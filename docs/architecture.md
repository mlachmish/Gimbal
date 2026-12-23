[Gimbal](../README.md) / Architecture

# From one click to one corner

Suppose a window sits in the top left. You turn clockwise twice before the app has reported the first move. Gimbal needs to finish in the bottom right, even if the second position read still says top left.

## The path of a turn

1. **Input.** The [plugin](../StreamDeck/family.lachmish.gimbal.sdPlugin/plugin.js) receives a signed tick count from Stream Deck. It maps the action identifier to `turn` or `display` and keeps the context for feedback. [Global shortcuts](../Sources/HotKeys.swift) enter the same Swift controller directly.
2. **Ordering.** The [bridge](../Sources/Bridge.swift) reads newline-delimited commands on the main queue. It retains incomplete lines and groups complete commands from the same read. A full-screen request splits the batch because macOS needs to transition between Spaces.
3. **Placement.** The [controller](../Sources/MacWindows.swift) reads the focused window. The [layout engine](../Sources/Layout.swift) applies the commands in order to a proposed frame. A batch can finish with a single window write, or none if the frame is unchanged.
4. **Feedback.** Swift returns the layout, position and display metadata. The plugin draws the grid for the Window Dial and the monitor indicator for the Display Dial. Each visible action gets its own feedback. An idle status request refreshes the strip once per second.

## When the Mac reports an old frame

Two clicks in one batch advance two corners. For clicks in different batches, the engine remembers the intended frame and up to five older frames **per window** for 180 ms. A read matching an older frame can continue from the intended position. A new drag, a changed display area or a rejected write invalidates the prediction. Other windows keep their own histories.

The engine keeps overrides by display ID. Auto checks the full screen’s aspect ratio before considering the arrangement of other displays. A ratio of 21:9 or wider selects Ultrawide. Moving a window preserves its tile across all three layouts. The next turn uses the destination’s mode.

## Keyboard and menu bar

[HotKeys.swift](../Sources/HotKeys.swift) defines the six bindings used for global shortcuts, menu equivalents and Practice. Adding Shift to either horizontal shortcut sends the same display command as the Display Dial.

[MenuIndicator.swift](../Sources/MenuIndicator.swift) renders a template image from the layout and display order. Commands update it immediately. [FocusMonitor.swift](../Sources/FocusMonitor.swift) observes the front app for focus, move and resize events and refreshes after 90 ms of quiet. It also listens for app, Space and display changes. When the front app lacks notification support, a 1.5-second timer refreshes the status. These checks work without a connected dial.

If the focused frame is unavailable, Gimbal resolves the last display’s layout again, clears the position and display highlights, and exposes the status message through the tooltip and Accessibility value.

## Three columns

`Mode.frames(in:)` supplies the same geometry to the placement engine and the Practice preview. For a usable width of `w`, the column boundaries are `floor(w / 4)` and `floor(3 * w / 4)` points from the usable left edge. Adjacent columns share a boundary, so odd widths leave no gaps. Moving the Dock changes the usable frame without changing the aspect ratio used by Auto.

Ultrawide turns advance through **Left → Center → Right**. A free or maximized window starts the calculation at the center index, so a single tick lands on the corresponding side. The plugin uses the existing `mode` and `position` fields to highlight the column on the strip. Existing profiles keep the same action identifiers.

## Coordinates and constraints

[Display geometry](../Sources/Layout.swift) uses points with the origin at the top left of the primary display. AppKit coordinates are flipped using that display’s height. A screen above or to the left can have negative coordinates. In Halves and Quarters, any extra point goes to the right or bottom tile.

[Window writes](../Sources/MacWindows.swift) check focus, shrink before moving when needed, then enlarge on the destination. When macOS clips an enlargement at the previous display’s edge, Gimbal retries immediately. If the window is still too small, it waits 20 ms and retries once more only if the frame is stable. Each retry checks focus. A window’s own size limits still apply.

## Local communication

The plugin connects to Stream Deck’s loopback WebSocket. It uses two named pipes in `~/Library/Caches/family.lachmish.Gimbal/` to reach the app. The directory and pipes are restricted to the current user. Gimbal uses Accessibility for other apps’ focused windows. Practice can move its own window without that permission.

| Direction | Data |
| --- | --- |
| Plugin → app | `turn N`, `display N`, `switch`, `auto`, `max`, `center`, `fullscreen`, `status` |
| App → plugin | A JSON line with `mode`, `position` and optional `screenNumber`, `screenCount`, `screenName` |

For either movement command, `N` is a nonzero integer from −65,535 to 65,535. Commands carry no window titles or document contents. The reply pipe has a single consumer, so the [live test helper](../Tests/Live.swift) needs a profile without active Gimbal actions.

[Read the geometry tests](../Tests/main.swift) · [Trace a simulated turn](../Tests/dial.js)
