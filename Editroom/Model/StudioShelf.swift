import Foundation
import Combine

struct StudioEntry: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    var title: String { url.deletingPathExtension().lastPathComponent }
    var modified: Date
    var duration: Double
    var width: Int
    var height: Int
    var fps: Double
    var pinned: Bool
    var missing: Bool
}

/// An index, never a second copy of the project. Files outside the default
/// folder keep their original media paths, even after their tabs are closed.
@MainActor
final class StudioShelf: ObservableObject {
    static let shared = StudioShelf()
    @Published private(set) var entries: [StudioEntry] = []
    @Published var folder: URL {
        didSet {
            defaults.set(folder.path, forKey: Self.folderKey)
            reload([])
        }
    }

    private static let indexKey = "studio.shelf.v1"
    private static let folderKey = "studio.shelf.folder"
    private struct Index: Codable, Equatable, Sendable {
        var known = Set<String>()
        var pins = Set<String>()
        var hidden = Set<String>()
    }

    private let defaults: UserDefaults
    private var index: Index
    private var reader: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        index = defaults.data(forKey: Self.indexKey).flatMap { try? JSONDecoder().decode(Index.self, from: $0) } ?? Index()
        let home = FileManager.default.homeDirectoryForCurrentUser
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? home.appendingPathComponent("Movies", isDirectory: true)
        folder = defaults.string(forKey: Self.folderKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? movies.appendingPathComponent("Editroom Studio/工程", isDirectory: true)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(index) { defaults.set(data, forKey: Self.indexKey) }
    }

    nonisolated private static func supported(_ url: URL) -> Bool {
        url.isFileURL && url.pathExtension.lowercased() == "roomstudio" && !url.lastPathComponent.hasPrefix(".")
    }

    /// The editor calls this after a successful open or save. Register the path
    /// synchronously so that a quit immediately after saving can't lose it.
    func record(_ url: URL) {
        guard Self.supported(url) else { return }
        let path = url.standardizedFileURL.path
        index.hidden.remove(path)
        index.known.insert(path)
        persist()
        reload([])
    }

    func togglePin(_ url: URL) {
        let path = url.standardizedFileURL.path
        guard let i = entries.firstIndex(where: { $0.id == path }) else { return }
        if !index.pins.insert(path).inserted { index.pins.remove(path) }
        entries[i].pinned = index.pins.contains(path)
        entries.sort(by: Self.ordered)
        persist()
    }

    /// A forgotten item can be explicitly opened again. Never delete media,
    /// the document, or another project's history.
    func forget(_ url: URL) {
        let path = url.standardizedFileURL.path
        index.hidden.insert(path)
        index.known.remove(path)
        index.pins.remove(path)
        entries.removeAll { $0.id == path }
        persist()
        reload([])
    }

    nonisolated private static func ordered(_ a: StudioEntry, _ b: StudioEntry) -> Bool {
        if a.pinned != b.pinned { return a.pinned }
        if a.missing != b.missing { return !a.missing }
        if a.modified != b.modified { return a.modified > b.modified }
        return a.id < b.id
    }

    func reload(_ visible: [URL]) {
        reader?.cancel()
        // Keep pending seeds when several tabs open in rapid succession.
        for url in visible where Self.supported(url) {
            let path = url.standardizedFileURL.path
            if !index.hidden.contains(path) { index.known.insert(path) }
        }
        let directory = folder
        let snapshot = index
        let cache = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        reader = Task { [weak self] in
            let task = Task.detached(priority: .utility) {
                Self.load(directory: directory, index: snapshot, cache: cache)
            }
            let result = await withTaskCancellationHandler(operation: { await task.value },
                                                          onCancel: { task.cancel() })
            guard let self, !Task.isCancelled else { return }
            let paths = Set(result.map(\.id))
            self.index.known = paths
            self.index.pins.formIntersection(paths)
            self.persist()
            // The user can pin a project while the scan is in flight.
            self.entries = result.map { entry in
                var updated = entry
                updated.pinned = self.index.pins.contains(entry.id)
                return updated
            }.sorted(by: Self.ordered)
        }
    }

    nonisolated private static func load(directory: URL, index: Index,
                                         cache: [String: StudioEntry]) -> [StudioEntry] {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys),
                                                 options: [.skipsHiddenFiles])) ?? []
        var paths = index.known
        for file in files where supported(file) { paths.insert(file.standardizedFileURL.path) }
        var rows: [StudioEntry] = []
        for path in paths.subtracting(index.hidden) {
            if Task.isCancelled { break }
            let url = URL(fileURLWithPath: path)
            let previous = cache[path]
            if let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true {
                let date = values.contentModificationDate ?? .distantPast
                if let previous, !previous.missing, date != .distantPast, previous.modified == date {
                    rows.append(previous)
                    continue
                }
                // Never ask the media engine to open or repair a file for the shelf.
                if let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                   let project = try? JSONDecoder().decode(SavedDocument.self, from: data).project {
                    rows.append(StudioEntry(url: url, modified: date, duration: project.duration,
                                            width: project.width, height: project.height, fps: project.fps,
                                            pinned: false, missing: false))
                    continue
                }
            }
            // Keep a known path available when an external drive is offline.
            // Unreadable files discovered in the folder don't create new cards.
            guard index.known.contains(path) else { continue }
            var row = previous ?? StudioEntry(url: url, modified: .distantPast, duration: 0, width: 0,
                                              height: 0, fps: 0, pinned: false, missing: true)
            row.missing = true
            rows.append(row)
        }
        return rows
    }

    private enum Issue: LocalizedError {
        case name, exists, format, invalid
        var errorDescription: String? {
            switch self {
            case .name: return "请输入有效的工程名称，名称中不能包含斜杠或冒号。"
            case .exists: return "这个文件夹里已经有同名工程，请换个名字。"
            case .format: return "请检查画面尺寸和帧率。"
            case .invalid: return "无法读取该工程，请检查原文件。"
            }
        }
    }

    func create(name: String, in folder: URL, width: Int, height: Int, fps: Double) throws -> URL {
        var stem = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if stem.lowercased().hasSuffix(".roomstudio") {
            stem = String(stem.dropLast(".roomstudio".count)).trimmingCharacters(in: .whitespaces)
        }
        guard !stem.isEmpty, !stem.hasPrefix("."), !stem.contains("/"), !stem.contains(":"),
              !stem.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              stem.utf8.count + ".roomstudio".utf8.count <= 255 else { throw Issue.name }
        guard (2...16384).contains(width), (2...16384).contains(height),
              fps.isFinite, (1...240).contains(fps) else { throw Issue.format }

        var project = Project()
        project.width = width
        project.height = height
        project.fps = fps
        project.settingsLocked = true
        let url = folder.appendingPathComponent(stem + ".roomstudio", isDirectory: false)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(SavedDocument(project: project)).write(to: url, options: .withoutOverwriting)
        } catch CocoaError.fileWriteFileExists { throw Issue.exists }
        record(url)
        return url
    }

    /// Same directory, identical bytes. No relinking and no duplicated media.
    func duplicate(_ url: URL) throws -> URL {
        guard Self.supported(url) else { throw Issue.invalid }
        let data = try Data(contentsOf: url)
        guard (try? JSONDecoder().decode(SavedDocument.self, from: data)) != nil else { throw Issue.invalid }
        let directory = url.deletingLastPathComponent()
        let name = url.deletingPathExtension().lastPathComponent
        var i = 1
        while true {
            let suffix = (i == 1 ? " 副本" : " 副本 \(i)") + ".roomstudio"
            var stem = name
            while stem.utf8.count + suffix.utf8.count > 255 { stem.removeLast() }
            let candidate = directory.appendingPathComponent(stem + suffix, isDirectory: false)
            do {
                try data.write(to: candidate, options: .withoutOverwriting)
                record(candidate)
                return candidate
            } catch CocoaError.fileWriteFileExists { i += 1 }
        }
    }
}
