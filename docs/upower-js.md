# contents/code/upower.js
**Purpose:** Parses `upower --dump` (plus an optional `##SYSFS` section) into device objects. Shared by main.qml and configGeneral.qml.
**How to run:** Imported by QML (`import "../code/upower.js" as Upower`). Tested by `node .test/test_js.mjs`.
**Dependencies:** none.
## Functions
- `parse(text, overrides, laptopLabel) -> [device]`: splits the dump into `Device:` blocks. It skips DisplayDevice, line-power and non-present devices. It maps the type (`typeMap`, overridable by `"Name=Type"` strings), handles level-only devices (`levelPercent`), falls back to the sysfs status when the state is missing, and parses upower's time to full and `ageSec`. It dedups by serial or by name (keeping the freshest entry, or the charging one) and appends the last 4 serial characters to identical names. Device fields: id, path, name, baseName, serial, detectedType, type, percent, levelOnly, level, state, upowerTtf, ageSec.
- `nameMap(list)`: turns "Rename devices" entries `["<id>=<name>"]` into `{id: name}`. Splits at the first "=" and ignores empty names.
- `cleanName(model, vendor)`: strips the vendor or a known brand prefix.
- `slug(t)`: file-name-safe lowercase slug.
- `shq(t)`: single-quote escape for shell.
## Data flow
Shell stdout → device array → main.qml model.
## Quirks
Sony/Nintendo controllers often report state `unknown`, so the sysfs fallback is needed. Placeholder percentages are marked "(should be ignored)".
## Change history
- 2026-12-21 (v1.53): `nameMap()` added (tested).
- 2026-12-18: documented and tested.
