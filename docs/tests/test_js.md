# .test/test_js.mjs
**Covers:** charge.js (usage scaling loadRatio/nextLoad/scalePlan, plausible, addSample outlier guard, detectStep with connected drops, interpolateDown/Up, taper, profiles, format, encode/decode, samples, median, learnStep, plan/planDown/eta, closestSet) and upower.js (parse with a sysfs fallback and type override, slug, cleanName, shq, nameMap).
**Run:** `node .test/test_js.mjs` (Node 18+). No fixtures. The upower dump is inline.
**Pass:** each test prints `ok - ...`, then `16 tests passed` with exit code 0. **Fail:** an AssertionError and a non-zero exit code.
**How it loads QML libs:** strips `.pragma library` and evaluates the file with `new Function`.
