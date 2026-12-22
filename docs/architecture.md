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

The engine keeps display choices separately. One display can stay in Quarters while another stays in Halves. Moving a window between them preserves its current tile. The next turn uses the destination’s mode.

## Coordinates and constraints

[Display geometry](../Sources/Layout.swift) uses points with the origin at the top left of the primary display. AppKit coordinates are flipped using that display’s height. A screen above or to the left can have negative coordinates. Splitting the usable frame at whole-point boundaries gives any leftover point to the right or bottom tile.

[Window writes](../Sources/MacWindows.swift) check focus, shrink before moving when needed, then enlarge on the destination. If the first enlargement was clipped by the old display, Gimbal can retry after checking focus again. A window’s own size limits still apply.

## Local communication

The plugin connects to Stream Deck’s loopback WebSocket. It uses two named pipes in `~/Library/Caches/family.lachmish.Gimbal/` to reach the app. The directory and pipes are restricted to the current user. Gimbal uses Accessibility for other apps’ focused windows. Practice can move its own window without that permission.

| Direction | Data |
| --- | --- |
| Plugin → app | `turn N`, `display N`, `switch`, `auto`, `max`, `center`, `fullscreen`, `status` |
| App → plugin | A JSON line with `mode`, `position` and optional `screenNumber`, `screenCount`, `screenName` |

For either movement command, `N` is a nonzero integer from −65,535 to 65,535. Commands carry no window titles or document contents. The reply pipe has a single consumer, so the [live test helper](../Tests/Live.swift) needs a profile without active Gimbal actions.

[Read the geometry tests](../Tests/main.swift) · [Trace a simulated turn](../Tests/dial.js)
