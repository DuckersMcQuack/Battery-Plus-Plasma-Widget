// Unit tests for the pure-JS libraries (contents/code/charge.js, upower.js).
// Run: node .test/test_js.mjs   (exit code 0 = all passed)
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import assert from "node:assert/strict";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");

// QML ".pragma library" files are plain ES5 with top-level functions/vars:
// strip the pragma and return everything as one object.
function load(name, exportsList) {
    const src = readFileSync(join(root, "contents/code", name), "utf8").replace(".pragma library", "");
    return new Function(src + "\nreturn {" + exportsList.join(",") + "}")();
}

const C = load("charge.js", ["mult", "FULL_UNITS", "profileRate", "remaining", "format", "emptyCurve",
    "decode", "encode", "addSample", "median", "learnStep", "learnDrop", "plan", "planDown",
    "etaFromPlan", "closestSet", "MAX_SAMPLES", "detectStep", "interpolateDown", "interpolateUp", "walkDown", "plausible", "loadRatio", "nextLoad", "scalePlan"]);
const U = load("upower.js", ["parse", "slug", "cleanName", "shq", "nameMap"]);

let passed = 0;
function test(name, fn) { fn(); passed++; console.log("ok -", name); }

// ---- charge.js ----
test("taper multiplier", () => {
    assert.equal(C.mult(50), 1);
    assert.equal(C.mult(100), 4);
    assert.ok(C.mult(90) > 1 && C.mult(90) < 4);
});
test("profile rate gives rated full charge time", () => {
    const r = C.profileRate("WH-1000XM6");
    assert.ok(Math.abs(C.remaining(0, r) - 210) < 0.01);
    assert.equal(C.profileRate("unknown thing"), 0);
});
test("format modes", () => {
    assert.equal(C.format(0.4), "<1m");
    assert.equal(C.format(45), "45m");
    assert.equal(C.format(200), "3h 20m");
    assert.equal(C.format(52 * 60, 0), "2d 4h");
    assert.equal(C.format(125, 1), "2h 05m");
    assert.equal(C.format(60, 2), "1 hour");
    assert.equal(C.format(52 * 60, 3), "2 days 4 hours");
});
test("encode/decode round trip", () => {
    const c = C.emptyCurve();
    c[3] = [1.5, 2.25]; c[99] = [7];
    const back = C.decode(C.encode(c));
    assert.deepEqual(back[3], [1.5, 2.25]);
    assert.deepEqual(back[99], [7]);
    assert.deepEqual(back[50], []);
});
test("addSample dedups and caps", () => {
    const a = [];
    assert.equal(C.addSample(a, 1), true);
    assert.equal(C.addSample(a, 1.001), false);
    for (let i = 2; i < 20; i++) C.addSample(a, i);
    assert.equal(a.length, C.MAX_SAMPLES);
});
test("addSample rejects idle-gap outliers", () => {
    const a = [];
    C.addSample(a, 10); C.addSample(a, 12); C.addSample(a, 11);
    assert.equal(C.addSample(a, 200), false);   // > 4x median (11): sleep gap
    assert.equal(C.addSample(a, 40), true);     // within 4x: real slower use
    const b = [5, 6];
    assert.equal(C.addSample(b, 100), true);    // < 3 samples: no basis yet
});

test("plausible filters idle-time timings", () => {
    const med = new Array(100).fill(0);
    assert.equal(C.plausible(med, 999), true);                    // nothing learned: accept
    [2.81, 2.90, 3.65, 5.30, 12.75].forEach((v, i) => med[10 * i + 5] = v);
    assert.equal(C.plausible(med, 92.52), false);                 // 75 -> 65 while disconnected
    assert.equal(C.plausible(med, 12.75), true);                  // slow but real
});

test("usage scaling (load factor)", () => {
    const med = new Array(100).fill(0); for (let q = 0; q < 100; q++) med[q] = 3;   // 3 min per 1% normally
    assert.equal(C.loadRatio(med, 0, 80, 90, 15), 0.5);           // 10% in 15 min instead of 30: 2x drain
    assert.equal(C.loadRatio(med, 0, 80, 90, 600), 4);            // capped
    assert.equal(C.loadRatio(new Array(100).fill(0), 0, 80, 90, 15), 0);   // nothing to compare with
    assert.equal(C.nextLoad(undefined, 0.5), 0.5);
    assert.ok(Math.abs(C.nextLoad(0.5, 2) - 1) < 1e-9);          // geometric smoothing
    assert.equal(C.nextLoad(0.8, 0), 0.8);
    assert.deepEqual(C.scalePlan({ current: 10, after: 100 }, 0.5), { current: 5, after: 50 });
});

test("median", () => {
    assert.equal(C.median([3, 1, 2]), 2);
    assert.equal(C.median([4, 1, 2, 3]), 2.5);
    assert.equal(C.median([]), 0);
});
test("learnStep splits a jump", () => {
    const c = C.emptyCurve();
    assert.ok(C.learnStep(c, 10, 12, 4));
    assert.deepEqual([c[10][0], c[11][0]], [2, 2]);
});
test("plan / eta with fallback rate", () => {
    const med = new Array(100).fill(0);
    assert.equal(C.plan(50, med, 0), null);
    const pl = C.plan(50, med, 1);
    assert.ok(pl.current === 1 && pl.after > 49);
    assert.ok(C.etaFromPlan(pl, 0.5) < pl.after + 1);
    assert.equal(C.etaFromPlan(null, 0), -1);
});
test("planDown", () => {
    const med = new Array(100).fill(0);
    const pl = C.planDown(10, med, 2);
    assert.deepEqual(pl, { current: 2, after: 18 });
});
test("closestSet picks nearest", () => {
    const a = new Array(100).fill(0).map((_, i) => (i < 50 ? 10 : 0));
    const b = new Array(100).fill(0).map((_, i) => (i < 50 ? 30 : 0));
    const s = [{ q: 40, v: 29 }, { q: 41, v: 31 }, { q: 42, v: 30 }];
    assert.equal(C.closestSet(s, { 1: { med: a }, 2: { med: b } }).id, 2);
});

test("detectStep", () => {
    assert.equal(C.detectStep([100], []), 0);                       // not sure yet
    assert.equal(C.detectStep([100, 90], [10]), 0);                 // one drop isn't enough
    assert.equal(C.detectStep([100, 90, 80], [10, 10]), 10);
    assert.equal(C.detectStep([100, 95, 90], [5, 5]), 5);
    assert.equal(C.detectStep([25, 15, 5], [10, 10]), 10);        // DualSense: 10% steps on the 5s
    assert.equal(C.detectStep([78], []), 1);                        // in-between value: normal device
    assert.equal(C.detectStep([100, 90, 87], [10]), 1);
    // headphones used elsewhere: 100 -> 70 -> 40 over disconnects gives no drops -> not a step device
    assert.equal(C.detectStep([100, 70, 40], []), 0);
    assert.equal(C.detectStep([100, 70, 50], [20]), 0);             // a big connected drop proves nothing
    assert.equal(C.detectStep([90, 80, 70], [10, 1]), 1);           // a 1% drop: normal device
});
test("interpolateDown stays within the step", () => {
    const med = new Array(100).fill(0); for (let q = 80; q < 90; q++) med[q] = 30;   // 30 min per % learned
    assert.equal(C.interpolateDown(90, 10, med, 0, 0), 90);
    assert.equal(C.interpolateDown(90, 10, med, 0, 65), 88);      // two steps of 30 min done
    assert.equal(C.interpolateDown(90, 10, med, 0, 10000), 81);   // never reaches the next real step (80)
    assert.equal(C.interpolateDown(90, 10, new Array(100).fill(0), 0, 500), 90);   // nothing learned: no guess
    assert.equal(C.interpolateDown(90, 10, new Array(100).fill(0), 20, 45), 88);   // fallback rate
    assert.equal(C.interpolateDown(90, 1, med, 0, 10000), 90);    // step 1: nothing to estimate
    // lowest level with no step below it (DualSense "5%"): shown as reported
    assert.equal(C.interpolateDown(5, 10, new Array(100).fill(0), 12, 90), 5);
    assert.equal(C.interpolateDown(10, 10, new Array(100).fill(0), 12, 90), 3);    // 10 -> 0 is a real step: estimated, at least 1%
    const w = C.walkDown(15, 10, new Array(100).fill(0), 12, 30);  // 2 steps of 12 min, 6 min into the third
    assert.equal(w.q, 13); assert.ok(Math.abs(w.e - 6) < 1e-9);
});
test("interpolateUp uses the charge curve", () => {
    const med = new Array(100).fill(0); for (let q = 50; q < 60; q++) med[q] = 2;
    assert.equal(C.interpolateUp(50, 10, med, 0, 5), 52);
    assert.equal(C.interpolateUp(50, 10, med, 0, 999), 59);
    assert.equal(C.interpolateUp(95, 10, med, 1, 9999), 99);      // only the device says 100
});

// ---- upower.js ----
const dump = `Device: /org/freedesktop/UPower/devices/battery_BAT0
  native-path:          BAT0
  power supply:         yes
  updated:              x (5 seconds ago)
  battery
    present:             yes
    state:               discharging
    percentage:          64%

Device: /org/freedesktop/UPower/devices/mouse_hidpp_1
  native-path:          hidpp_battery_0
  model:                Logitech G502 X PLUS
  vendor:               Logitech
  serial:               ab-12
  updated:              x (3 seconds ago)
  mouse
    present:             yes
    state:               unknown
    percentage:          80%
##SYSFS
hidpp_battery_0=Charging
`;
test("parse upower dump", () => {
    const d = U.parse(dump, ["G502 X PLUS=Keyboard"], "Laptop");
    assert.equal(d.length, 2);
    assert.equal(d[0].name, "Laptop");
    assert.equal(d[0].percent, 64);
    assert.equal(d[0].state, "Discharging");
    assert.equal(d[1].name, "G502 X PLUS");
    assert.equal(d[1].state, "Charging");          // from sysfs fallback
    assert.equal(d[1].type, "Keyboard");           // override
    assert.equal(d[1].detectedType, "Mouse");
});
test("slug / cleanName / shq", () => {
    assert.equal(U.slug("G502 X PLUS"), "g502-x-plus");
    assert.equal(U.cleanName("Sony Interactive Entertainment Wireless Controller", ""), "Wireless Controller");
    assert.equal(U.shq("it's"), "'it'\\''s'");
});

test("nameMap (rename devices)", () => {
    const m = U.nameMap(["serial:aa:bb:cc:dd:ee:ff=PS5 controller", "serial:x=a=b", "serial:empty=  ", "broken"]);
    assert.equal(m["serial:aa:bb:cc:dd:ee:ff"], "PS5 controller");   // IDs with ":" kept whole
    assert.equal(m["serial:x"], "a=b");                              // split at the first "="
    assert.equal(m["serial:empty"], undefined);                       // empty name = no rename
    assert.equal(Object.keys(m).length, 2);
    assert.deepEqual(U.nameMap(undefined), {});
});

console.log(`\n${passed} tests passed`);
