import AppKit
import AVFoundation
import SwiftUI

/// High-performance virtualized text viewer backed by AppKit NSScrollView + NSTextView.
/// Uses non-contiguous layout so even multi-megabyte / 100k+ word documents open and scroll at 60fps.
struct FastTextDocumentView: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    let onFocus: () -> Void

    final class Coordinator {
        var appliedTextVersion: Int = -1
        var appliedFontSize: CGFloat = -1
        var appliedTextCount: Int = -1
        var isLoaded: Bool = false
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor(calibratedRed: 0.085, green: 0.092, blue: 0.112, alpha: 1.0)
        scrollView.scrollerStyle = .overlay

        let textView = NonBlockingTextView()
        textView.onMouseDownFocus = onFocus
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.drawsBackground = true
        textView.backgroundColor = NSColor(calibratedRed: 0.085, green: 0.092, blue: 0.112, alpha: 1.0)
        textView.textColor = NSColor(calibratedRed: 0.94, green: 0.93, blue: 0.90, alpha: 1.0)
        textView.textContainerInset = NSSize(width: 14, height: 14)

        // Disable all expensive automatic detectors / spellcheckers for huge docs
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false

        // Critical: non-contiguous virtualized layout for instant large-document performance
        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 420, height: CGFloat.greatestFiniteMagnitude)

        scrollView.documentView = textView
        applyIfNeeded(textView: textView, coordinator: context.coordinator)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NonBlockingTextView else { return }
        textView.onMouseDownFocus = onFocus
        applyIfNeeded(textView: textView, coordinator: context.coordinator)
    }

    private func applyIfNeeded(textView: NSTextView, coordinator: Coordinator) {
        let needsTextUpdate = !coordinator.isLoaded || coordinator.appliedTextCount != text.utf16.count
        let needsFontUpdate = abs(coordinator.appliedFontSize - fontSize) > 0.1

        guard needsTextUpdate || needsFontUpdate else { return }

        let font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4.5

        if needsTextUpdate {
            textView.textStorage?.beginEditing()
            textView.string = text
            let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
            textView.textStorage?.addAttributes([
                .font: font,
                .foregroundColor: NSColor(calibratedRed: 0.94, green: 0.93, blue: 0.90, alpha: 1.0),
                .paragraphStyle: paragraph
            ], range: fullRange)
            textView.textStorage?.endEditing()
            coordinator.appliedTextCount = text.utf16.count
            coordinator.appliedFontSize = fontSize
            coordinator.isLoaded = true
        } else if needsFontUpdate {
            let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
            textView.textStorage?.beginEditing()
            textView.textStorage?.addAttribute(.font, value: font, range: fullRange)
            textView.textStorage?.endEditing()
            coordinator.appliedFontSize = fontSize
        }
    }

    final class NonBlockingTextView: NSTextView {
        var onMouseDownFocus: (() -> Void)?

        override func mouseDown(with event: NSEvent) {
            onMouseDownFocus?()
            super.mouseDown(with: event)
        }
    }
}

struct AVPlayerSurfaceView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> PlayerHostNSView {
        let view = PlayerHostNSView()
        view.playerLayer.player = player
        return view
    }

    func updateNSView(_ nsView: PlayerHostNSView, context: Context) {
        if nsView.playerLayer.player !== player {
            nsView.playerLayer.player = player
        }
    }

    final class PlayerHostNSView: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer?.backgroundColor = NSColor.black.cgColor
            playerLayer.videoGravity = .resizeAspect
            playerLayer.backgroundColor = NSColor.black.cgColor
            layer?.addSublayer(playerLayer)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            playerLayer.frame = bounds
            CATransaction.commit()
        }
    }
}

struct VideoCardView: View {
    @ObservedObject var item: VideoItem
    @ObservedObject var store: BoardStore

    @State private var isHovered = false
    @State private var dragStartWorldOrigin: CGPoint?
    @State private var resizeStartWorldSize: CGSize?
    @State private var copiedFeedback = false

    private var isSelected: Bool {
        store.selectedID == item.id
    }

    private var viewRect: CGRect {
        store.worldToView(item.worldRect)
    }

    var body: some View {
        let rect = viewRect
        ZStack {
            switch item.kind {
            case .video:
                videoContent
            case .image:
                imageContent
            case .text:
                textContent
            }

            // Bottom-right large resize handle
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    resizeHandle
                }
            }
        }
        .frame(width: max(90, rect.width), height: max(60, rect.height))
        .background(item.kind == .text ? Color(red: 0.085, green: 0.092, blue: 0.112) : Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    isSelected ? Color(red: 0.25, green: 0.56, blue: 1.0) : Color.white.opacity(0.16),
                    lineWidth: isSelected ? 2.5 : 1.0
                )
        )
        .shadow(color: Color.black.opacity(isSelected ? 0.65 : 0.45), radius: isSelected ? 20 : 14, x: 0, y: 8)
        .position(x: rect.midX, y: rect.midY)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    // MARK: - Video Card

    private var videoContent: some View {
        ZStack {
            if let player = item.player {
                AVPlayerSurfaceView(player: player)
                    .allowsHitTesting(false)
            }

            // Invisible hit layer for drag-move & double-click play/pause
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    selectAndFocus()
                    item.togglePlayPause()
                }
                .onTapGesture(count: 1) {
                    selectAndFocus()
                }
                .gesture(cardDragGesture)

            // Hover cinematic gradient overlays
            VStack(spacing: 0) {
                videoTopOverlayBar
                Spacer(minLength: 0)
                videoBottomOverlayBar
            }
            .opacity(isHovered ? 1.0 : 0.0)
            .animation(.easeOut(duration: 0.15), value: isHovered)
        }
    }

    // MARK: - Image Card

    private var imageContent: some View {
        ZStack {
            if let nsImage = item.image {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .allowsHitTesting(false)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.system(size: 28))
                        .foregroundColor(.white.opacity(0.4))
                    Text("无法加载图片")
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.5))
                }
            }

            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    selectAndFocus()
                }
                .gesture(cardDragGesture)

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "photo.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 0.40, green: 0.78, blue: 1.0))

                    Text(item.url.lastPathComponent)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 6)

                    if let sz = item.image?.size, sz.width > 0, sz.height > 0 {
                        Text("\(Int(sz.width))×\(Int(sz.height))")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundColor(.white.opacity(0.75))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }

                    TileIconButton(
                        systemName: "xmark",
                        tint: Color(red: 1.0, green: 0.42, blue: 0.44),
                        hoverBg: Color.red.opacity(0.28),
                        helpText: "移除图片"
                    ) {
                        store.removeItem(item)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    LinearGradient(
                        colors: [Color.black.opacity(0.84), Color.black.opacity(0.35), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                Spacer(minLength: 0)
            }
            .opacity(isHovered ? 1.0 : 0.0)
            .animation(.easeOut(duration: 0.15), value: isHovered)
        }
    }

    // MARK: - Text Card (Direct Display)

    private var textContent: some View {
        VStack(spacing: 0) {
            // Draggable document header bar
            HStack(spacing: 8) {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(red: 0.98, green: 0.68, blue: 0.28))

                Text(item.url.lastPathComponent)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 6)

                // Font size - / +
                TileIconButton(
                    systemName: "textformat.size.smaller",
                    tint: .white.opacity(0.82),
                    helpText: "缩小字号"
                ) {
                    item.adjustTextFontSize(delta: -2)
                }

                TileIconButton(
                    systemName: "textformat.size.larger",
                    tint: .white.opacity(0.82),
                    helpText: "放大字号"
                ) {
                    item.adjustTextFontSize(delta: 2)
                }

                // Copy all text
                TileIconButton(
                    systemName: copiedFeedback ? "checkmark" : "doc.on.doc",
                    tint: copiedFeedback ? Color(red: 0.24, green: 0.88, blue: 0.54) : .white.opacity(0.82),
                    helpText: "复制全部文本"
                ) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.textContent, forType: .string)
                    copiedFeedback = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        copiedFeedback = false
                    }
                }

                TileIconButton(
                    systemName: "xmark",
                    tint: Color(red: 1.0, green: 0.42, blue: 0.44),
                    hoverBg: Color.red.opacity(0.28),
                    helpText: "移除文本"
                ) {
                    store.removeItem(item)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(red: 0.125, green: 0.135, blue: 0.162))
            .contentShape(Rectangle())
            .onTapGesture { selectAndFocus() }
            .gesture(cardDragGesture)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            if let notice = item.textTruncatedNotice {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Color(red: 0.98, green: 0.68, blue: 0.28))
                    Text(notice)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color(red: 0.98, green: 0.68, blue: 0.28).opacity(0.12))
            }

            // Virtualized high-speed text document body (60fps even on huge documents)
            if item.isLoadingText {
                VStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在极速加载文档…")
                        .font(.system(size: 12.5))
                        .foregroundColor(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 0.085, green: 0.092, blue: 0.112))
            } else {
                FastTextDocumentView(
                    text: item.textContent,
                    fontSize: item.textFontSize,
                    onFocus: { selectAndFocus() }
                )
            }
        }
    }

    // MARK: - Shared Gestures & Overlays

    private var cardDragGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("canvasSpace"))
            .onChanged { value in
                if dragStartWorldOrigin == nil {
                    selectAndFocus()
                    dragStartWorldOrigin = item.worldRect.origin
                }
                guard let start = dragStartWorldOrigin else { return }
                let scale = max(0.05, store.zoomScale)
                item.worldRect.origin = CGPoint(
                    x: start.x + value.translation.width / scale,
                    y: start.y + value.translation.height / scale
                )
            }
            .onEnded { _ in
                dragStartWorldOrigin = nil
                store.scheduleAutoSave()
            }
    }

    private func selectAndFocus() {
        store.selectedID = item.id
        store.bringToFront(item)
    }

    private var videoTopOverlayBar: some View {
        HStack(spacing: 8) {
            Text(item.url.lastPathComponent)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 6)

            TileIconButton(
                systemName: item.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                tint: item.isMuted ? Color.white.opacity(0.75) : Color(red: 0.24, green: 0.88, blue: 0.54),
                helpText: "静音 / 取消静音"
            ) {
                item.toggleMute()
            }

            Button {
                item.cycleRate()
            } label: {
                Text(item.rateLabel)
                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                    .foregroundColor(.white)
                    .frame(width: 44, height: 26)
                    .background(Color.white.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.white.opacity(0.20), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .help("切换播放倍速 (0.25x ~ 2x)")

            TileIconButton(
                systemName: "repeat",
                tint: item.isLooping ? Color(red: 0.30, green: 0.62, blue: 1.0) : Color.white.opacity(0.65),
                helpText: "循环播放"
            ) {
                item.toggleLoop()
            }

            TileIconButton(
                systemName: "xmark",
                tint: Color(red: 1.0, green: 0.42, blue: 0.44),
                hoverBg: Color.red.opacity(0.28),
                helpText: "移除视频"
            ) {
                store.removeItem(item)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.84), Color.black.opacity(0.35), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var videoBottomOverlayBar: some View {
        HStack(spacing: 8) {
            TileIconButton(
                systemName: item.isPlaying ? "pause.fill" : "play.fill",
                tint: .white,
                helpText: "播放 / 暂停 (双击画面)"
            ) {
                item.togglePlayPause()
            }

            TileIconButton(
                systemName: "backward.frame.fill",
                tint: .white.opacity(0.9),
                helpText: "上一帧 (←)"
            ) {
                item.stepBackward()
            }

            TileIconButton(
                systemName: "forward.frame.fill",
                tint: .white.opacity(0.9),
                helpText: "下一帧 (→)"
            ) {
                item.stepForward()
            }

            Slider(
                value: Binding(
                    get: { item.currentTime },
                    set: { newVal in
                        item.seek(to: newVal)
                    }
                ),
                in: 0...max(item.duration, 0.1),
                onEditingChanged: { editing in
                    item.isSeeking = editing
                }
            )
            .tint(Color(red: 0.28, green: 0.58, blue: 1.0))

            if viewRect.width > 330 {
                Text("\(formatTime(item.currentTime)) / \(formatTime(item.duration))")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.92))
                    .frame(width: 90, alignment: .trailing)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 24)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(
            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.45), Color.black.opacity(0.86)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var resizeHandle: some View {
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: 6, y: 18))
                path.addLine(to: CGPoint(x: 18, y: 6))
                path.move(to: CGPoint(x: 11, y: 18))
                path.addLine(to: CGPoint(x: 18, y: 11))
            }
            .stroke(Color.white.opacity(isHovered ? 0.95 : 0.45), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        .frame(width: 24, height: 24)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.crosshair.push()
            } else {
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named("canvasSpace"))
                .onChanged { value in
                    if resizeStartWorldSize == nil {
                        selectAndFocus()
                        resizeStartWorldSize = item.worldRect.size
                    }
                    guard let startSize = resizeStartWorldSize else { return }
                    let scale = max(0.05, store.zoomScale)
                    let dx = value.translation.width / scale
                    let dy = value.translation.height / scale

                    // Text cards always resize freely; video/image preserve aspect ratio unless Shift is held
                    let freeAspect = (item.kind == .text) || NSEvent.modifierFlags.contains(.shift)

                    let proposedW = max(180, startSize.width + dx)
                    let proposedH = max(110, startSize.height + dy)
                    if freeAspect {
                        item.worldRect.size = CGSize(width: proposedW, height: proposedH)
                    } else {
                        let ratio = item.naturalAspectRatio
                        if abs(dx) >= abs(dy) {
                            item.worldRect.size = CGSize(width: proposedW, height: max(110, proposedW / ratio))
                        } else {
                            item.worldRect.size = CGSize(width: max(180, proposedH * ratio), height: proposedH)
                        }
                    }
                }
                .onEnded { _ in
                    resizeStartWorldSize = nil
                    store.scheduleAutoSave()
                }
        )
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private struct TileIconButton: View {
    let systemName: String
    let tint: Color
    var hoverBg: Color = Color.white.opacity(0.18)
    let helpText: String
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 30, height: 30)
                .background(hovered ? hoverBg : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hovered = $0 }
    }
}
