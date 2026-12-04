import AppKit

/// The `NSWorkspace` file actions the editor uses, so tests can record them instead of opening Finder.
protocol WorkspaceOpening {
    func activateFileViewerSelecting(_ fileURLs: [URL])
    @discardableResult func open(_ url: URL) -> Bool
}

extension NSWorkspace: WorkspaceOpening {}
