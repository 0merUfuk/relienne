import AppKit
import SwiftUI

/// SwiftUI may move a restored window back to the main screen during launch.
struct RestoreWindow: NSViewRepresentable {
    let savedFrame: String?

    func makeNSView(context: Context) -> View {
        View(savedFrame: savedFrame)
    }

    func updateNSView(_ view: View, context: Context) {}

    final class View: NSView {
        private var savedFrame: String?

        init(savedFrame: String?) {
            self.savedFrame = savedFrame
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, let savedFrame else { return }
            self.savedFrame = nil

            let parts = savedFrame.split(separator: " ").prefix(4).compactMap { Double($0) }
            guard parts.count == 4, parts[2] > 0, parts[3] > 0 else { return }
            let frame = NSRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
            guard NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) else { return }

            // Apply after SwiftUI finishes its initial placement, retaining the system's saved size.
            DispatchQueue.main.async {
                window.setFrame(frame, display: true)
            }
        }
    }
}
