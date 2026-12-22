# Gimbal 1.1

Gimbal is a macOS menu bar app and a Stream Deck + plugin. Turn one dial to tile the focused window and the other to move it between displays. Each turn acts immediately. You can also use the menu bar and keyboard without a Stream Deck.

| Gesture | Window Dial | Display Dial |
| --- | --- | --- |
| Turn left | Previous corner or left half | Previous display |
| Turn right | Next corner or right half | Next display |
| Press | Switch halves and quarters on this display | Center the window |
| Tap the strip | Maximize within the usable desktop | Center the window |
| Hold the strip | Restore automatic layout on this display | Toggle native full screen |

Hold **Control + Option + Command** and press **←** or **→** to tile, **↓** to switch layouts or **↑** to maximize. The menu also offers display transfers, centering and native full screen.

## Build and test

Use a source checkout separate from any running copy. The scripts replace products in `outputs/` and use `work/` for intermediate files. **Both directories are local to the checkout.** The following commands build and test without launching Gimbal, installing the plugin, editing a profile or requiring Accessibility access.

- Use macOS with Xcode tools providing Swift, the macOS SDK, Make, `codesign` and `plutil`. The app targets macOS 13 or later and builds for the host architecture.
- Python 3 builds the sample profile. Packaging uses `zip` and `unzip`.
- Use Node.js 24 for the plugin tests. The test script looks for Stream Deck’s bundled Node 24 first, then uses `node` on `PATH`. No package installation is needed.

From the repository root, run these commands in order.

```sh
make all
make test
```

**Build before testing**, including after plugin edits. `make all` builds and verifies an ad hoc signed app, stages the plugin with generated icons and creates a sample profile. `make test` checks the staged files against the plugin source before running the tests. For a build without the sample profile, use `make plugin` followed by `make test`.

| Output | Purpose |
| --- | --- |
| `outputs/Gimbal.app` | Menu bar app. Signing defaults to ad hoc unless `SIGN_IDENTITY` is set. |
| `outputs/Gimbal.streamDeckPlugin` | Both encoder actions for Stream Deck 7.1 or later. |
| `outputs/Gimbal.streamDeckProfile` | Optional **Gimbal Two Dials** example generated from the manifest with an empty device UUID. |

The Swift tests in [Tests/main.swift](Tests/main.swift) cover placement, mixed commands, stale frames, display changes and rapid turns. [Tests/dial.js](Tests/dial.js) simulates Stream Deck events and checks feedback through real named pipes in a temporary directory under `work/`. The 1.1 baseline passes 11,136 Swift assertions and a burst of 501 simulated dial turns.

## Running Gimbal

Launching an app or opening a Stream Deck package is a separate, manual step. If you already have a working installation, leave it in place for development builds and automated tests.

1. For manual use, keep a single running copy of Gimbal in a stable location outside disposable build directories. Open **Practice Window** from the menu bar and choose **Test displays** to exercise the practice window alone.
2. To control other apps, grant Gimbal access in **System Settings → Privacy & Security → Accessibility**. A rebuilt app may need renewed permission. **Other apps enabled** in Practice confirms access.
3. To use the dials, open the plugin package with Stream Deck and assign **Window Dial** and **Display Dial** to two encoders. The optional sample profile opens separately. Keep Gimbal running. **Open app** on the strip means the plugin cannot reach it.

### Optional live checks

`make live` only builds `work/GimbalCheck.app`. Opening the helper and selecting **Run live checks** sends commands to the running, authorized Gimbal. This moves two test windows, changes Spaces for full-screen checks and resets layout overrides to Auto. Use a dedicated test setup with no active Gimbal dials competing for replies. Keep the helper focused until it finishes.

To check physical hardware, turn both dials in each direction, press each dial, then tap and hold each strip segment. Confirm that the display label follows the focused window. Automated tests simulate these inputs.

## How placement works

- The display with the largest overlap owns the window. A display with another screen below it defaults to quarters. Other displays default to halves. Overrides last until reset or quit.
- Clockwise visits top left, top right, bottom right and bottom left. Counterclockwise reverses the cycle. A centered window starts at top left clockwise or bottom left counterclockwise.
- Display transfers follow horizontal screen centers, breaking ties by vertical center. A snapped window keeps its half or corner. A maximized window stays maximized. A free window keeps its size and proportional position when it fits.
- Maximize respects the menu bar and Dock. Native full screen uses a macOS Space where supported. Exit full screen before tiling or transferring. Fixed and minimum-size windows can limit placement.

## Working on the code

- [Sources/Layout.swift](Sources/Layout.swift) implements geometry and the ordered command engine. It tracks predicted frames for up to 180 ms per window to handle delayed readback.
- [Sources/MacWindows.swift](Sources/MacWindows.swift) applies changes through Accessibility. [Sources/main.swift](Sources/main.swift), [Practice.swift](Sources/Practice.swift) and [HotKeys.swift](Sources/HotKeys.swift) handle the menu, practice window and shortcuts.
- [plugin.js](StreamDeck/family.lachmish.gimbal.sdPlugin/plugin.js) connects to Stream Deck over a loopback WebSocket. It shares one pair of owner-only pipes with [Sources/Bridge.swift](Sources/Bridge.swift) under `~/Library/Caches/family.lachmish.Gimbal`. Keep the bundle, plugin and action identifiers stable for existing installations.
- [Scripts/Icons.swift](Scripts/Icons.swift) draws the app and plugin icons. [Scripts/profile.py](Scripts/profile.py) creates the portable sample. Keep personal profiles, backups, signing material and generated products out of commits.

### Local packaging

The 1.1 packaging script copies whole source directories, including untracked files. To package only reviewed inputs, start with a clean export of the committed tree. Run the following from the repository root. The archive stays under `work/`.

```sh
mkdir -p work
stage=$(mktemp -d "$PWD/work/export.XXXXXX")
git archive HEAD | tar -x -C "$stage"
(cd "$stage" && make all && make test && ./Scripts/package.sh)
```

Inspect `"$stage/outputs/Gimbal-1.1.zip"` before distribution. It includes the app, plugin, generated sample profile, source and tests. The script verifies the extracted app signature and executable. Update the package filename, app plist and plugin manifest together for future versions.

Compare extracted files when checking a rebuild. ZIP timestamps can vary, and the sample profile records the build machine’s macOS and Stream Deck versions in `package.json`. Its `AppVersion` refers to Stream Deck. The plugin version comes from [manifest.json](StreamDeck/family.lachmish.gimbal.sdPlugin/manifest.json).

### Import reference

The source baseline is the corrected `Gimbal-1.1.zip` containing app **1.1.0 (2)** and plugin **1.1.0.0**. Its SHA-256 is `258e5d7c11375145473a0a9b8c17fb68b7e3b250c8d56fd4c0a69e50b6069a93`. The corrected build retries a clipped resize after a display transfer and includes minimum-width and native full-screen checks in [Tests/Live.swift](Tests/Live.swift).

The initial import preserves the Makefile, scripts, resources, source and tests byte for byte. The README and ignore rules are repository-specific. Generated packages and local profile instructions are excluded from version control.

## License

Copyright © 2026 Matan Lachmish. Gimbal is available under the [MIT License](LICENSE).

The original 1.1 packaging script omits the license file. Include `LICENSE` with any copies you distribute.
