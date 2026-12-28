<img src="assets/icon.svg" width="96" height="96" alt="">

# Better Stats

A very light macOS menu bar app that shows live CPU, GPU, RAM, SSD, network,
temperature, power and battery readings. Click a reading to see more.

Free, open source, native Swift, no dependencies.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-dark.png">
  <img src="assets/screenshot-light.png" width="860" alt="The menu bar with all eight readings, and the CPU, RAM and network panels below it">
</picture>

## Install

1. Download the `.dmg` from the
   [latest release](https://github.com/whoyoux/better-stats/releases).
2. Open it and drag Better Stats to Applications.
3. Open Better Stats. The readings appear in the menu bar.

You need a Mac with Apple Silicon and macOS 15 or later. Releases are signed and
notarized by Apple.

There is no automatic update. The About tab in Settings links to new versions.

## What it does

- **Eight readings**, each in its own menu bar item. Turn them on and off in
  Settings, and change their order with ⌘-drag. The first launch shows CPU, GPU,
  RAM and SSD.
- **A panel for each reading**, with a chart, details and the processes that use
  the most CPU, GPU, memory or disk. You can quit a process there.
- **Two styles**: a small label over the value, or an icon next to it.
- **Colors** when a value needs attention. You choose the levels.
- **Notifications**, if you want them: a busy CPU, a full disk, heat or a low
  battery.
- **Eco mode**: fewer updates on battery and in Low Power Mode.
- **Launch at login**, which you can turn off.

If some items are missing, the menu bar is probably full: macOS then hides the
leftmost ones without saying so. Open Better Stats again to get to Settings, which
marks the hidden items.

## How light it is

Measured on a MacBook Air M1 with macOS 27, with a refresh every 3 seconds:

| | CPU, share of one core | Memory |
| --- | --- | --- |
| Better Stats, 4 readings | 0.07% | 14 MB |
| Better Stats, all 8 readings and alerts | 0.17% | 17 MB |
| [Stats](https://github.com/exelban/stats) 3.1.5, as used on that Mac | 2.6% | 194 MB |

The figures for Better Stats come from 30 seconds on a quiet Mac, and the one for
Stats is an average over six days of normal use, so this is not a strict benchmark.
Stats also does much more. Memory grows to about 25 MB after you open panels, and
to 35-38 MB after you open Settings.

`scripts/measure.sh` repeats the measurement on your Mac.

## Privacy

Better Stats makes no network requests at all. It has no analytics and no accounts,
and nothing leaves your Mac. Links to GitHub open in your browser.

## Build it yourself

You need Xcode 26.6 or later.

```sh
./build.sh            # builds "build/Better Stats.app"
./build.sh --install  # also copies it to Applications and opens it
swift test
```

- [Plan](docs/PLAN.md)
- [Where the readings come from](docs/DATA-SOURCES.md)
- [How to release](docs/RELEASING.md)

## License

[MIT](LICENSE)
