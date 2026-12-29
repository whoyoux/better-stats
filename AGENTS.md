# Agent notes for Better Stats

Better Stats is a very light macOS menu bar app that shows live CPU, GPU, RAM,
SSD, network, temperature, power and battery readings. Click a reading to open
a small panel with details. It is free, public on GitHub, and written in native
Swift with no third-party dependencies.

**Start here:** open [docs/PLAN.md](docs/PLAN.md) and take the first unchecked
task. Hardware readings are described in
[docs/DATA-SOURCES.md](docs/DATA-SOURCES.md); read it before writing a sampler.

## Owner's decisions (28 Dec 2026)

Do not reopen these without asking the owner.

| Topic | Decision |
| --- | --- |
| Menu bar | One separate item per module. Order is changed with ⌘-drag. Each can be hidden. |
| Item style | Default: small label over the value, both aligned to the left. Alternative in Settings: SF Symbol + value on one line. The GPU has its own icon, a graphics card (`GraphicsCard.swift`), because SF Symbols has none. |
| Modules | CPU, GPU, RAM, SSD, Network, Temperature, Power, Battery. The first launch shows only CPU, GPU, RAM and SSD. All can be turned on and off. |
| Panel | Big number, chart, 3-4 details, top 5 processes where they make sense. |
| Extras | Colour above a threshold, eco mode on battery, threshold notifications (off by default), quitting a process from the panel (always confirmed). |
| Launch at login | On by default, can be turned off in Settings. |
| Platform | Apple Silicon only, macOS 15 or later. |
| Icon | An orange chart line on graphite, one family with Better Tabs, Better Files, Awake and Snapped (29 Dec 2026). |
| Language | The app is in English only. |
| Temperature | Always shown with its unit, °C or °F. The unit can be changed in Settings. |
| Updates | No updater. Users download releases from GitHub. |
| Releases | Built, signed and notarized by GitHub Actions in this public repo. |
| Signing | A **new** Developer ID certificate and a **new** App Store Connect API key, used only by this repo. |

Defaults chosen by the planning agent. The owner may change them: app name
`Better Stats`, executable `BetterStats`, bundle id `dev.whxx.betterstats`,
MIT licence (as in `whoyoux/awake`), 3 s refresh.

## Being light is the main feature

Every change is judged against these budgets, checked with `scripts/measure.sh`
(task 1.5) on a release build. They were lowered after stage 3, which measured
0.03% and 13 MB for 4 modules, 0.10% and 16 MB for all 8:

| Situation | CPU, average of one core | Memory (`footprint`) |
| --- | --- | --- |
| 4 core modules visible, panel closed | at most 0.15% | at most 18 MB |
| All 8 modules visible, panel closed | at most 0.25% | at most 22 MB |
| After opening and closing panels | same as above | at most 35 MB |
| After opening and closing Settings | same as above | at most 45 MB |

For comparison, Stats 3.1.5 on the owner's M1 averaged 2.6% of a core over six
days with a 194 MB footprint.

Measured with prototypes on that Mac, and the reason for the rules below:

- **Redrawing is the cost, not reading.** 4 items at 2 s used 0.99% of a core
  when every value changed on every tick, 0.35% when about a third changed, and
  0.016% when nothing changed. (Drawn the slow way, before `ItemView`.)
- **Draw items with Core Animation layers.** Changing a text layer costs about
  0.5 ms. Setting an `NSStatusItem` image or title costs 5 to 7 ms, and SwiftUI's
  `MenuBarExtra` about twice that. `ItemView` does this; do not go back.
- An idle AppKit app is about 10 MB. The first SwiftUI panel adds about 10 MB
  that is never returned. Swift Charts adds about 2 MB more than a `Canvas`.

Rules that follow:

1. The menu bar is AppKit (`NSStatusItem`). SwiftUI is only for panels and
   Settings, created on open and released on close.
2. Never redraw an item whose displayed text, colour and style are unchanged.
3. One shared timer with leeway. Module intervals are multiples of its tick, so
   the app wakes once for all of them.
4. A hidden module has no status item and is not sampled, unless an enabled
   alert needs it.
5. Process lists are read only while a panel showing them is open.
6. Nothing is sampled while the Mac or its display sleeps.
7. No third-party dependencies. Charts use `Canvas`, not Swift Charts.

## How macOS 27 places menu bar items

Found by testing, not documented by Apple:

- Items appear asynchronously. Creating them from right to left is not enough:
  about one time in three they were shuffled.
- `NSStatusItem Preferred Position <autosaveName>` in the app's preferences sets
  the first position, as the distance from the right edge. `StatusItemController`
  writes it only when it is missing, so it never undoes a ⌘-drag.
- macOS also remembers items by itself, under the **executable name** and the
  autosave name, and that beats the preference. When testing the order, use a new
  executable name, or you will see the result of an earlier run.
- When the menu bar is full, the leftmost items disappear without any notice.
- A click on the app's own item also reaches a global event monitor, before the
  item's action. `PanelController` handles that, so a second click closes a panel.
- `NSStatusBarButton.highlight(true)` draws nothing, so an open panel does not
  highlight its item.
- `occlusionState` of an item's window says whether macOS shows the item, and
  `didChangeOcclusionStateNotification` reports changes.
- A SwiftUI switch with a hidden label has no press action for VoiceOver. Add
  `accessibilityAction`, as `ModulesSettings` does.
- `UNUserNotificationCenter.current()` crashes outside an app bundle, for example with
  `swift run`. `Notifier` checks for a bundle first.
- A click on a notification also calls `applicationShouldHandleReopen`, right after the
  notification delegate. macOS sends the click to the copy in `/Applications`, so test
  with that one.
- Switching Spaces or full-screen apps makes macOS redraw every item several times,
  which costs the app some 50 ms. Measure on a quiet Mac.
- Another app in full screen hides the menu bar. Check `occlusionState` before
  trusting a screenshot or a cost measurement.

## Conventions

- Talk to the owner in **Polish**. Code, comments, commits and docs are in
  **English**.
- SwiftPM package plus `build.sh`, the same setup as `whoyoux/Snapped`. No
  Xcode project.
- `BetterStatsCore` holds samplers and logic and imports no UI framework.
  `BetterStats` holds AppKit and SwiftUI code. Tests cover `BetterStatsCore`.
- CI uses Xcode 26.6 / Swift 6.3 while the owner's Mac has Xcode 27.3. Do not
  use API that needs the macOS 27 SDK.
- App Sandbox is off: SMC access, `/bin/ps` and quitting processes need it.
  Hardened runtime is on, with no entitlements.
- A reading that is missing on some Mac shows as `–` or hides its row. It never
  crashes and never shows a made-up number.

## How to work

1. Work on the first unchecked task in `docs/PLAN.md`. If it is marked
   **Owner** and not done, tell the owner what is needed and go on to the next
   task that does not depend on it.
2. One branch and one pull request per stage, one commit per task. A stage may
   branch from the previous one if that is not merged yet.
3. A task is done only when its "Done when" line has been checked by running
   it. Tick the box in the same commit. If something could not be verified,
   write that under the task.
4. If reality differs from the plan, fix the plan in the same commit.
5. Ask the owner before merging, pushing a `v*` tag or publishing a release.

## Secrets

- Never ask for keys, certificates or passwords in chat, and never print them.
- Never commit `.p12`, `.p8`, `.cer`, `.key` or `.certSigningRequest` files.
- Signing secrets live only in the GitHub environment `release`. How to release
  and renew them: [docs/RELEASING.md](docs/RELEASING.md).
