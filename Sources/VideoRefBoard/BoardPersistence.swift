import Foundation
import CoreGraphics

struct SavedItemSnapshot: Codable {
    let filePath: String
    let kind: String // "video", "image", "text"
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let isMuted: Bool
    let isLooping: Bool
    let rateIndex: Int
    let textFontSize: Double
}

struct SavedBoardRecord: Codable, Identifiable {
    let id: UUID
    var name: String
    var updatedAt: Date
    var zoomScale: Double
    var panOffsetX: Double
    var panOffsetY: Double
    var items: [SavedItemSnapshot]

    var summaryText: String {
        let v = items.filter { $0.kind == "video" }.count
        let i = items.filter { $0.kind == "image" }.count
        let t = items.filter { $0.kind == "text" }.count
        var parts: [String] = []
        if v > 0 { parts.append("\(v) 视频") }
        if i > 0 { parts.append("\(i) 图片") }
        if t > 0 { parts.append("\(t) 文本") }
        return parts.isEmpty ? "空白画布" : parts.joined(separator: " · ")
    }
}

struct LastSessionSnapshot: Codable {
    var activeBoardID: UUID?
    var activeBoardName: String?
    var zoomScale: Double
    var panOffsetX: Double
    var panOffsetY: Double
    var isAlwaysOnTop: Bool
    var windowOpacity: Double
    var items: [SavedItemSnapshot]
}

final class BoardPersistence {
    static let shared = BoardPersistence()

    private let fm = FileManager.default
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private var baseDirectory: URL {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = appSupport.appendingPathComponent("VideoRefBoard", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var boardsDirectory: URL {
        let dir = baseDirectory.appendingPathComponent("boards", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var lastSessionURL: URL {
        baseDirectory.appendingPathComponent("last_session.json")
    }

    // MARK: - Last Session (Auto-Restore)

    func saveLastSession(_ snapshot: LastSessionSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: lastSessionURL, options: .atomic)
    }

    func loadLastSession() -> LastSessionSnapshot? {
        guard let data = try? Data(contentsOf: lastSessionURL) else { return nil }
        return try? decoder.decode(LastSessionSnapshot.self, from: data)
    }

    // MARK: - Saved Boards Library

    func listSavedBoards() -> [SavedBoardRecord] {
        guard let files = try? fm.contentsOfDirectory(
            at: boardsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var boards: [SavedBoardRecord] = []
        for file in files where file.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: file),
               let record = try? decoder.decode(SavedBoardRecord.self, from: data) {
                boards.append(record)
            }
        }
        return boards.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveBoard(_ record: SavedBoardRecord) {
        let url = boardsDirectory.appendingPathComponent("\(record.id.uuidString).json")
        guard let data = try? encoder.encode(record) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func deleteBoard(id: UUID) {
        let url = boardsDirectory.appendingPathComponent("\(id.uuidString).json")
        try? fm.removeItem(at: url)
    }
}
