# Better Stats: plan

Tasks are in order. Take the first unchecked one. Decisions, budgets and working
rules are in [AGENTS.md](../AGENTS.md); hardware readings are in
[DATA-SOURCES.md](DATA-SOURCES.md).

| Stage | Result |
| --- | --- |
| 1. Skeleton | CPU shows in the menu bar, CI is green, cost is measured |
| 2. Signed release | A tag produces a notarized DMG on GitHub |
| 3. All modules | All eight readings show in the menu bar |
| 4. Panels | Clicking a reading opens its panel |
| 5. Settings | Modules, style, refresh and launch at login can be changed |
| 6. Extras | Colours, eco mode, notifications |
| 7. Version 1.0 | Icon, accessibility, README, release |

Stage 2 comes early on purpose: signing is the part most likely to go wrong, and
it is easiest to fix while the app is tiny. It needs the owner once (task 2.2).
Stage 3 does not depend on it, so carry on if that task is waiting.

## What it looks like

Default style, small label over the value:

```
 CPU   GPU   RAM   SSD   ↓ 1.2 MB/s   TEMP   PWR   BAT
 23%   31%   64%   76%   ↑ 84 KB/s    47°C   9.6W  74%
```

Alternative style: SF Symbol and value on one line (the GPU has a drawn graphics card). Network keeps two lines in
both styles.

Panel, about 260 pt wide, system material, no custom colours except the accent:

```
┌──────────────────────────┐
│ CPU                  23% │   title and big number
│ ▁▂▂▅▇▅▃▂▂▁▁▂▃▂▂▁         │   last 60 samples
│                          │
│ User                15%  │   3-4 details
│ System               8%  │
│ Load        2.1 1.9 1.7  │
│                          │
│ Top processes            │   only CPU, GPU, RAM, SSD
│ Xcode               41%  │
│ Safari              12%  │
│ ──────────────────────── │
│ Activity Monitor   ⚙     │
└──────────────────────────┘
```

Digits are monospaced and each item has a fixed width, so the menu bar never
jumps when a value changes.

---

## Stage 1: Skeleton

- [x] **1.1 Package.** `Package.swift` (tools version 6.3, macOS 15) with targets
  `BetterStats` (executable), `BetterStatsCore` (library, no UI imports) and
  `BetterStatsCoreTests` (Swift Testing). Add the MIT `LICENSE`.
  *Done when* `swift build` and `swift test` pass.
- [x] **1.2 App bundle.** `build.sh`, modelled on the one in `whoyoux/Snapped`:
  arm64 only, `LSUIElement`, `LSMinimumSystemVersion` 15.0, version from the
  `VERSION` variable or the latest tag, `SIGN_IDENTITY` or ad-hoc signing,
  `--install` copies to `/Applications` and launches. Look at an existing
  `/Applications/Better Stats.app` before replacing it.
  *Done when* the built app launches with no Dock icon and
  `codesign --verify --strict` passes.
- [x] **1.3 CI.** `.github/workflows/build.yml` on pushes to `main` and on pull
  requests: `swift test`, then `build.sh` with ad-hoc signing. Runner
  `macos-26`, `permissions: contents: read`, actions pinned to commit SHAs, no
  secrets.
  *Done when* the run is green on GitHub.
- [x] **1.4 Sampling core and the CPU item.**
  - `Sampler` protocol, one per module, returning a `Sendable` value.
  - `History`: fixed-size ring buffer of 60 values.
  - `Scheduler`: one `DispatchSourceTimer` with 20% leeway and a 3 s base tick.
    Each module has an interval that is a multiple of the tick. Sampling runs
    off the main thread. Pauses on system sleep and display sleep, resumes on
    wake, and drops the first delta after a pause.
  - `CPUSampler`: usage from tick deltas, total and per core.
  - `StatusItemController` and `ItemView`: one `NSStatusItem` with
    `autosaveName`, both styles, drawn with Core Animation layers that follow the
    menu bar's appearance, redraw only when the displayed text changes.

  *Done when* unit tests cover the delta maths, counter wrap-around, the ring
  buffer and the scheduler intervals, and the value stays close to Activity
  Monitor both idle and under load.

  *Checked:* over the same 5 s, the sampler and `top` read 22.2% and 22.1% idle,
  72.1% and 71.2% with four busy loops. Both styles were seen updating in the
  menu bar. The pause during sleep is covered by unit tests only: it has not been
  watched on a Mac that really went to sleep.
- [x] **1.5 Cost check.** `scripts/measure.sh`: launches the release build,
  waits for it to settle, samples CPU time for 30 s and prints average CPU and
  `footprint` against the budgets in AGENTS.md. Finishes in under a minute.
  Try to lower the cost of one redraw (about 5 ms in the prototype), for example
  with cached layers, and keep the cheapest approach.
  *Done when* the script runs and the result is written below this task.

  *Result* (28 Dec 2026, MacBook Air M1, macOS 27.2.1, items visible):

  | What | CPU, one core | Memory |
  | --- | --- | --- |
  | The app with the CPU item | 0.03-0.07% | 11-12 MB |
  | Worst case: 4 items, every value changes every 3 s | 0.07% | |

  Cost of one redraw, by technique:

  | Technique | Per redraw |
  | --- | --- |
  | Status item image, drawn each time | 7.1 ms |
  | Status item title | 5.6 ms |
  | Status item image, drawn in advance | 4.5 ms |
  | Text layer in a subview (**used**) | 0.5 ms |

  Not checked: a second display, where macOS shows a copy of each item. Task 7.2
  covers it.

## Stage 2: Signed release from GitHub

The current Developer ID certificate on the owner's Mac was issued by Apple's old
authority and stops working for signing on **1 February 2027**. The new one must
come from **G2**. Apple issues G2 certificates for **one year**, so renewal is
part of this stage. An account can hold five Developer ID Application
certificates at a time.
([Apple: replacing certificates](https://developer.apple.com/help/account/certificates/replace-developer-id-certificates/),
[creating certificates](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/))

- [x] **2.1 Setup script.** `scripts/setup-signing.sh`, run by the owner in their
  own terminal, in two steps:
  1. `request` creates a new private key and a signing request in a private
     temporary folder outside the repo and prints where to upload the request.
  2. `upload <certificate.cer> <AuthKey.p8>` asks for the key ID and issuer ID,
     checks that the certificate matches the key and was issued by G2, builds a
     `.p12` with a random password including the G2 intermediate, creates the
     GitHub environment `release` limited to `v*` tags, sends the secrets with
     `gh secret set --env release` through standard input, and removes its own
     temporary files.

  It never prints a secret and never touches the login keychain.
  Secrets: `MACOS_CERTIFICATE`, `MACOS_CERTIFICATE_PWD`, `NOTARY_KEY`,
  `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID`.
  *Done when* a dry run with a self-signed test certificate works end to end
  without contacting GitHub.

  *Checked:* `scripts/test-setup-signing.sh` does this and runs in CI. The check
  for G2 was also tried on certificates of installed apps: it accepted Claude,
  ChatGPT, Godot and GitHub Desktop and refused Awake and Docker, which use the
  old authority. The real upload to GitHub is first tried in 2.2.
- [x] **2.2 Owner: create the certificate and the API key.** About five steps, all
  done by the Account Holder. [RELEASING.md](RELEASING.md) has the details:
  1. Run `scripts/setup-signing.sh request`.
  2. On developer.apple.com, Certificates, add a **Developer ID Application**
     certificate, choose **G2 Sub-CA** if asked, upload the request, download the
     `.cer`.
  3. In App Store Connect, Users and Access, Integrations, **Team Keys**, request
     access if needed and generate a key named `better-stats-notary` with the
     Developer role. It must be a team key: individual keys cannot notarize.
     Download the `.p8`; Apple allows that only once.
  4. Run `scripts/setup-signing.sh upload` with both files.
  5. Store the `.p8` in a password manager or delete it.

  *Done when* `gh secret list --env release` shows the five names.
- [x] **2.3 Release workflow.** `.github/workflows/release.yml` on `v*` tags,
  environment `release`, `contents: write` only for this job. Steps: tests,
  temporary keychain with a random password, fail early if the certificate
  expires within 14 days, build and sign with hardened runtime and timestamp,
  notarize with the API key, staple, make a DMG with an Applications shortcut,
  sign, notarize and staple the DMG, publish a GitHub release with the DMG, a ZIP
  and SHA-256 sums, and always delete the keychain and key files.
  `scripts/release.sh` holds the logic so it can also be run locally.
  *Done when* the workflow file passes `actionlint` or an equivalent check and
  the script has been run locally up to notarization.

  *Checked:* the script made a signed DMG that opens and runs, and it stops when
  Apple rejects a file, gives no answer, or a file is not really notarized
  (simulated answers). The workflow was checked for valid YAML and shell syntax
  only. It runs for real for the first time in 2.4.
- [x] **2.4 First signed build.** After the owner agrees, tag `v0.1.0` and mark
  the release as a pre-release.
  *Done when* the DMG downloaded from GitHub passes `spctl -a -vv` and
  `stapler validate`, and the app opens normally after a browser download.

  *Checked* (28 Dec 2026): the first run published
  [v0.1.0](https://github.com/whoyoux/better-stats/releases/tag/v0.1.0). The
  downloaded DMG and ZIP pass `spctl`, `stapler validate`,
  `syspolicy_check distribution` and their checksums, with the download flag set.
  The certificate is from G2 and expires on **27 January 2028**. Double-clicking
  a browser download was left to the owner.
- [x] **2.5 Renewal note.** `docs/RELEASING.md`: how to release, how to renew the
  certificate each year, and how to revoke it and the API key after a leak.
  *Done when* the steps match the scripts.

## Stage 3: All modules

Each task adds one sampler with tests for its maths and one menu bar item. *Done
when*, for every task: the value agrees with the named system tool, a missing
source shows `–`, and the item appears and disappears cleanly. Intervals assume
the 3 s tick.

- [x] **3.1 Module registry.** One list that defines each module: id, title,
  symbol, interval, formatter, default order. Items are created so that the
  first-launch order is CPU, GPU, RAM, SSD, Network, Temperature, Power, Battery
  from left to right.

  *Checked* in the real menu bar with new, updated and moved items. What macOS 27
  does with the order is described in AGENTS.md.

  **Space:** all eight need about 400 pt. On the owner's 13-inch MacBook Air, with
  Stats still running, macOS hid the two leftmost items, CPU and GPU. The owner
  therefore chose to show only CPU, GPU, RAM and SSD at the first launch. Task 5.2
  makes hidden items visible to the user.
- [x] **3.2 RAM**, 3 s. Used = app + wired + compressed. Compare with Activity
  Monitor.

  *Checked:* app, wired and compressed match `vm_stat` to within 0.01 GB. Swap matches
  `sysctl vm.swapusage`.
- [x] **3.3 GPU**, 3 s. Device utilization. Compare with Activity Monitor's GPU
  History window.

  *Checked:* 13-15% in normal use and 98-99% while a Metal program kept the GPU busy.
- [x] **3.4 SSD**, space every 60 s, read and write speed every 3 s only while the
  panel is open. Menu bar shows the used percentage. Compare with Disk Utility
  and Activity Monitor.

  *Checked:* free and total space match `df`. During an 839 MB write the speed sampler
  counted 832 MB. It is ready but not used yet: the panel in 4.3 starts it.
- [x] **3.5 Network**, 3 s. Download and upload of the primary interface, handling
  interface changes, counter resets and VPN. Compare with Activity Monitor
  during a download.

  *Checked:* a 40 MB download limited to 5.2 MB/s showed 3-7 MB/s and added up to 44 MB
  with other traffic. Interface changes and counter resets have unit tests. Not
  tried with a real VPN.
- [x] **3.6 Temperature**, 6 s. CPU average in the menu bar. °C or °F follows the
  system setting. GPU sensors read exactly 30.0 while the GPU is idle on M1:
  treat that as "idle", not as a temperature.

  *Checked:* the CPU rose from 40 to 47 °C and the GPU from idle to 52 °C under load. No
  system tool shows these values without `sudo`, so there was nothing to compare
  them with. Only tried on an M1.
- [x] **3.7 Power**, 6 s. Whole-system watts.

  *Checked:* 6.3-6.5 W, while the battery controller reported 6.5 W (`SystemLoad` in
  `PowerTelemetryData` of `AppleSmartBattery`, updated about once a minute). 14 W
  under GPU load.
- [x] **3.8 Battery**, updated by system notifications instead of polling. Hidden
  on Macs without a battery.

  *Checked:* charge, charging state and time left match `pmset -g batt`. Hiding it on a
  Mac without a battery could not be tried.
- [x] **3.9 Cost check.** Run `scripts/measure.sh` with 4 and with 8 modules.
  *Done when* both budgets are met. If not, reduce redraws before going on. Stage 1
  came in far below them, so lower the budgets to about twice what is measured
  here.

  *Result* (28 Dec 2026, MacBook Air M1):

  | Modules | CPU, one core | Memory | New budget |
  | --- | --- | --- | --- |
  | CPU, GPU, RAM, SSD | 0.03% | 13.3 MB | 0.15%, 18 MB |
  | All 8 | 0.10% | 16.4 MB | 0.25%, 22 MB |

  With all 8, macOS probably hid two items for lack of space. They are still
  updated, but may cost a little more when visible.

## Stage 4: Panels

- [x] **4.1 Snapshot mode.** A debug-only `-snapshot <folder>` argument that renders
  every panel to PNG with fixed sample data, in light and dark. This lets an agent
  look at the interface without screen recording permission. Settings tabs are added
  in 5.2.
  *Done when* the PNG files are correct. Look at them after every task below.

  *Checked:* `swift run BetterStats -snapshot build/snapshots` writes 16 correct
  files. SSD and battery show a filled bar instead of a chart, because a line that
  never moves in three minutes says nothing.
- [x] **4.2 Panel shell.** One panel controller for all modules: opens under the
  clicked item, closes on an outside click or Escape, switches when another item
  is clicked, stays on screen at the edge, and releases its views on close.
  Header, chart, detail rows, footer with Activity Monitor. A secondary click on
  any item opens a small menu with Quit. Task 5.2 adds Settings to both.
  *Done when* it works by hand on both menu bar edges and memory stays in budget
  after opening it 20 times.

  *Checked* with real clicks: opening, switching to another item, closing with a
  second click, with a click in another app and with Escape, and the menu. Memory
  went from 13.3 MB to 20.7 MB after 40 openings. The screen edges are covered by
  unit tests, because the items could not be moved there.
- [x] **4.3 CPU, GPU, RAM and SSD content.**
  - CPU: user, system, load average, one small bar per core, grouped into
    performance and efficiency cores.
  - GPU: utilization, GPU memory in use, temperature.
  - RAM: app, wired, compressed, swap, and memory pressure as a word.
  - SSD: free of total, read speed, write speed, SSD temperature if available.

  *Checked* in the running app: memory, swap and disk space match `vm_stat`,
  `sysctl` and `df`, load average matches `uptime`. The kernel names the kinds of
  cores. If they cannot be matched to single cores on a new chip, all cores are
  shown together. Only tried on an M1.
- [x] **4.4 Network, Temperature, Power and Battery content.**
  - Network: speeds, interface name, local IP address, totals since launch. No
    public IP address, since that would need an outside service.
  - Temperature: CPU average and hottest, GPU, SSD, battery, thermal state.
  - Power: now, average and peak since launch, adapter power.
  - Battery: charge, time left, health, cycles, charging power.

  *Checked* in the running app: the address matches `ipconfig`, battery health and
  cycles match `system_profiler`. The Mac was plugged in and full, so charging and
  draining are covered by unit tests only. "Since launch" leaves out traffic while
  the Mac slept.
- [x] **4.5 Top processes.** Top 5 in the CPU, GPU, RAM and SSD panels, refreshed
  every 3 s only while that panel is open, with app icons. SSD can list only the
  user's own processes; say so in the panel.
  *Done when* the order matches Activity Monitor under load and no `ps` runs
  after the panel closes.

  *Checked* against `top`, which shows the same figures as Activity Monitor: the
  same order for CPU with three loads of 100, 75 and 50% of a core, and for RAM. A
  Metal program showed 74% while the GPU was at 99%, and a program writing
  49 MB/s was first in the SSD list. No child process runs after closing. As in
  Activity Monitor, 100% is one core; the CPU panel says so, because its big number
  is a share of all cores.
- [x] **4.6 Quit a process.** A button that appears on hover. Always confirm.
  Offer Quit first and Force Quit second. Only for the user's own processes, and
  check that the process ID still belongs to the same process before signalling.
  *Done when* it quits a test app, refuses a system process, and a reused
  process ID is covered by a test.

  *Checked* in the running app: a test app was asked to quit and could refuse, and
  Force Quit ended it anyway. `WindowServer` offers no button. Neither do parts of
  macOS that run as the user, such as `loginwindow`, which would log the user out.
  The question replaces the list inside the panel, because a separate window would
  close the panel.

*Cost after stage 4* (28 Dec 2026, MacBook Air M1, macOS 27.2.1):

| Situation | CPU, one core | Memory |
| --- | --- | --- |
| 4 modules, no panel opened yet | 0.07% | 13.3 MB |
| 8 modules, no panel opened yet | 0.13% | 16.8 MB |
| 4 modules, closed again after 40 openings | 0.10% | 23.5 MB |
| CPU panel open | 0.33%, plus one `ps` every 3 s | |

The CPU figures depend on how often values change. Run side by side, the builds
from stage 3 and stage 4 used the same amount.

## Stage 5: Settings

- [x] **5.1 Preferences.** Typed wrapper over `UserDefaults` with defaults in one
  place. Changes apply at once, without a restart.

  *Checked:* unit tests cover saving, unknown values, the last module and the
  reset. Most modules follow the refresh interval. Temperature, power and disk
  space keep their own, rounded to it. An open panel is refreshed at least every
  3 s.
- [x] **5.2 Settings window** in three tabs. It opens in front even though the app
  has no Dock icon.
  - Add a gear to the panel's footer and Settings to the secondary-click menu.
    Opening the app again also opens Settings, which is the way in when macOS hides
    every item.
  - **General**: refresh every 2, 3, 5 or 10 s, temperature unit. Task 5.3 adds
    launch at login.
  - **Modules**: a list of the eight modules with a switch and a live preview,
    the item style, and a note that ⌘-drag changes the order. Mark modules that
    are on but hidden by macOS because the menu bar is full
    (`occlusionState` of the item's window). The last visible
    module cannot be turned off, so the app never becomes unreachable.
  - **About**: version, GitHub link, Releases link, reset to defaults.
  - The eco mode switch and the Alerts tab come in stage 6, together with what they
    control, so that no switch is without effect.

  *Checked* in the real window: it opens in front from the gear and when the app is
  opened again, changes apply at once and are saved, new items appear in the
  right place, the last module stays on, reset works, ⌘W closes the window. With a full
  menu bar the hidden modules are marked, and the mark goes away when space returns.
  Snapshots cover all tabs. The secondary-click menu opens Settings too, checked with
  a real click.

  **Memory:** the first opening adds memory that macOS does not take back, but further
  openings add nothing. A plain layout instead of the system's grouped form would save
  only 1.6 MB, and `malloc_zone_pressure_relief` returns almost nothing. AGENTS.md
  therefore has a separate budget for this rare case.

  | Release build, 4 modules | Memory |
  | --- | --- |
  | Just launched | 14.3 MB |
  | After opening one panel | 21.9 MB |
  | All Settings tabs opened | 39.2 MB |
  | Settings closed | 34.7 to 37.5 MB |
- [ ] **5.3 Launch at login** with `SMAppService.mainApp`. Turned on once at the
  first launch from `/Applications` or `~/Applications`, never for development builds.
  The switch shows the real system state, which the user can also change in System
  Settings.
  *Done when* the app starts by itself after logging out and in. Ask the owner to
  confirm this one.

  **Owner:** the code is ready. Run `./build.sh --install` or install a release, then
  log out and in. The box stays empty until that is confirmed, because registering a
  login item changes the owner's Mac.

  *Checked:* unit tests with a stand-in for macOS cover the first launch, a later
  launch, a build outside Applications, changes made in System Settings and a refusal.
  In the real app, a build outside Applications registers nothing and says why the
  switch is off, and with the stand-in the switch follows every state. macOS 27 reports an app that was never registered as `.notFound`, not
  `.notRegistered`. *Not checked:* a real registration.

*Cost after stage 5*, on the same Mac. All budgets are met:

| Situation | CPU, one core | Memory |
| --- | --- | --- |
| 4 modules, no panel opened yet | 0.07% | 14.5 MB |
| 8 modules, no panel opened yet | 0.17% | 17.4 MB |
| 4 modules, closed again after 40 openings | 0.05% | 25.3 MB |

## Stage 6: Extras

- [x] **6.1 Colour above a threshold.** Orange at the first level, red at the
  second, plain otherwise. It must reach a level for two samples and fall more than 5
  points below it to change back, so it does not flicker. Defaults: CPU and GPU
  80/95%, SSD 85/95%, battery 20/10%, temperature 85/95 °C. RAM uses the
  system's memory pressure, not a percentage, because macOS fills RAM on purpose.
  The levels can be changed in a new Alerts tab in Settings.

  Only the value changes colour, in the menu bar and in the panel. SSD and battery do
  not wait for a second sample, because they never jump and the next one may be minutes
  away. A battery that is plugged in stays plain.

  *Checked* in the real menu bar with lower levels: the SSD was orange from the start,
  the CPU turned red during a short load and plain after it. Unit tests cover peaks,
  values around a level, missing readings and saved levels. High memory pressure and a
  low battery are covered only by tests.
- [x] **6.2 Eco mode.** On battery or in Low Power Mode, the tick becomes 10 s.
  On by default, with a switch in the General tab. An open panel still refreshes
  every 3 s. A slower interval chosen by the user stays.

  *Checked* in a copy that believed it was on battery: the CPU was read every 10 s, and
  every 3 s while a panel was open. On mains power it was read every 3 s. macOS reports
  both changes, so nothing is polled. *Not checked:* unplugging a real charger.
- [x] **6.3 Notifications**, off by default; permission is requested only when the
  first one is turned on in the Alerts tab. CPU at 90% for one minute, SSD 95% full,
  high thermal state, battery at 20%. These levels are fixed and do not depend on the
  colours. Each has a 30-minute cooldown, and one problem is reported only once, so a
  disk that stays full does not notify every half an hour. A click opens the panel of
  the module, if it is in the menu bar.

  To try it, turn on "CPU stays at 90% or more for a minute" in Settings, Alerts, and
  allow notifications. Then load the CPU:
  `for i in {1..8}; do yes >/dev/null & done; sleep 100; killall yes`. The
  notification comes after 60 to 80 seconds.

  *Checked:* unit tests cover the minute, the cooldown, sleep, and a problem that
  lasts. In a copy with low levels and a stand-in for sending, hidden modules were
  read only for their alerts, each problem was reported once, and a click opened the
  right panel. The switches work in the real window.

  *First try by the owner* (28 Dec 2026): no notification, for two reasons. macOS had
  stored "no" as the answer to its question. And on battery the CPU is read every 10 s,
  while the minute was counted from the first high reading, so 80 seconds of load were
  too short. The minute now starts at the reading before that one, and an alert that
  the user could not see no longer uses up its 30 minutes.
  With both fixed and the permission given, macOS showed the banner 66 seconds after
  the load started, on battery.

  *The owner's first click* opened the CPU panel, but Settings replaced it at once. After
  a click macOS also asks the app to open again, and that shows Settings. The app now
  ignores this request for a second after a click. Checked with real notifications:
  Settings closed, Settings open behind another app, and the app not running.
- [x] **6.4 Cost check** with everything turned on.
  *Done when* the budgets are met and the results are written below.

*Cost after stage 6*, on the same Mac. All budgets are met:

| Situation | CPU, one core | Memory |
| --- | --- | --- |
| 4 modules, colours on | 0.07% | 14.1 MB |
| 8 modules, colours and all four alerts on | 0.17% | 17.4 MB |
| 4 modules, closed again after 40 openings | | 25.2 MB |

A first run showed 0.30% for 4 modules. The reason was not the app: while the user
switches Spaces or full-screen apps, macOS moves and redraws all items several times.
That took 60 to 230 million instructions per switch, of which about 4% were ours, and
the build from stage 5 used the same. Run side by side on a quiet Mac, stage 6 needed
0.05% and stage 5 0.04%.

## Stage 7: Version 1.0

- [x] **7.1 App icon.** Simple and readable at small sizes. Show the owner two or
  three options first.

  The owner chose the chart over level meters and a gauge. Since 1.0.1 it is graphite and
  orange, like the owner's other apps. Both files in `assets` come from
  [Better IconKit](https://github.com/whoyoux/better-iconkit): in that repository run
  `better-iconkit export examples/graphite/icons/better-stats.svg --out out --for mac`.

  *Checked:* how macOS itself draws the icon from 16 to 256 points. The first version
  got a grey tile at 16 and 32, so the `.icns` file starts at 128.
- [x] **7.2 Polish.** VoiceOver labels for items and panels, light and dark menu
  bar, two displays, full-screen apps, a notched display if available, Reduce
  Transparency, Increase Contrast, first launch with no preferences. A panel
  opened by VoiceOver instead of a click must get the keyboard, so that Escape
  closes it.

  *Checked:* VoiceOver reads an item as "CPU, 97%, critical" and the top of a panel
  in the same way. A panel opened without a click closes with Escape, and the app that
  was in front gets the keyboard back. Real clicks still open, switch and close panels.
  Light and dark, and a first launch with no preferences: four items in the right
  order, 15 MB.

  *Not checked*, because this Mac has one display without a notch and its system
  settings were left alone: a second display, a notch, full-screen apps, Reduce
  Transparency and Increase Contrast. The app uses system materials and colours there
  and has no code of its own for them.
- [ ] **7.3 Long run.** Leave the release build running for a day.
  *Done when* average CPU is in budget and memory has not grown.

  **Owner:** run `./build.sh --install` and use the Mac as usual for a day. Then
  `ps -o etime,time -p $(pgrep -x BetterStats)` shows how long the app has run and how
  much CPU time it took, and `footprint -p BetterStats` shows its memory.

  *Checked so far:* a run with 25 readings a second instead of one every 3 s, all 8
  modules on. In 90 seconds it took as many readings as in about 2 hours. Memory stayed
  at 17.1 to 17.2 MB, and `leaks` found none.
  When reading the day's figures, remember that moving the mouse over an open panel or
  Settings takes about 14% of a core for as long as it moves. That is what SwiftUI
  needs to follow the mouse, and views without any hover code cost the same.
- [x] **7.4 README.** Screenshots, install steps, requirements, privacy note (no
  network requests at all), and measured numbers compared with Stats.

  The pictures are drawn by the app itself with sample values
  (`BetterStats -snapshot <folder>`), so they show no private data and are easy to redraw.
  The privacy note was checked in the release build: it links no networking framework
  and uses no networking functions.
- [ ] **7.5 Release 1.0.0** after the owner tries the build and agrees.

*Cost after stage 7* (28 Dec 2026, MacBook Air M1, macOS 27.2.1): 0.03% and 14.2 MB
with 4 modules, 0.10% and 17.3 MB with all 8. The README gives the higher figures from
stage 6.

## Not in 1.0

Automatic updates, Intel Macs, translations, fan control, widgets, long-term
history, public IP address, Bluetooth devices, one combined menu bar item.
