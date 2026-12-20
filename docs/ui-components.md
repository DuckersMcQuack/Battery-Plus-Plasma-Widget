# UI components and config
- **DeviceTile.qml**: one device: icon, name, % and state, laid out by orientation and % position.
- **DeviceIcon.qml**: shows the custom image when available, otherwise a themed icon.
- **BatteryGauge.qml**: battery fill drawing with a step size of 1/5/10%.
- **configGeneral.qml**: settings page. Functions: `loadFonts`, `famIndex`, `fontLabel`, `overrideFor(name)`, `setOverride(name, type)`, `openAddIcon()`.
- **AddIconWindow.qml**: dialog to pick a device and an image. Functions: `start()`, `useUrl(u)`, `save()` (runs add-icon.sh or rgb-live.py).
- **config/main.xml**: kcfg schema for every setting. **config/config.qml**: registers the General page.
**How to run:** they are loaded by main.qml or the Plasma config dialog. There are no automated tests.
## Change history
- 2026-12-20 (v1.52): new `showTitle` setting (main.xml, default true) and a "Battery Plus" title checkbox in configGeneral.
- 2026-12-18 (v1.50): main.xml `showTimeLeft` default changed from false to true.
- 2026-12-18: documented.
