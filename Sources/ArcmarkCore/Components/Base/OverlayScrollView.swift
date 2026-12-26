import AppKit

/// Scroll bars float over the content and show while scrolling, even when macOS is set to always show them,
/// so no track takes space inside the narrow lists.
final class OverlayScrollView: NSScrollView {
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }
}
