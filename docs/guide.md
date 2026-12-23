[Gimbal](../README.md) / Field guide

# Finding the right spot

## Move a window between displays

Hold **Control + Option + Shift + Command** and press **←** for the previous display or **→** for the next. Both directions wrap around in the same order as the Display Dial. The same window moves with you. Release Shift to tile it on the destination.

Open **Gimbal → Practice Window** to try the shortcuts or click **Prev display** and **Next display**. The menu lists each display in order and marks the current one.

## Read the menu bar

The miniature layout follows the focused window, including changes made by dragging it. On a desk with multiple screens, the longer mark underneath shows the active display. Hover for the layout, position and display name.

- **One bright tile** shows where a snapped window sits.
- **All bright tiles** mean maximized. A solid pane means native full screen.
- **Evenly shaded tiles** mean a free window. If Gimbal loses access to the focused window, it also hides the display marker and shows the reason in the tooltip. It keeps the last display’s layout, falling back to the primary display at startup or after disconnection.

## Try three columns

Open **Gimbal → Practice Window** and move it to the display you want to try. In the Gimbal menu, choose that display and select **Ultrawide (25% / 50% / 25%)**. Click **Maximize** to start with the full usable desktop.

| Click in Practice | Where the window lands | Width on a 5120-point desktop |
| --- | --- | ---: |
| Turn left | Left column | 1280 points |
| Turn right | Center column | 2560 points |
| Turn right | Right column | 1280 points |
| Turn right | Back to the left column | 1280 points |

Each column uses the full height available around the menu bar and Dock. From a free or maximized window, the first click goes to the side you turn toward. Further clicks cycle through the columns in either direction. The Window Dial and **⌃⌥⌘ ← / →** follow the same sequence.

Press the Window Dial, use **⌃⌥⌘ ↓** or click **Switch** to change the layout. The window stays put until you turn.

- **21:9 or wider.** The cycle is **Ultrawide → Quarters → Halves → Ultrawide**.
- **Narrower displays.** The switch alternates **Halves** and **Quarters**. If you picked Ultrawide from the menu, the first switch takes you to Quarters.

## Try a full rotation

In **Gimbal → Practice Window**, click **Switch** until you see **Quarters**. Click **Maximize**, then **Turn right** four times.

| Turn | Clockwise from maximized | Counterclockwise from maximized |
| :---: | :--- | :--- |
| 1 | Top left | Bottom left |
| 2 | Top right | Bottom right |
| 3 | Bottom right | Top right |
| 4 | Bottom left | Top left |

Turn back a click from any corner to go the other way. Switch to **Halves** and the direction now picks the side directly. Repeated right turns keep the window on the right.

For a freely placed window, Gimbal checks where its center falls. A window already near a corner advances to the next one. A window centered on either axis starts the sequence in the table.

## Set up a desk

- **Automatic layouts.** Auto checks each display’s full width and height first. At 21:9 or wider it chooses Ultrawide, even on a stacked desk. For other screens it chooses Quarters if another display begins below that screen and Halves otherwise.
- **One display at a time.** Open a display’s submenu to choose Halves, Quarters or Ultrawide. The menu shows which layout Auto would use.
- **Back to Auto.** Choose **Auto** in that submenu or hold the strip above the Window Dial. Choose **Reset all displays to Auto** in the menu for a fresh start. Quitting also clears overrides.
- **Across screens.** The screen containing the most window area wins. The Display Dial visits displays from left to right by center point, using top to bottom to break ties. It wraps at either end. The strip shows the current display number and a shortened name.

A snapped window keeps its half, corner or column when you move it. For example, a center column stays centered at half width on a display set to Halves. Turn the Window Dial right there and the window fills the right half.

A free window retains its relative position in the available space on the next screen. If one dimension is too large, Gimbal shrinks that dimension to fit. A window’s own minimum size can limit the result.

## Choose how much space to use

| Goal | Gesture | Result |
| --- | --- | --- |
| Fit the desktop | Tap the Window Dial strip | Fills the usable area, respecting the Dock and menu bar |
| Fill the center column | In Ultrawide, turn the Window Dial right from the left column | Uses the middle 50% at full height |
| Put a window in the middle | Press the Display Dial or tap its strip | Centers at the current size when it fits |
| Work in a separate Space | Hold the Display Dial strip | Enters native full screen in supported apps. Hold again to leave |

Exit native full screen before tiling or changing displays. A maximized window can move directly.

## Troubleshooting

| What you see | What to try |
| --- | --- |
| **Open app** | Start Gimbal and leave it running in the menu bar. The plugin discards turns made while disconnected. |
| **Allow access** or **Practice window only** | Check **System Settings → Privacy & Security → Accessibility**. After a rebuild, an old entry can still appear enabled. Re-add the copy of Gimbal you intend to run and check for **Other apps enabled**. |
| **No window** or **Focus changed** | Focus a regular document window and turn again. Menus and dialogs may have no movable window. |
| **Fixed window** or **Size limited** | Try a resizable window. Some apps enforce a minimum width larger than a side column. |
| **One display** | Only one desktop is available. Check the arrangement in macOS Displays if you expected more. |
| **Unavailable** on a long touch | Check whether the app supports native full screen on this window. |
| **Hotkeys in use** | Check for another utility using the same key combination. You can still use the two Gimbal actions directly. |
| A turn selects an item and waits for a press | Assign **Window Dial** or **Display Dial** directly to the encoder. A selection wheel adds a confirmation step. |

## Updating a working installation

Upgrading from 1.2.0 or 1.2.1 to 1.2.2 only requires replacing the app. The Stream Deck plugin remains at 1.2.0.0.

Build in a separate folder. Keep a copy of the current app and plugin package until the replacement works. Quit Gimbal before replacing the app, then open the new copy. Click the menu bar icon and check the first line for **Gimbal 1.2.2 (build 6)**. **Ready** means Gimbal has Accessibility access. If you see **Practice only**, check Accessibility before trying to move another app’s window.

When the plugin changes, open the matching plugin package in Stream Deck. Existing Gimbal actions use stable identifiers, so updating the plugin does not require importing the sample profile again.

[Back to controls](../README.md#controls) · [Verification steps](../CONTRIBUTING.md#manual-checks)
