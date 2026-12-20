# WattBar - macOS

**[Download WattBar for macOS (.zip)](https://github.com/CNuhlar/WattBar-macOS/releases/latest/download/WattBar-macOS.zip)** · [Release notes](https://github.com/CNuhlar/WattBar-macOS/releases/latest)

For Apple silicon MacBooks running macOS 13 or later. Unzip the download, move `WattBar.app` to Applications, and open it. Look for the wattage in the menu bar.

The download is ad hoc signed and has no Apple notarization. macOS may block it on first launch. You can also [build from source](#build-and-run).

WattBar shows live power readings in the macOS menu bar. Click the reading to see your battery percentage, adapter input, and system power together.

<img src="docs/wattbar.png" alt="WattBar menu with battery level and power readings in watts" width="240">

## Reading the menu bar

| Example | Meaning |
| --- | --- |
| ↑ 31.5 W | Power going into the battery |
| ↓ 12.4 W | Power drawn from the battery |
| — 15.0 W | Adapter input when the battery is not charging |
| ↓ — W | Cable disconnected, awaiting a discharge reading |

The up arrow appears only while the battery is charging. A leading dash marks adapter input while charging is paused or the battery is full. You may briefly see `— 0.0 W` after connecting the cable, before power starts flowing. Click the reading to see battery power and adapter input separately.

WattBar refreshes every five seconds and when macOS reports a power source change or wakes from sleep. When the Mac is charging, adapter input typically covers both the running system and the battery. For example, if the adapter supplies 38 W and the system uses 7 W, about 31 W goes into the battery. Adapter input is measured at the Mac, so it excludes losses at the wall outlet.

## Build and run

Use an Apple silicon MacBook with macOS 13 or later and Xcode or the Xcode Command Line Tools installed.

```sh
git clone git@github.com:CNuhlar/WattBar-macOS.git
cd WattBar-macOS
sh build.sh
open ~/Applications/WattBar.app
```

The build script installs an ad hoc signed app in `~/Applications`. Quit WattBar before rebuilding. Select **Open at Login** in its menu to start it automatically.

## Check the readings

```sh
~/Applications/WattBar.app/Contents/MacOS/WattBar --check
```

This checks the display states and cable reconnection sequence with sample data, prints a live reading, and exits.

WattBar reads AppleSmartBattery data locally through IOKit. Available fields vary by Mac and macOS version. On battery, WattBar uses system load and falls back to discharge readings from battery power or current and voltage. Missing readings appear as a dash. The app keeps no history by default and sends no readings over the network.
