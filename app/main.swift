// Window around play.sh: lists the games and launches them.
import Sparkle
import SwiftUI

let home = FileManager.default.homeDirectoryForCurrentUser
let bottles = home.appending(path: "Library/Application Support/CrossOver/Bottles")
let runtimes = home.appending(path: "Library/Application Support/Bebetorros Launcher/runtimes")
let logFile = home.appending(path: "Library/Logs/Bebetorros Launcher.log")

struct Game: Identifiable, Hashable { let id, name: String }

func playScript(_ args: [String], bottle: String) -> Process {
    let p = Process()
    p.executableURL = Bundle.main.resourceURL!.appending(path: "play.sh")
    p.arguments = args
    p.environment = ProcessInfo.processInfo.environment
        .merging(["BOTTLE": bottle, "RUNTIMES": runtimes.path]) { $1 }
    p.currentDirectoryURL = home // games may write relative to it; never inside the app
    p.standardInput = FileHandle.nullDevice
    return p
}

func gameIsOpen() async -> Bool {
    await Task.detached {
        let p = playScript(["--running"], bottle: "")
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }.value
}

// ObservableObject, not @Observable/@State: those macros need full Xcode to build
@MainActor final class Launcher: ObservableObject {
    @Published var games: [Game] = []
    @Published var bottleNames: [String] = []
    @Published var status = ""
    @Published var showGames = false
    private var current: Process?
    private var follower: Task<Void, Never>?

    func refresh(bottle: String) async {
        let fm = FileManager.default
        bottleNames = ((try? fm.contentsOfDirectory(atPath: bottles.path)) ?? [])
            .filter { fm.fileExists(atPath: bottles.appending(path: "\($0)/cxbottle.conf").path) }.sorted()
        let p = playScript([], bottle: bottle), pipe = Pipe()
        p.standardOutput = pipe
        do { try p.run() } catch { status = error.localizedDescription; return }
        let data = await Task.detached { pipe.fileHandleForReading.readDataToEndOfFile() }.value
        games = String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap {
            let f = $0.split(separator: "\t", maxSplits: 1).map(String.init)
            return f.count == 2 ? Game(id: f[0], name: f[1]) : nil
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func play(_ game: Game, bottle: String) async {
        // A file, not a pipe: the game outlives this app and must still be able to write
        FileManager.default.createFile(atPath: logFile.path, contents: nil)
        guard let out = try? FileHandle(forWritingTo: logFile) else {
            status = "Cannot write \(logFile.path)"; return
        }
        let alreadyOpen = await gameIsOpen()
        // Full name, not id: play.sh matches substrings and an id can be part of another
        let p = playScript([game.name], bottle: bottle)
        p.standardOutput = out; p.standardError = out
        do { try p.run() } catch { status = error.localizedDescription; return }
        current = p
        status = "Launching \(game.name)..."
        follower?.cancel()
        if !alreadyOpen { follower = Task { await hideWhilePlaying() } }
        while p.isRunning {
            try? await Task.sleep(for: .seconds(1))
            guard current === p else { return } // another game was launched meanwhile
            if let line = scriptLine() { status = line }
        }
        status = p.terminationStatus == 0 ? "" : (scriptLine() ?? "Exited with code \(p.terminationStatus)")
    }

    // Steam starts the game, so watch for the game itself and not for the script
    private func hideWhilePlaying() async {
        var tries = 0
        while await !gameIsOpen() {
            tries += 1
            if tries > 300 { return } // Steam may update or ask to sign in first
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
        }
        NSApp.hide(nil)
        var misses = 0 // two in a row: some games swap a launcher for the real game
        while misses < 2 {
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            misses = await gameIsOpen() ? 0 : misses + 1
        }
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // Last line of the log that is for people, skipping Wine's own diagnostics
    private func scriptLine() -> String? {
        guard let data = try? Data(contentsOf: logFile) else { return nil }
        return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).last {
            $0.first?.isUppercase == true && !$0.contains(":err:") && !$0.contains(":fixme:")
        }.map(String.init)
    }
}

// Checks on launch and every hour, downloads in the background (SU* keys in build.sh), then offers the button.
// An update that is never clicked installs on quit.
@MainActor final class Updates: NSObject, ObservableObject, SPUUpdaterDelegate {
    @Published var ready: (version: String, install: () -> Void)?
    private(set) lazy var controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)

    override init() {
        super.init()
        controller.updater.checkForUpdatesInBackground()
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock: @escaping () -> Void) -> Bool {
        ready = (item.displayVersionString, immediateInstallationBlock)
        return true
    }
}

extension View {
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.12)))
    }

    func pill(_ color: Color) -> some View {
        font(.callout.weight(.medium)).foregroundStyle(color)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color.opacity(0.15), in: .capsule)
            .overlay(Capsule().strokeBorder(color.opacity(0.3)))
    }
}

struct ContentView: View {
    @ObservedObject var updates: Updates
    @StateObject private var launcher = Launcher()
    @AppStorage("bottle") private var bottle = "Steam"
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    private let gradient = LinearGradient(colors: [.purple, .pink, .orange], startPoint: .leading, endPoint: .trailing)
    private var hasCrossOver: Bool { FileManager.default.fileExists(atPath: "/Applications/CrossOver.app") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if let update = updates.ready {
                    HStack {
                        Text("New version available!").fontWeight(.semibold)
                        Text("v\(update.version)").pill(.green)
                        Spacer()
                        Button("Update & Relaunch", action: update.install).foregroundStyle(.pink)
                    }
                    .card()
                }
                Button { withAnimation { launcher.showGames.toggle() } } label: {
                    Label("Play", systemImage: "play.fill").font(.title3.weight(.semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .background(gradient.opacity(0.85), in: .rect(cornerRadius: 10))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint(launcher.showGames ? "Hides the games" : "Shows the games")
                if launcher.showGames { games }
                if !launcher.status.isEmpty {
                    Text(launcher.status).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Divider()
                link("person.crop.circle", "More from guillemgonzalo", "GitHub", "https://github.com/guillemgonzalo")
                link("chevron.left.forwardslash.chevron.right", "Source code and releases", "Project",
                     "https://github.com/guillemgonzalo/mac-game-launcher")
            }
            .frame(width: 500).padding(.vertical, 40).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
        .frame(minWidth: 560, minHeight: 540)
        .background(Color(red: 0.115, green: 0.12, blue: 0.13))
        .preferredColorScheme(.dark)
        .task(id: bottle) { await launcher.refresh(bottle: bottle) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Image(systemName: "gamecontroller.fill").font(.system(size: 16)).foregroundStyle(.white)
                    .frame(width: 32, height: 32).background(gradient, in: .rect(cornerRadius: 7))
                    .accessibilityHidden(true)
                Text("Bebetorros Launcher").font(.title2.bold())
                Spacer()
                Text("v\(version)").pill(.secondary)
                Menu {
                    Picker("Bottle", selection: $bottle) {
                        ForEach(Set(launcher.bottleNames + [bottle]).sorted(), id: \.self) { Text($0) }
                    }
                    Button("Refresh Games") { Task { await launcher.refresh(bottle: bottle) } }
                    Button("Check for Updates...") { updates.controller.checkForUpdates(nil) }
                    Button("Show Log") { NSWorkspace.shared.open(logFile) }
                } label: {
                    Image(systemName: "gearshape").font(.title3)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Settings")
            }
            Text("Your CrossOver games, one click away").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var games: some View {
        if !hasCrossOver {
            Text("CrossOver not found. Install it in the Applications folder.").foregroundStyle(.secondary).card()
        } else if launcher.games.isEmpty {
            Text("No games in \"\(bottle)\". Choose the bottle that has Steam in the settings menu.")
                .foregroundStyle(.secondary).card()
        } else {
            VStack(spacing: 8) {
                ForEach(launcher.games) { game in
                    HStack {
                        Text(game.name).fontWeight(.medium)
                        Spacer()
                        Button("Play", systemImage: "play.fill") {
                            Task { await launcher.play(game, bottle: bottle) }
                        }
                        .accessibilityLabel("Play \(game.name)")
                    }
                    .card()
                }
            }
        }
    }

    private func link(_ icon: String, _ text: String, _ action: String, _ url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 20)
                Text(text)
                Spacer()
                Text(action).fontWeight(.medium)
                Image(systemName: "arrow.up.right")
            }
            .foregroundStyle(.secondary).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

@main struct BebetorrosLauncher: App {
    @StateObject private var updates = Updates()

    var body: some Scene {
        Window("Bebetorros Launcher", id: "main") { ContentView(updates: updates) }
            .windowStyle(.hiddenTitleBar).defaultSize(width: 760, height: 560)
            .commands {
                CommandGroup(after: .appInfo) {
                    Button("Check for Updates...") { updates.controller.checkForUpdates(nil) }
                }
            }
    }
}
