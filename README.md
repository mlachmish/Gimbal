<h1 align="center">
  <img src="docs/assets/gimbal.svg" width="100%" alt="Gimbal · Window control for macOS">
</h1>

<p align="center">
  <strong>Turn one dial to tile a window. Turn the other to move it between displays.</strong><br>
  Gimbal lives in your Mac’s menu bar and works with Stream Deck + or just a keyboard.
</p>

<p align="center">
  <a href="#controls">Controls</a> &nbsp;·&nbsp;
  <a href="#get-started">Get started</a> &nbsp;·&nbsp;
  <a href="#multiple-displays">Multiple displays</a> &nbsp;·&nbsp;
  <a href="docs/guide.md">Field guide</a> &nbsp;·&nbsp;
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

## Controls

**Every turn moves the focused window immediately.** In Quarters, turn clockwise to visit all four corners. Turn back one click to retrace your last move. If you switch windows or drag one by hand, Gimbal picks up from its position on screen.

| Gesture | Window Dial | Display Dial |
| :--- | :--- | :--- |
| Turn left | Left half or previous corner | Previous display |
| Turn right | Right half or next corner | Next display |
| Press | Switch Halves and Quarters on this display | Center the window |
| Tap the strip | Fill the usable desktop | Center the window |
| Hold the strip | Restore Auto on this display | Toggle native full screen |

**Keyboard** &nbsp; Hold <kbd>⌃ Control</kbd> <kbd>⌥ Option</kbd> <kbd>⌘ Command</kbd> and press <kbd>←</kbd> or <kbd>→</kbd> to tile, <kbd>↓</kbd> to switch layouts, or <kbd>↑</kbd> to maximize. Use the menu bar for display moves, centering and full screen.

## Get started

Build on **macOS 13 or later** with Xcode command line tools and Python 3. For the dials, use **Stream Deck 7.1 or later** and a Stream Deck +.

```sh
git clone https://github.com/mlachmish/Gimbal.git
cd Gimbal
make all
```

The build creates three files in `outputs/`. It leaves your installed apps and profiles alone.

1. **Try it on one window.** Move `Gimbal.app` to Applications and open it. In **Practice Window**, choose **Test displays**. Only the practice window moves.
2. **Enable other apps.** In **System Settings → Privacy & Security → Accessibility**, enable Gimbal. Look for **Other apps enabled** in Practice, then choose **Done**. Gimbal stays in the menu bar.
3. **Connect the dials.** Open `Gimbal.streamDeckPlugin` in Stream Deck. Drag **Window Dial** and **Display Dial** onto any two encoders as standalone actions. To try both in a separate profile, open `Gimbal.streamDeckProfile` instead of editing your own.

Already running Gimbal? [Build and test in a separate checkout](CONTRIBUTING.md#build-and-test) to keep your working copy in place.

## Multiple displays

Stack two displays and Auto gives the upper one **Quarters** and the lower one **Halves**. Press the Window Dial to change just the current display. Hold its touch strip to return to Auto.

![A bottom-right window stays in that corner on the next display. Turning the Window Dial right then fills the right half.](docs/assets/transfer.svg)

The Display Dial keeps a snapped window in its half or corner, even when the destination uses a different layout. A maximized window stays maximized. A free window keeps its size when it fits.

## Under the hood

A native Swift app handles window placement through macOS Accessibility. The Stream Deck plugin talks to it locally. Gimbal processes rapid turns in order and keeps short-lived predictions for each window while macOS catches up.

[Placement and troubleshooting](docs/guide.md) &nbsp;·&nbsp; [How it works](docs/architecture.md) &nbsp;·&nbsp; [Build and tests](CONTRIBUTING.md)

---

Gimbal 1.1 &nbsp;·&nbsp; Made by [Matan Lachmish](https://github.com/mlachmish) &nbsp;·&nbsp; [MIT License](LICENSE)
