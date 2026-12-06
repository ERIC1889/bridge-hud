import AppKit

/// Starts dragging a file out of a web view, so it can be dropped on another app's window or in the Finder.
/// The page only says which picture is being dragged and where it is; the file and the drag are the app's.
@MainActor
final class FileDrag: NSObject, NSDraggingSource {
    /// Called when a drag ended; `true` when it was dropped on something that took it.
    var onEnd: ((Bool) -> Void)?
    private(set) var isDragging = false

    /// `rect` is the picture's box in the page (points from the view's top left). `event` is the mouse-down that
    /// began the press; the drag starts only while that button is still down and the press was in this view's window.
    @discardableResult
    func begin(file: URL, rect: CGRect, in view: NSView, event: NSEvent?) -> Bool {
        guard !isDragging, let event, event.type == .leftMouseDown, event.window === view.window, view.window != nil,
              NSEvent.pressedMouseButtons & 1 == 1,
              rect.width > 0, rect.height > 0, rect.width < 4000, rect.height < 4000 else { return false }
        let frame = NSRect(x: rect.minX, y: view.isFlipped ? rect.minY : view.bounds.height - rect.maxY, width: rect.width, height: rect.height)
        let item = NSDraggingItem(pasteboardWriter: file as NSURL)
        item.setDraggingFrame(frame, contents: NSImage(contentsOf: file) ?? NSWorkspace.shared.icon(forFile: file.path))
        isDragging = true
        let session = view.beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        Log.write("capture drag")
        return true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        isDragging = false
        Log.write(operation == [] ? "capture drag ended" : "capture drag dropped")
        onEnd?(operation != [])
    }
}
