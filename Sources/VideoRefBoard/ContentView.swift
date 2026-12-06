import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var store: BoardStore
    @State private var saveBoardNameInput: String = ""
    @State private var renamingBoard: SavedBoardRecord?
    @State private var renameInput: String = ""

    var body: some View {
        VStack(spacing: 0) {
            topStudioBar
            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(height: 1)

            HStack(spacing: 0) {
                if store.showBoardsSidebar {
                    savedBoardsSidebar
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 1)
                }

                ZStack(alignment: .bottom) {
                    InfiniteCanvasView(store: store)

                    if let toast = store.toastMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(Color(red: 0.30, green: 0.85, blue: 0.56))
                            Text(toast)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.95))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.95))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                        .padding(.bottom, 22)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .allowsHitTesting(false)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: store.showBoardsSidebar)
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
        .sheet(isPresented: $store.showSaveSheet) {
            saveBoardSheetView
        }
        .sheet(item: $renamingBoard) { board in
            renameBoardSheetView(for: board)
        }
    }

    // MARK: - Top Studio Bar

    private var topStudioBar: some View {
        HStack(spacing: 8) {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }

            // Saved Boards Library toggle
            ToolbarPillButton(
                title: store.savedBoards.isEmpty ? "参考库" : "参考库 (\(store.savedBoards.count))",
                systemName: "sidebar.left",
                variant: store.showBoardsSidebar ? .primary : .secondary,
                disabled: false
            ) {
                store.refreshSavedBoards()
                store.showBoardsSidebar.toggle()
            }
            .help("显示 / 隐藏已保存的参考板列表 (⌘B)")

            // Save board button
            ToolbarPillButton(
                title: store.activeBoardID != nil ? "更新保存" : "保存参考",
                systemName: "square.and.arrow.down",
                variant: .secondary,
                disabled: store.items.isEmpty
            ) {
                store.triggerSaveCurrentBoard()
            }
            .help("保存当前参考板到参考库 (⌘S)，另存为请按 ⇧⌘S")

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
            .help("一键整齐排列所有素材 (⌘G)")

            ToolbarPillButton(
                title: "清空",
                systemName: "trash",
                variant: .danger,
                disabled: store.items.isEmpty
            ) {
                store.clearAll()
            }
            .help("清空当前画布")

            Spacer(minLength: 8)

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
            .help("点击重置 100% / 适应全部素材 (⌘0 / F)")

            // Opacity slider group
            HStack(spacing: 6) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.68))

                Slider(value: $store.windowOpacity, in: 0.35...1.0)
                    .frame(width: 82)
                    .tint(Color(red: 0.30, green: 0.60, blue: 1.0))

                Text("\(Int(round(store.windowOpacity * 100)))%")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.72))
                    .frame(width: 36, alignment: .trailing)
            }
            .padding(.horizontal, 9)
            .frame(height: 36)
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
            .help("开启后窗口将一直叠放在其他软件上方 (⌘T)")
        }
        .padding(.horizontal, 14)
        .frame(height: 62)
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

    // MARK: - Saved Boards Sidebar

    private var savedBoardsSidebar: some View {
        VStack(spacing: 0) {
            // Sidebar Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("已保存参考板")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                    Text(store.activeBoardName.map { "当前：\($0)" } ?? "当前：未命名画布（自动暂存）")
                        .font(.system(size: 11.5))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 10)

            // Quick Actions
            HStack(spacing: 8) {
                Button {
                    store.createNewBlankBoard()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                        Text("新建画布")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundColor(.white.opacity(0.92))
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.11), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    saveBoardNameInput = store.activeBoardName ?? ""
                    store.showSaveSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 12, weight: .bold))
                        Text("另存为")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .background(Color(red: 0.22, green: 0.52, blue: 1.0))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(store.items.isEmpty)
                .opacity(store.items.isEmpty ? 0.45 : 1.0)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            // Saved Boards List
            if store.savedBoards.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "tray")
                        .font(.system(size: 28, weight: .light))
                        .foregroundColor(.white.opacity(0.35))
                    Text("还没有保存的参考板")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                    Text("点击顶部「保存参考」或 ⌘S\n随时归档当前素材布局")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(20)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 8) {
                        ForEach(store.savedBoards) { board in
                            SavedBoardRow(
                                board: board,
                                isActive: store.activeBoardID == board.id,
                                onOpen: { store.openSavedBoard(board) },
                                onOverwrite: { store.saveBoard(named: board.name, overwriteID: board.id) },
                                onRename: {
                                    renameInput = board.name
                                    renamingBoard = board
                                },
                                onDelete: { store.deleteSavedBoard(id: board.id) }
                            )
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(width: 268)
        .background(Color(red: 0.082, green: 0.088, blue: 0.106))
    }

    // MARK: - Save & Rename Sheets

    private var saveBoardSheetView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("保存当前参考板")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)

            Text("保存后会直接显示在左侧「参考库」中，包含当前所有视频、图片、文本的位置、大小和画布缩放。")
                .font(.system(size: 12.5))
                .foregroundColor(.white.opacity(0.65))

            TextField("输入参考板名称（如：赛博朋克运镜对标）", text: $saveBoardNameInput)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 14))
                .onSubmit {
                    commitSaveNewBoard()
                }

            HStack {
                Spacer()
                Button("取消") {
                    store.showSaveSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Button("保存") {
                    commitSaveNewBoard()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .frame(width: 390)
        .onAppear {
            if saveBoardNameInput.isEmpty {
                let fmt = DateFormatter()
                fmt.dateFormat = "MM-dd HH:mm"
                saveBoardNameInput = "参考板 \(fmt.string(from: Date()))"
            }
        }
    }

    private func commitSaveNewBoard() {
        store.saveBoard(named: saveBoardNameInput, overwriteID: nil)
        saveBoardNameInput = ""
        store.showSaveSheet = false
        if !store.showBoardsSidebar {
            store.showBoardsSidebar = true
        }
    }

    private func renameBoardSheetView(for board: SavedBoardRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("重命名参考板")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)

            TextField("新名称", text: $renameInput)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 14))
                .onSubmit {
                    store.renameSavedBoard(id: board.id, newName: renameInput)
                    renamingBoard = nil
                }

            HStack {
                Spacer()
                Button("取消") {
                    renamingBoard = nil
                }
                .keyboardShortcut(.cancelAction)

                Button("确定") {
                    store.renameSavedBoard(id: board.id, newName: renameInput)
                    renamingBoard = nil
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .frame(width: 340)
    }
}

private struct SavedBoardRow: View {
    let board: SavedBoardRecord
    let isActive: Bool
    let onOpen: () -> Void
    let onOverwrite: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM/dd HH:mm"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isActive ? Color(red: 0.25, green: 0.56, blue: 1.0) : Color.white.opacity(0.25))
                    .frame(width: 7, height: 7)

                Text(board.name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(1)

                Spacer()

                if isHovered {
                    HStack(spacing: 4) {
                        miniActionButton(icon: "arrow.triangle.2.circlepath", help: "用当前画布覆盖此参考板", tint: Color(red: 0.35, green: 0.68, blue: 1.0), action: onOverwrite)
                        miniActionButton(icon: "pencil", help: "重命名", tint: .white.opacity(0.8), action: onRename)
                        miniActionButton(icon: "trash", help: "删除", tint: Color(red: 1.0, green: 0.45, blue: 0.45), action: onDelete)
                    }
                }
            }

            HStack {
                Text(board.summaryText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
                Spacer()
                Text(Self.dateFormatter.string(from: board.updatedAt))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundColor(.white.opacity(0.42))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            isActive
                ? Color(red: 0.22, green: 0.52, blue: 1.0).opacity(0.18)
                : (isHovered ? Color.white.opacity(0.08) : Color.white.opacity(0.04))
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    isActive ? Color(red: 0.28, green: 0.58, blue: 1.0).opacity(0.65) : Color.white.opacity(0.08),
                    lineWidth: isActive ? 1.5 : 1
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen()
        }
        .onHover { isHovered = $0 }
    }

    private func miniActionButton(icon: String, help: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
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
            HStack(spacing: 5) {
                Image(systemName: systemName)
                    .font(.system(size: 13.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .fixedSize()
            }
            .foregroundColor(foregroundColor)
            .padding(.horizontal, 11)
            .frame(height: 36)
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
