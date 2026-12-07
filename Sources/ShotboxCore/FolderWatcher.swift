import Foundation

/// Watches one folder and calls `onChange` (on the main actor) shortly after anything in it is
/// added, removed or renamed. Events are coalesced with a short debounce.
public final class FolderWatcher: @unchecked Sendable {
    public let folder: URL
    private let debounce: TimeInterval
    private let onChange: @MainActor @Sendable () -> Void
    private let queue = DispatchQueue(label: "shotbox.folderwatcher")
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?

    public init(folder: URL, debounce: TimeInterval = 0.2, onChange: @escaping @MainActor @Sendable () -> Void) {
        self.folder = folder
        self.debounce = debounce
        self.onChange = onChange
    }

    deinit { stopOnQueue() }

    /// Starts watching. Returns false if the folder can't be opened (missing or no access).
    @discardableResult
    public func start() -> Bool {
        queue.sync {
            stopOnQueue()
            let fd = open(folder.path, O_EVTONLY)
            guard fd >= 0 else { return false }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd, eventMask: [.write, .rename, .delete, .extend, .attrib, .link], queue: queue)
            source.setEventHandler { [weak self] in self?.schedule() }
            source.setCancelHandler { close(fd) }
            self.source = source
            source.resume()
            return true
        }
    }

    public func stop() { queue.sync { stopOnQueue() } }

    private func stopOnQueue() {
        pending?.cancel()
        pending = nil
        source?.cancel()
        source = nil
    }

    private func schedule() {
        pending?.cancel()
        let onChange = self.onChange
        let item = DispatchWorkItem { Task { @MainActor in onChange() } }
        pending = item
        queue.asyncAfter(deadline: .now() + debounce, execute: item)
    }
}
