import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct InfiniteCanvasView: View {
    @ObservedObject var store: BoardStore
    @State private var isDropTargeted = false
    @State private var panStartOffset: CGSize?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 1. Dynamic ComfyUI-style infinite dot-grid background
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.055, green: 0.059, blue: 0.072)))

                    var spacing: CGFloat = 30.0 * store.zoomScale
                    while spacing < 16.0 { spacing *= 2.0 }
                    while spacing > 80.0 { spacing *= 0.5 }

                    let dotR = max(0.85, min(1.8, 1.15 * sqrt(store.zoomScale)))
                    let alpha = max(0.04, min(0.11, 0.075 * sqrt(store.zoomScale)))
                    let dotColor = Color.white.opacity(alpha)

                    let offsetX = store.panOffset.width.truncatingRemainder(dividingBy: spacing)
                    let offsetY = store.panOffset.height.truncatingRemainder(dividingBy: spacing)

                    var path = Path()
                    var y = offsetY - spacing
                    while y <= size.height + spacing {
                        var x = offsetX - spacing
                        while x <= size.width + spacing {
                            path.addEllipse(in: CGRect(x: x - dotR, y: y - dotR, width: dotR * 2, height: dotR * 2))
                            x += spacing
                        }
                        y += spacing
                    }
                    context.fill(path, with: .color(dotColor))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    store.selectedID = nil
                }
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            if panStartOffset == nil {
                                store.selectedID = nil
                                panStartOffset = store.panOffset
                                NSCursor.closedHand.push()
                            }
                            guard let start = panStartOffset else { return }
                            store.panOffset = CGSize(
                                width: start.width + value.translation.width,
                                height: start.height + value.translation.height
                            )
                        }
                        .onEnded { _ in
                            if panStartOffset != nil {
                                panStartOffset = nil
                                NSCursor.pop()
                                store.scheduleAutoSave()
                            }
                        }
                )

                // 2. Video cards in world space
                ForEach(store.items) { item in
                    VideoCardView(item: item, store: store)
                }

                // 3. Empty state card when no videos loaded
                if store.items.isEmpty {
                    emptyStateCard
                }

                // 4. Drag-and-drop highlight ring
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color(red: 0.28, green: 0.58, blue: 1.0), style: StrokeStyle(lineWidth: 3, dash: [10, 7]))
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color(red: 0.28, green: 0.58, blue: 1.0).opacity(0.08))
                        )
                        .padding(14)
                        .allowsHitTesting(false)
                }

                // 5. Native event monitor for trackpad pinch, mouse wheel zoom, middle-drag pan, and hotkeys
                CanvasEventBridge(store: store)
                    .allowsHitTesting(false)
            }
            .coordinateSpace(name: "canvasSpace")
            .clipped()
            .onAppear {
                store.viewportSize = geo.size
            }
            .onChange(of: geo.size) { newSize in
                store.viewportSize = newSize
            }
            .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers, location in
                handleDrop(providers: providers, location: location)
            }
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.24, green: 0.50, blue: 1.0).opacity(0.24), Color(red: 0.58, green: 0.28, blue: 0.96).opacity(0.18)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color(red: 0.35, green: 0.62, blue: 1.0).opacity(0.38), lineWidth: 1)
                    )
                Image(systemName: "film.stack.fill")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(red: 0.40, green: 0.72, blue: 1.0), Color(red: 0.78, green: 0.52, blue: 1.0)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .frame(width: 72, height: 72)

            VStack(spacing: 8) {
                Text("拖入视频、图片或文本文件，开始同屏参考")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))

                Text("支持 MP4 / MOV · PNG / JPG / WEBP · TXT / MD / SRT  ·  滚轮或双指缩放画布")
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundColor(.white.opacity(0.62))
            }

            Button {
                store.onRequestImportPanel?()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.rectangle.on.folder")
                        .font(.system(size: 15, weight: .semibold))
                    Text("选择素材文件")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .frame(height: 44)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.22, green: 0.52, blue: 1.0), Color(red: 0.16, green: 0.42, blue: 0.94)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                )
                .shadow(color: Color(red: 0.22, green: 0.52, blue: 1.0).opacity(0.35), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)

            HStack(spacing: 10) {
                hintChip(icon: "magnifyingglass", text: "滚轮 / 双指缩放")
                hintChip(icon: "hand.draw", text: "空白拖动平移")
                hintChip(icon: "pin.fill", text: "⌘T 始终置顶")
                hintChip(icon: "square.grid.2x2", text: "⌘G 网格整理")
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 36)
        .padding(.vertical, 34)
        .background(Color(red: 0.095, green: 0.102, blue: 0.125).opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.11), lineWidth: 1.2)
        )
        .shadow(color: Color.black.opacity(0.5), radius: 30, y: 12)
    }

    private func hintChip(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .medium))
            Text(text)
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundColor(.white.opacity(0.68))
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(0.09), lineWidth: 1)
        )
    }

    private func handleDrop(providers: [NSItemProvider], location: CGPoint) -> Bool {
        var collected: [URL] = []
        let group = DispatchGroup()

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    collected.append(url)
                } else if let url = item as? URL {
                    collected.append(url)
                }
            }
        }

        group.notify(queue: .main) {
            if !collected.isEmpty {
                store.addVideos(urls: collected, dropPointInView: location)
            }
        }
        return true
    }
}

/// Bridges native macOS trackpad pinch, mouse wheel zoom, middle-mouse pan, and keyboard shortcuts into BoardStore.
private struct CanvasEventBridge: NSViewRepresentable {
    let store: BoardStore

    func makeNSView(context: Context) -> EventMonitorNSView {
        let view = EventMonitorNSView()
        view.store = store
        return view
    }

    func updateNSView(_ nsView: EventMonitorNSView, context: Context) {
        nsView.store = store
    }

    final class EventMonitorNSView: NSView {
        weak var store: BoardStore?
        private var monitor: Any?
        private var isMiddlePanning = false
        private var middleStartPoint: NSPoint = .zero
        private var middleStartOffset: CGSize = .zero

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }

            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.scrollWheel, .magnify, .otherMouseDown, .otherMouseDragged, .otherMouseUp, .keyDown]
            ) { [weak self] event in
                guard let self = self, let store = self.store, let win = self.window, event.window === win else {
                    return event
                }

                switch event.type {
                case .magnify:
                    if let anchor = self.canvasPoint(from: event) {
                        let factor = max(0.2, 1.0 + event.magnification)
                        store.zoom(to: store.zoomScale * factor, anchorInView: anchor)
                        return nil
                    }

                case .scrollWheel:
                    if let anchor = self.canvasPoint(from: event) {
                        let hasModifierZoom = event.modifierFlags.contains(.command)
                            || event.modifierFlags.contains(.option)
                            || event.modifierFlags.contains(.control)

                        // If cursor is over a text document card and no zoom modifier is pressed,
                        // let the native NSScrollView scroll the long document smoothly.
                        if !hasModifierZoom, self.isPointerOverTextScrollView(event: event, window: win) {
                            return event
                        }

                        if !event.hasPreciseScrollingDeltas || hasModifierZoom {
                            let dy = event.scrollingDeltaY
                            if abs(dy) > 0.001 {
                                let sensitivity: CGFloat = event.hasPreciseScrollingDeltas ? 0.008 : 0.075
                                let factor = exp(dy * sensitivity)
                                store.zoom(to: store.zoomScale * factor, anchorInView: anchor)
                            }
                        } else {
                            store.panOffset = CGSize(
                                width: store.panOffset.width + event.scrollingDeltaX,
                                height: store.panOffset.height + event.scrollingDeltaY
                            )
                            store.scheduleAutoSave()
                        }
                        return nil
                    }

                case .otherMouseDown:
                    if event.buttonNumber == 2, self.canvasPoint(from: event) != nil {
                        self.isMiddlePanning = true
                        self.middleStartPoint = event.locationInWindow
                        self.middleStartOffset = store.panOffset
                        NSCursor.closedHand.push()
                        return nil
                    }

                case .otherMouseDragged:
                    if self.isMiddlePanning {
                        let pt = event.locationInWindow
                        store.panOffset = CGSize(
                            width: self.middleStartOffset.width + (pt.x - self.middleStartPoint.x),
                            height: self.middleStartOffset.height - (pt.y - self.middleStartPoint.y)
                        )
                        return nil
                    }

                case .otherMouseUp:
                    if self.isMiddlePanning {
                        self.isMiddlePanning = false
                        NSCursor.pop()
                        store.scheduleAutoSave()
                        return nil
                    }

                case .keyDown:
                    // Ignore when modifier keys (Cmd/Ctrl/Opt) are held so menu shortcuts work normally
                    let mods = event.modifierFlags.intersection([.command, .option, .control])
                    if mods.isEmpty {
                        switch event.keyCode {
                        case 49: // Space
                            store.togglePlayPauseAll()
                            return nil
                        case 51, 117: // Delete / Forward Delete
                            store.removeSelected()
                            return nil
                        case 123: // Left arrow
                            store.stepBackwardSelectedOrAll()
                            return nil
                        case 124: // Right arrow
                            store.stepForwardSelectedOrAll()
                            return nil
                        case 3: // 'F'
                            store.fitAllVideos()
                            return nil
                        default:
                            break
                        }
                    }

                default:
                    break
                }
                return event
            }
        }

        private func isPointerOverTextScrollView(event: NSEvent, window: NSWindow) -> Bool {
            guard let contentView = window.contentView else { return false }
            let pt = contentView.convert(event.locationInWindow, from: nil)
            var hit = contentView.hitTest(pt)
            while let view = hit {
                if view is NSTextView || view is NSScrollView {
                    return true
                }
                hit = view.superview
            }
            return false
        }

        private func canvasPoint(from event: NSEvent) -> CGPoint? {
            let local = convert(event.locationInWindow, from: nil)
            guard bounds.contains(local) else { return nil }
            // Convert AppKit bottom-left Y to SwiftUI top-left Y
            return CGPoint(x: local.x, y: bounds.height - local.y)
        }

        private func removeMonitor() {
            if let monitor = monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            removeMonitor()
        }
    }
}
