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
contents/code/         upower.js, charge.js, add-icon.sh, rgb-live.py, thumbs.sh
.test/                 test_js.mjs (node unit tests), test_thumbs.sh (thumbnail cache)
docs/                  per-module docs, tests/, licenses/
LICENSE                GPL-3.0-or-later
pictures/              README screenshots (widget.png, add-widgets.png)
```

## Scripts & Entry Points
- `contents/ui/main.qml`: the widget entry point (loaded by Plasma).
- `contents/code/add-icon.sh <in> <out.png>`: the Add-icon dialog calls this to crop an image to its visible area.
- `contents/code/rgb-live.py <in> <out.webp> [height]`: the Add-icon dialog calls this when "Live RGB" is ticked. It can also be run by hand.
- `contents/code/thumbs.sh <icon dir> <size>`: thumbnail cache, run by main.qml with each icon check.
- `node .test/test_js.mjs`, `sh .test/test_thumbs.sh`: tests.

## Script Relationships
- main.qml and configGeneral.qml import `upower.js` (device parsing, slug/shq helpers). main.qml also imports `charge.js` (estimates).
- main.qml runs shell commands through `P5Support.DataSource` (engine "executable"): `upower --dump` plus sysfs status, `ls` of the icon dir, and `sqlite3` reads and batched writes.
- AddIconWindow.qml (opened from configGeneral) runs `add-icon.sh` or `rgb-live.py` and writes into `~/.local/share/battery-plus/icons/`.
- Settings are passed through `Plasmoid.configuration` (schema in main.xml). `curveReset` is a one-shot signal from the settings page to main.qml.

## Key Functions
See [docs/](docs/index.md) for full lists. Highlights:
- upower.js: `parse(text, overrides, laptopLabel)`, `nameMap()`, `cleanName()`, `slug()`, `shq()`
- charge.js: `mult()`, `learnStep()`, `learnDrop()`, `plan()`, `planDown()`, `etaFromPlan()`, `closestSet()`, `format()`
- main.qml: `parse()`, `trackCharging()`, `chargeInfo()`, `decideSet()`, `flushSql()`, `writeReadme()`, `customIconFor()`

## Configuration
- Widget settings: `contents/config/main.xml` (group General: selectedDevices, listMode, orientation, icon/font/gauge options, typeOverrides, time display, detectBatterySets, …)
- Data dir: `~/.local/share/battery-plus/` (`batteryplus.db` SQLite with the curves, profiles, last, pending, rechargeable and steps tables; `icons/` with original/ (full resolution), <size>/ thumbnail folders and a generated README.txt)
- Hidden `demoFile`: path to a saved `upower --dump` (plus optional ##SYSFS lines) to show instead of live data.
- No env vars and no secrets.

## Commands Reference
```bash
kpackagetool6 -t Plasma/Applet -i .        # install
kpackagetool6 -t Plasma/Applet -u .        # update after edits
plasmawindowed org.kde.plasma.batteryplus  # run in a window (QML errors print here)
zip -r ../battery-plus.plasmoid metadata.json contents LICENSE README.md  # package
node .test/test_js.mjs && sh .test/test_thumbs.sh   # tests
```

## Menu / UI Order
Full view top bar: device picker button, then the "Battery Plus" title (optional), with ⚙ on the right. Compact view: device tiles (icon, name, %). Hover opens the device picker dropdown, and ⚙ toggles list mode. Settings page (General): New devices (auto-show), Show: (title, names, icons, % , gauge), device selection, Rename devices…, type overrides, layout (arrange: vertical / horizontal / grid, % position, size), icons (generic/custom, open folder, Add custom icon…), fonts, gauge, time to full/left, battery sets, curve reset.

## License & Dependency Summary
Project: GPL-3.0-or-later. Runtime deps (system tools, not bundled): Plasma/Qt (LGPL/GPL), upower (GPL-2.0+), sqlite3 (public domain), ffmpeg (LGPL-2.1+/GPL), numpy/scipy/pillow/scikit-image (BSD/MIT-CMU). All are GPL-3.0 compatible. The full breakdown is in `.licenses-used.md` (not committed). No borrowed code was found.

## What Works
- Device parsing including level-only devices, wired/wireless dedup, identical-device serial tags, and the sysfs state fallback
- Learned median per-1% curves, battery-set matching, SQLite batched writes
- The JS libraries are covered by unit tests

## What Doesn't / Known Issues
- Don't put a Repeater directly in Kirigami.FormLayout for lists that change while the page is open: the form appends late items at the end. Wrap them in one ColumnLayout.
- QML files have no automated tests (they need a Plasma runtime). Test them by hand with `plasmawindowed`.
- Charge profiles exist only for Sony WH-1000XM5/6 and G502 X.
- The `chargeCurves` config entry is legacy (1.19–1.20). It is kept only for migration.

## External Dependencies & APIs
upower CLI (device data), `/sys/class/power_supply/*/status`, sqlite3 CLI, ffmpeg, Python scientific stack.

## Recent Changes
- 2026-12-22 (v1.56): Usage scaling of the time left (`adaptToUsage`, default true, checkbox "Adjust time left to current usage" under Show time left). On each timed discharge drop, `Charge.loadRatio(med, rate, pLow, pHigh, minutes)` = actual / curve-expected time (clamped 0.25-4, needs 3+ learned steps). `Charge.nextLoad()` smooths it into `tr.load` (geometric mean). The plan is scaled with `Charge.scalePlan(plan, load)`, and the 1% estimate walks `elapsed / load`. The tooltip shows "usage ×1.5" (= 1/load) when it's off by 15% or more. Session-only: the track and its load reset on disconnect or charge. The learned curve itself is unchanged (it stays the median of normal use).
- 2026-12-22 (v1.55): Timing runs only from one registered % change to the next. `resumeTrack()` picks a timer up from the `last` table only the first time a device is seen in a widget session (a Plasma restart) and only when the level is unchanged (`seenThisSession`). A device that disconnects and reconnects starts timing at its next change. Cause: the DualSense learned 92.5 min per 1% for 75 -> 65 because it was disconnected in between and the reconnect resumed the old timer. New `Charge.plausible(med, perPct)` (`IMPLAUSIBLE_FACTOR` 8 x the median over all learned steps, once 3+ are known) gates learning for both charge and discharge. The bad 65-74 rows were removed from the user's DB (backup in ~/battery-plus-backup-2026-12-18/batteryplus-before-dualsense-cleanup-*.db).
- 2026-12-22 (v1.55): Fix: the DualSense (reports 5, 15, 25 …) showed "0%" with 1 h 11 min left after 1.5 h at 5%. Cause: interpolateDown had no lower limit (floor max(0, p-step+1)), and the time left was computed from the reported level, not the estimate. New `Charge.walkDown()` returns {q, e} with a floor of 1%; main.qml computes leftMin from `planDown(w.q)` + `etaFromPlan(pl, w.e)`, so the shown % and time agree. Devices detected as 1% steps never get the estimate. Follow-up the same day: at the lowest level with no real step below it (p - step < 0, e.g. DualSense 5%) walkDown returns the reported value, so the widget shows "5%" and the normal time left. Any device that reports in coarser steps gets the estimate, whatever the offset: the DualSense (45, 35, 25, 15, 5) counts as 10% steps like the XM3 (100, 90, 80 …).
- 2026-12-21 (v1.55): Timing stays as before: read the level on connect, time until the next drop. A device that reads 100% when it connects (not charging) starts timing right away, so a step device like the XM3 also learns 100 -> 90. Safety net in `Charge.addSample()`: when a step has 3 or more samples, a new one above 4x the median (`OUTLIER_FACTOR`) is rejected, for a mouse that sleeps while still listed through its receiver. An "active time only" version (pausing timers, a `last.seen` column) was tried the same day and reverted at the user's request. The column was dropped from the user's DB.
- 2026-12-21 (v1.55): Checkbox "Estimate every 1% for devices that report in 10% or 5% steps" (`estimateSteps`, default true, under "Gauge changes every") for devices like the WH-1000XM3. `Charge.detectStep(levels, drops)`: any level that isn't a multiple of 5, or any drop under 5 → 1; two connected drops of exactly 10 → 10 (5 → 5); otherwise 0 = not sure. Only drops between two polls less than 60 s apart count (`stepObs`), so a big drop after a reconnect doesn't make a device a "step device". It's stored in the `steps` table. Between reports, `interpolateDown/Up()` walk the elapsed time through the learned curve, capped at the next real step (99 when charging), shown as "~87%". Tracking always uses the reported level (`d.reportedPercent`). Replaced an earlier dropdown (`percentResolution`) the same day; that dropdown was never released.
- 2026-12-21: Hidden setting `demoFile` (main.xml, no UI). When set, `upowerCmd` reads that saved upower dump instead of live data, for screenshots and testing. Set it only in the plasmawindowed config (~/.config/plasmawindowedrc, [Applets][4][Configuration][General]). Don't commit demo dumps with real serials/MACs.
- 2026-12-21 (v1.54): Fix: spaces couldn't be typed in Rename devices. Cause: the TextField `text` was bound to `nameFor()`, and each key press saved a trimmed name that the binding wrote back, removing the trailing space just typed. The field is now filled once (`Component.onCompleted`). Verified by typing "My mouse 2" key by key in the qml6 harness.
- 2026-12-21 (v1.53): Fix: the DualSense rename field appeared under "Device types". Cause: Kirigami.FormLayout puts items a Repeater creates later at the end of the form, and the DualSense (last device, and/or reconnecting) landed after the type combos. The rename fields and the type combos are now each one ColumnLayout of RowLayouts (label + field). The rename list uses `namesWhenOpened` (a snapshot taken on open), so typing doesn't rebuild it. Verified with a qml6 offscreen harness that dumps item positions (scratchpad).
- 2026-12-21 (v1.53): Fix: the DualSense was missing from Rename devices / Device types. Cause: the settings page read `upower` only once when opened, and a sleeping or reconnecting controller isn't listed then. The page now re-reads every 5 s (Timer → `lister`) and only replaces `foundDevices` when the device set changes, so fields keep the cursor. The rename list (`renameList`) also shows renamed devices that are not connected.
- 2026-12-21 (v1.53): "Rename devices…" button (settings, Device names section) shows a name field per connected device. Stored in `deviceNames` as "<device id>=<name>", parsed by `Upower.nameMap()`. main.qml `parse()` replaces `d.name` (keeps `d.origName`). Icon lookup and rated times use `d.baseName`, so renaming doesn't break custom icons, rated estimates or learned curves (keyed by id). The widget size follows the label widths, so it adjusts to new names. Sorting uses the new name.
- 2026-12-21 (v1.53): Fix: wasted space right of short device names in grid and horizontal layouts. Cause: every tile reserved the widest text in the whole widget (`tileGrid.maxTextW`). Text width is now shared per column (`tileGrid.colTextWs`, `colOf(i)`), each tile's `Layout.preferredWidth` = `inner.tileWFor(column text width)`, and the auto width `inner.colsW` = sum of the column widths. Vertical mode (one column) is unchanged.
- 2026-12-21 (v1.53): Icon thumbnail cache. The cropper (and Live RGB) save full resolution in icons/original/. New contents/code/thumbs.sh builds icons/<size>/<name>.png (fit inside, never enlarged, rebuilt when the source is newer, stale ones removed). New setting `iconResolution` (0 = Original, 64…8192, default 512) as an "Icon resolution" dropdown under "Use custom images". Size folders are created only on Apply (`applyIconResolution()` → thumbs.sh --apply, which removes other size folders and rebuilds). Routine checks only update an existing folder. Images already within the size get no copy, so the original is used (8192 only thumbnails images larger than 8192). `customIconFor()` looks in <size>/ → original/ → top folder. Hand-placed top-level images keep working. Test: .test/test_thumbs.sh.
- 2026-12-21 (v1.53): "Arrange devices" has a third option, Grid (`orientation` = 2). Columns = ceil(sqrt(n)) (at most n), rows = ceil(n / columns), filled row by row: 2 devices give 2x1, 3-4 give 2x2, 5-6 give 3x2, 7-9 give 3x3, 10-12 give 4x3. `root.grid/gridCols/gridRows`, and inner.fullW/fullH size the widget to the grid. List mode stays a vertical list.
- 2026-12-21 (v1.53): New setting "New devices: Show automatically when they connect" (`autoAddDevices`, default on). Every device that connects (it wasn't in the previous upower check), new or known, is added to `selectedDevices`. An unticked device stays hidden until it disconnects and shows again on its next connect. Devices already connected when the widget starts count as connecting too (so a device connected before login/restart is shown). Unticking lasts until disconnect or Plasma restart. An earlier "keep selection at startup" rule hid a DualSense that was connected before a restart, so it was removed. `noteNewDevices()` in main.qml with in-memory `presentIds`. A first version (tick only never-seen devices via `knownDevices`/`hasHistory`) was replaced at the user's request.
- 2026-12-21 (v1.53): The Add custom icon cropper accepts AVIF. FFmpeg 9 exposes AVIF alpha as a separate stream, so `alphaextract,bbox` failed and the image went uncropped. add-icon.sh now converts .avif/.AVIF to a temp PNG first (mktemp, removed by trap) and then crops as usual. Tested: transparent AVIF crops correctly, uppercase extension, PNG unchanged, broken file gives an error, no temp files left.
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
