import Foundation

/// Watches one file and calls `onChange` when it is written, replaced, or renamed.
/// Editors often save "atomically" (write a temp file, then swap it in), which
/// invalidates the old file handle, so the watcher re-attaches after such events.
final class FileWatcher {
    private var source: DispatchSourceFileSystemObject?
    private let url: URL
    private let onChange: () -> Void

    init(url: URL, onChange: @escaping () -> Void) {
        self.url = url
        self.onChange = onChange
        attach()
    }

    deinit { source?.cancel() }

    private func attach(retries: Int = 10) {
        source?.cancel()
        source = nil
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else {
            // File may be mid-swap; try again shortly.
            if retries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                    self?.attach(retries: retries - 1)
                }
            }
            return
        }
        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .delete, .rename, .attrib],
            queue: .main
        )
        src.setEventHandler { [weak self, weak src] in
            guard let self, let src else { return }
            let flags = src.data
            if flags.contains(.delete) || flags.contains(.rename) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    self?.attach()
                    self?.onChange()
                }
            } else {
                self.onChange()
            }
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }
}
