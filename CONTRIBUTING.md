[Gimbal](README.md) / Contributing

# Working on Gimbal

Start with a separate checkout if you use Gimbal every day. The build replaces products in `outputs/` and stages intermediate files in `work/`. Both directories are local to the checkout and ignored by Git.

## Build and test

Use a Mac with Xcode command line tools, the macOS SDK, Python 3, `zip` and `unzip`. The app targets macOS 13 or later on the host architecture. Tests look for Stream Deck’s bundled Node.js 24 first. If it is absent, make Node.js 24 available as `node` on your path. There are no npm packages to install.

```sh
make all
make test
```

Build first, including after plugin edits. `make test` compares the staged plugin against the source before exercising it. The automated tests use simulated windows and temporary pipes. These two commands do not launch the menu bar app, require Accessibility permission or touch a profile.

The tests cover all six shortcut bindings, menu bar highlights and idle states, the 21:9 threshold, odd usable widths, column wraparound, display transfers and independent layout choices. The simulated dials check the strip highlights. [Icon tests](Tests/Icons.swift) decode all ten app icon sizes and scales with macOS `iconutil` and compare them to the source artwork.

| Command | What it produces |
| --- | --- |
| `make app` | `outputs/Gimbal.app`, signed ad hoc unless `SIGN_IDENTITY` is set |
| `make plugin` | The app and `outputs/Gimbal.streamDeckPlugin` with generated icons |
| `make profile` | `outputs/Gimbal.streamDeckProfile`, a portable **Gimbal Two Dials** example |
| `make all` | All three products |
| `make live` | `work/GimbalCheck.app`, an optional manual test helper |

## Pick a starting point

| Change | Implementation | Check |
| --- | --- | --- |
| Placement, display order or rapid turns | [Layout.swift](Sources/Layout.swift) | [Swift assertions](Tests/main.swift) |
| Window access or resizing | [MacWindows.swift](Sources/MacWindows.swift) | [Live window checks](Tests/Live.swift) |
| Gestures and touch strip | [Plugin](StreamDeck/family.lachmish.gimbal.sdPlugin/plugin.js) and [manifest](StreamDeck/family.lachmish.gimbal.sdPlugin/manifest.json) | [Simulated dials](Tests/dial.js) |
| Command protocol | [Bridge.swift](Sources/Bridge.swift) | [Simulated dials](Tests/dial.js) |
| Menu, shortcuts or practice window | [main.swift](Sources/main.swift), [HotKeys.swift](Sources/HotKeys.swift), [Practice.swift](Sources/Practice.swift) | Practice Window |
| Artwork or sample profile | [Icons.swift](Scripts/Icons.swift) and [profile.py](Scripts/profile.py) | Inspect the generated packages |

The [architecture notes](docs/architecture.md) explain how the two processes handle a burst of turns. Keep bundle, plugin and action identifiers stable so existing profiles continue to resolve their actions.

## Manual checks

**Practice.** Open **Gimbal → Practice Window → Test displays**. This runs 13 checks per display plus nine more on each ultrawide. With multiple displays, it also tests maximized transfers in both directions around the entire desk. It preserves existing layout overrides.

**Keyboard and icon.** With `work/GimbalCheck.app` built using `make live`, focus test window A. Try **⌃⌥⇧⌘ →** and **⌃⌥⇧⌘ ←**. Check the display number in the title, confirm B stays put and compare the menu bar with the window. Drag the window off a tile, then switch focus. **Test display transfers** checks both directions using the command pipe and real window frames. You can leave Stream Deck running for this test.

**Live windows.** Run `make live` to build the helper. Before launching it, quit Stream Deck or select a profile with no active Gimbal actions so the plugin and helper do not compete for replies. Use a single running copy of Gimbal with Accessibility enabled.

Open `work/GimbalCheck.app`, choose **Run live checks** and keep it focused. It moves two disposable windows, enters and exits a full-screen Space, and resets tested displays to Auto. It checks column order on ultrawides and verifies that a maximized window fills the usable frame after a round trip between displays. It stops if you switch apps. Quit the helper and restart Stream Deck or return to your own profile afterward.

**Physical controls.** Turn each dial in both directions, press each dial, then tap and hold its strip segment. Confirm the first turn moves the focused window, reversing direction retraces a corner, and the display number follows the window. Check the [gesture table](README.md#controls) against the strip.

## Submitting changes

Explain what a user does, what previously happened and what happens now. Include the affected macOS and Stream Deck versions when relevant. For a geometry bug, add a small synthetic layout that reproduces it. State which tests you ran and whether you used physical hardware.

Keep personal profiles, device identifiers, screenshots of private windows, build products, logs and signing material out of commits. The generated sample profile is enough to reproduce most dial changes.

## Packaging

Package from a clean export of the intended commit. The packaging script copies directories in full, including any untracked files they contain. Start at the repository root.

```sh
mkdir -p work
stage=$(mktemp -d "$PWD/work/export.XXXXXX")
git archive HEAD | tar -x -C "$stage"
(cd "$stage" && make all && make test && ./Scripts/package.sh)
```

Inspect `"$stage/outputs/Gimbal-1.2.2.zip"` before distributing it. The archive includes the app, plugin, sample profile, source, tests, docs and MIT license. The script verifies the extracted app’s signature and compares its executable with the build.

Increment the build number in the [app plist](Resources/Info.plist) for each distributed build, even when the version stays the same. The menu and Practice window both read the running bundle’s [version label](Sources/AppVersion.swift). Check that both show **1.2.2 (build 6)** for this build. The [packaging script](Scripts/package.sh) uses the app version for the filename. The unchanged [plugin](StreamDeck/family.lachmish.gimbal.sdPlugin/manifest.json) stays at **1.2.0.0**.

ZIP timestamps vary. The generated profile uses an empty device UUID, but `package.json` records the build machine’s macOS and Stream Deck versions. Its `AppVersion` refers to Stream Deck.

<details>
<summary>Gimbal 1.1 import reference</summary>

The initial import used the corrected `Gimbal-1.1.zip` with app **1.1.0 (2)** and plugin **1.1.0.0**. Its SHA-256 was `258e5d7c11375145473a0a9b8c17fb68b7e3b250c8d56fd4c0a69e50b6069a93`. This identifies the original import only. The initial source and scripts matched that archive byte for byte. The corrected build retries clipped transfers and tests minimum width and native full screen.

The baseline passed 11,136 Swift assertions and a burst of 501 simulated clockwise turns. The test counts may change as coverage grows.

</details>
