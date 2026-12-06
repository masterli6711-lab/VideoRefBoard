import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var store: BoardStore

    var body: some View {
        VStack(spacing: 0) {
            topStudioBar
            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 1)
            InfiniteCanvasView(store: store)
        }
        .background(Color(red: 0.055, green: 0.059, blue: 0.072))
        .overlay(
            Rectangle()
                .stroke(
                    store.isAlwaysOnTop ? Color(red: 1.0, green: 0.56, blue: 0.14).opacity(0.85) : Color.clear,
                    lineWidth: store.isAlwaysOnTop ? 3 : 0
                )
                .allowsHitTesting(false)
        )
        .preferredColorScheme(.dark)
    }

    private var topStudioBar: some View {
        HStack(spacing: 10) {
            // App icon badge
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }

            // Primary import button
            ToolbarPillButton(
                title: "导入素材",
                systemName: "plus.rectangle.on.folder",
                variant: .primary,
                disabled: false
            ) {
                store.onRequestImportPanel?()
            }
            .help("导入视频、图片或文本文件 (⌘O)")

            ToolbarPillButton(
                title: store.isAnyPlaying ? "全部暂停" : "全部播放",
                systemName: store.isAnyPlaying ? "pause.fill" : "play.fill",
                variant: .secondary,
                disabled: !store.hasVideos
            ) {
                store.togglePlayPauseAll()
            }
            .help("全部视频播放 / 暂停 (Space)")

            ToolbarPillButton(
                title: store.areAllMuted ? "取消静音" : "全静音",
                systemName: store.areAllMuted ? "speaker.wave.2.fill" : "speaker.slash.fill",
                variant: .secondary,
                disabled: !store.hasVideos
            ) {
                store.toggleMuteAll()
            }
            .help("全部视频静音 / 取消静音 (⌘M)")

            ToolbarPillButton(
                title: "网格排布",
                systemName: "square.grid.2x2",
                variant: .secondary,
                disabled: store.items.isEmpty
            ) {
                store.arrangeInGrid()
            }
            .help("一键整齐排列所有视频 (⌘G)")

            ToolbarPillButton(
                title: "清空",
                systemName: "trash",
                variant: .danger,
                disabled: store.items.isEmpty
            ) {
                store.clearAll()
            }
            .help("清空所有视频")

            // Count badge
            Text("\(store.items.count) 个参考")
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundColor(.white.opacity(0.72))
                .padding(.horizontal, 11)
                .frame(height: 30)
                .background(Color.white.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                )

            Spacer(minLength: 12)

            // Zoom HUD button
            ToolbarPillButton(
                title: store.zoomPercentText,
                systemName: "magnifyingglass",
                variant: .secondary,
                disabled: false
            ) {
                if abs(store.zoomScale - 1.0) < 0.02 && !store.items.isEmpty {
                    store.fitAllVideos()
                } else {
                    store.resetViewport()
                }
            }
            .help("点击重置 100% / 适应全部视频 (⌘0 / F) · 滚轮或双指捏合缩放")

            // Opacity slider group
            HStack(spacing: 7) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.68))

                Slider(value: $store.windowOpacity, in: 0.35...1.0)
                    .frame(width: 92)
                    .tint(Color(red: 0.30, green: 0.60, blue: 1.0))

                Text("\(Int(round(store.windowOpacity * 100)))%")
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.72))
                    .frame(width: 38, alignment: .trailing)
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(Color.white.opacity(0.055))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.09), lineWidth: 1)
            )
            .help("调整窗口整体透明度（方便半透明叠放参考）")

            // Always-on-top toggle
            ToolbarPillButton(
                title: store.isAlwaysOnTop ? "已置顶" : "始终置顶",
                systemName: store.isAlwaysOnTop ? "pin.fill" : "pin",
                variant: store.isAlwaysOnTop ? .amber : .secondary,
                disabled: false
            ) {
                store.isAlwaysOnTop.toggle()
            }
            .help("开启后窗口将一直叠放在其他软件上方，不会被点击盖住 (⌘T)")
        }
        .padding(.horizontal, 16)
        .frame(height: 64)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.125, green: 0.135, blue: 0.162),
                    Color(red: 0.092, green: 0.100, blue: 0.120)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

private struct ToolbarPillButton: View {
    enum Variant {
        case primary
        case secondary
        case amber
        case danger
    }

    let title: String
    let systemName: String
    let variant: Variant
    let disabled: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemName)
                    .font(.system(size: 14, weight: .semibold))
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .fixedSize()
            }
            .foregroundColor(foregroundColor)
            .padding(.horizontal, 13)
            .frame(height: 38)
            .background(backgroundFill)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(borderColor, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovered = $0 }
    }

    private var foregroundColor: Color {
        switch variant {
        case .primary, .amber:
            return .white
        case .secondary:
            return .white.opacity(0.95)
        case .danger:
            return isHovered ? Color(red: 1.0, green: 0.44, blue: 0.46) : .white.opacity(0.75)
        }
    }

    @ViewBuilder
    private var backgroundFill: some View {
        switch variant {
        case .primary:
            LinearGradient(
                colors: isHovered
                    ? [Color(red: 0.30, green: 0.60, blue: 1.0), Color(red: 0.22, green: 0.50, blue: 0.98)]
                    : [Color(red: 0.22, green: 0.52, blue: 1.0), Color(red: 0.16, green: 0.42, blue: 0.94)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .amber:
            LinearGradient(
                colors: isHovered
                    ? [Color(red: 1.0, green: 0.64, blue: 0.22), Color(red: 0.96, green: 0.50, blue: 0.10)]
                    : [Color(red: 0.98, green: 0.56, blue: 0.14), Color(red: 0.90, green: 0.44, blue: 0.08)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .danger:
            isHovered ? Color.red.opacity(0.24) : Color(red: 0.145, green: 0.155, blue: 0.185)
        case .secondary:
            isHovered ? Color(red: 0.205, green: 0.220, blue: 0.260) : Color(red: 0.145, green: 0.155, blue: 0.185)
        }
    }

    private var borderColor: Color {
        switch variant {
        case .primary, .amber:
            return Color.white.opacity(0.26)
        case .danger:
            return isHovered ? Color.red.opacity(0.55) : Color.white.opacity(0.11)
        case .secondary:
            return isHovered ? Color.white.opacity(0.22) : Color.white.opacity(0.11)
        }
    }
}
