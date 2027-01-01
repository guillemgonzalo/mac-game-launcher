# mac-game-launcher

Launch the Windows games installed in CrossOver bottles: Steam games from the `Steam` bottle, plus Battle.net games from their own bottle.

Requires: Apple Silicon Mac, CrossOver with a bottle named `Steam` (override with `BOTTLE=...`).

```bash
./play.sh                      # list installed games
./play.sh buckshot [args...]   # launch by name or appid
FORCE_WINE=1 ./play.sh buckshot  # skip native runtime, use CrossOver
```

DirectX games run through CrossOver with D3DMetal (Apple GPTK). Optional: update
CrossOver's D3DMetal to a newer GPTK (Apple Developer download, "Evaluation
environment for Windows games") with the steps in its Read Me; it keeps the
originals as `apple_gptk/*.old`. Redo after each CrossOver update.

Motor Town: Behind The Wheel does not render correctly when the bottle's graphics setting is DXMT, so
`play.sh` always starts it with D3DMetal (`--env CX_GRAPHICS_BACKEND=d3dmetal`) and leaves the
bottle's setting alone. Games inherit it from Steam: if Steam is open in the bottle, it is restarted
first. If you launch the game from CrossOver or Steam instead, set the bottle's graphics to D3DMetal.

Battle.net games are listed too when their own bottle exists (`Diablo IV`):
`./play.sh diablo4` opens Battle.net in that bottle and starts the game
(`--exec="launch Fen"`).

## Bebetorros Launcher (`app/`)

A window whose Play button shows your games, each with its own Play button. It hides while
a game is open and comes back when you close it. For Apple Silicon and macOS 14+.
CrossOver and the games must be installed separately.

1. Download the `.dmg` from [Releases](https://github.com/guillemgonzalo/mac-game-launcher/releases)
   and drag the app to Applications.
2. Open it. The app is not notarized by Apple, so macOS blocks it the first time: go to
   System Settings > Privacy & Security and choose Open Anyway.

From 0.2.0 on, the app updates itself with [Sparkle](https://sparkle-project.org): it checks
on launch and every hour, downloads the new version and shows an Update & Relaunch button.
If you don't click it, the update installs when you quit. 0.1.0 does not update itself; replace it
by hand.

`VERSION=1.2.3 app/build.sh` builds the app and the `.dmg` into `build/` (needs the Xcode
command line tools). The app runs the `play.sh` inside its bundle and keeps its runtimes in
`~/Library/Application Support/Bebetorros Launcher`.

To release, push a tag: `git tag v1.2.3 && git push origin v1.2.3`. `.github/workflows/release.yml`
builds the `.dmg`, signs the update and publishes both. The signing key is the `SPARKLE_PRIVATE_KEY`
secret and the `bebetorros-launcher` item in the maintainer's keychain. Without it, installed apps
reject every new update.

## Native Godot runtimes (`runtimes/`, not in git)

Godot games embed their data pack in the `.exe`, so they can run on the native
macOS build of the same engine, with no Wine involved. Buckshot Roulette was
built with Godot 4.1.1 + GodotSteam; `play.sh` downloads the matching
[GodotSteam 4.4](https://codeberg.org/godotsteam/godotsteam/releases/tag/v4.4)
macOS build into `runtimes/` on first launch.

Machine Party (Godot 4.5.2) runs its `.pck` on the official Godot 4.5.2 macOS build,
with the game's GDExtensions for macOS (GodotSteam 4.14, steam-multiplayer-peer 0.2.4)
in `Contents/Frameworks`. Its `audio_gate` extension (voice chat noise gate) has
no macOS build, so `play.sh` points the game at `machine-party/bus_layout.tres`, its
bus layout without the Gate effect, through an `override.cfg` next to a symlinked pack.

Native saves and settings: `~/Library/Application Support/Godot/app_userdata/<game>`.
