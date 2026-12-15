import SwiftUI

@main
struct MDReaderApp: App {
    var body: some Scene {
        DocumentGroup(viewing: MarkdownDocument.self) { file in
            ReaderView(text: file.document.text, fileURL: file.fileURL)
        }
        .defaultSize(width: 1100, height: 780)
        .commands {
            SidebarCommands()
            ReaderCommands()
        }
    }
}

struct ReaderCommands: Commands {
    @FocusedObject private var model: ReaderModel?
    @FocusedValue(\.findAction) private var find
    @FocusedValue(\.zoomAction) private var zoom

    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Section {
                Button("Find…") { find?.showFind() }
                    .keyboardShortcut("f")
                Button("Find Next") { find?.findNext() }
                    .keyboardShortcut("g")
                Button("Find Previous") { find?.findPrevious() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
            }
            .disabled(find == nil)
        }
        CommandMenu("Document") {
            Button("Reload") { model?.forceReload() }
                .keyboardShortcut("r")
            Divider()
            Button("Back") { model?.goBack() }
                .keyboardShortcut("[")
                .disabled(model?.backStack.isEmpty ?? true)
            Button("Forward") { model?.goForward() }
                .keyboardShortcut("]")
                .disabled(model?.forwardStack.isEmpty ?? true)
            Divider()
            Button("Show Contents") { model?.sidebarMode = .contents }
                .keyboardShortcut("1", modifiers: [.command, .option])
            Button("Show Files in Folder") { model?.sidebarMode = .files }
                .keyboardShortcut("2", modifiers: [.command, .option])
            Divider()
            Button("Open in Editor") { model?.openInEditor() }
                .keyboardShortcut("e")
            Button("Reveal in Finder") { model?.revealInFinder() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
        CommandGroup(after: .toolbar) {
            Button("Larger Text") { zoom?.bigger() }
                .keyboardShortcut("+")
            Button("Smaller Text") { zoom?.smaller() }
                .keyboardShortcut("-")
            Button("Actual Size") { zoom?.reset() }
                .keyboardShortcut("0")
            Divider()
        }
    }
}
