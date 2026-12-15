import SwiftUI

struct ReaderView: View {
    @StateObject private var model: ReaderModel
    @AppStorage("zoom") private var zoom: Double = 1.0

    init(text: String, fileURL: URL?) {
        _model = StateObject(wrappedValue: ReaderModel(text: text, fileURL: fileURL))
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $model.columnVisibility) {
            SidebarView(model: model)
                .navigationSplitViewColumnWidth(min: 180, ideal: 250, max: 420)
        } detail: {
            MarkdownWebView(model: model, renderToken: model.renderToken, zoom: zoom)
                .navigationTitle(model.title)
                .navigationSubtitle(model.headings.first(where: { $0.id == model.activeHeadingID })?.title ?? "")
                .toolbar {
                    ToolbarItemGroup(placement: .navigation) {
                        Button { model.goBack() } label: { Image(systemName: "chevron.left") }
                            .help("Back")
                            .disabled(model.backStack.isEmpty)
                        Button { model.goForward() } label: { Image(systemName: "chevron.right") }
                            .help("Forward")
                            .disabled(model.forwardStack.isEmpty)
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button { zoom = max(0.5, zoom - 0.1) } label: { Image(systemName: "textformat.size.smaller") }
                            .help("Smaller text")
                        Button { zoom = min(3.0, zoom + 0.1) } label: { Image(systemName: "textformat.size.larger") }
                            .help("Larger text")
                        Button { model.openInEditor() } label: { Image(systemName: "square.and.pencil") }
                            .help("Open in editor")
                    }
                }
                .searchable(text: $model.searchText, isPresented: $model.searchPresented, placement: .toolbar, prompt: "Find in document")
                .onSubmit(of: .search) { model.find(model.searchText) }
        }
        .frame(minWidth: 640, minHeight: 420)
        .background(WindowTitleSetter(url: model.fileURL))
        .focusedSceneObject(model)
        .focusedSceneValue(\.findAction, FindAction(
            showFind: { model.searchPresented = true },
            findNext: { model.find(model.searchText) },
            findPrevious: { model.find(model.searchText, backwards: true) }))
        .focusedSceneValue(\.zoomAction, ZoomAction(
            bigger: { zoom = min(3.0, zoom + 0.1) },
            smaller: { zoom = max(0.5, zoom - 0.1) },
            reset: { zoom = 1.0 }))
    }
}

struct SidebarView: View {
    @ObservedObject var model: ReaderModel

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $model.sidebarMode) {
                ForEach(SidebarMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            switch model.sidebarMode {
            case .contents: ContentsList(model: model)
            case .files: FilesList(model: model)
            }
        }
    }
}

struct ContentsList: View {
    @ObservedObject var model: ReaderModel

    private var minLevel: Int { model.headings.map(\.level).min() ?? 1 }

    var body: some View {
        if model.headings.isEmpty {
            ContentUnavailableView("No Headings", systemImage: "list.bullet.indent",
                                   description: Text("Add # headings to see an outline."))
        } else {
            ScrollViewReader { proxy in
                List(selection: Binding(
                    get: { model.activeHeadingID },
                    set: { if let id = $0 { model.scrollTo(headingID: id) } })) {
                    ForEach(model.headings) { h in
                        Text(h.title)
                            .font(h.level == minLevel ? .body.weight(.semibold) : .body)
                            .foregroundStyle(h.level > minLevel + 1 ? .secondary : .primary)
                            .lineLimit(2)
                            .padding(.leading, CGFloat(h.level - minLevel) * 12)
                            .help(h.title)
                            .tag(h.id)
                            .id(h.id)
                    }
                }
                .listStyle(.sidebar)
                .onChange(of: model.activeHeadingID) { _, id in
                    if let id { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(id) } }
                }
            }
        }
    }
}

struct FilesList: View {
    @ObservedObject var model: ReaderModel

    var body: some View {
        List(selection: Binding(
            get: { model.fileURL?.standardizedFileURL },
            set: { if let url = $0 { model.navigate(to: url) } })) {
            Section(model.fileURL?.deletingLastPathComponent().lastPathComponent ?? "Folder") {
                ForEach(model.siblingFiles, id: \.self) { url in
                    Label(url.deletingPathExtension().lastPathComponent, systemImage: "doc.text")
                        .lineLimit(1)
                        .help(url.lastPathComponent)
                        .tag(url)
                }
            }
        }
        .listStyle(.sidebar)
        .onAppear { model.refreshSiblings() }
    }
}

/// Keeps the window title and proxy icon on the file being read
/// (it can differ from the document the window was opened with after following links).
struct WindowTitleSetter: NSViewRepresentable {
    let url: URL?
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = view.window, let url else { return }
            window.representedURL = url
            window.title = url.lastPathComponent
        }
    }
}

// MARK: Focused actions for menu commands

struct FindAction { let showFind: () -> Void; let findNext: () -> Void; let findPrevious: () -> Void }
struct ZoomAction { let bigger: () -> Void; let smaller: () -> Void; let reset: () -> Void }

struct FindActionKey: FocusedValueKey { typealias Value = FindAction }
struct ZoomActionKey: FocusedValueKey { typealias Value = ZoomAction }

extension FocusedValues {
    var findAction: FindAction? {
        get { self[FindActionKey.self] }
        set { self[FindActionKey.self] = newValue }
    }
    var zoomAction: ZoomAction? {
        get { self[ZoomActionKey.self] }
        set { self[ZoomActionKey.self] = newValue }
    }
}
