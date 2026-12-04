# How GoodScroll works

macOS keeps one scroll-direction setting, `com.apple.swipescrolldirection`, shared by every pointing device. GoodScroll changes that setting whenever you switch between an external mouse and the trackpad. It never touches the scroll events themselves.

## The idea

A scroll is always preceded by something else. Before the wheel turns, the mouse moves. Before a two-finger swipe, a finger lands on the trackpad. GoodScroll listens for those earlier signals and has the setting in place before the scroll begins.

| Signal | Source | Result |
| --- | --- | --- |
| Mouse moved, clicked, or wheel turned | `IOHIDManager` | Setting becomes "classic" |
| A finger lands on the trackpad | MultitouchSupport (private) | Setting becomes "natural" |
| Last external mouse disconnected | `IOHIDManager` | Setting becomes "natural" |
| Pause, quit | Menu, termination signals | Setting becomes "natural" |

Natural is the resting state on purpose: whatever happens to GoodScroll, the built-in trackpad should behave the way macOS ships.

## Detecting the mouse

`IOHIDManager` is matched against the Generic Desktop usages *Mouse* and *Pointer*, so it sees mice over USB, Bluetooth and wireless receivers alike. A device counts as an external mouse when it is not built in and its product name does not contain "trackpad".

Any non-zero report from such a device counts as activity: X or Y movement, the wheel, horizontal pan, or a button. Reports are only compared against that rule and then discarded.

Reading HID reports requires the **Input Monitoring** permission. Until it is granted, GoodScroll checks every two seconds and attaches to the mouse as soon as it can.

## Detecting the trackpad

There is no public API that reports a finger resting on the trackpad before a gesture starts, so GoodScroll uses the private `MultitouchSupport.framework`: `MTDeviceCreateList`, `MTRegisterContactFrameCallback` and `MTDeviceStart`. The callback delivers contact frames; GoodScroll only looks at the finger count and reacts to the edge from zero fingers to one or more.

One finger is enough. Waiting for two would be more precise, but the switch needs every millisecond it can get before the gesture starts, and an accidental brush is corrected by the next mouse movement.

The device list is rebuilt after wake from sleep and when the set of connected HID devices changes, so a trackpad that reconnects is picked up again.

## Changing the setting

Writing the preference alone is not enough; running apps would not notice until the next login. A switch is three steps, in this order:

1. `CGSSetSwipeScrollDirection(_CGSDefaultConnection(), natural)`, a private SkyLight call that changes the direction live in the window server.
2. `CFPreferencesSetAppValue("com.apple.swipescrolldirection", …)` in the global domain, followed by a synchronize, so the choice persists and System Settings shows it.
3. The distributed notification `SwipeScrollDirectionDidChangeNotification`, which is what System Settings itself posts, so anything observing the setting updates.

The steps run only when the direction actually changes. In testing a switch took between 3 and 41 ms.

GoodScroll also listens for that notification. If you change the setting yourself in System Settings, it adopts your choice instead of fighting it, until the next mouse or trackpad signal.

## When something is missing

All private symbols are resolved with `dlopen` and `dlsym` at launch. If a macOS update removes one, GoodScroll shows a warning in its menu and does nothing, rather than crash or half-work.

`GoodScroll --diagnose` prints what the app can see on the current Mac without changing anything:

```
direction: natural
switching: available
touch-detection: available
hid-open: ok
hid-access: granted
mice: 1
trackpads: 1
```

## Code layout

| Path | Contents |
| --- | --- |
| `Sources/GoodScrollCore` | Pure logic with no system dependencies: which signal wins, when to switch, the resting state, which HID devices and reports count. Covered by unit tests. |
| `Sources/GoodScroll` | Thin adapters around `IOHIDManager`, MultitouchSupport and SkyLight, plus the menu bar UI and the login item. |
| `Tests/GoodScrollCoreTests` | Tests for the core. |
| `scripts/` | Bundle assembly, release and icon generation. |

The adapters cannot be unit-tested in a meaningful way, since their whole job is to talk to hardware and private APIs. They are kept as small as possible and checked by hand.

## What GoodScroll deliberately does not do

- **Rewrite scroll events.** No `CGEventTap`, ever. That is the mechanism this project exists to avoid.
- **Support Magic Mouse.** Its surface is both a mouse and a touch device, so the two signals contradict each other.
- **Run in the sandbox or ship on the Mac App Store.** The private APIs rule both out.
