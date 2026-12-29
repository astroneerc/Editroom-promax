import AppKit
import SwiftUI

private extension StudioEntry {
    var lengthText: String {
        let n = duration.isFinite && duration >= 0 && duration < 1e8 ? Int(duration.rounded()) : 0
        if n >= 3600 { return String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) }
        return String(format: "%02d:%02d", n / 60, n % 60)
    }
    var canvasText: String {
        "\(width) × \(height)   ·   \(fps.formatted(.number.precision(.fractionLength(0...3)))) fps"
    }
    var dateText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = Calendar.current.isDateInToday(modified) ? "'今天' HH:mm" : "yyyy.MM.dd  HH:mm"
        return f.string(from: modified)
    }
}

private struct StudioArt: View {
    let entry: StudioEntry
    @State private var image: NSImage?
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x26272B), Color(hex: 0x17181B)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let image, !entry.missing {
                GeometryReader { bounds in
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: bounds.size.width, height: bounds.size.height).clipped()
                }
            } else {
                Image(systemName: entry.missing ? "externaldrive.badge.exclamationmark" : "film")
                    .font(.system(size: 26, weight: .light)).foregroundStyle(.white.opacity(0.35))
            }
        }
        .task(id: entry) {
            if entry.missing { image = nil; return }
            let next = await StudioCovers.cover(for: entry.url, revision: entry.modified)
            if !Task.isCancelled { image = next }
        }
    }
}

private struct LibraryButton: ButtonStyle {
    let primary: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 18).frame(height: 39)
            .background(primary ? Theme.accent : Theme.raised, in: RoundedRectangle(cornerRadius: 9))
            .foregroundStyle(primary ? .white : Theme.text)
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.text.opacity(0.075)))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct StudioSaveControl: View {
    @ObservedObject var model: EditorModel
    @State private var confirmed = false
    var body: some View {
        HStack(spacing: 4) {
            Button {
                model.save()
                if model.fileURL != nil && !model.isDirty && model.importError == nil { confirmed = true }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: confirmed && !model.isDirty ? "checkmark.circle.fill" : "square.and.arrow.down")
                    Text(confirmed && !model.isDirty ? "已保存" : "保存")
                }.padding(.leading, 8).padding(.vertical, 5).contentShape(Rectangle())
            }.buttonStyle(.plain).help("保存工程  ⌘S")
            Menu {
                Button("保存工程") { model.save() }
                Button("工程另存为…") { model.saveAs() }
                if let file = model.fileURL {
                    Divider()
                    Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                }
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 10)).frame(width: 16, height: 22)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.trailing, 4).background(Theme.raised, in: RoundedRectangle(cornerRadius: 6))
        .task(id: confirmed) {
            guard confirmed else { return }
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            confirmed = false
        }
    }
}

/// The shelf references the saved documents themselves. Entering the library suspends
/// playback and leaves the tabs and their undo history alive.
struct StudioLibrary: View {
    @ObservedObject var workspace: Workspace
    @ObservedObject private var shelf = StudioShelf.shared
    @Environment(\.openSettings) private var openSettings
    @AppStorage("studio.shelf.rows") private var listMode = false
    @AppStorage("studio.shelf.order") private var sort = "time"
    @State private var query = ""
    @State private var message: String?
    @State private var hovering: String?
    @State private var dropped = false
    @FocusState private var searching: Bool

    private var featured: StudioEntry? {
        if let current = workspace.active.openPath,
           let shot = shelf.entries.first(where: { $0.id == current && !$0.missing }) { return shot }
        return shelf.entries.filter { !$0.missing }.max { $0.modified < $1.modified }
    }
    private var matches: [StudioEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = shelf.entries.filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) }
        if sort == "time" { return found }
        return found.sorted {
            if $0.pinned != $1.pinned { return $0.pinned }
            if sort == "length" && $0.duration != $1.duration { return $0.duration > $1.duration }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }
    private func resume(_ e: StudioEntry) {
        if e.missing {
            message = "未找到「\(e.title)」。请连接原磁盘，或点「打开工程」选择它的新位置。"
        } else { workspace.open(e.url) }
    }
    private func duplicate(_ e: StudioEntry) {
        if let tab = workspace.tabs.first(where: { $0.openPath == e.id }), tab.showsUnsaved {
            message = "这个工程有尚未保存的更改。请先进入工程保存，或使用「工程另存为」。"
            return
        }
        do { _ = try shelf.duplicate(e.url) } catch { message = error.localizedDescription }
    }
    private func showFolder() {
        do {
            try FileManager.default.createDirectory(at: shelf.folder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(shelf.folder)
        } catch { message = error.localizedDescription }
    }

    var body: some View {
        GeometryReader { area in
            let compact = area.size.height < 770
            let pad: CGFloat = area.size.width < 1200 ? 34 : 54
            let width = min(1510, area.size.width - 2 * pad)
            VStack(spacing: 0) {
                heading.frame(width: width).padding(.vertical, compact ? 17 : 24)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let e = featured, query.isEmpty {
                            feature(e, width: width, compact: compact)
                                .frame(width: width, height: compact ? 172 : min(280, area.size.height * 0.285))
                                .padding(.bottom, compact ? 22 : 30)
                        }
                        ForEach(workspace.tabs.filter { $0.openPath == nil && $0.showsUnsaved }, id: \.slot) { tab in
                            Button { workspace.enterEditor(tab) } label: {
                                Label("继续未命名工程  ·  有未保存的更改", systemImage: "clock.arrow.circlepath")
                            }.padding(.bottom, 16)
                        }
                        tools.padding(.bottom, 16)
                        gallery(width: width)
                    }
                    .frame(width: width).padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                }
                footer.frame(width: width).padding(.vertical, 13)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
        }
        .foregroundStyle(Theme.text)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            workspace.reloadLibrary()
        }
        .onDrop(of: [.fileURL], isTargeted: $dropped) { providers in
            loadURLs(providers) { items in
                let files = items.filter { EditorModel.isProjectFile($0) }
                if files.isEmpty { message = "请拖入工程文件。导入视频、图片和音乐前，先新建或打开一个工程。" }
                for url in files { workspace.open(url) }
            }
            return true
        }
        .overlay { if dropped { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 3).allowsHitTesting(false) } }
        .alert("工程库", isPresented: Binding(get: { message != nil || workspace.active.importError != nil },
            set: { if !$0 { message = nil; workspace.active.importError = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(message ?? workspace.active.importError ?? "") }
    }

    private var heading: some View {
        HStack(spacing: 12) {
            Text("工程库").font(.system(size: 27, weight: .bold))
            Spacer()
            Button { workspace.active.openProject() } label: { Label("打开工程", systemImage: "folder") }
                .buttonStyle(LibraryButton(primary: false))
            Button { workspace.beginProject() } label: { Label("新建工程", systemImage: "plus") }
                .buttonStyle(LibraryButton(primary: true))
        }
    }
    private func feature(_ e: StudioEntry, width: CGFloat, compact: Bool) -> some View {
        Button { resume(e) } label: {
            ZStack(alignment: .leading) {
                Color(hex: 0x191B1E)
                StudioArt(entry: e)
                    .frame(width: width * 0.69).frame(maxWidth: .infinity, alignment: .trailing)
                LinearGradient(stops: [.init(color: Color(hex: 0x191B1E), location: 0.315),
                         .init(color: Color(hex: 0x191B1E).opacity(0.87), location: 0.417),
                         .init(color: .black.opacity(0.13), location: 0.72),
                         .init(color: .black.opacity(0.04), location: 1)], startPoint: .leading, endPoint: .trailing)
                VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                    HStack(spacing: 7) {
                        Circle().fill(Theme.accent).frame(width: 6, height: 6)
                        Text("上次编辑").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.79))
                    }
                    Text(e.title).font(.system(size: compact ? 23 : 30, weight: .bold))
                        .lineLimit(1).truncationMode(.middle)
                    Text(e.canvasText + "    ·    " + e.lengthText)
                        .font(.system(size: 13, weight: .regular)).monospacedDigit().foregroundStyle(.white.opacity(0.69))
                    HStack(spacing: 7) {
                        Image(systemName: "play.fill").font(.system(size: 10))
                        Text("继续剪辑").font(.system(size: 13, weight: .semibold))
                    }.padding(.horizontal, 16).frame(height: 34)
                        .background(.white, in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(.black).padding(.top, compact ? 4 : 12)
                }
                .foregroundStyle(.white).padding(.horizontal, compact ? 26 : 36)
                .frame(width: width * 0.54, alignment: .leading)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.08)))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("继续剪辑 " + e.title)
    }

    private var tools: some View {
        HStack(spacing: 12) {
            Text(query.isEmpty ? "全部工程" : "搜索结果").font(.system(size: 18, weight: .semibold))
            Text(String(matches.count)).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.textDim)
            Spacer()
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.textDim)
                TextField("搜索工程", text: $query).textFieldStyle(.plain).focused($searching)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textDim) }
                        .buttonStyle(.plain)
                }
            }.padding(.horizontal, 10).frame(width: 210, height: 32)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(searching ? Theme.accent : Theme.stroke))
            Menu {
                Picker("排序", selection: $sort) {
                    Text("最近修改").tag("time")
                    Text("工程名称").tag("name")
                    Text("时长优先").tag("length")
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.up.arrow.down")
                    Text(sort == "name" ? "工程名称" : sort == "length" ? "时长优先" : "最近修改")
                }.padding(.horizontal, 8).frame(height: 32)
            }.fixedSize().menuStyle(.borderlessButton).menuIndicator(.hidden).help("排序")
            HStack(spacing: 0) {
                mode(false, icon: "square.grid.2x2.fill")
                mode(true, icon: "list.bullet")
            }.padding(3).background(Theme.raised, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func mode(_ rows: Bool, icon: String) -> some View {
        Button { listMode = rows } label: {
            Image(systemName: icon).frame(width: 32, height: 26)
                .foregroundStyle(rows == listMode ? Theme.text : Theme.textDim)
                .background(rows == listMode ? Theme.buttonHover : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(rows ? "列表视图" : "封面视图")
    }

    @ViewBuilder private func gallery(width: CGFloat) -> some View {
        let found = matches
        if found.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: query.isEmpty ? "film.stack" : "magnifyingglass")
                    .font(.system(size: 32, weight: .light)).foregroundStyle(Theme.textDim)
                Text(query.isEmpty ? "新建工程，或把已有工程拖到这里" : "未找到匹配的工程")
                    .font(.system(size: 15, weight: .medium))
                if !query.isEmpty { Button("清空搜索") { query = "" } }
            }.frame(maxWidth: .infinity).frame(height: 230)
        } else if listMode {
            LazyVStack(spacing: 3) {
                ForEach(found) { e in item(e, row: true) }
            }
        } else {
            let count = max(3, Int((width + 18) / 348))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: count), alignment: .leading, spacing: 25) {
                ForEach(found) { e in item(e, row: false) }
            }
        }
    }

    @ViewBuilder private func actions(_ e: StudioEntry) -> some View {
        Button("打开工程") { resume(e) }.disabled(e.missing)
        Button(e.pinned ? "取消置顶" : "置顶") { shelf.togglePin(e.url) }
        Button("复制工程") { duplicate(e) }.disabled(e.missing)
        Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([e.url]) }.disabled(e.missing)
        Divider()
        Button("从工程库移除（保留文件）") { shelf.forget(e.url) }
    }
    private func item(_ e: StudioEntry, row: Bool) -> some View {
        HStack(spacing: 0) {
            Button { resume(e) } label: {
                Group {
                    if row {
                        HStack(spacing: 18) {
                            artwork(e, row: true).frame(width: 96, height: 54)
                            caption(e).frame(maxWidth: .infinity, alignment: .leading)
                            Text(e.canvasText).frame(width: 200, alignment: .leading)
                            Text(e.lengthText).monospacedDigit().frame(width: 84, alignment: .trailing)
                            Text(e.dateText).frame(width: 156, alignment: .trailing)
                        }.font(.system(size: 12)).foregroundStyle(Theme.textDim).padding(8)
                    } else {
                        VStack(alignment: .leading, spacing: 11) {
                            artwork(e, row: false)
                            VStack(alignment: .leading, spacing: 6) {
                                caption(e)
                                Text(e.missing ? "文件不在原位置" : e.dateText + "   ·   " + String(e.height) + "p")
                                    .font(.system(size: 12)).foregroundStyle(Theme.textDim)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 35)
                        }
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("打开 " + e.title).help(e.url.path)
            if row { menu(e).padding(.horizontal, 10) }
        }
        .overlay(alignment: .bottomTrailing) { if !row { menu(e).padding(.bottom, 12) } }
        .background(row && hovering == e.id ? Theme.raised : Color.clear, in: RoundedRectangle(cornerRadius: 9))
        .contextMenu { actions(e) }
        .onHover { over in if over { hovering = e.id } else if hovering == e.id { hovering = nil } }
    }

    private func caption(_ e: StudioEntry) -> some View {
        HStack(spacing: 7) {
            if e.pinned { Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(Theme.accent) }
            Text(e.title).font(.system(size: 15, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(Theme.text)
            if e.missing { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange) }
        }
    }
    private func artwork(_ e: StudioEntry, row: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: row ? 5 : 11)
        return StudioArt(entry: e)
            .aspectRatio(16 / 9, contentMode: .fit).clipShape(shape)
            .overlay(alignment: .bottomTrailing) {
                if !row && !e.missing {
                    Text(e.lengthText).font(.system(size: 11.5, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 4)
                        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 5)).padding(10)
                }
            }
            .overlay(shape.strokeBorder(hovering == e.id ? Theme.accent : Theme.stroke, lineWidth: hovering == e.id ? 2 : 1))
    }
    private func menu(_ e: StudioEntry) -> some View {
        Menu { actions(e) } label: {
            Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).frame(width: 27, height: 24)
                .contentShape(Rectangle())
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("工程操作")
    }
    private var footer: some View {
        HStack(spacing: 14) {
            Button(action: showFolder) {
                HStack(spacing: 8) {
                    Image(systemName: "folder")
                    Text("默认保存位置").foregroundStyle(Theme.text)
                    Text((shelf.folder.path as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "arrow.up.right").font(.system(size: 10))
                }
            }.help("在访达中打开默认保存位置")
            Spacer()
            Button { workspace.reloadLibrary() } label: { Label("刷新", systemImage: "arrow.clockwise") }
            Button { openSettings() } label: { Label("设置", systemImage: "gearshape") }
        }
        .font(.system(size: 12)).foregroundStyle(Theme.textDim).buttonStyle(.plain)
    }
}
