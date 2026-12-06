import AppKit
import AVFoundation
import CoreMedia
import SwiftUI

final class VideoItem: ObservableObject, Identifiable {
    let id = UUID()
    let url: URL
    let player: AVPlayer

    @Published var worldRect: CGRect
    @Published var naturalAspectRatio: CGFloat = 16.0 / 9.0
    @Published var isPlaying: Bool = true
    @Published var isMuted: Bool = true
    @Published var isLooping: Bool = true
    @Published var rateIndex: Int = 2 // 1.0x
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0

    let playbackRates: [Float] = [0.25, 0.5, 1.0, 1.5, 2.0]
    var isSeeking: Bool = false

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?

    var currentRate: Float {
        playbackRates[rateIndex]
    }

    var rateLabel: String {
        let r = currentRate
        return r == floor(r) ? "\(Int(r))x" : String(format: "%.2gx", r)
    }

    init(url: URL, worldRect: CGRect) {
        self.url = url
        self.worldRect = worldRect
        let item = AVPlayerItem(url: url)
        self.player = AVPlayer(playerItem: item)
        self.player.isMuted = true
        self.player.actionAtItemEnd = .none

        loadMetadata(item: item)
        attachObservers(item: item)

        self.player.play()
        self.player.rate = currentRate
    }

    deinit {
        cleanup()
    }

    func cleanup() {
        player.pause()
        if let token = timeObserver {
            player.removeTimeObserver(token)
            timeObserver = nil
        }
        if let obs = endObserver {
            NotificationCenter.default.removeObserver(obs)
            endObserver = nil
        }
        player.replaceCurrentItem(with: nil)
    }

    private func loadMetadata(item: AVPlayerItem) {
        let asset = item.asset
        Task {
            do {
                let tracks = try await asset.loadTracks(withMediaType: .video)
                if let track = tracks.first {
                    let size = try await track.load(.naturalSize)
                    let transform = try await track.load(.preferredTransform)
                    let transformed = size.applying(transform)
                    let w = abs(transformed.width)
                    let h = abs(transformed.height)
                    if w > 0 && h > 0 {
                        let ratio = w / h
                        await MainActor.run {
                            self.naturalAspectRatio = ratio
                            let targetH = max(160, min(600, self.worldRect.width / ratio))
                            let targetW = max(240, targetH * ratio)
                            self.worldRect.size = CGSize(width: targetW, height: targetH)
                        }
                    }
                }
                let dur = try await asset.load(.duration)
                let secs = CMTimeGetSeconds(dur)
                if secs.isFinite && secs > 0 {
                    await MainActor.run {
                        self.duration = secs
                    }
                }
            } catch {
                // Keep default 16:9 ratio
            }
        }
    }

    private func attachObservers(item: AVPlayerItem) {
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self, !self.isSeeking else { return }
            let secs = CMTimeGetSeconds(time)
            if secs.isFinite {
                self.currentTime = secs
            }
            if self.duration <= 0 {
                let dur = CMTimeGetSeconds(item.duration)
                if dur.isFinite && dur > 0 {
                    self.duration = dur
                }
            }
            let playingNow = self.player.timeControlStatus == .playing || self.player.rate > 0
            if self.isPlaying != playingNow {
                self.isPlaying = playingNow
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            if self.isLooping {
                self.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                    guard let self = self else { return }
                    self.player.play()
                    self.player.rate = self.currentRate
                    self.isPlaying = true
                }
            } else {
                self.player.pause()
                self.isPlaying = false
            }
        }
    }

    func play() {
        player.play()
        player.rate = currentRate
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { play() }
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        player.isMuted = muted
    }

    func toggleMute() {
        setMuted(!isMuted)
    }

    func toggleLoop() {
        isLooping.toggle()
    }

    func cycleRate() {
        rateIndex = (rateIndex + 1) % playbackRates.count
        if isPlaying {
            player.rate = currentRate
        }
    }

    func stepBackward() {
        pause()
        player.currentItem?.step(byCount: -1)
    }

    func stepForward() {
        pause()
        player.currentItem?.step(byCount: 1)
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, max(duration, 0.01)))
        currentTime = clamped
        let t = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
    }
}

final class BoardStore: ObservableObject {
    @Published var items: [VideoItem] = []
    @Published var selectedID: UUID?
    @Published var zoomScale: CGFloat = 1.0
    @Published var panOffset: CGSize = .zero
    @Published var isAlwaysOnTop: Bool = false {
        didSet { onWindowConfigChanged?() }
    }
    @Published var windowOpacity: Double = 1.0 {
        didSet { onWindowConfigChanged?() }
    }

    var viewportSize: CGSize = CGSize(width: 1280, height: 740)
    var onWindowConfigChanged: (() -> Void)?
    var onRequestImportPanel: (() -> Void)?

    let minZoom: CGFloat = 0.15
    let maxZoom: CGFloat = 4.0

    static let supportedExtensions: Set<String> = ["mp4", "mov", "m4v", "qt", "mpg", "mpeg", "ts", "mts", "m2ts"]

    var isAnyPlaying: Bool {
        items.contains { $0.isPlaying }
    }

    var areAllMuted: Bool {
        items.allSatisfy { $0.isMuted }
    }

    var zoomPercentText: String {
        "\(Int(round(zoomScale * 100)))%"
    }

    func viewToWorld(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: (point.x - panOffset.width) / zoomScale,
            y: (point.y - panOffset.height) / zoomScale
        )
    }

    func worldToView(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.origin.x * zoomScale + panOffset.width,
            y: rect.origin.y * zoomScale + panOffset.height,
            width: rect.width * zoomScale,
            height: rect.height * zoomScale
        )
    }

    func zoom(to newZoom: CGFloat, anchorInView anchor: CGPoint) {
        let clamped = min(max(newZoom, minZoom), maxZoom)
        guard abs(clamped - zoomScale) > 0.0005 else { return }
        let worldAtAnchor = viewToWorld(anchor)
        zoomScale = clamped
        panOffset = CGSize(
            width: anchor.x - worldAtAnchor.x * zoomScale,
            height: anchor.y - worldAtAnchor.y * zoomScale
        )
    }

    func zoomIn() {
        let center = CGPoint(x: viewportSize.width * 0.5, y: viewportSize.height * 0.5)
        zoom(to: zoomScale * 1.2, anchorInView: center)
    }

    func zoomOut() {
        let center = CGPoint(x: viewportSize.width * 0.5, y: viewportSize.height * 0.5)
        zoom(to: zoomScale / 1.2, anchorInView: center)
    }

    func resetViewport() {
        withAnimation(.easeInOut(duration: 0.2)) {
            zoomScale = 1.0
            panOffset = .zero
        }
    }

    func fitAllVideos() {
        guard !items.isEmpty else {
            resetViewport()
            return
        }
        var unionRect = items[0].worldRect
        for item in items.dropFirst() {
            unionRect = unionRect.union(item.worldRect)
        }
        guard unionRect.width > 1 && unionRect.height > 1 else { return }

        let pad: CGFloat = 44
        let availW = max(120, viewportSize.width - pad * 2)
        let availH = max(120, viewportSize.height - pad * 2)
        let targetScale = min(max(min(availW / unionRect.width, availH / unionRect.height), minZoom), 1.5)

        withAnimation(.easeInOut(duration: 0.22)) {
            zoomScale = targetScale
            panOffset = CGSize(
                width: (viewportSize.width - unionRect.width * targetScale) * 0.5 - unionRect.minX * targetScale,
                height: (viewportSize.height - unionRect.height * targetScale) * 0.5 - unionRect.minY * targetScale
            )
        }
    }

    func addVideos(urls: [URL], dropPointInView: CGPoint? = nil) {
        let validURLs = urls.filter { BoardStore.supportedExtensions.contains($0.pathExtension.lowercased()) }
        guard !validURLs.isEmpty else { return }

        let wasEmpty = items.isEmpty
        let defaultW: CGFloat = 480
        let defaultH: CGFloat = 270

        for (idx, url) in validURLs.enumerated() {
            let worldCenter: CGPoint
            if let pt = dropPointInView {
                worldCenter = viewToWorld(pt)
            } else {
                worldCenter = viewToWorld(CGPoint(x: viewportSize.width * 0.5, y: viewportSize.height * 0.5))
            }
            let offset = CGFloat((items.count + idx) % 8) * 38.0
            let rect = CGRect(
                x: worldCenter.x - defaultW * 0.5 + offset,
                y: worldCenter.y - defaultH * 0.5 + offset,
                width: defaultW,
                height: defaultH
            )
            let item = VideoItem(url: url, worldRect: rect)
            items.append(item)
            selectedID = item.id
        }

        if wasEmpty && validURLs.count > 1 {
            arrangeInGrid()
        }
    }

    func removeItem(_ item: VideoItem) {
        item.cleanup()
        items.removeAll { $0.id == item.id }
        if selectedID == item.id {
            selectedID = nil
        }
    }

    func removeSelected() {
        guard let id = selectedID, let item = items.first(where: { $0.id == id }) else { return }
        removeItem(item)
    }

    func clearAll() {
        items.forEach { $0.cleanup() }
        items.removeAll()
        selectedID = nil
        resetViewport()
    }

    func bringToFront(_ item: VideoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }), idx != items.count - 1 else { return }
        items.remove(at: idx)
        items.append(item)
    }

    func togglePlayPauseAll() {
        guard !items.isEmpty else { return }
        if isAnyPlaying {
            items.forEach { $0.pause() }
        } else {
            items.forEach { $0.play() }
        }
        objectWillChange.send()
    }

    func toggleMuteAll() {
        guard !items.isEmpty else { return }
        let shouldMute = !areAllMuted
        items.forEach { $0.setMuted(shouldMute) }
        objectWillChange.send()
    }

    func stepBackwardSelectedOrAll() {
        if let id = selectedID, let item = items.first(where: { $0.id == id }) {
            item.stepBackward()
        } else {
            items.forEach { $0.stepBackward() }
        }
    }

    func stepForwardSelectedOrAll() {
        if let id = selectedID, let item = items.first(where: { $0.id == id }) {
            item.stepForward()
        } else {
            items.forEach { $0.stepForward() }
        }
    }

    func arrangeInGrid() {
        guard !items.isEmpty else { return }
        let count = items.count
        let pad: CGFloat = 20
        let cols = Int(ceil(sqrt(Double(count))))
        let rows = Int(ceil(Double(count) / Double(cols)))

        let availW = max(320, viewportSize.width - pad * CGFloat(cols + 1))
        let availH = max(220, viewportSize.height - pad * CGFloat(rows + 1))
        let cellW = availW / CGFloat(cols)
        let cellH = availH / CGFloat(rows)

        withAnimation(.easeInOut(duration: 0.24)) {
            zoomScale = 1.0
            panOffset = .zero
            for (index, item) in items.enumerated() {
                let row = index / cols
                let col = index % cols
                let ratio = item.naturalAspectRatio
                var w = cellW
                var h = w / ratio
                if h > cellH {
                    h = cellH
                    w = h * ratio
                }
                let cellX = pad + CGFloat(col) * (cellW + pad)
                let cellY = pad + CGFloat(row) * (cellH + pad)
                let x = cellX + (cellW - w) * 0.5
                let y = cellY + (cellH - h) * 0.5
                item.worldRect = CGRect(x: x, y: y, width: max(220, w), height: max(135, h))
            }
        }
    }
}
