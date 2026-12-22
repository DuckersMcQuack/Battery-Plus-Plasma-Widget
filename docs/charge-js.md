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
- `addSample(arr, v)`: pushes the value if it differs from the last one and caps at `MAX_SAMPLES` (7). With 3 or more samples, rejects a value above `OUTLIER_FACTOR` (4) x the median (idle/sleep time that slipped through). Returns whether anything changed.
- `median(arr)`, `medians(curve)`, `medRate(med)`, `avgKnown(med)`, `known(med)`
- `learnStep(curve, p0, p1, min)`: records charge steps (a multi-% jump is split by taper weight). `learnDrop(curve, pLow, pHigh, min)` does the same for discharge.
- `plan(p, med, fallbackRate)` / `planDown(...)`: run once per % change and return `{current, after}`, or null when there is no data. `etaFromPlan(pl, elapsed)` is the cheap per-poll countdown.
- `setDistance(session, med)`, `closestSet(session, sets)`: battery-set matching (mean |log ratio|, limit `MATCH_LIMIT`=ln 1.35 after `MATCH_SAMPLES`=3).
## Functions (stepped devices)
- `detectStep(values, drops)`: 1 if a level isn't a multiple of 5 or a drop is under 5; 10/5 after two connected drops of exactly 10/5; else 0 (not sure). `drops` only holds drops seen between polls while connected.
- `interpolateDown(p, step, med, rate, elapsed)`: estimated % while discharging, never below p - step + 1.
- `interpolateUp(p, step, med, rate, elapsed)`: estimated % while charging (taper model), at most p + step - 1 and never 100.

## Change history
- 2026-12-22 (v1.56): `loadRatio`, `nextLoad`, `scalePlan` for usage scaling of the time left.
- 2026-12-22: `plausible(med, perPct)`: rejects timings above 8x the median of all learned steps (needs 3+).
- 2026-12-22: `walkDown(p, step, med, rate, elapsed)` → {q, e}, floor 1%; returns p unchanged when p - step < 0 (lowest level, e.g. DualSense 5%); interpolateDown wraps it.
- 2026-12-21 (v1.55): addSample outlier guard; detectStep uses connected drops (a reconnect drop no longer makes a step device).
- 2026-12-21 (v1.55): detectStep / interpolateDown / interpolateUp (tested).
- 2026-12-18: documented and tested.
