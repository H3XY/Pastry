import Foundation
import ServiceManagement

/// Launch at login. Off until the user turns it on from the menu.
@MainActor
enum LoginItem {
    private static let key = "launchAtLogin"

    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// What the user wants, given their saved choice (nil if they never made one).
    ///
    /// Direct-download versions up to 1.1.0 turned this on by themselves without saving a choice, so
    /// there an existing registration is kept rather than silently removed. The App Store build never
    /// keeps one: only an explicit choice counts (App Review guideline 2.4.5(iii)).
    nonisolated static func wanted(saved: Bool?, registered: Bool, appStore: Bool) -> Bool {
        saved ?? (appStore ? false : registered)
    }

    /// Runs at launch. The choice is stored separately from macOS's login-item record, so after Pastry
    /// moves or is replaced by an update it re-registers at its new location.
    static func sync() {
        #if APPSTORE
        let appStore = true
        #else
        let appStore = false
        #endif
        let saved = UserDefaults.standard.object(forKey: key) as? Bool
        let want = wanted(saved: saved, registered: isOn, appStore: appStore)
        if want {
            UserDefaults.standard.set(true, forKey: key)
            if !isOn { try? SMAppService.mainApp.register() }
        } else if isOn {
            try? SMAppService.mainApp.unregister()
        }
    }

    /// The menu item: the only place launch at login gets turned on.
    static func toggle() throws {
        let turnOn = !isOn
        if turnOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        UserDefaults.standard.set(turnOn, forKey: key)
    }
}
