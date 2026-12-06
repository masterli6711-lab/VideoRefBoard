import AppKit
import AVFoundation
import CoreMedia
import SwiftUI

enum BoardItemKind {
    case video
    case image
    case text
}

final class VideoItem: ObservableObject, Identifiable {
    let id = UUID()
    let url: URL
    let kind: BoardItemKind

    // Video state
    let player: AVPlayer?
    @Published var isPlaying: Bool = true
    @Published var isMuted: Bool = true
    @Published var isLooping: Bool = true
    @Published var rateIndex: Int = 2 // 1.0x
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0

    // Image state
    @Published var image: NSImage?

    // Text state
    @Published var textContent: String = ""
    @Published var isLoadingText: Bool = false
    @Published var textTruncatedNotice: String?
    @Published var textFontSize: CGFloat = 14.5

    // Common layout state
    @Published var worldRect: CGRect
    @Published var naturalAspectRatio: CGFloat = 16.0 / 9.0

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

    init(url: URL, kind: BoardItemKind, worldRect: CGRect) {
        self.url = url
        self.kind = kind
        self.worldRect = worldRect

        switch kind {
        case .video:
            let item = AVPlayerItem(url: url)
            let avPlayer = AVPlayer(playerItem: item)
            avPlayer.isMuted = true
            avPlayer.actionAtItemEnd = .none
            self.player = avPlayer

            loadVideoMetadata(item: item)
            attachVideoObservers(item: item)

            avPlayer.play()
            avPlayer.rate = currentRate

        case .image:
            self.player = nil
            self.isPlaying = false
            self.isMuted = true
            loadImage(url: url)

        case .text:
            self.player = nil
            self.isPlaying = false
            self.isMuted = true
            self.naturalAspectRatio = 4.0 / 3.0
            loadText(url: url)
        }
    }

    deinit {
        cleanup()
    }

    func cleanup() {
        guard let player = player else { return }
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

    // MARK: - Loaders

    private func loadImage(url: URL) {
        if let nsImg = NSImage(contentsOf: url) {
            self.image = nsImg
            let size = nsImg.size
            if size.width > 0 && size.height > 0 {
                let ratio = size.width / size.height
                self.naturalAspectRatio = ratio
                let targetH = max(180, min(560, worldRect.width / ratio))
                let targetW = max(220, targetH * ratio)
                self.worldRect.size = CGSize(width: targetW, height: targetH)
            }
        }
    }

    private func loadText(url: URL) {
        self.worldRect.size = CGSize(width: 460, height: 360)
        self.isLoadingText = true

        Task.detached(priority: .userInitiated) {
            let maxBytes = 2 * 1024 * 1024 // 2 MB cap (~600k+ CJK chars) to keep memory & layout instant
            var loadedText = "无法读取文本文件内容"
            var truncatedMsg: String? = nil

            if let handle = try? FileHandle(forReadingFrom: url) {
                defer { try? handle.close() }
                let fileSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
                let data: Data
                if fileSize > maxBytes {
                    data = (try? handle.read(upToCount: maxBytes)) ?? Data()
                    let mb = String(format: "%.1f MB", Double(fileSize) / (1024.0 * 1024.0))
                    truncatedMsg = "文件较大（\(mb)），已极速预览前 2 MB 内容"
                } else {
                    data = (try? handle.readToEnd()) ?? Data()
                }

                if let utf8 = String(data: data, encoding: .utf8) {
                    loadedText = utf8
                } else if let gb18030 = String(
                    data: data,
                    encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
                ) {
                    loadedText = gb18030
                } else if let utf16 = String(data: data, encoding: .utf16) {
                    loadedText = utf16
                } else {
                    loadedText = String(decoding: data, as: UTF8.self)
                }
            }

            await MainActor.run {
                self.textContent = loadedText
                self.textTruncatedNotice = truncatedMsg
                self.isLoadingText = false
            }
        }
    }

    private func loadVideoMetadata(item: AVPlayerItem) {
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

    private func attachVideoObservers(item: AVPlayerItem) {
        guard let player = player else { return }
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self, let player = self.player, !self.isSeeking else { return }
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
            let playingNow = player.timeControlStatus == .playing || player.rate > 0
            if self.isPlaying != playingNow {
                self.isPlaying = playingNow
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, let player = self.player else { return }
            if self.isLooping {
                player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                    guard let self = self, let player = self.player else { return }
                    player.play()
                    player.rate = self.currentRate
                    self.isPlaying = true
                }
            } else {
                player.pause()
                self.isPlaying = false
            }
        }
    }

    // MARK: - Controls

    func play() {
        guard let player = player else { return }
        player.play()
        player.rate = currentRate
        isPlaying = true
    }

    func pause() {
        guard let player = player else { return }
        player.pause()
        isPlaying = false
    }

    func togglePlayPause() {
        guard kind == .video else { return }
        if isPlaying { pause() } else { play() }
    }

    func setMuted(_ muted: Bool) {
        guard let player = player else { return }
        isMuted = muted
        player.isMuted = muted
    }

    func toggleMute() {
        guard kind == .video else { return }
        setMuted(!isMuted)
    }

    func toggleLoop() {
        guard kind == .video else { return }
        isLooping.toggle()
    }

    func cycleRate() {
        guard let player = player else { return }
        rateIndex = (rateIndex + 1) % playbackRates.count
        if isPlaying {
            player.rate = currentRate
        }
    }

    func stepBackward() {
        guard let player = player else { return }
        pause()
        player.currentItem?.step(byCount: -1)
    }

    func stepForward() {
        guard let player = player else { return }
        pause()
        player.currentItem?.step(byCount: 1)
    }

    func seek(to seconds: Double) {
        guard let player = player else { return }
        let clamped = max(0, min(seconds, max(duration, 0.01)))
        currentTime = clamped
        let t = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func adjustTextFontSize(delta: CGFloat) {
        textFontSize = min(max(textFontSize + delta, 10), 36)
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

    static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "qt", "mpg", "mpeg", "ts", "mts", "m2ts"]
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "heic", "heif", "gif", "tiff", "tif", "bmp"]
    static let textExtensions: Set<String> = ["txt", "md", "markdown", "srt", "vtt", "ass", "json", "csv", "log", "yaml", "yml", "xml", "py", "js", "swift", "html", "css", "rtf"]

    static func detectKind(for url: URL) -> BoardItemKind? {
        let ext = url.pathExtension.lowercased()
        if videoExtensions.contains(ext) { return .video }
        if imageExtensions.contains(ext) { return .image }
        if textExtensions.contains(ext) { return .text }
        return nil
    }

    var videoItems: [VideoItem] {
        items.filter { $0.kind == .video }
    }

    var hasVideos: Bool {
        !videoItems.isEmpty
    }

    var isAnyPlaying: Bool {
        videoItems.contains { $0.isPlaying }
    }

    var areAllMuted: Bool {
        videoItems.allSatisfy { $0.isMuted }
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

    func addFiles(urls: [URL], dropPointInView: CGPoint? = nil) {
        let typedURLs: [(URL, BoardItemKind)] = urls.compactMap { url in
            guard let kind = BoardStore.detectKind(for: url) else { return nil }
            return (url, kind)
        }
        guard !typedURLs.isEmpty else { return }

        let wasEmpty = items.isEmpty
        let defaultW: CGFloat = 480
        let defaultH: CGFloat = 270

        for (idx, pair) in typedURLs.enumerated() {
            let (url, kind) = pair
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
            let item = VideoItem(url: url, kind: kind, worldRect: rect)
            items.append(item)
            selectedID = item.id
        }

        if wasEmpty && typedURLs.count > 1 {
            arrangeInGrid()
        }
    }

    // Backwards-compatible alias
    func addVideos(urls: [URL], dropPointInView: CGPoint? = nil) {
        addFiles(urls: urls, dropPointInView: dropPointInView)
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
        guard hasVideos else { return }
        if isAnyPlaying {
            videoItems.forEach { $0.pause() }
        } else {
            videoItems.forEach { $0.play() }
        }
        objectWillChange.send()
    }

    func toggleMuteAll() {
        guard hasVideos else { return }
        let shouldMute = !areAllMuted
        videoItems.forEach { $0.setMuted(shouldMute) }
        objectWillChange.send()
    }

    func stepBackwardSelectedOrAll() {
        if let id = selectedID, let item = items.first(where: { $0.id == id }), item.kind == .video {
            item.stepBackward()
        } else {
            videoItems.forEach { $0.stepBackward() }
        }
    }

    func stepForwardSelectedOrAll() {
        if let id = selectedID, let item = items.first(where: { $0.id == id }), item.kind == .video {
            item.stepForward()
        } else {
            videoItems.forEach { $0.stepForward() }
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
                let cellX = pad + CGFloat(col) * (cellW + pad)
                let cellY = pad + CGFloat(row) * (cellH + pad)

                if item.kind == .text {
                    item.worldRect = CGRect(x: cellX, y: cellY, width: max(240, cellW), height: max(180, cellH))
                } else {
                    let ratio = item.naturalAspectRatio
                    var w = cellW
                    var h = w / ratio
                    if h > cellH {
                        h = cellH
                        w = h * ratio
                    }
                    let x = cellX + (cellW - w) * 0.5
                    let y = cellY + (cellH - h) * 0.5
                    item.worldRect = CGRect(x: x, y: y, width: max(220, w), height: max(135, h))
                }
            }
        }
    }
}
