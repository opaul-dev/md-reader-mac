import SwiftUI
import WebKit

struct Heading: Identifiable, Hashable, Decodable {
    let id: String
    let level: Int
    let title: String
}

enum SidebarMode: String, CaseIterable, Identifiable {
    case contents = "Contents"
    case files = "Files"
    var id: String { rawValue }
}

/// State for one reader window.
@MainActor
final class ReaderModel: ObservableObject {
    @Published private(set) var fileURL: URL?
    @Published private(set) var text: String
    @Published var headings: [Heading] = []
    @Published var activeHeadingID: String?
    @Published var siblingFiles: [URL] = []
    @Published var sidebarMode: SidebarMode = .contents
    @Published var searchText = ""
    @Published var searchPresented = false
    @Published var columnVisibility: NavigationSplitViewVisibility = .all
    @Published private(set) var backStack: [URL] = []
    @Published private(set) var forwardStack: [URL] = []

    /// Bumped whenever the web view must re-render (`preserveScroll` tells it whether to keep position).
    @Published private(set) var renderToken = 0
    private(set) var preserveScroll = false
    /// Heading to jump to after the next render (from a link like other.md#setup).
    var pendingAnchor: String?

    weak var webView: WKWebView?
    private var watcher: FileWatcher?

    static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn", "mdwn", "mdtxt", "text", "txt"]

    init(text: String, fileURL: URL?) {
        self.text = text
        self.fileURL = fileURL
        startWatching()
        refreshSiblings()
    }

    var title: String { fileURL?.lastPathComponent ?? "Untitled" }

    // MARK: Loading

    func reloadFromDisk(preserveScroll: Bool = true) {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return }
        let newText = String(decoding: data, as: UTF8.self)
        guard newText != text else { return }
        text = newText
        requestRender(preserveScroll: preserveScroll)
    }

    func forceReload() {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return }
        text = String(decoding: data, as: UTF8.self)
        requestRender(preserveScroll: true)
        refreshSiblings()
    }

    /// Opens another markdown file in this same window (with back/forward history).
    func navigate(to url: URL, recordHistory: Bool = true) {
        let url = url.standardizedFileURL
        guard url != fileURL, let data = try? Data(contentsOf: url) else { return }
        if recordHistory, let current = fileURL {
            backStack.append(current)
            forwardStack.removeAll()
        }
        fileURL = url
        text = String(decoding: data, as: UTF8.self)
        headings = []
        activeHeadingID = nil
        NSDocumentController.shared.noteNewRecentDocumentURL(url)
        startWatching()
        refreshSiblings()
        requestRender(preserveScroll: false)
    }

    func goBack() {
        guard let prev = backStack.popLast() else { return }
        if let current = fileURL { forwardStack.append(current) }
        navigate(to: prev, recordHistory: false)
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        if let current = fileURL { backStack.append(current) }
        navigate(to: next, recordHistory: false)
    }

    private func requestRender(preserveScroll: Bool) {
        self.preserveScroll = preserveScroll
        renderToken &+= 1
    }

    private func startWatching() {
        guard let url = fileURL else { watcher = nil; return }
        watcher = FileWatcher(url: url) { [weak self] in
            Task { @MainActor in self?.reloadFromDisk() }
        }
    }

    func refreshSiblings() {
        guard let dir = fileURL?.deletingLastPathComponent() else { siblingFiles = []; return }
        let items = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        siblingFiles = items
            .filter { ["md", "markdown", "mdown", "mkd", "mkdn", "mdwn"].contains($0.pathExtension.lowercased()) }
            .map(\.standardizedFileURL)
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    // MARK: Web view actions

    func scrollTo(headingID: String) {
        activeHeadingID = headingID
        webView?.evaluateJavaScript("window.reader && reader.scrollToHeading(\(jsString(headingID)))")
    }

    func find(_ query: String, backwards: Bool = false) {
        guard let webView, !query.isEmpty else { return }
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.caseSensitive = false
        config.wraps = true
        webView.find(query, configuration: config) { _ in }
    }

    func revealInFinder() {
        guard let url = fileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openInEditor() {
        guard let url = fileURL else { return }
        // Opens with the user's default app for .md files (falls back to TextEdit).
        if let app = NSWorkspace.shared.urlForApplication(toOpen: url),
           app.lastPathComponent != (Bundle.main.bundleURL.lastPathComponent) {
            NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
            let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
            NSWorkspace.shared.open([url], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Handles a link the user clicked in the document.
    func handleLink(_ url: URL, newWindow: Bool) {
        if url.isFileURL {
            var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let fragment = comps?.fragment
            comps?.fragment = nil
            let path = comps?.url ?? url
            if Self.markdownExtensions.contains(path.pathExtension.lowercased()) {
                if newWindow {
                    NSDocumentController.shared.openDocument(withContentsOf: path, display: true) { _, _, _ in }
                } else if path.standardizedFileURL == fileURL {
                    if let fragment { scrollTo(headingID: fragment) }
                } else {
                    pendingAnchor = fragment
                    navigate(to: path)
                }
            } else if FileManager.default.fileExists(atPath: path.path) {
                // Never open local files from a document: a linked .command, .app or script would run.
                NSWorkspace.shared.activateFileViewerSelecting([path])
            }
        } else if ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
            NSWorkspace.shared.open(url)
        }
    }
}

func jsString(_ s: String) -> String {
    let data = try? JSONSerialization.data(withJSONObject: [s])
    let arr = data.flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
    return String(arr.dropFirst().dropLast())
}
