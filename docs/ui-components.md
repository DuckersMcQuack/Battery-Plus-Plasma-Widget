# UI components and config
- **DeviceTile.qml**: one device: icon, name, % and state, laid out by orientation and % position.
- **DeviceIcon.qml**: shows the custom image when available, otherwise a themed icon.
- **BatteryGauge.qml**: battery fill drawing with a step size of 1/5/10%.
- **configGeneral.qml**: settings page. Functions: `loadFonts`, `famIndex`, `fontLabel`, `overrideFor(name)`, `setOverride(name, type)`, `openAddIcon()`.
- **AddIconWindow.qml**: dialog to pick a device and an image. Functions: `start()`, `useUrl(u)`, `save()` (runs add-icon.sh or rgb-live.py).
- **config/main.xml**: kcfg schema for every setting. **config/config.qml**: registers the General page.
**How to run:** they are loaded by main.qml or the Plasma config dialog. There are no automated tests.
## Change history
- 2026-12-22 (v1.56): "Adjust time left to current usage" checkbox (`adaptToUsage`).
- 2026-12-21 (v1.55): `estimateSteps` checkbox (main.xml Bool, default true) under "Gauge changes every" (1% / 5% / 10%, unchanged), with a tooltip explaining detection. It replaced a short-lived "Battery percentage" dropdown. DeviceTile's % label uses `pctText` (so "~" shows).
- 2026-12-21 (v1.54): rename TextField is filled once instead of bound, so spaces can be typed.
- 2026-12-21 (v1.53): rename fields and Device types are self-contained ColumnLayouts (not Repeaters directly in FormLayout, which appended late items at the end). `namesWhenOpened` snapshot.
- 2026-12-21 (v1.53): configGeneral refreshes `foundDevices` every 5 s (only on change). `renameList` adds renamed devices that aren't connected, labelled "(not connected)".
- 2026-12-21 (v1.53): `deviceNames` (main.xml). configGeneral has a "Device names" section, a Rename devices… / Done renaming button and a TextField per device (`nameFor()`, `setName()`). Empty means the device's own name.
- 2026-12-21 (v1.53): `iconResolution` (main.xml, default 512) and an "Icon resolution" combo (Original, 64…8192) in configGeneral. AddIconWindow saves to icons/original/ and removes earlier images for the device in original/ and the top folder (never the file being added).
- 2026-12-21 (v1.53): `orientation` gets value 2 (grid). The "Arrange devices" combo has the "Grid (2×2, 3×3, …)" item.
- 2026-12-21 (v1.53): `autoAddDevices` (default true) in main.xml, with a "New devices: Show automatically when they connect" checkbox and tooltip at the top of configGeneral.
- 2026-12-21 (v1.53): AddIconWindow accepts .avif (exts list, error text, file dialog filter).
- 2026-12-20 (v1.52): new `showTitle` setting (main.xml, default true) and a "Battery Plus" title checkbox in configGeneral.
- 2026-12-18 (v1.50): main.xml `showTimeLeft` default changed from false to true.
- 2026-12-18: documented.
