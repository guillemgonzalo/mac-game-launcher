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

// ObservableObject, not @Observable/@State: those macros need full Xcode to build
@MainActor final class Launcher: ObservableObject {
    @Published var games: [Game] = []
    @Published var bottleNames: [String] = []
    @Published var status = ""
    private var current: Process?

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
        // Full name, not id: play.sh matches substrings and an id can be part of another
        let p = playScript([game.name], bottle: bottle)
        p.standardOutput = out; p.standardError = out
        do { try p.run() } catch { status = error.localizedDescription; return }
        current = p
        status = "Launching \(game.name)..."
        while p.isRunning {
            try? await Task.sleep(for: .seconds(1))
            guard current === p else { return } // another game was launched meanwhile
            if let line = scriptLine() { status = line }
        }
        status = p.terminationStatus == 0 ? "" : (scriptLine() ?? "Exited with code \(p.terminationStatus)")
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
    @Published var install: (() -> Void)?
    private(set) lazy var controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)

    override init() {
        super.init()
        controller.updater.checkForUpdatesInBackground()
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock: @escaping () -> Void) -> Bool {
        install = immediateInstallationBlock
        return true
    }
}

struct ContentView: View {
    @ObservedObject var updates: Updates
    @StateObject private var launcher = Launcher()
    @AppStorage("bottle") private var bottle = "Steam"
    private var hasCrossOver: Bool { FileManager.default.fileExists(atPath: "/Applications/CrossOver.app") }

    var body: some View {
        VStack(spacing: 0) {
            if !hasCrossOver {
                ContentUnavailableView("CrossOver not found", systemImage: "exclamationmark.triangle",
                    description: Text("Install CrossOver in the Applications folder, then refresh."))
            } else if launcher.games.isEmpty {
                ContentUnavailableView("No games in \"\(bottle)\"", systemImage: "gamecontroller",
                    description: Text("Choose the bottle that has Steam and your games."))
            } else {
                List(launcher.games) { game in
                    HStack {
                        Text(game.name)
                        Spacer()
                        Button("Play") {
                            Task { await launcher.play(game, bottle: bottle) }
                        }
                        .accessibilityLabel("Play \(game.name)")
                    }
                    .padding(.vertical, 4)
                }
            }
            if !launcher.status.isEmpty {
                Divider()
                HStack {
                    Text(launcher.status).lineLimit(2).textSelection(.enabled)
                    Spacer()
                    Button("Show Log") { NSWorkspace.shared.open(logFile) }
                }
                .font(.callout).padding(10)
            }
            Divider()
            HStack {
                Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                    .foregroundStyle(.secondary)
                Spacer()
                if let install = updates.install {
                    Button("Update & Relaunch", action: install).buttonStyle(.borderedProminent)
                }
            }
            .font(.callout).padding(.horizontal, 10).padding(.vertical, 6)
        }
        .frame(minWidth: 460, minHeight: 300)
        .toolbar {
            Picker("Bottle", selection: $bottle) {
                ForEach(Set(launcher.bottleNames + [bottle]).sorted(), id: \.self) { Text($0) }
            }
            Button("Refresh", systemImage: "arrow.clockwise") { Task { await launcher.refresh(bottle: bottle) } }
        }
        .task(id: bottle) { await launcher.refresh(bottle: bottle) }
    }
}

@main struct BebetorrosLauncher: App {
    @StateObject private var updates = Updates()

    var body: some Scene {
        Window("Bebetorros Launcher", id: "main") { ContentView(updates: updates) }.defaultSize(width: 560, height: 380)
            .commands {
                CommandGroup(after: .appInfo) {
                    Button("Check for Updates...") { updates.controller.checkForUpdates(nil) }
                }
            }
    }
}
