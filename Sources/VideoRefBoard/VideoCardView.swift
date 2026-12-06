import AppKit
import AVFoundation
import SwiftUI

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

    private var isSelected: Bool {
        store.selectedID == item.id
    }

    private var viewRect: CGRect {
        store.worldToView(item.worldRect)
    }

    var body: some View {
        let rect = viewRect
        ZStack {
            // Native hardware-accelerated video surface
            AVPlayerSurfaceView(player: item.player)
                .allowsHitTesting(false)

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
                .gesture(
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
                        }
                )

            // Hover cinematic gradient overlays
            VStack(spacing: 0) {
                topOverlayBar
                Spacer(minLength: 0)
                bottomOverlayBar
            }
            .opacity(isHovered ? 1.0 : 0.0)
            .animation(.easeOut(duration: 0.15), value: isHovered)

            // Bottom-right large resize handle
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    resizeHandle
                }
            }
        }
        .frame(width: max(80, rect.width), height: max(50, rect.height))
        .background(Color.black)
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

    private func selectAndFocus() {
        store.selectedID = item.id
        store.bringToFront(item)
    }

    private var topOverlayBar: some View {
        HStack(spacing: 8) {
            Text(item.url.lastPathComponent)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 6)

            // Mute button
            TileIconButton(
                systemName: item.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                tint: item.isMuted ? Color.white.opacity(0.75) : Color(red: 0.24, green: 0.88, blue: 0.54),
                helpText: "静音 / 取消静音"
            ) {
                item.toggleMute()
            }

            // Playback speed pill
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

            // Loop button
            TileIconButton(
                systemName: "repeat",
                tint: item.isLooping ? Color(red: 0.30, green: 0.62, blue: 1.0) : Color.white.opacity(0.65),
                helpText: "循环播放"
            ) {
                item.toggleLoop()
            }

            // Close button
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

    private var bottomOverlayBar: some View {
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
                    let freeAspect = NSEvent.modifierFlags.contains(.shift)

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
