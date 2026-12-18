# contents/code/charge.js
**Purpose:** Time-to-full and time-left estimator. It uses a Li-ion taper model and learned per-1% median timings.
**How to run:** Imported by main.qml. Tested by `node .test/test_js.mjs`.
**Dependencies:** none.
## Functions
- `mult(p)`: taper multiplier (1 below 80%, rising linearly to 4 at 100%). `FULL_UNITS` = sum over 0..99.
- `profileRate(name)` / `dischargeProfileRate(name)`: rated rates for known devices (min per %).
- `remaining(p, rate)`, `measuredRate(steps)`, `dischargeRate(steps)`: model-based helpers.
- `format(min, mode)`: 0 auto, 1 h+m, 2 hours, 3 days+hours.
- `emptyCurve()`, `decode(str)`, `encode(curve)`: a curve is 100 arrays of samples, stored as "a/b,c,,…".
- `addSample(arr, v)`: pushes the value if it differs from the last one and caps at `MAX_SAMPLES` (7). Returns whether anything changed.
- `median(arr)`, `medians(curve)`, `medRate(med)`, `avgKnown(med)`, `known(med)`
- `learnStep(curve, p0, p1, min)`: records charge steps (a multi-% jump is split by taper weight). `learnDrop(curve, pLow, pHigh, min)` does the same for discharge.
- `plan(p, med, fallbackRate)` / `planDown(...)`: run once per % change and return `{current, after}`, or null when there is no data. `etaFromPlan(pl, elapsed)` is the cheap per-poll countdown.
- `setDistance(session, med)`, `closestSet(session, sets)`: battery-set matching (mean |log ratio|, limit `MATCH_LIMIT`=ln 1.35 after `MATCH_SAMPLES`=3).
## Change history
- 2026-12-18: documented and tested.
