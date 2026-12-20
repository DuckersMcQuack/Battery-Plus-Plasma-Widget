# Battery Plus — KDE Plasma 6 widget

## Project Overview
Plasmoid (`org.kde.plasma.batteryplus`) that shows battery status for the laptop and connected devices (mice, keyboards, headsets, controllers, phones). It has a per-device picker, a list mode, custom/animated icons, and learned charge/discharge time estimates. Made for Plasma 6 desktop users. User-facing docs are in [README.md](README.md).

## Tech Stack
- QML (Qt 6 / Plasma 6 APIs: plasmoid, plasma5support, kirigami, ksvg)
- JavaScript (`.pragma library` ES5 modules in `contents/code/`)
- POSIX sh (`add-icon.sh`) and Python 3 (`rgb-live.py`)
- Runtime tools that are called through the executable DataSource: `upower`, `sqlite3`, `ffmpeg`, `python3`
- No build step. Packaging = zip the folder into a `.plasmoid` file

## Project Structure
```
metadata.json          plugin metadata (id, version, license)
contents/config/       main.xml (settings schema), config.qml (settings pages)
contents/ui/           QML: main.qml, DeviceTile, DeviceIcon, BatteryGauge, configGeneral, AddIconWindow
contents/icons/        battery-plus.png (widget icon)
contents/code/         upower.js, charge.js, add-icon.sh, rgb-live.py
.test/                 test_js.mjs (node unit tests)
docs/                  per-module docs, tests/, licenses/
LICENSE                GPL-3.0-or-later
pictures/              README screenshots (widget.png, add-widgets.png)
```

## Scripts & Entry Points
- `contents/ui/main.qml`: the widget entry point (loaded by Plasma).
- `contents/code/add-icon.sh <in> <out.png>`: the Add-icon dialog calls this to crop an image to its visible area.
- `contents/code/rgb-live.py <in> <out.webp> [height]`: the Add-icon dialog calls this when "Live RGB" is ticked. It can also be run by hand.
- `node .test/test_js.mjs`: runs the unit tests.

## Script Relationships
- main.qml and configGeneral.qml import `upower.js` (device parsing, slug/shq helpers). main.qml also imports `charge.js` (estimates).
- main.qml runs shell commands through `P5Support.DataSource` (engine "executable"): `upower --dump` plus sysfs status, `ls` of the icon dir, and `sqlite3` reads and batched writes.
- AddIconWindow.qml (opened from configGeneral) runs `add-icon.sh` or `rgb-live.py` and writes into `~/.local/share/battery-plus/icons/`.
- Settings are passed through `Plasmoid.configuration` (schema in main.xml). `curveReset` is a one-shot signal from the settings page to main.qml.

## Key Functions
See [docs/](docs/index.md) for full lists. Highlights:
- upower.js: `parse(text, overrides, laptopLabel)`, `cleanName()`, `slug()`, `shq()`
- charge.js: `mult()`, `learnStep()`, `learnDrop()`, `plan()`, `planDown()`, `etaFromPlan()`, `closestSet()`, `format()`
- main.qml: `parse()`, `trackCharging()`, `chargeInfo()`, `decideSet()`, `flushSql()`, `writeReadme()`, `customIconFor()`

## Configuration
- Widget settings: `contents/config/main.xml` (group General: selectedDevices, listMode, orientation, icon/font/gauge options, typeOverrides, time display, detectBatterySets, …)
- Data dir: `~/.local/share/battery-plus/` (`batteryplus.db` SQLite with the curves, profiles, last, pending and rechargeable tables; `icons/`, with a generated README.txt)
- No env vars and no secrets.

## Commands Reference
```bash
kpackagetool6 -t Plasma/Applet -i .        # install
kpackagetool6 -t Plasma/Applet -u .        # update after edits
plasmawindowed org.kde.plasma.batteryplus  # run in a window (QML errors print here)
zip -r ../battery-plus.plasmoid metadata.json contents LICENSE README.md  # package
node .test/test_js.mjs                     # tests
```

## Menu / UI Order
Full view top bar: device picker button, then the "Battery Plus" title (optional), with ⚙ on the right. Compact view: device tiles (icon, name, %). Hover opens the device picker dropdown, and ⚙ toggles list mode. Settings page (General): device selection and type overrides, layout (orientation, % position, size), icons (generic/custom, open folder, Add custom icon…), fonts, gauge, time to full/left, battery sets, curve reset.

## License & Dependency Summary
Project: GPL-3.0-or-later. Runtime deps (system tools, not bundled): Plasma/Qt (LGPL/GPL), upower (GPL-2.0+), sqlite3 (public domain), ffmpeg (LGPL-2.1+/GPL), numpy/scipy/pillow/scikit-image (BSD/MIT-CMU). All are GPL-3.0 compatible. The full breakdown is in `.licenses-used.md` (not committed). No borrowed code was found.

## What Works
- Device parsing including level-only devices, wired/wireless dedup, identical-device serial tags, and the sysfs state fallback
- Learned median per-1% curves, battery-set matching, SQLite batched writes
- The JS libraries are covered by unit tests

## What Doesn't / Known Issues
- QML files have no automated tests (they need a Plasma runtime). Test them by hand with `plasmawindowed`.
- Charge profiles exist only for Sony WH-1000XM5/6 and G502 X.
- The `chargeCurves` config entry is legacy (1.19–1.20). It is kept only for migration.

## External Dependencies & APIs
upower CLI (device data), `/sys/class/power_supply/*/status`, sqlite3 CLI, ffmpeg, Python scientific stack.

## Recent Changes
- 2026-12-20 (v1.52): "Battery Plus" title label in the widget's top bar, right after the device picker. New setting `showTitle` (default true), with a checkbox under Show: in settings.
- 2026-12-20 (v1.52): Added a logo. The widget icon is contents/icons/battery-plus.png (256 px, cropped from the user's battery.png), and metadata.json has `"Icon": "/icons/battery-plus.png"`. The leading slash is needed: Plasma 6 resolves it relative to contents/ (it doesn't show in plasmoidviewer or on the About page, KDE bug 510308). The README logo is pictures/logo.png. Widget name changed to "Battery-Plus".
- 2026-12-20: Renamed the GitHub repo again, to DuckersMcQuack/Battery-Plus-Plasma-Widget (older names redirect). Updated the remote and README links.
- 2026-12-20: Renamed the GitHub repo to DuckersMcQuack/Battery-Plus (old URL redirects) and updated the git remote and README links and clone folder. Added a README disclaimer at the top: code written by Claude, tested and maintained by the author.
- 2026-12-19: README note under the screenshots: the device pictures shown are user-provided custom icons and not bundled. By default the widget uses Plasma's theme icons.
- 2026-12-19 (v1.51): Fix: the rechargeable G502 got a "battery set 2". Cause: battery sets applied to every device, and after a charge the first timed drops (23 vs 405 min per 1%, depending on use) never matched the stored set. A device that reports Charging itself (not inferred) is now stored in a new `rechargeable` table and always uses one discharge curve. A % rise on such a device restarts timing but keeps the set. The G502's set 2 was merged into set 1 in the user's DB (backup in ~/battery-plus-backup-2026-12-18/).
- 2026-12-18: Tested every README command on a fresh clone (with a backup in ~/battery-plus-backup-2026-12-18). Fixed the README: the clone folder is `cluck-coded-battery-plus`, not `battery-plus`; `zip -r … .` packed .git/docs (353 KB instead of 52 KB), so it now lists only the needed files. Added install from Releases, the -i vs -u hint and what uninstall keeps.
- 2026-12-18: Rewrote the README intro and the GitHub repo description to explain the learned per-device curves, battery sets, type detection/override and drag-and-drop custom icons.
- 2026-12-18 (v1.50): `showTimeLeft` now defaults to true, so discharge times show and learning starts for new installs. Existing users keep whatever they have saved.
- 2026-12-18: Added README screenshots in pictures/. Published to GitHub as DuckersMcQuack/cluck-coded-battery-plus.
- 2026-12-18 (v1.49): Shortened the metadata.json Description (shown in the Add Widgets list) to one short sentence.
- 2026-12-18 (v1.48): `shown` is now sorted alphabetically by name (case-insensitive, natural numbers). Sorting by selection order (v1.47) didn't help, because the stored list starts with stale old-format IDs (`Headset:…`, `Mouse:…`) and the mouse's current serial ID comes later.
- 2026-12-18 (v1.47): Fix: a reconnected device jumped to the bottom. Cause: `shown` followed upower's dump order, and upower appends a reconnected device at the end. `shown` is now sorted by its position in `selectedDevices`.
- 2026-12-18: Reviewed the files another session wrote: canonical FSF LICENSE text, metadata v1.46 (GPL-3.0-or-later, author duckers), SPDX headers on all 12 source files (XML, shebang and .pragma placement verified). Restored the README file layout and added the `pending` table.
- 2026-12-18: GitHub prep. Added LICENSE (GPL-3.0-or-later; metadata changed from GPL-2.0+), .gitignore, CLAUDE.md, docs/ and .test/test_js.mjs. Updated the README file layout.
