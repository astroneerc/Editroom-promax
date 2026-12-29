import AppKit
import UniformTypeIdentifiers

/// SRT times stay in integer milliseconds through parsing and lane assignment.
/// Only actual timeline edits convert them to/from Editroom's seconds.
enum StudioSRT {
    struct Cue: Equatable {
        let startMS: Int
        let endMS: Int
        let text: String
    }

    enum Problem: LocalizedError {
        case encoding, empty, malformed(Int)
        var errorDescription: String? {
            switch self {
            case .encoding: return "请将字幕保存为 UTF-8 编码的 SRT 文件后再导入。"
            case .empty: return "没有可用的字幕。请检查字幕文本及起止时间。"
            case .malformed(let row): return "第 \(row) 行附近的字幕格式有误。请检查时码、字幕正文和段落之间的空行。"
            }
        }
    }

    private static func stamp(_ raw: Substring) -> Int? {
        let v = raw.replacingOccurrences(of: ",", with: ".")
            .split(omittingEmptySubsequences: false, whereSeparator: { $0 == ":" || $0 == "." })
        guard v.count == 4, v[0].count <= 4, v[1].count == 2, v[2].count == 2,
              (1...3).contains(v[3].count), raw.filter({ $0 == ":" }).count == 2,
              raw.split(separator: ":").last?.contains(where: { $0 == "." || $0 == "," }) == true,
              v.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let h = Int(v[0]), let m = Int(v[1]), let s = Int(v[2]), let part = Int(v[3]),
              m < 60, s < 60 else { return nil }
        return ((h * 60 + m) * 60 + s) * 1000 + part * [100, 10, 1][v[3].count - 1]
    }

    static func parse(_ data: Data) throws -> [Cue] {
        guard var string = String(data: data, encoding: .utf8) else { throw Problem.encoding }
        if string.first == "\u{feff}" { string.removeFirst() }
        let lines = string.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        var rows = [Cue]()
        var i = 0
        while i < lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespaces)
            if line.isEmpty { i += 1; continue }
            if line.allSatisfy(\.isNumber) { i += 1 }
            let row = i + 1
            guard i < lines.count else { throw Problem.malformed(i) }
            let parts = lines[i].components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = stamp(parts[0].trimmingCharacters(in: .whitespaces)[...]),
                  let endText = parts[1].split(whereSeparator: \.isWhitespace).first,
                  let end = stamp(endText), end > start else { throw Problem.malformed(row) }
            i += 1
            let first = i
            while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                // Never swallow another time range into the preceding caption.
                if lines[i].contains("-->"), let lhs = lines[i].components(separatedBy: "-->").first,
                   stamp(lhs.trimmingCharacters(in: .whitespaces)[...]) != nil { throw Problem.malformed(i + 1) }
                i += 1
            }
            guard first < i else { throw Problem.malformed(row) }
            let text = lines[first..<i].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            rows.append(Cue(startMS: start, endMS: end, text: text))
        }
        guard !rows.isEmpty else { throw Problem.empty }
        return rows.sorted { $0.startMS < $1.startMS }
    }

    static func cue(start: Double, end: Double, text: String) -> Cue? {
        let lines = text.split(whereSeparator: \.isNewline).filter { !$0.allSatisfy(\.isWhitespace) }
        guard !lines.isEmpty, start.isFinite, end.isFinite, start >= 0, end > start,
              end < 36_000_000 else { return nil }
        let a = Int((start * 1000).rounded()), b = Int((end * 1000).rounded())
        return Cue(startMS: a, endMS: max(a + 1, b), text: lines.joined(separator: "\n"))
    }

    static func encode(_ cues: [Cue]) throws -> Data {
        func time(_ ms: Int) -> String {
            String(format: "%02ld:%02ld:%02ld,%03ld", ms / 3_600_000, (ms / 60_000) % 60,
                   (ms / 1000) % 60, ms % 1000)
        }
        let sorted = cues.sorted { $0.startMS < $1.startMS }
        guard !sorted.isEmpty else { throw Problem.empty }
        var output = "\u{feff}"
        for (index, cue) in sorted.enumerated() {
            let body = cue.text.replacingOccurrences(of: "\n", with: "\r\n")
            output += "\(index + 1)\r\n\(time(cue.startMS)) --> \(time(cue.endMS))\r\n\(body)\r\n\r\n"
        }
        return Data(output.utf8)
    }

    /// Earliest available lane. Touching cue edges share a track.
    static func lanes(_ cues: [Cue]) -> [[Cue]] {
        var result: [[Cue]] = []
        for cue in cues.sorted(by: { $0.startMS < $1.startMS }) {
            let lane = result.firstIndex { ($0.last?.endMS ?? 0) <= cue.startMS } ?? result.count
            if lane == result.count { result.append([]) }
            result[lane].append(cue)
        }
        return result
    }
}

extension Project {
    /// New tracks only. Import cannot replace or ripple existing video, sound or captions.
    @discardableResult
    mutating func studioAddSubtitles(_ cues: [StudioSRT.Cue], name: String) -> Set<UUID> {
        let lanes = StudioSRT.lanes(cues)
        var added = Set<UUID>()
        let aspect = Double(max(1, width)) / Double(max(1, height))
        let size = min(52.0, max(28.0, aspect * 42.0))
        let step = min(size * 2.85 / 1080, 0.77 / Double(max(1, lanes.count - 1)))
        for (index, rows) in lanes.enumerated() {
            var track = Track(kind: .video)
            track.rename("字幕 · " + name + (index > 0 ? " (\(index + 1))" : ""))
            videoTracks.append(track)
            for row in rows {
                var c = Clip(trackID: track.id, kind: .text, start: Double(row.startMS) / 1000,
                             duration: Double(row.endMS - row.startMS) / 1000)
                c.text.string = row.text
                c.text.fontName = ""
                c.text.size = size
                c.text.color = .white
                c.text.x = 0.5
                c.text.y = 0.87 - Double(index) * step
                c.text.outline = TextOutline(on: true, color: .black, width: size * 0.065)
                clips.append(c)
                added.insert(c.id)
            }
        }
        return added
    }
}

extension EditorModel {
    func studioImportSubtitles() {
        let panel = NSOpenPanel()
        panel.title = "导入 SRT 字幕"
        panel.message = "按原时码添加到新的字幕轨，每条字幕都能单独编辑。"
        panel.prompt = "导入"
        panel.allowedContentTypes = [UTType(filenameExtension: "srt") ?? .plainText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let cues = try StudioSRT.parse(Data(contentsOf: url))
            let name = url.deletingPathExtension().lastPathComponent
            var added = Set<UUID>()
            pause()
            mutate { p in added = p.studioAddSubtitles(cues, name: name) }
            selection = added
        } catch {
            studioSubtitleIssue("未能导入字幕", error: error)
        }
    }

    func studioExportSubtitles() {
        let text = project.clips.filter { $0.kind == .text }
        let picked = text.filter { selection.contains($0.id) }
        let automatic = picked.isEmpty ? captionBlocks : []
        let rows: [StudioSRT.Cue]
        let scope: String
        if !automatic.isEmpty {
            let blocks = captionSelection.isEmpty ? automatic : automatic.filter { captionSelection.contains($0.id) }
            rows = blocks.compactMap { StudioSRT.cue(start: $0.start, end: $0.end, text: $0.text) }
            scope = captionSelection.isEmpty ? "自动字幕" : "选中的自动字幕"
        } else {
            rows = (picked.isEmpty ? text : picked).compactMap {
                StudioSRT.cue(start: $0.start, end: $0.end, text: $0.text.string)
            }
            scope = picked.isEmpty ? "全部文本片段" : "选中的文本片段"
        }
        do {
            let data = try StudioSRT.encode(rows)
            let panel = NSSavePanel()
            panel.title = "导出 SRT 字幕"
            panel.message = "\(scope) · 共 \(rows.count) 条，保留时间线时码。"
            panel.prompt = "导出"
            panel.allowedContentTypes = [UTType(filenameExtension: "srt") ?? .plainText]
            panel.nameFieldStringValue = title + ".srt"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to: url, options: .atomic)
        } catch {
            studioSubtitleIssue("未能导出字幕", error: error)
        }
    }

    private func studioSubtitleIssue(_ title: String, error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
