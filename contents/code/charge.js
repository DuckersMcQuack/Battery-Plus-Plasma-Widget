.pragma library
// SPDX-FileCopyrightText: 2026 duckers
// SPDX-License-Identifier: GPL-3.0-or-later
// Charge-time estimator.
// Li-ion batteries charge at a steady rate (constant current) to about 80%,
// then slow down (constant voltage / taper). We model the time each 1% takes as
//   rate * mult(p)   where mult = 1 below 80% and rises linearly to TAPER at 100%.
// "rate" (minutes per % in the steady part) is measured live while charging,
// remembered per device, or taken from a known profile before any measurement.

var TAPER_START = 80
var TAPER = 4            // the last 1% takes ~4x as long as a 1% step below 80%

function mult(p) { return p < TAPER_START ? 1 : 1 + (TAPER - 1) * (p - TAPER_START) / (100 - TAPER_START) }

// sum of mult over 0..99 -> converts a rated full-charge time into a rate
var FULL_UNITS = (function () { var s = 0; for (var p = 0; p < 100; p++) s += mult(p); return s })()

// rated full charge times (minutes, 0 -> 100%)
var profiles = [
    { match: /wh-?1000xm6/i, minutes: 210 },   // Sony: approx. 3.5 h
    { match: /wh-?1000xm5/i, minutes: 210 },
    { match: /g502 ?x/i,     minutes: 120 },   // reviews: "a couple of hours"
]
function profileRate(name) {
    for (var i = 0; i < profiles.length; i++) if (profiles[i].match.test(name)) return profiles[i].minutes / FULL_UNITS
    return 0
}

// minutes from p% to 100% at a given steady-part rate
function remaining(p, rate) {
    var m = 0
    for (var q = Math.max(0, Math.floor(p)); q < 100; q++) m += rate * mult(q)
    return m
}

// steps: [{p, t}] — times (ms) at which the percentage changed while charging.
// Returns the steady-part rate (min per %) from the most recent steps, or 0.
function measuredRate(steps) {
    if (steps.length < 2) return 0
    var used = steps.slice(-6), sum = 0, n = 0
    for (var i = 1; i < used.length; i++) {
        var dp = used[i].p - used[i - 1].p
        if (dp <= 0) continue
        var units = 0
        for (var q = used[i - 1].p; q < used[i].p; q++) units += mult(q)
        sum += (used[i].t - used[i - 1].t) / 60000 / units
        n++
    }
    return n ? sum / n : 0
}

// mode: 0 auto (45m / 3h 20m / 2d 4h), 1 hours+minutes (52h 10m),
//       2 hours (52 hours), 3 days+hours (2 days 4 hours)
function format(min, mode) {
    min = Math.round(min)
    if (min < 1) return "<1m"
    var h = Math.floor(min / 60), mm = min % 60, d = Math.floor(h / 24), hh = h % 24
    function pl(n, w) { return n + " " + w + (n === 1 ? "" : "s") }
    switch (mode || 0) {
    case 1: return h > 0 ? h + "h " + (mm < 10 ? "0" : "") + mm + "m" : mm + "m"
    case 2: return h > 0 ? pl(Math.round(min / 60), "hour") : pl(mm, "minute")
    case 3: return d > 0 ? pl(d, "day") + (hh ? " " + pl(hh, "hour") : "")
                         : h > 0 ? pl(h, "hour") + (mm ? " " + pl(mm, "minute") : "") : pl(mm, "minute")
    default:
        if (min < 60) return mm + "m"
        if (h < 24) return h + "h " + (mm < 10 ? "0" : "") + mm + "m"
        return d + "d " + hh + "h"
    }
}

// ---------------- learned per-percent time curve ----------------
// For every 1% step (q% -> q+1%) we keep the last MAX_SAMPLES timings (minutes).
// The value used for a step is the MEDIAN of its samples, so one odd charge
// doesn't skew it. Each charge fills in whichever steps it passes through:
// 12->80% one day and 5->90% the next together cover 5->90%.
var MAX_SAMPLES = 7
var OUTLIER_FACTOR = 4   // reject a timing above 4x the step median (sleep/idle gaps)

function emptyCurve() { var a = []; for (var i = 0; i < 100; i++) a.push([]); return a }

// stored as "s1/s2/s3,s1/s2,,..." (100 steps, samples separated by "/")
function decode(str) {
    var a = emptyCurve()
    if (!str) return a
    var steps = String(str).split(",")
    for (var i = 0; i < 100 && i < steps.length; i++) {
        if (!steps[i] || steps[i] === "0") continue
        var ss = steps[i].split("/")
        for (var j = 0; j < ss.length; j++) { var v = parseFloat(ss[j]); if (v > 0) a[i].push(v) }
    }
    return a
}
function encode(curve) {
    var out = []
    for (var i = 0; i < 100; i++) out.push(curve[i].map(function (v) { return v.toFixed(2) }).join("/"))
    return out.join(",")
}

// add a timing to one step; skipped (returns false) if it equals the last stored
// timing for that step, so the file is only rewritten when something new was learned
function addSample(arr, v) {
    v = Math.round(v * 100) / 100
    if (v <= 0) return false
    if (arr.length && Math.abs(arr[arr.length - 1] - v) < 0.005) return false
    // Outlier guard: a timing far above the usual one for this step is
    // almost always idle/sleep time that slipped through. Skip it.
    if (arr.length >= 3) {
        var s = arr.slice().sort(function (a, b) { return a - b })
        var m = s[Math.floor(s.length / 2)]
        if (m > 0 && v > OUTLIER_FACTOR * m) return false
    }
    arr.push(v)
    if (arr.length > MAX_SAMPLES) arr.shift()
    return true
}

function median(arr) {
    if (!arr.length) return 0
    var s = arr.slice().sort(function (x, y) { return x - y })
    var m = s.length >> 1
    return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2
}
// medians for all 100 steps (0 = never seen); recomputed only when a step is learned
function medians(curve) { var out = []; for (var i = 0; i < 100; i++) out.push(median(curve[i])); return out }

// percentage went from p0 to p1 in `minutes`; a multi-% jump is split by the taper model
function learnStep(curve, p0, p1, minutes) {
    if (p1 <= p0 || minutes <= 0) return false
    var units = 0
    for (var q = p0; q < p1; q++) units += mult(q)
    var changed = false
    for (var q2 = p0; q2 < p1 && q2 < 100; q2++) changed = addSample(curve[q2], minutes * mult(q2) / units) || changed
    return changed
}

// A timing (minutes per 1%) far above the device's usual one, compared with the median over all its
// learned steps, is idle/off time (e.g. a controller left disconnected while counted), not real drain.
var IMPLAUSIBLE_FACTOR = 8
function plausible(med, perPct) {
    var k = []
    for (var q = 0; q < med.length; q++) if (med[q] > 0) k.push(med[q])
    if (k.length < 3) return true                     // too little learned to judge
    k.sort(function (a, b) { return a - b })
    return perPct <= IMPLAUSIBLE_FACTOR * k[Math.floor(k.length / 2)]
}

// steady-part rate implied by the learned steps (min per % before taper), or 0
function medRate(med) {
    var sum = 0, n = 0
    for (var q = 0; q < 100; q++) if (med[q] > 0) { sum += med[q] / mult(q); n++ }
    return n ? sum / n : 0
}
function known(med) { var n = 0; for (var q = 0; q < 100; q++) if (med[q] > 0) n++; return n }

// time of one step: learned median, or model from the learned/fallback rate
function stepTime(med, q, rate) { return med[q] > 0 ? med[q] : (rate > 0 ? rate * mult(q) : -1) }

// Done once per % change: { current: minutes for the step we're in, after: minutes for all later steps }
function plan(p, med, fallbackRate) {
    var rate = medRate(med) || fallbackRate
    var cur = stepTime(med, p, rate)
    if (cur < 0) return null
    var after = 0
    for (var q = p + 1; q < 100; q++) { var s = stepTime(med, q, rate); if (s < 0) return null; after += s }
    return { current: cur, after: after }
}
// cheap per-poll countdown: subtract the time already spent in the current step
function etaFromPlan(pl, elapsedInStep) {
    if (!pl) return -1
    return pl.after + Math.max(pl.current * 0.1, pl.current - elapsedInStep)
}

// ---------------- discharging ----------------
// Same storage (array[100] of samples, median per step), but no taper model:
// step q = time for the drop from (q+1)% to q%.
var dischargeProfiles = [
    { match: /wh-?1000xm6/i, hours: 30 },   // Sony: up to 30 h with noise cancelling on
    { match: /wh-?1000xm5/i, hours: 30 },
]
function dischargeProfileRate(name) {
    for (var i = 0; i < dischargeProfiles.length; i++) if (dischargeProfiles[i].match.test(name)) return dischargeProfiles[i].hours * 60 / 100
    return 0
}
// percentage dropped from pHigh to pLow in `minutes`
function learnDrop(curve, pLow, pHigh, minutes) {
    if (pHigh <= pLow || minutes <= 0) return false
    var each = minutes / (pHigh - pLow), changed = false
    for (var q = pLow; q < pHigh && q < 100; q++) changed = addSample(curve[q], each) || changed
    return changed
}
function dischargeRate(steps) {         // min per % from recent drops (steps: [{p,t}], p decreasing)
    if (steps.length < 2) return 0
    var a = steps[Math.max(0, steps.length - 6)], b = steps[steps.length - 1]
    var dp = a.p - b.p
    return dp > 0 ? (b.t - a.t) / 60000 / dp : 0
}
function avgKnown(med) { var s = 0, n = 0; for (var q = 0; q < 100; q++) if (med[q] > 0) { s += med[q]; n++ } return n ? s / n : 0 }
// once per % change: time for the drop we're in now, and for all drops below it
function planDown(p, med, fallbackRate) {
    if (p <= 0) return { current: 0, after: 0 }
    var rate = avgKnown(med) || fallbackRate
    function st(q) { return med[q] > 0 ? med[q] : (rate > 0 ? rate : -1) }
    var cur = st(p - 1)
    if (cur < 0) return null
    var after = 0
    for (var q = 0; q < p - 1; q++) { var s = st(q); if (s < 0) return null; after += s }
    return { current: cur, after: after }
}

// ---------------- usage (load) scaling ----------------
// The learned curve is the device's normal drain. During a session, each timed drop is compared with
// what the curve expected for the same steps: ratio = actual / expected (0.5 = draining twice as fast,
// e.g. gaming with rumble or loud music). The remaining time is multiplied by the smoothed ratio,
// like a laptop's or Steam Deck's "time left" following the current load.
function loadRatio(med, rate, pLow, pHigh, minutes) {
    var exp = 0
    for (var q = pLow; q < pHigh; q++) {
        var t = med[q] > 0 ? med[q] : rate
        if (!(t > 0)) return 0
        exp += t
    }
    if (exp <= 0 || minutes <= 0) return 0
    return Math.min(4, Math.max(0.25, minutes / exp))
}
// smoothed (geometric mean of the old factor and the new ratio), so one odd drop doesn't swing it
function nextLoad(prev, ratio) {
    if (!(ratio > 0)) return prev > 0 ? prev : 1
    if (!(prev > 0)) return ratio
    return Math.sqrt(prev * ratio)
}
function scalePlan(pl, f) { return pl ? { current: pl.current * f, after: pl.after * f } : pl }

// ---------------- battery sets (several discharge curves per device) ----------------
// Devices with replaceable batteries (e.g. AA in Xbox controllers) drain very
// differently depending on the cells. Each discharge session collects its first
// few timed drops, then is matched to the stored set with the most similar timing,
// or starts a new set if none is close.
var MATCH_SAMPLES = 3            // timed drops needed before deciding
var MATCH_LIMIT = Math.log(1.35) // a set "matches" if timings are within ~35% on average

// session: [{q, v}] (step index, minutes) ; med: medians of one set
function setDistance(session, med) {
    var sum = 0, n = 0
    for (var i = 0; i < session.length; i++) {
        var m = med[session[i].q]
        if (m > 0) { sum += Math.abs(Math.log(session[i].v / m)); n++ }
    }
    if (n >= 2) return sum / n
    // no overlap in percent range: compare average speed instead
    var avg = avgKnown(med)
    if (!avg) return Infinity
    var s = 0
    for (var j = 0; j < session.length; j++) s += session[j].v
    return Math.abs(Math.log((s / session.length) / avg))
}
// sets: { id: {med} } -> { id, dist } of the closest set (id -1 if none)
function closestSet(session, sets) {
    var best = { id: -1, dist: Infinity }
    for (var id in sets) {
        var d = setDistance(session, sets[id].med)
        if (d < best.dist) best = { id: parseInt(id), dist: d }
    }
    return best
}

// ---------------- devices that report in steps (e.g. 100, 90, 80 ...) ----------------
// Some devices (many Bluetooth headphones) only send their level every 10% (or 5%).
// The percentages in between are estimated from the learned per-1% curve.

// step size from the distinct levels a device has reported: 10, 5, 1, or 0 = not sure yet
function detectStep(values, drops) {
    // values: distinct levels reported. drops: sizes of the % drops seen between two polls while the
    // device stayed connected (a drop over a disconnect, e.g. headphones used elsewhere, isn't passed in).
    var i
    for (i = 0; i < values.length; i++) if (values[i] % 5 !== 0) return 1   // any in-between value: normal device
    drops = drops || []
    var n10 = 0, n5 = 0
    for (i = 0; i < drops.length; i++) {
        if (drops[i] < 5 || drops[i] % 5 !== 0) return 1                  // a small drop: normal device
        if (drops[i] === 10) n10++
        else if (drops[i] === 5) n5++
        // a bigger connected drop (20, 30 ...) proves nothing either way
    }
    if (n5 >= 2) return 5
    // any offset: WH-1000XM3 reports 100, 90, 80 ..., the DualSense 45, 35, 25, 15, 5
    if (n10 >= 2) return 10
    return 0                                                              // not sure yet
}

// discharging: reported p%, `elapsed` minutes since it was reported. Walk down the learned
// per-step times (med[q] = time for (q+1)% -> q%, or `rate` where not learned yet), but never
// past the device's next real step (p - step + 1).
function walkDown(p, step, med, rate, elapsed) {
    // the lowest level with no real step below it (DualSense 5%): no lower step to estimate towards, show it as reported
    if (p - step < 0) return { q: p, e: elapsed }
    var q = p, e = elapsed, floor = Math.max(1, p - step + 1)
    while (q > floor) {
        var t = med[q - 1] > 0 ? med[q - 1] : rate
        if (!(t > 0) || e < t) break
        e -= t; q--
    }
    return { q: Math.min(q, p), e: e }   // e = minutes already spent in the step q -> q-1
}
function interpolateDown(p, step, med, rate, elapsed) { return walkDown(p, step, med, rate, elapsed).q }

// charging: same upwards, using the charge curve and its taper model (stepTime); never shows 100
function interpolateUp(p, step, med, rate, elapsed) {
    var q = p, e = elapsed, ceil = Math.min(99, p + step - 1)   // only the device itself says "full"
    while (q < ceil) {
        var t = stepTime(med, q, rate)
        if (!(t > 0) || e < t) break
        e -= t; q++
    }
    return q
}
