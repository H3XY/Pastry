#if !APPSTORE
import AppKit

/// Presses ⌘V in the frontmost app after an item is chosen. Needs the Accessibility permission.
///
/// Left out of the App Store build entirely: App Review only allows Accessibility for features that
/// help people with disabilities (guideline 2.4.5). There, choosing an item copies it.
@MainActor
enum AutoPaste {
    static var isAllowed: Bool { AXIsProcessTrusted() }

    static func pressCommandV() {
        let src = CGEventSource(stateID: .combinedSessionState)
        let v: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }

    static func requestPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(opts),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
#endif
