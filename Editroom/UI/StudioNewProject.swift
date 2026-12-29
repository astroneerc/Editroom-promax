import SwiftUI
import AppKit

@MainActor
struct StudioNewProject: View {
    @ObservedObject var workspace: Workspace
    @State private var name = ""
    @State private var location = StudioShelf.shared.folder
    @State private var ratio = Ratio.wide
    @State private var large = false
    @State private var fps = 30.0
    @State private var errorMessage: String?
    @FocusState private var naming: Bool

    private enum Ratio: String, CaseIterable {
        case wide = "16:9  横屏", tall = "9:16  竖屏", square = "1:1  方形"
        var symbol: String {
            switch self {
            case .wide: return "rectangle"
            case .tall: return "rectangle.portrait"
            case .square: return "square"
            }
        }
    }

    private var dimensions: (w: Int, h: Int) {
        let short = large ? 2160 : 1080
        let long = large ? 3840 : 1920
        switch ratio {
        case .wide: return (long, short)
        case .tall: return (short, long)
        case .square: return (short, short)
        }
    }

    private var stem: String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.lowercased().hasSuffix(".roomstudio") {
            return String(clean.dropLast(".roomstudio".count)).trimmingCharacters(in: .whitespaces)
        }
        return clean
    }

    private var fullPath: String {
        let dir = (location.path as NSString).abbreviatingWithTildeInPath
        return dir + "/" + (stem.isEmpty ? "工程名称" : stem) + ".roomstudio"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("新建工程").font(.system(size: 21, weight: .semibold))
            VStack(alignment: .leading, spacing: 8) {
                caption("工程名称")
                TextField("输入工程名称", text: $name)
                    .textFieldStyle(.plain).font(.system(size: 15)).focused($naming)
                    .padding(.horizontal, 12).frame(height: 38)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(naming ? Theme.accent : Theme.stroke))
                    .onChange(of: name) { _, _ in errorMessage = nil }
            }
            formats
            VStack(alignment: .leading, spacing: 8) {
                caption("保存位置")
                HStack(spacing: 10) {
                    Image(systemName: "folder").foregroundStyle(Theme.textDim)
                    Text(verbatim: fullPath).font(.system(size: 12)).lineLimit(1)
                        .truncationMode(.middle).help(fullPath)
                    Spacer(minLength: 0)
                    Button("更改…", action: chooseFolder)
                }
                Text("下次新建工程时将沿用这个文件夹。").font(.system(size: 11)).foregroundStyle(Theme.textDim)
                if let errorMessage {
                    Text(errorMessage).font(.system(size: 12)).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button("取消") { workspace.creating = false }.keyboardShortcut(.cancelAction)
                Button("创建工程", action: create).buttonStyle(.borderedProminent).tint(Theme.accent)
                    .keyboardShortcut(.defaultAction).disabled(stem.isEmpty)
            }.controlSize(.large)
        }
        .foregroundStyle(Theme.text).padding(28).frame(width: 522)
        .background(Theme.panel).preferredColorScheme(Theme.scheme)
        .onAppear { naming = true }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.textDim)
    }

    private var formats: some View {
        VStack(alignment: .leading, spacing: 10) {
            caption("画面比例")
            HStack(spacing: 8) {
                ForEach(Ratio.allCases, id: \.self) { item in
                    let selected = item == ratio
                    Button { ratio = item } label: {
                        HStack(spacing: 9) {
                            Image(systemName: item.symbol).foregroundStyle(selected ? Theme.accent : Theme.textDim)
                            Text(item.rawValue).font(.system(size: 13, weight: .medium))
                        }
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(selected ? Theme.accent.opacity(0.09) : Theme.field, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(selected ? Theme.accent : Theme.stroke))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            HStack(spacing: 18) {
                Picker("分辨率", selection: $large) {
                    Text(ratio == .square ? "1080 × 1080" : (ratio == .wide ? "1920 × 1080" : "1080 × 1920")).tag(false)
                    Text(ratio == .square ? "2160 × 2160" : (ratio == .wide ? "3840 × 2160  4K" : "2160 × 3840  4K")).tag(true)
                }
                Picker("帧率", selection: $fps) {
                    ForEach(EditorModel.frameRates, id: \.self) { value in
                        Text(value.formatted(.number.precision(.fractionLength(0...3))) + " fps").tag(value)
                    }
                }
            }.font(.system(size: 12)).padding(.top, 4)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "工程保存位置"
        panel.prompt = "选择文件夹"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = location
        guard panel.runModal() == .OK, let url = panel.url else { return }
        location = url
        errorMessage = nil
    }

    private func create() {
        do {
            let shelf = StudioShelf.shared
            let url = try shelf.create(name: name, in: location, width: dimensions.w, height: dimensions.h, fps: fps)
            if shelf.folder != location { shelf.folder = location }
            workspace.creating = false
            workspace.open(url)
        } catch {
            errorMessage = error.localizedDescription
            naming = true
        }
    }
}
