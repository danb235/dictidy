import AppKit
import SwiftUI

private extension Notification.Name {
    static let dictidyOpenSettings = Notification.Name("DictidyOpenSettings")
}

@main
struct DictidyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state = AppState()
    @StateObject private var updater = Updater()

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent()
                .environmentObject(state)
                .environmentObject(updater)
        } label: {
            MenuBarLabel()
                .environmentObject(state)
                .environmentObject(updater)
        }

        Window("Dictidy Settings", id: "settings") {
            SettingsView()
                .environmentObject(state)
                .frame(width: 560, height: 640)
        }
        .windowResizability(.contentSize)

        Window("History", id: "history") {
            HistoryView()
                .environmentObject(state)
                .frame(minWidth: 680, minHeight: 440)
        }
        .windowResizability(.contentSize)

        Window("Welcome to Dictidy", id: "onboarding") {
            OnboardingView()
                .environmentObject(state)
                .frame(width: 480, height: 560)
        }
        .windowResizability(.contentSize)

        Window("Software Update", id: "update") {
            UpdateView()
                .environmentObject(updater)
        }
        .windowResizability(.contentSize)
    }
}

/// The menu-bar status glyph: the Equalizer `WaveformIcon` rendered to a **template** `NSImage` so
/// AppKit tints it for light/dark menu bars and inverts it to white when the menu is open — which a
/// raw SwiftUI label does not do. Animation comes from the frame counters `AppState` already ticks.
struct MenuBarLabel: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var updater: Updater
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let icon = iconState()
        Image(nsImage: Self.render(mode: icon.mode, frame: icon.frame, level: state.recordingLevel))
            .accessibilityLabel(icon.label)
            .onAppear {                                // the label is present at launch
                maybeStartOnboarding()
                updater.checkOnLaunchIfDue()
            }
            .onReceive(NotificationCenter.default.publisher(for: .dictidyOpenSettings)) { _ in
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "settings")
            }
    }

    /// First launch: open the onboarding wizard for genuinely new users; silently mark an existing,
    /// already-configured install as onboarded so upgraders never see it.
    private func maybeStartOnboarding() {
        if UserDefaults.standard.bool(forKey: "hasCompletedOnboarding") {
            // A replaced signing certificate can leave old permission entries looking enabled
            // while this build has no access. Show the recovery controls instead of only a menu warning.
            if !state.accessibilityTrusted || (state.dictationEngaged && !MicrophonePermissions.isGranted) {
                state.settingsTab = .general
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "settings")
            }
            return
        }
        if state.accessibilityTrusted && state.rewriteReady {
            UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "onboarding")
    }

    private func iconState() -> (mode: WaveformIcon.Mode, frame: Double, label: String) {
        if state.isRecording { return (.recording, state.recordingFrame, "Recording") }
        if state.isWorking { return (.processing, Double(state.spinnerFrame), "Working") }
        if state.showCancellationFlash { return (.cancelled, 0, "Cancelled") }
        if state.showErrorFlash { return (.error, 0, "No text selected") }
        if state.needsSetup || state.dictationNeedsSetup { return (.setup, Double(state.setupFrame), "Setup needed") }
        return (.idle, 0, "Dictidy")
    }

    /// Rasterize the SwiftUI icon to a template NSImage. A fresh image each frame guarantees the
    /// menu-bar item repaints as the animation advances.
    @MainActor private static func render(mode: WaveformIcon.Mode, frame: Double, level: Double) -> NSImage {
        let renderer = ImageRenderer(content: WaveformIcon(mode: mode, frame: frame, level: level)
            .frame(width: 18, height: 18))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage()
        image.isTemplate = true
        return image
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // MenuBarExtra can count as a visible window even when all app panels are closed.
        NotificationCenter.default.post(name: .dictidyOpenSettings, object: nil)
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar-only app (no Dock icon). LSUIElement in Info.plist handles this for the
        // bundled .app; set it here too so behavior is correct even when run unbundled.
        NSApp.setActivationPolicy(.accessory)

        // New users grant Accessibility inside the onboarding wizard, so don't double-prompt here;
        // existing (already-onboarded) users still get the system prompt if they've revoked it.
        if UserDefaults.standard.bool(forKey: "hasCompletedOnboarding"), !AccessibilityPermissions.isTrusted {
            AccessibilityPermissions.prompt()
        }
    }
}
