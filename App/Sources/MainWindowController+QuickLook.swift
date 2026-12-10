import AppKit
import Quartz

/// Quick Look of the selected items: a tap of Space on the canvas (holding it pans), or File ›
/// Quick Look (⌘Y). Arrow keys pressed in the preview go on moving the selection in the panel;
/// Space closes it.
extension MainWindowController: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    @objc func quickLook(_: Any?) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    /// Shows the new selection when the preview is open.
    static func reloadQuickLook() {
        guard QLPreviewPanel.sharedPreviewPanelExists(), let panel = QLPreviewPanel.shared(), panel.isVisible else {
            return
        }
        panel.reloadData()
    }

    override func acceptsPreviewPanelControl(_: QLPreviewPanel!) -> Bool {
        true
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            panel.dataSource = self
            panel.delegate = self
        }
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        MainActor.assumeIsolated {
            panel.dataSource = nil
            panel.delegate = nil
        }
    }

    nonisolated func numberOfPreviewItems(in _: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { canvas.operationTargets.count }
    }

    nonisolated func previewPanel(_: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        let url: URL? = MainActor.assumeIsolated {
            let targets = canvas.operationTargets
            return targets.indices.contains(index) ? targets[index] : nil
        }
        return url as NSURL?
    }

    nonisolated func previewPanel(_: QLPreviewPanel!, handle received: NSEvent!) -> Bool {
        // Quick Look calls its delegate on the main thread, where the event stays.
        nonisolated(unsafe) let event = received
        return MainActor.assumeIsolated {
            // Arrows move the selection, Space closes; Quick Look keeps the rest (Escape).
            guard let event, event.type == .keyDown else { return false }
            if event.charactersIgnoringModifiers == " " {
                quickLook(nil)
                return true
            }
            let arrows: [NSEvent.SpecialKey] = [.upArrow, .downArrow, .leftArrow, .rightArrow]
            guard event.specialKey.map(arrows.contains) == true, let responder = window?.firstResponder else {
                return false
            }
            responder.keyDown(with: event)
            return true
        }
    }
}
