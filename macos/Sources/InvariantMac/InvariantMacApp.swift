import AppKit
import AVKit
import SwiftUI

@main
struct InvariantMacApp: App {
    @NSApplicationDelegateAdaptor(InvariantAppDelegate.self) private var appDelegate
    @State private var host = Host()
    @State private var shell = ShellModel()
    @State private var showsQuickStart = false
    @AppStorage(AppLanguage.storageKey) private var language = AppLanguage.system.rawValue
    @AppStorage("invariant.appearance") private var appearance = "dark"

    init() { Brand.registerFonts() }

    var body: some Scene {
        Window("INVARIANT", id: "workspaces") {
            InvariantShell(shell: shell, showsQuickStart: $showsQuickStart)
                .id(language)
                .environment(\.locale, AppLanguage.resolved.locale)
                .frame(minWidth: 900, minHeight: 600)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
        }
        .defaultSize(width: 1320, height: 840)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .appInfo) { OpeningFilmCommand() }
            CommandGroup(after: .help) { QuickStartCommand { showsQuickStart = true } }
        }

        Window(tr("Configured host journal", "Journal d’un hôte configuré", "Konfigurerad värdjournal"), id: "activity") {
            ActivityView(host: host)
                .frame(minWidth: 970, minHeight: 610)
                .tint(Brand.accent)
                .task { await host.watch() }
        }
        .defaultSize(width: 1240, height: 760)

        Window(tr("Opening film", "Film d’ouverture", "Öppningsfilm"), id: "opening-film") {
            OpeningFilmView().frame(minWidth: 450, minHeight: 282)
        }
        .defaultSize(width: 720, height: 450)

        MenuBarExtra {
            MenuBarMenu()
        } label: {
            Image(nsImage: Brand.menuBarMark).accessibilityLabel("INVARIANT")
        }
    }
}

private final class InvariantAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
              let icon = NSImage(contentsOf: url) else { return }
        NSApp.applicationIconImage = icon
    }
}

private struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(tr("Open INVARIANT", "Ouvrir INVARIANT", "Öppna INVARIANT")) { show("workspaces") }
        Button(tr("Configured host journal", "Journal d’un hôte configuré", "Konfigurerad värdjournal")) { show("activity") }
        Divider()
        Button(tr("Quit INVARIANT", "Quitter INVARIANT", "Avsluta INVARIANT")) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }

    private func show(_ id: String) {
        openWindow(id: id)
        NSApp.activate()
    }
}

private struct QuickStartCommand: View {
    @Environment(\.openWindow) private var openWindow
    let show: () -> Void

    var body: some View {
        Button(QuickStartView.menuTitle) {
            openWindow(id: "workspaces")
            show()
        }
    }
}

private struct OpeningFilmCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(tr("Play the opening film", "Voir le film d’ouverture", "Spela öppningsfilmen")) { openWindow(id: "opening-film") }
    }
}

private struct OpeningFilmView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if reduceMotion, let url = asset("webp"), let poster = NSImage(contentsOf: url) {
                Image(nsImage: poster).resizable().scaledToFit().accessibilityLabel(tr("INVARIANT opening film", "Film d’ouverture INVARIANT", "INVARIANT öppningsfilm"))
            } else if let player {
                VideoPlayer(player: player).accessibilityLabel(tr("INVARIANT opening film", "Film d’ouverture INVARIANT", "INVARIANT öppningsfilm"))
            } else if asset("mp4") == nil {
                ContentUnavailableView(tr("Opening film unavailable", "Film d’ouverture indisponible", "Öppningsfilmen är inte tillgänglig"), systemImage: "play.rectangle")
                    .foregroundStyle(Brand.paper)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Brand.hero)
        .task(id: reduceMotion) {
            guard !reduceMotion, let url = asset("mp4") else {
                player?.pause()
                player = nil
                return
            }
            let clip = AVPlayer(url: url)
            player = clip
            clip.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }

    private func asset(_ extensionName: String) -> URL? {
        Bundle.main.url(forResource: "invariant-macos", withExtension: extensionName, subdirectory: "Motion")
    }
}
