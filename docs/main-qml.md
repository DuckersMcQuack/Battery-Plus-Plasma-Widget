# contents/ui/main.qml
**Purpose:** Widget root (`PlasmoidItem`). It polls upower, builds the compact and full views, learns curves, stores them in SQLite, and manages custom icons.
**How to run:** `plasmawindowed org.kde.plasma.batteryplus` after `kpackagetool6 -t Plasma/Applet -i .`
**Dependencies:** Plasma 6 QML modules, upower.js, charge.js, the DeviceTile/DeviceIcon/BatteryGauge components, and the `upower`, `sqlite3` and `xdg-open`-style shell tools.
## Functions (main)
- `refresh()`: re-runs the upower and icon-list commands.
- `parse(text)` / `inferStates(list)`: wraps `Upower.parse` and fills in missing states.
- `parseIconList`, `customIconFor(dev)`, `writeReadme()`, `openIconFolder()`: handle custom icons in the data dir.
- `parseCurveFiles(text)`: loads the curves, profiles, last and pending tables (plus legacy import).
- `sql()`, `flushSql()`, `rowSql()`, `saveSteps()`, `saveAll()`, `writeLast()`, `savePending()`: queue writes and run them as one `sqlite3` transaction.
- `trackCharging(list, now)`, `resumeTrack()`, `decideSet()`, `guessSet()`: time each % step and pick the battery set.
- `chargeInfo(dev)`, `pctText()`, `stateText()`, `iconFor()`: display strings and icons.
- `noteNewDevices(list)`: called from `parse()`. Compares with `presentIds` (the previous check) and ticks every device that has just connected, when `autoAddDevices` is on. At startup every connected device counts as connecting.
- `isSelected/isShown/toggle(id)`: device selection. `shown` (property) = selected devices sorted alphabetically by name, or the first device when nothing is selected.
## Data flow
upower + sysfs → devices → UI. % changes → curves → SQLite `~/.local/share/battery-plus/batteryplus.db`.
## Quirks
DataSource sources are de-duplicated by command string, so writes append `#timestamp` to make every command unique.
## Change history
- 2026-12-22 (v1.56): `tr.load` per discharge track, applied to leftMin and walkDown when `cfg.adaptToUsage`; `d.usage` adds "usage ×N" to the tooltip.
- 2026-12-22: `resumeTrack` only on first sighting per session with an unchanged level (`seenThisSession`); learning gated by `Charge.plausible`.
- 2026-12-21 (v1.55): discharge tracks start timing when the first reading is 100% (not charging). `stepObs` collects % drops between polls under `gapMs` (60 s) apart for `detectStep`, and `cfg.estimateSteps` switches the 1% estimate. An active-time/gap-skipping version was reverted.
- 2026-12-21 (v1.55): stepped devices: `seenLevels`, `deviceSteps` (steps table), `tr.med`/`tr.rate` saved with each plan, `d.estPercent` → `d.percent` with `percentEstimated`/`reportedPercent`. `pctText()` adds "~". DeviceTile always uses `pctText`.
- 2026-12-21: `upowerCmd` uses `cat demoFile` when the hidden `demoFile` setting is set.
- 2026-12-21 (v1.53): custom device names applied in `parse()` (`d.name`, `d.origName`). Rated-time lookups use `d.baseName`.
- 2026-12-21 (v1.53): per-column text width (`colTextWs`, `colOf()`, `tileWFor()`, `colsW`), so grid and horizontal columns are only as wide as their own longest name.
- 2026-12-21 (v1.53): icon thumbnails: `iconRes`, `thumbScript`, `lsCmd` runs thumbs.sh and lists top-level, original/ and <size>/ files, and `customIconFor()` prefers <size>/<name>.png, then original/, then the top folder. README.txt explains the folders.
- 2026-12-21 (v1.53): grid arrangement: `grid`, `gridCols`, `gridRows`, tileGrid columns/rows, auto size `fullW/fullH` from the grid.
- 2026-12-21 (v1.53): `noteNewDevices()`: devices are shown when they connect (new or known).
- 2026-12-20 (v1.52): title label "Battery Plus" in topBar after pickBtn, shown when `showTitle` is on.
- 2026-12-19 (v1.51): new `rechargeable` table and property. `decideSet()` skips matching for rechargeable devices, the swap reset keeps their set, and the set label is hidden for them. A device is marked the first time it reports Charging itself (`!stateInferred`).
- 2026-12-18 (v1.48): `shown` is sorted alphabetically by name (replaces the v1.47 selection-order sort).
- 2026-12-18 (v1.47): `shown` is sorted by `selectedDevices` order, so a reconnecting device keeps its place.
- 2026-12-18: documented.
