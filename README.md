# WattBar

WattBar shows live power readings in the macOS menu bar. Click the reading to see your battery percentage, adapter input, and system power together.

<img src="docs/wattbar.png" alt="WattBar menu with battery level and power readings in watts" width="240">

## Reading the menu bar

| Example | Meaning |
| --- | --- |
| ↑ 31.5 W | Power going into the battery |
| ↓ 12.4 W | Power drawn from the battery |
| ⚡ 15.0 W | Total adapter input while plugged in with charging idle |

WattBar refreshes every two seconds. When the Mac is charging, adapter input typically covers both the running system and the battery. For example, if the adapter supplies 38 W and the system uses 7 W, about 31 W goes into the battery. Adapter input is measured at the Mac, so it excludes losses at the wall outlet.

## Build and run

Use an Apple silicon MacBook with macOS 13 or later and Xcode or the Xcode Command Line Tools installed.

```sh
git clone git@github.com:CNuhlar/WattBar.git
cd WattBar
sh build.sh
open ~/Applications/WattBar.app
```

The build script installs an ad hoc signed app in `~/Applications`. Quit WattBar before rebuilding. Select **Open at Login** in its menu to start it automatically.

## Check the readings

```sh
~/Applications/WattBar.app/Contents/MacOS/WattBar --check
```

This checks the three display states with sample data, prints a live reading, and exits.

WattBar reads AppleSmartBattery data locally through IOKit. Available fields vary by Mac and macOS version. When running on battery, WattBar uses current and voltage to estimate power when available. Missing readings appear as a dash. The app doesn't log readings or send them over the network.
