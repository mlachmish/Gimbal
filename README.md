<h1 align="center">
  <img src="docs/assets/gimbal.svg" width="100%" alt="Gimbal · Window control for macOS">
</h1>

<p align="center">
  <strong>Turn one dial to tile a window. Turn the other to move it between displays.</strong><br>
  Gimbal lives in your Mac’s menu bar and works with Stream Deck + or just a keyboard.
</p>

<p align="center">
  <a href="#controls">Controls</a> &nbsp;·&nbsp;
  <a href="#menu-bar">Menu bar</a> &nbsp;·&nbsp;
  <a href="#ultrawide">Ultrawide</a> &nbsp;·&nbsp;
  <a href="#get-started">Get started</a> &nbsp;·&nbsp;
  <a href="#multiple-displays">Multiple displays</a> &nbsp;·&nbsp;
  <a href="docs/guide.md">Field guide</a> &nbsp;·&nbsp;
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

## Controls

**Every turn moves the focused window immediately.** In Quarters, turn clockwise to visit all four corners. Turn back one click to retrace your last move. If you switch windows or drag one by hand, Gimbal picks up from its position on screen.

| Gesture | Window Dial | Display Dial |
| :--- | :--- | :--- |
| Turn left | Previous column, previous corner or left half | Previous display |
| Turn right | Next column, next corner or right half | Next display |
| Press | Cycle layouts on this display | Center the window |
| Tap the strip | Fill the usable desktop | Center the window |
| Hold the strip | Restore Auto on this display | Toggle native full screen |

**Keyboard** &nbsp; Hold <kbd>⌃ Control</kbd> <kbd>⌥ Option</kbd> <kbd>⌘ Command</kbd> and press <kbd>←</kbd> or <kbd>→</kbd> to tile, <kbd>↓</kbd> to switch layouts, or <kbd>↑</kbd> to maximize.

**New in 1.2.1** &nbsp; Add <kbd>⇧ Shift</kbd> to the left or right shortcut to move the focused window to the previous or next display. Try **⌃⌥⇧⌘ →** in Practice Window, then **⌃⌥⇧⌘ ←** to bring it back.

## Menu bar

The icon shows the focused window’s layout. The bright tile marks its position, and the longer mark underneath identifies the display. Hover for details or click to see the shortcuts.

**Which version is running?** Click the Gimbal icon. The top line shows the app version and build number next to **Ready** or **Practice only**. You’ll also find them beside **Gimbal** in the Practice window.

<img src="docs/assets/menu-bar.png" width="440" alt="Menu bar examples showing left half, top right quarter, ultrawide center, bottom left quarter, maximized and free">

A maximized window lights every tile. A free window leaves the tiles evenly shaded. When Gimbal can’t read a focused window, it keeps the layout visible and clears the highlights. [How to read the icon](docs/guide.md#read-the-menu-bar)

## Ultrawide

Give your main window the middle half of the desktop and keep a full-height column on each side. Auto selects **Ultrawide** on displays with an aspect ratio of 21:9 or wider. On any display, open the Gimbal menu, choose the display’s name and select **Ultrawide (25% / 50% / 25%)**.

![Three full-height columns. Left 25%, center 50%, right 25%.](docs/assets/ultrawide.svg)

To put a maximized window in the center, turn the **Window Dial** one click left, then one click right. The touch strip highlights the active column. [Try the same moves in Practice](docs/guide.md#try-three-columns) with the keyboard or on-screen buttons.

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

Already running Gimbal? [Build and test in a separate checkout](CONTRIBUTING.md#build-and-test). You can [update the app and plugin](docs/guide.md#updating-a-working-installation) and keep your existing dial assignments.

## Multiple displays

Auto chooses a layout for each display independently. On screens narrower than 21:9, it uses **Quarters** when another display sits below and **Halves** otherwise. Press the Window Dial to change the current display’s layout. Hold its touch strip to return to Auto.

The Display Dial preserves a window’s half, corner or column. Your next turn of the Window Dial uses the destination’s layout. Here the second display is set to **Halves**.

![A bottom-right window stays in that corner on the next display. Turning the Window Dial right then fills the right half.](docs/assets/transfer.svg)

A maximized window stays maximized. Version 1.2 fixes a case where the window stopped short of the bottom when returning to a larger display. A free window keeps its size when it fits.

## Under the hood

A native Swift app handles window placement through macOS Accessibility. The Stream Deck plugin talks to it locally. Gimbal processes rapid turns in order and keeps short-lived predictions for each window while macOS catches up.

[Placement and troubleshooting](docs/guide.md) &nbsp;·&nbsp; [How it works](docs/architecture.md) &nbsp;·&nbsp; [Build and tests](CONTRIBUTING.md)

---

Gimbal 1.2.2 &nbsp;·&nbsp; Made by [Matan Lachmish](https://github.com/mlachmish) &nbsp;·&nbsp; [MIT License](LICENSE)
