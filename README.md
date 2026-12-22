<p align="center"><img src="pictures/logo.png" alt="Battery-Plus logo" width="160"></p>

# Battery-Plus – KDE Plasma 6 widget

> **Disclaimer:** the code in this project was written by Claude (Anthropic's AI
> assistant). It has been tested and is maintained by the author, DuckersMcQuack.

Battery status for your laptop and wireless devices (mice, keyboards, headsets,
controllers, phones…), with time estimates that learn from each device's real
charging and discharging.

**Learned time estimates**
- Every time a device's battery changes by 1%, the widget records how long that
  step took and stores it per device in a local SQLite database.
- From these timings it builds a charging curve and a discharging curve for each
  device (median of the last 7 timings per 1% step). Time until full and battery
  time left therefore follow how the device really behaves, including the slow
  trickle near 100%, instead of a straight-line guess.
- **Battery sets:** devices with replaceable batteries (e.g. AA cells in a
  controller) can keep several discharge curves. After a battery swap the widget
  compares the first few timed drops with the stored sets and picks the closest
  one, or starts a new set.
- Devices that only report every 10% or 5% (many Bluetooth headphones, the DualSense) can show every 1%:
  the levels in between are estimated from the learned curve and shown with "~".
- The time left follows how you use the device right now: heavy use (gaming with rumble,
  loud music) shortens it and light use lengthens it, like a laptop's battery estimate.
- Works with any device that reports a percentage. Devices that only report a
  rough level (low/normal/full) are shown but can't be timed.

**Devices and icons**
- Device type (mouse, headset, controller…) is detected automatically and can be
  changed by hand in settings if the guess is wrong.
- Rename any device (e.g. "DualSense Wireless Controller" → "PS5 controller");
  the widget resizes to fit the new names.
- Custom icon per device: drag and drop an image onto the "Add custom icon"
  dialog. Icons are matched by device ID (serial), so two identical devices can
  have different icons. Optional animated "Live RGB" icons from a product photo.
- Devices show up automatically when they connect (can be turned off). Hiding one
  lasts until it disconnects or Plasma restarts.
- Pick which devices to show, list view, vertical, horizontal or grid layout, battery
  gauge, and font and size options.

<p>
  <img src="pictures/widget.png" alt="Battery Plus showing a charging mouse and headphones with custom icons" height="400">
  <img src="pictures/add-widgets.png" alt="Battery Plus in the Add Widgets list" height="300">
</p>

> **Note:** the device pictures in the screenshot are custom icons and are **not
> included** with the widget. By default it uses the standard device icons from
> your Plasma icon theme (mouse, headset, controller…). Custom images can be added
> per device; see [Custom icons](#custom-icons).

## Do I need to compile it?
No. Plasma widgets are written in QML, which Plasma reads directly,
so there is nothing to compile. "Building" just means zipping the folder.

## Requirements
- KDE Plasma 6.0 or newer
- `kpackagetool6` (comes with Plasma)
- `zip` (only to make a .plasmoid package)
- `ffmpeg` (only for the "Add custom icon" button)
- `python-numpy python-scipy python-pillow python-scikit-image` (only for "Live RGB" icons)
- `sqlite3` (for learned charging/discharging curves; package `sqlite` on Arch/CachyOS)

## Install
Easiest: download the `.plasmoid` from [Releases](https://github.com/DuckersMcQuack/Battery-Plus-Plasma-Widget/releases), then
```bash
kpackagetool6 -t Plasma/Applet -i battery-plus-*.plasmoid
```
or straight from the source:
```bash
git clone https://github.com/DuckersMcQuack/Battery-Plus-Plasma-Widget.git
cd Battery-Plus-Plasma-Widget
kpackagetool6 -t Plasma/Applet -i .
```
Then right-click the desktop → Add Widgets… → search "Battery-Plus".
If it says "already exists", it is installed already: use `-u` instead of `-i` to upgrade.

## Build a .plasmoid package
```bash
cd Battery-Plus-Plasma-Widget
zip -r ../battery-plus.plasmoid metadata.json contents LICENSE README.md
kpackagetool6 -t Plasma/Applet -i ../battery-plus.plasmoid
```

## After editing the code
```bash
kpackagetool6 -t Plasma/Applet -u .     # update the installed copy
plasmawindowed org.kde.plasma.batteryplus   # test it in its own window
```
If the change doesn't show up on the desktop, restart Plasma:
`systemctl --user restart plasma-plasmashell`

## Uninstall
```bash
kpackagetool6 -t Plasma/Applet -r org.kde.plasma.batteryplus
```
This removes only the widget's code. Your learned curves and custom icons in
`~/.local/share/battery-plus/` are kept, so reinstalling picks up where you left off.
To remove everything, first remove the widget from the desktop/panel (that deletes
its settings), then also run `rm -rf ~/.local/share/battery-plus`.

## File layout
```
metadata.json                  widget name, ID, version
contents/config/main.xml       saved settings
contents/config/config.qml     registers the settings page
contents/ui/main.qml           main UI, device polling, curve learning, SQLite storage
contents/ui/DeviceTile.qml     one device: icon + name + percentage layout
contents/ui/DeviceIcon.qml     generic or custom device icon
contents/ui/BatteryGauge.qml   battery fill gauge
contents/ui/configGeneral.qml  settings page
contents/ui/AddIconWindow.qml  "Add custom icon" dialog
contents/icons/battery-plus.png widget icon (Add Widgets list)
contents/code/upower.js        `upower --dump` parser
contents/code/charge.js        charge/discharge time estimator
contents/code/add-icon.sh      crops an image into a custom icon (ffmpeg)
contents/code/thumbs.sh        thumbnail cache for custom icons (one folder per size)
contents/code/rgb-live.py      turns a product photo into an animated RGB icon
pictures/                      logo and screenshots for this README
.test/test_js.mjs              unit tests for the JS libraries (`node .test/test_js.mjs`)
.test/test_thumbs.sh           thumbnail cache tests (`sh .test/test_thumbs.sh`)
```

## Troubleshooting
Run `plasmawindowed org.kde.plasma.batteryplus` from a terminal; QML errors
print there. To see which devices Plasma knows about: `upower -d`.

## Custom icons
Images go in `~/.local/share/battery-plus/icons/`. The "Add custom icon" button
keeps the full-resolution image in `icons/original/`; the widget shows a thumbnail
made from it, at the size chosen under Icon resolution (64 to 8192 px, or Original;
default 512). The thumbnail folder (`icons/512/` …) is created when you choose a
resolution and press Apply; other size folders are removed then. Images already
smaller than the chosen size get no thumbnail and are shown from the original. Open that folder from the
settings page with the "Open icon folder" button. The widget keeps a
`README.txt` in that folder up to date with your connected devices and the
exact file names to use: `<serial>.png` for one exact device (e.g. one of two
identical controllers, `9c-aa-1b-dd-91-a2.png`), `<name>.png` for every device
with that name, or `mouse.png` / `gamepad.png` for a whole type.
Learned battery curves are also stored per serial number. Switch between generic icons and custom images in the settings.

## Charging speed and time to full
While a device charges, the widget times every 1% step and stores a per-device
"time curve": for each 1% step (0->1%, 1->2%, ... 99->100%) it keeps the last
7 timings and uses their MEDIAN, so one odd charge can't skew it. Each charge
fills in whichever steps it passes (12->80% one day + 5->90% the next = 5->90%
covered), so the slow trickle near 100% and charge limits are learned from
real readings. The full sum is only recalculated when the % changes; between
changes the widget just counts down.

Time to full = sum of the stored step times from the current % to 100%, minus
the time already spent on the current step. Steps not seen yet are filled in
from the speed of the known steps, using a lithium-ion taper model (steady to
~80%, then the last 1% takes ~4x longer). With nothing learned yet it uses
rated times (Sony WH-1000XM6 about 3.5 h, Logitech G502 X PLUS about 2 h),
shown with "~". If a device sits around 80% for 20+ minutes it shows
"holding at 80%". Discharging works the same way (each 1% drop is timed, median per step) when
"time left" is on. Turning either setting off stops learning but keeps what was
learned.

Battery sets: devices with replaceable batteries (e.g. AA in Xbox controllers)
drain very differently per battery type, so each device can have several
discharge curves. After a battery swap (% goes up without charging) or after a
charge, the first 3 timed drops are compared with the stored sets; the closest
one (within ~35%) is used, otherwise a new set is started. Devices that
charge themselves (seen charging) always keep a single set, since their battery
can't be swapped. Shown as
"battery set 2" when a device has more than one.

Everything is stored in one SQLite database:
  ~/.local/share/battery-plus/batteryplus.db
  tables: curves(device, kind, profile, step, samples), profiles, last, pending, rechargeable
Only changed rows are written, and only when a step gets a new timing.
Old per-device curve files are imported automatically. Reset in Configure.
Tuning lives in contents/code/charge.js.

## Live RGB icons
In "Add custom icon", tick "Live RGB" to animate a product photo's RGB lighting.
contents/code/rgb-live.py removes a plain light background, finds thin bright
coloured light strips automatically (joining LEDs/gaps of one strip), works out
the path along each strip and renders a 4 s rainbow wave (animated WebP). Only
the HUE of the photo's own light is changed (saturation and brightness stay as
in the photo), so the light keeps its exact shape and colour can't bleed. Every
pixel moves around the colour wheel at the same speed, so there are no jumps.
It can also be run by hand:
  python3 contents/code/rgb-live.py photo.jpg ~/.local/share/battery-plus/icons/<name>.webp

## License
Battery Plus is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. It is distributed WITHOUT ANY WARRANTY; see the GNU General Public
License for more details. The full license text is in the LICENSE file.

Copyright (C) 2026 duckers. Every source file carries an SPDX header
(GPL-3.0-or-later).

No third-party code, images, icons or fonts are bundled. The widget only uses,
at runtime, software installed on your system:
- Qt 6 / KDE Frameworks / Plasma (LGPL/GPL) and your icon theme, by name
- upower (GPL-2.0-or-later), sqlite3 (public domain), ffmpeg (LGPL/GPL)
- for Live RGB: NumPy, SciPy, scikit-image (BSD-3-Clause), Pillow (MIT-CMU)
All of these are compatible with using them from GPL-3.0 software.

Custom icons are your own files in ~/.local/share/battery-plus/icons and are
not part of this package; only add images you have the right to use.
Product names (e.g. in rated battery times) are used only to identify devices.
