// SPDX-FileCopyrightText: 2026 duckers
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtCore
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.ksvg as KSvg
import org.kde.plasma.components as PC
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support
import "../code/upower.js" as Upower
import "../code/charge.js" as Charge

PlasmoidItem {
    id: root
    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 6
    // on the desktop we draw our own background, sized exactly to the devices
    readonly property bool onDesktop: Plasmoid.formFactor === PlasmaCore.Types.Planar
    Plasmoid.backgroundHints: onDesktop ? PlasmaCore.Types.NoBackground : PlasmaCore.Types.DefaultBackground

    readonly property bool horizontal: Plasmoid.configuration.orientation === 1
    // grid: smallest square that fits the shown devices (1-4 -> 2x2, 5-9 -> 3x3, ...),
    // filled row by row; a single row when that is enough (2 devices side by side)
    readonly property bool grid: Plasmoid.configuration.orientation === 2
    readonly property int gridSide: Math.max(1, Math.ceil(Math.sqrt(shown.length)))
    readonly property int gridCols: Math.min(gridSide, Math.max(1, shown.length))
    readonly property int gridRows: Math.max(1, Math.ceil(shown.length / gridCols))

    // ---------- data (from `upower --dump`) ----------
    property var devices: []

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.upowerCmd) root.parse(data["stdout"] || "")
            else if (source === root.lsCmd) root.parseIconList(data["stdout"] || "")
            else if (source === root.openCmd) Qt.openUrlExternally(root.iconDirUrl)
            else if (source === root.loadCurvesCmd) root.parseCurveFiles(data["stdout"] || "")
            else if (source.indexOf(" --apply ") !== -1) root.refresh()          // thumbnails rebuilt: show them
            disconnectSource(source)
        }
    }
    // upower data + kernel battery status (fallback when upower omits the state)
    // demoFile (hidden setting, empty by default): read devices from a saved `upower --dump`
    // instead, for screenshots and testing (e.g. a device charging at 50%)
    readonly property string upowerCmd: Plasmoid.configuration.demoFile
        ? "cat " + shq(Plasmoid.configuration.demoFile) + " 2>/dev/null; true"
        : "LC_ALL=C upower --dump; echo '##SYSFS'; "
        + "for f in /sys/class/power_supply/*/status; do [ -r \"$f\" ] && d=${f%/status} && echo \"${d##*/}=$(cat \"$f\")\"; done 2>/dev/null; true"
    function refresh() {
        exec.connectSource(upowerCmd)
        if (Plasmoid.configuration.useCustomIcons) exec.connectSource(lsCmd)
    }
    Connections {
        target: Plasmoid.configuration
        function onUseCustomIconsChanged() { root.applyIconResolution() }
        function onTypeOverridesChanged() { root.refresh() }
        // only after the user picks a resolution and presses Apply are size folders made
        function onIconResolutionChanged() { root.applyIconResolution() }
    }
    function applyIconResolution() {
        if (Plasmoid.configuration.useCustomIcons)
            exec.connectSource("mkdir -p " + shq(iconDir) + " && sh " + shq(thumbScript) + " " + shq(iconDir) + " "
                               + iconRes + " --apply >/dev/null 2>&1; echo applied #" + Date.now())
        refresh()
    }

    // ---------- custom icons ----------
    // Folder: ~/.local/share/battery-plus/icons
    readonly property string iconDirUrl: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/battery-plus/icons"
    readonly property string iconDir: decodeURIComponent(iconDirUrl.toString().replace(/^file:\/\//, ""))
    // icons/original/  full-resolution images (written by the cropper)
    // icons/<size>/    thumbnail cache, one folder per resolution (thumbs.sh keeps it up to date)
    // icons/           images dropped in by hand; used like originals
    readonly property int iconRes: Plasmoid.configuration.iconResolution       // 0 = original
    readonly property string thumbScript: decodeURIComponent(Qt.resolvedUrl("../code/thumbs.sh").toString().replace(/^file:\/\//, ""))
    // routine check: thumbs.sh only updates an existing <size>/ folder (new or changed images)
    readonly property string lsCmd: "mkdir -p " + shq(iconDir) + " && cd " + shq(iconDir)
        + (iconRes > 0 ? " && sh " + shq(thumbScript) + " . " + iconRes + " >/dev/null 2>&1" : "")
        + "; for f in * original/*" + (iconRes > 0 ? " " + iconRes + "/*" : "") + "; do [ -f \"$f\" ] && echo \"$f\"; done; true"
    readonly property string openCmd: "mkdir -p " + shq(iconDir) + " && echo open"
    function openIconFolder() { writeReadmeNow(); exec.connectSource(openCmd) }
    function writeReadmeNow() { lastReadme = ""; writeReadme() }
    readonly property var imageExts: ["svg", "webp", "gif", "png", "jpg", "jpeg"]
    readonly property var typeFile: ({
        "Battery": "battery", "Mouse": "mouse", "Keyboard": "keyboard", "Headset": "headset",
        "Headphones": "headset", "Phone": "phone", "GamingInput": "gamepad",
        "Tablet": "tablet", "Pen": "pen", "UPS": "ups"
    })
    property var customFiles: ({})
    property string lastReadme: ""

    function shq(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function slug(t) { return String(t).toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "") }

    function parseIconList(text) {
        const m = {}
        for (const f of text.split("\n")) if (f.trim()) m[f.trim().toLowerCase()] = f.trim()
        customFiles = m
    }
    function customIconFor(dev) {
        // 1) this exact controller (serial)  2) device name  3) device type
        const bases = []
        if (dev.serial) bases.push(slug(dev.serial))
        bases.push(slug(dev.baseName || dev.name), typeFile[dev.type] || "battery")
        // per name: thumbnail at the chosen resolution, else the original, else a hand-placed file
        const dirs = (iconRes > 0 ? [iconRes + "/"] : []).concat(["original/", ""])
        for (const base of bases)
            for (const d of dirs)
                for (const e of (d === iconRes + "/" ? ["png"] : imageExts)) {
                    const f = customFiles[d + base + "." + e]
                    if (f) return iconDirUrl + "/" + f
                }
        return ""
    }

    function writeReadme() {
        let t = "BATTERY PLUS - CUSTOM ICONS\n"
              + "===========================\n\n"
              + "Put your own images in this folder (or in original/) to replace the device icons.\n"
              + "The \"Add custom icon\" button saves full-resolution images in original/.\n"
              + "A folder named 64, 128, ... 8192 is a thumbnail cache at the resolution chosen\n"
              + "in settings (Icon resolution), made when you press Apply. Images already\n"
              + "smaller than that are shown from the original. Safe to delete.\n"
              + "Turn them on in: right-click the widget > Configure Battery Plus > Use custom images.\n\n"
              + "Supported formats: .svg .png .jpg .jpeg .webp .gif (animated WebP/GIF play in the widget).\n"
              + "File names are lowercase, with spaces and symbols turned into dashes.\n\n"
              + "Lookup order for each device:\n"
              + "  1. <serial>.png        - this exact device (e.g. one of two identical controllers)\n"
              + "  2. <device-name>.png   - every device with that name\n"
              + "  3. <type>.png          - every device of that type\n"
              + "  4. the normal Plasma icon, if no image is found\n\n"
              + "Changes show up within about 5 seconds.\n\n"
              + "Wrong type (e.g. a mouse listed as keyboard)? Fix it in:\n"
              + "  Configure Battery Plus > Device types. The names below follow that setting.\n\n"
              + "YOUR CONNECTED DEVICES (updated automatically)\n"
              + "----------------------------------------------\n"
        if (devices.length === 0) t += "  (none found right now)\n"
        for (const d of devices) {
            t += "\n  " + d.name + "  (" + d.type + ")\n"
               + (d.serial ? "    this exact device : " + slug(d.serial) + ".png   (serial " + d.serial + ")\n" : "")
               + "    this device name : " + slug(d.baseName || d.name) + ".png\n"
               + "    all " + (typeFile[d.type] || "battery") + " devices : " + (typeFile[d.type] || "battery") + ".png\n"
        }
        t += "\nType names you can use: battery, mouse, keyboard, headset, phone, gamepad, tablet, pen, ups\n"
        if (t === lastReadme) return
        lastReadme = t
        exec.connectSource("mkdir -p " + shq(iconDir) + " && printf '%s' " + shq(t) + " > " + shq(iconDir + "/README.txt"))
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    // Devices that report no charging state at all (e.g. Bluetooth headphones whose
    // battery comes from BlueZ): work it out from the percentage instead.
    // Down = discharging, up = charging; until the first change, assume discharging.
    property var inferredState: ({})     // id -> { p, state }
    function inferStates(list) {
        for (const d of list) {
            if (d.state || d.levelOnly) { delete inferredState[d.id]; continue }
            const prev = inferredState[d.id]
            let st = prev ? prev.state : (d.percent >= 100 ? "FullyCharged" : "Discharging")
            if (prev && d.percent < prev.p) st = "Discharging"
            else if (prev && d.percent > prev.p) st = (d.percent >= 100 ? "FullyCharged" : "Charging")
            inferredState[d.id] = { p: d.percent, state: st }
            d.state = st
            d.stateInferred = true
        }
    }

    function parse(text) {
        const out = Upower.parse(text, Plasmoid.configuration.typeOverrides, i18n("Laptop battery"))
        // names chosen in "Rename devices" (by device ID). Only what is shown changes:
        // icon files, rated times and learned data keep using the device itself.
        const names = Upower.nameMap(Plasmoid.configuration.deviceNames)
        for (const d of out) if (names[d.id]) { d.origName = d.name; d.name = names[d.id] }
        inferStates(out)
        noteNewDevices(out)
        try { trackCharging(out, Date.now()) }
        catch (e) { console.warn("Battery Plus: tracking error:", e, e.stack) }   // never block the display
        flushSql()
        devices = out
        writeReadme()
    }

    // "Show devices when they connect": a device that connects (new or known) is ticked.
    // Devices already connected when the widget starts count as connecting too.
    // Unticking hides a device until it disconnects (or Plasma restarts).
    property var presentIds: null          // device IDs in the previous check (null = not started)
    function noteNewDevices(list) {
        const cfg = Plasmoid.configuration
        const ids = list.map(d => d.id)
        const prev = presentIds
        presentIds = ids
        if (!cfg.autoAddDevices) return
        const sel = cfg.selectedDevices.slice()
        const connected = prev === null ? ids : ids.filter(id => prev.indexOf(id) === -1)
        for (const id of connected) if (sel.indexOf(id) === -1) sel.push(id)
        if (sel.length !== cfg.selectedDevices.length) cfg.selectedDevices = sel
    }

    // ---------- charging speed / time to full ----------
    // ================= learned curves (SQLite) =================
    // One database: ~/.local/share/battery-plus/batteryplus.db
    //   curves(device, kind, profile, step, samples)  samples = "1.20/1.15/..." minutes
    //   profiles(device, kind, profile, last_used)    discharge "battery sets"
    //   last(device, kind, percent, t, profile)       latest registered % change
    //   rechargeable(device)                          seen charging -> one battery, no battery sets
    //   steps(device, step)                           reports its level in steps of 10 or 5 (%)
    // kind = "charge" (always profile 0) or "discharge" (one profile per battery set)
    readonly property string dataDir: iconDir.replace(/\/icons$/, "")
    readonly property string dbPath: dataDir + "/batteryplus.db"
    readonly property string schema:
          "CREATE TABLE IF NOT EXISTS curves(device TEXT, kind TEXT, profile INTEGER, step INTEGER, samples TEXT, PRIMARY KEY(device,kind,profile,step));"
        + "CREATE TABLE IF NOT EXISTS profiles(device TEXT, kind TEXT, profile INTEGER, last_used INTEGER, PRIMARY KEY(device,kind,profile));"
        + "CREATE TABLE IF NOT EXISTS last(device TEXT, kind TEXT, percent INTEGER, t INTEGER, profile INTEGER, PRIMARY KEY(device,kind));"
        + "CREATE TABLE IF NOT EXISTS pending(device TEXT, kind TEXT, samples TEXT, PRIMARY KEY(device,kind));"
        + "CREATE TABLE IF NOT EXISTS rechargeable(device TEXT PRIMARY KEY);"
        + "CREATE TABLE IF NOT EXISTS steps(device TEXT PRIMARY KEY, step INTEGER);"
    readonly property string oldCurveDir: dataDir + "/curves"
    readonly property string loadCurvesCmd: "command -v sqlite3 >/dev/null || { echo '##NOSQLITE'; exit 0; }; "
        + "mkdir -p " + shq(dataDir) + "; db=" + shq(dbPath) + "; sqlite3 \"$db\" " + shq(schema) + "; "
        + "echo '##CURVES'; sqlite3 -separator '|' \"$db\" 'SELECT device,kind,profile,step,samples FROM curves'; "
        + "echo '##PROFILES'; sqlite3 -separator '|' \"$db\" 'SELECT device,kind,profile,last_used FROM profiles'; "
        + "echo '##LAST'; sqlite3 -separator '|' \"$db\" 'SELECT device,kind,percent,t,profile FROM last'; "
        + "echo '##PENDING'; sqlite3 -separator '|' \"$db\" 'SELECT device,kind,samples FROM pending'; "
        + "echo '##RECHARGEABLE'; sqlite3 \"$db\" 'SELECT device FROM rechargeable'; "
        + "echo '##STEPS'; sqlite3 -separator '|' \"$db\" 'SELECT device,step FROM steps'; "
        + "echo '##FILES'; d=" + shq(oldCurveDir) + "; for f in \"$d\"/charge/*.curve \"$d\"/discharge/*.curve; do [ -f \"$f\" ] && printf '%s|' \"$f\" && cat \"$f\" && echo; done; true"

    property bool curvesLoaded: false
    property bool noSqlite: false
    // curves.charge[key]            = { samples, med }
    // curves.discharge[key]         = { sets: { id: { samples, med, lastUsed } } }
    property var curves: ({ charge: {}, discharge: {} })
    property var lastReadings: ({ charge: {}, discharge: {} })  // kind -> key -> {p, t, profile}
    property var deviceSteps: ({})                              // key -> 10/5/1: the device's own % step
    property var seenLevels: ({})                               // key -> distinct levels reported (to detect the step)
    property var stepObs: ({})                                  // key -> {p, seen, drops}: % drops between connected polls
    property var rechargeable: ({})                             // key -> true: charges itself, so its battery is never swapped
    property var pendingSessions: ({})                          // key -> [{q, v}] drops not yet assigned to a battery set
    property var tracks: ({ charge: {}, discharge: {} })

    Component.onCompleted: exec.connectSource(loadCurvesCmd)

    function curveKey(id) { return Upower.slug(id) }
    function newCurve() { const s = Charge.emptyCurve(); return { samples: s, med: Charge.medians(s), lastUsed: 0 } }
    function setsFor(key) {
        if (!curves.discharge[key]) curves.discharge[key] = { sets: {} }
        return curves.discharge[key].sets
    }
    function chargeCurve(key) {
        if (!curves.charge[key]) curves.charge[key] = newCurve()
        return curves.charge[key]
    }

    function parseCurveFiles(text) {
        if (text.indexOf("##NOSQLITE") !== -1) { noSqlite = true; curvesLoaded = false; return }
        const sec = name => { const i = text.indexOf("##" + name); if (i < 0) return []
                              const rest = text.slice(i + name.length + 2); const j = rest.indexOf("\n##")
                              return (j < 0 ? rest : rest.slice(0, j)).split("\n").filter(l => l.trim()) }
        for (const line of sec("CURVES")) {
            const [dev, kind, prof, step, samples] = line.split("|")
            const q = parseInt(step); if (!(q >= 0 && q < 100)) continue
            const c = kind === "charge" ? chargeCurve(dev) : (setsFor(dev)[prof] = setsFor(dev)[prof] || newCurve())
            c.samples[q] = (samples || "").split("/").map(parseFloat).filter(v => v > 0)
        }
        for (const line of sec("PROFILES")) {
            const [dev, kind, prof, lu] = line.split("|")
            if (kind === "discharge") { const s = setsFor(dev); s[prof] = s[prof] || newCurve(); s[prof].lastUsed = parseFloat(lu) || 0 }
        }
        for (const k in curves.charge) curves.charge[k].med = Charge.medians(curves.charge[k].samples)
        for (const k in curves.discharge) for (const id in curves.discharge[k].sets) {
            const s = curves.discharge[k].sets[id]; s.med = Charge.medians(s.samples)
        }
        for (const line of sec("PENDING")) {
            const [dev, kind, samples] = line.split("|")
            if (kind === "discharge" && samples)
                pendingSessions[dev] = samples.split(",").map(x => { const [q, v] = x.split(":"); return { q: parseInt(q), v: parseFloat(v) } })
                                                .filter(o => o.q >= 0 && o.v > 0)
        }
        for (const line of sec("RECHARGEABLE")) rechargeable[line.trim()] = true
        for (const line of sec("STEPS")) { const [dev, st] = line.split("|"); if (parseInt(st) > 0) deviceSteps[dev] = parseInt(st) }
        for (const line of sec("LAST")) {
            const [dev, kind, p, t, prof] = line.split("|")
            if (lastReadings[kind]) lastReadings[kind][dev] = { p: parseInt(p), t: parseFloat(t), profile: parseInt(prof) }
        }
        // one-time import of the old per-device curve files (1.21-1.28) and settings (1.19-1.20)
        let imported = false
        for (const line of sec("FILES")) {
            const bar = line.indexOf("|"); const mm = line.slice(0, bar).match(/\/(charge|discharge)\/([^\/]+)\.curve$/)
            if (!mm) continue
            const s = Charge.decode(line.slice(bar + 1))
            if (mm[1] === "charge") { if (Charge.known(chargeCurve(mm[2]).med) === 0) { curves.charge[mm[2]] = { samples: s, med: Charge.medians(s) }; saveAll("charge", mm[2], 0) } }
            else if (Object.keys(setsFor(mm[2])).length === 0) { setsFor(mm[2])[0] = { samples: s, med: Charge.medians(s), lastUsed: Date.now() }; saveAll("discharge", mm[2], 0) }
            imported = true
        }
        for (const e of Plasmoid.configuration.chargeCurves) {
            const k = e.indexOf("="); if (k < 0) continue
            const key = curveKey(e.slice(0, k))
            if (Charge.known(chargeCurve(key).med) === 0) {
                const s = Charge.decode(e.slice(k + 1)); curves.charge[key] = { samples: s, med: Charge.medians(s) }; saveAll("charge", key, 0)
            }
        }
        if (Plasmoid.configuration.chargeCurves.length) Plasmoid.configuration.chargeCurves = []
        flushSql()
        if (imported) exec.connectSource("mv " + shq(oldCurveDir) + " " + shq(oldCurveDir + "-imported-" + Date.now()) + " 2>/dev/null; true")
        curvesLoaded = true
    }

    // ---- database writes (only changed rows) ----
    // All writes from one check are queued and sent as ONE sqlite3 call (separate
    // calls at the same moment could collide and fail with "database is locked").
    property string sqlQueue: ""
    function sql(statements) { sqlQueue += statements }
    function flushSql() {
        if (!sqlQueue) return
        const st = sqlQueue; sqlQueue = ""
        exec.connectSource("sqlite3 -cmd '.timeout 10000' " + shq(dbPath) + " " + shq(schema + "BEGIN;" + st + "COMMIT;") + " #" + Date.now() + Math.random())
    }
    function rowSql(kind, key, profile, q, samples) {
        return "INSERT INTO curves VALUES('" + key + "','" + kind + "'," + profile + "," + q + ",'" + samples.map(v => v.toFixed(2)).join("/")
             + "') ON CONFLICT(device,kind,profile,step) DO UPDATE SET samples=excluded.samples;"
    }
    function saveSteps(kind, key, profile, steps) {
        const c = kind === "charge" ? curves.charge[key] : setsFor(key)[profile]
        let s = ""
        for (const q of steps) s += rowSql(kind, key, profile, q, c.samples[q])
        if (kind === "discharge")
            s += "INSERT INTO profiles VALUES('" + key + "','discharge'," + profile + "," + Date.now()
               + ") ON CONFLICT(device,kind,profile) DO UPDATE SET last_used=excluded.last_used;"
        if (s) sql(s)
    }
    function saveAll(kind, key, profile) {
        const c = kind === "charge" ? curves.charge[key] : setsFor(key)[profile]
        const steps = []; for (let q = 0; q < 100; q++) if (c.samples[q].length) steps.push(q)
        saveSteps(kind, key, profile, steps)
    }
    function writeLast(kind, key, p, t, profile) {
        lastReadings[kind][key] = { p: p, t: t, profile: profile }
        sql("INSERT INTO last VALUES('" + key + "','" + kind + "'," + p + "," + Math.round(t) + "," + profile
            + ") ON CONFLICT(device,kind) DO UPDATE SET percent=excluded.percent,t=excluded.t,profile=excluded.profile;")
    }
    readonly property int gapMs: 60000                          // step detection: drops between polls < 1 min apart
    function savePending(key, session) {
        pendingSessions[key] = session
        if (session.length)
            sql("INSERT INTO pending VALUES('" + key + "','discharge','" + session.map(o => o.q + ":" + o.v.toFixed(2)).join(",")
                + "') ON CONFLICT(device,kind) DO UPDATE SET samples=excluded.samples;")
        else
            sql("DELETE FROM pending WHERE device='" + key + "' AND kind='discharge';")
    }
    // Timing only runs from one registered % change to the next. It's picked up from the database only
    // after a Plasma restart (first time the device is seen) and only if the level hasn't changed;
    // a device that disconnects and comes back starts timing at its next change.
    property var seenThisSession: ({})
    function resumeTrack(kind, d, tr, now) {
        const first = !seenThisSession[kind + d.id]
        seenThisSession[kind + d.id] = true
        const last = lastReadings[kind][curveKey(d.id)]
        if (!last || !first || last.p !== d.percent) return
        const mins = (now - last.t) / 60000
        const ok = kind === "charge" ? (last.p <= d.percent && mins < 360)
                                     : (last.p >= d.percent && mins < 2880 * Math.max(1, last.p - d.percent))
        if (ok && mins >= 0) {
            tr.lastP = last.p; tr.lastChange = last.t; tr.started = true
            if (kind === "discharge") {
                tr.profile = last.profile
                if (tr.profile < 0) tr.session = (pendingSessions[curveKey(d.id)] || []).slice()
            }
        }
    }
    Connections {
        target: Plasmoid.configuration
        function onCurveResetChanged() {
            const kind = String(Plasmoid.configuration.curveReset).split(":")[0]
            if (kind !== "charge" && kind !== "discharge") return
            root.curves[kind] = {}; root.tracks[kind] = {}; root.lastReadings[kind] = {}
            root.sql("DELETE FROM curves WHERE kind='" + kind + "';DELETE FROM profiles WHERE kind='" + kind + "';DELETE FROM last WHERE kind='" + kind + "';DELETE FROM pending WHERE kind='" + kind + "';")
            if (kind === "discharge") root.pendingSessions = ({})
            root.flushSql()
        }
    }

    // pick/keep the battery set for a discharge session; returns profile id or -1 (undecided)
    function decideSet(key, tr) {
        if (tr.profile >= 0) return tr.profile
        if (!tr.session.length) return -1
        const sets = setsFor(key)
        // a device that charges itself keeps the same battery: no matching, never a new set
        // (its 1% timings vary with use, so matching them would keep creating new sets)
        if (rechargeable[key]) { const g = guessSet(key); if (g >= 0) return g; sets[0] = newCurve(); return 0 }
        const ids = Object.keys(sets)
        if (ids.length === 0) { sets[0] = newCurve(); return 0 }          // first set: start right away
        const best = Charge.closestSet(tr.session, sets)
        // a match needs just one drop; with detection off, always use the closest set
        if (best.id >= 0 && (best.dist <= Charge.MATCH_LIMIT || !Plasmoid.configuration.detectBatterySets)) return best.id
        if (tr.session.length < Charge.MATCH_SAMPLES) return -1          // not sure yet: maybe new batteries
        let id = 0; while (sets[id]) id++                                 // clearly different -> new battery set
        sets[id] = newCurve()
        return id
    }
    // best guess while undecided: the most recently used set
    function guessSet(key) {
        const sets = setsFor(key); let best = -1, lu = -1
        for (const id in sets) if (sets[id].lastUsed > lu) { lu = sets[id].lastUsed; best = parseInt(id) }
        return best
    }

    function trackCharging(list, now) {
        const cfg = Plasmoid.configuration
        const tc = tracks.charge, td = tracks.discharge
        const seen = {}
        for (const d of list) {
          seen[d.id] = true
          try {
            if (d.levelOnly) { delete tc[d.id]; delete td[d.id]; d.etaMin = -1; d.leftMin = -1; continue }   // levels are too coarse to time
            const key = curveKey(d.id)
            // only a state the device reported itself: a guessed "Charging" (% went up) can be a battery swap
            // learn the device's own step (e.g. headphones that only report 100, 90, 80 ...)
            if (curvesLoaded) {
                const lv = seenLevels[key] || (seenLevels[key] = [])
                const ob = stepObs[key] || (stepObs[key] = { p: -1, seen: 0, drops: [] })
                let fresh = false
                // only a drop between two polls while connected counts (not one over a disconnect)
                if (ob.p >= 0 && d.percent < ob.p && now - ob.seen <= gapMs) {
                    ob.drops.push(ob.p - d.percent); if (ob.drops.length > 8) ob.drops.shift(); fresh = true
                }
                ob.p = d.percent; ob.seen = now
                if (lv.indexOf(d.percent) === -1) { lv.push(d.percent); if (lv.length > 12) lv.shift(); fresh = true }
                if (fresh) {
                    const st = Charge.detectStep(lv, ob.drops)
                    if (st > 0 && st !== deviceSteps[key]) {
                        deviceSteps[key] = st
                        sql("INSERT INTO steps(device,step) VALUES('" + key + "'," + st + ") ON CONFLICT(device) DO UPDATE SET step=excluded.step;")
                    }
                }
            }
            const step = deviceSteps[key] || 1
            const smooth = cfg.estimateSteps && step > 1
            if (d.state === "Charging" && !d.stateInferred && curvesLoaded && !rechargeable[key]) {
                rechargeable[key] = true
                sql("INSERT OR IGNORE INTO rechargeable(device) VALUES('" + key + "');")
            }

            // ================= charging (one curve) =================
            if (d.state === "Charging" && cfg.showTimeToFull && curvesLoaded) {
                let tr = tc[d.id]
                if (!tr) { tr = tc[d.id] = { lastP: -1, lastChange: now, started: false, steps: [], plan: null, needPlan: true }; resumeTrack("charge", d, tr, now) }
                const cv = chargeCurve(key)
                if (d.percent !== tr.lastP || tr.needPlan) {      // once per % change, and right after a (re)start
                    tr.needPlan = false
                    if (tr.lastP >= 0 && d.percent > tr.lastP) {
                        if (tr.started && Charge.plausible(cv.med, (now - tr.lastChange) / 60000 / (d.percent - tr.lastP))
                                && Charge.learnStep(cv.samples, tr.lastP, d.percent, (now - tr.lastChange) / 60000)) {
                            cv.med = Charge.medians(cv.samples)
                            const st = []; for (let q = tr.lastP; q < d.percent; q++) st.push(q)
                            saveSteps("charge", key, 0, st)              // only rows that changed
                        }
                        tr.steps.push({ p: d.percent, t: now }); if (tr.steps.length > 12) tr.steps.shift()
                    }
                    if (tr.lastP >= 0) { tr.started = true; tr.lastChange = now }
                    tr.lastP = d.percent
                    if (tr.started) writeLast("charge", key, d.percent, tr.lastChange, 0)
                    const measured = Charge.measuredRate(tr.steps)
                    tr.plan = d.percent >= 100 ? null : Charge.plan(d.percent, cv.med, measured || Charge.profileRate(d.baseName || d.name))
                    tr.med = cv.med; tr.rate = Charge.medRate(cv.med) || measured || Charge.profileRate(d.baseName || d.name)
                    tr.estimated = measured <= 0 && Charge.known(cv.med) === 0
                    tr.minPerPct = tr.plan ? tr.plan.current : 0
                }
                // ---- every poll: count down ----
                const el = tr.started ? (now - tr.lastChange) / 60000 : 0
                d.rateMeasured = !tr.estimated
                d.minPerPct = tr.minPerPct
                d.holding = d.percent >= 78 && d.percent <= 85 && tr.started && el > 20
                d.etaMin = d.percent >= 100 ? 0 : d.upowerTtf > 0 ? d.upowerTtf : Charge.etaFromPlan(tr.plan, el)
                if (smooth && tr.started && d.percent < 100) d.estPercent = Charge.interpolateUp(d.percent, step, tr.med || [], tr.rate || 0, el)
            } else delete tc[d.id]

            // ================= discharging (battery sets) =================
            // also follow a full device, so the moment it drops 100% -> 99% is registered
            if ((d.state === "Discharging" || d.state === "FullyCharged") && cfg.showTimeLeft && curvesLoaded) {
                let tr = td[d.id]
                if (!tr) { tr = td[d.id] = { lastP: -1, lastChange: now, started: false, steps: [], plan: null, profile: -1, session: [], needPlan: true }
                           resumeTrack("discharge", d, tr, now)
                           // a resumed battery set that's missing (e.g. lost write) is recreated
                           if (tr.profile >= 0 && !setsFor(key)[tr.profile]) setsFor(key)[tr.profile] = newCurve() }
                if (d.percent !== tr.lastP || tr.needPlan) {      // once per % change, and right after a (re)start
                    tr.needPlan = false
                    if (tr.lastP >= 0 && d.percent > tr.lastP) {
                        // % went UP without charging: batteries were swapped -> new session, new set decision.
                        // A rechargeable device can't swap, so it's just a jumpy reading: restart timing, keep the set.
                        tr.started = false; tr.session = []; tr.steps = []
                        if (!rechargeable[key]) tr.profile = -1
                        if ((pendingSessions[key] || []).length) savePending(key, [])
                    } else if (tr.lastP >= 0 && d.percent < tr.lastP) {
                        const minutes = (now - tr.lastChange) / 60000
                        if (tr.started && minutes < 2880 * (tr.lastP - d.percent)
                                && Charge.plausible(tr.med || [], minutes / (tr.lastP - d.percent))) {
                            const each = minutes / (tr.lastP - d.percent)
                            // usage: how this drop compares with the curve (needs a few learned steps)
                            if (Charge.known(tr.med || []) >= 3)
                                tr.load = Charge.nextLoad(tr.load, Charge.loadRatio(tr.med, tr.rate || 0, d.percent, tr.lastP, minutes))
                            const newSteps = []; for (let q = d.percent; q < tr.lastP; q++) newSteps.push({ q: q, v: each })
                            const wasUndecided = tr.profile < 0
                            tr.session = tr.session.concat(newSteps)
                            tr.profile = decideSet(key, tr)
                            if (tr.profile < 0) savePending(key, tr.session)       // survive restarts
                            else if (wasUndecided && (pendingSessions[key] || []).length) savePending(key, [])
                            if (tr.profile >= 0) {
                                if (!setsFor(key)[tr.profile]) setsFor(key)[tr.profile] = newCurve()
                                const set = setsFor(key)[tr.profile]
                                const toAdd = wasUndecided ? tr.session : newSteps   // on decision, add the whole session
                                const changed = []
                                for (const s of toAdd) if (Charge.addSample(set.samples[s.q], s.v)) changed.push(s.q)
                                set.lastUsed = now
                                if (changed.length) { set.med = Charge.medians(set.samples); saveSteps("discharge", key, tr.profile, changed) }
                            }
                        }
                        tr.steps.push({ p: d.percent, t: now }); if (tr.steps.length > 12) tr.steps.shift()
                    }
                    if (tr.lastP >= 0 && d.percent < tr.lastP) { tr.started = true; tr.lastChange = now }
                    else if (tr.lastP < 0 || d.percent > tr.lastP) {
                        tr.lastChange = now
                        // reads 100% when it connects: start timing there, so 100 -> 90 (or 99) is learned too
                        if (tr.lastP < 0 && d.percent >= 100 && d.state !== "Charging") tr.started = true
                    }
                    tr.lastP = d.percent
                    if (tr.started) writeLast("discharge", key, d.percent, tr.lastChange, tr.profile)

                    const useSet = tr.profile >= 0 ? tr.profile : guessSet(key)
                    const useCurve = useSet >= 0 ? setsFor(key)[useSet] : null
                    const med = useCurve ? useCurve.med : Charge.medians(Charge.emptyCurve())
                    let measured = Charge.dischargeRate(tr.steps)
                    if (!measured && tr.session.length)                 // undecided: use the timed drops so far
                        measured = tr.session.reduce((a2, o) => a2 + o.v, 0) / tr.session.length
                    tr.plan = Charge.planDown(d.percent, med, measured || Charge.dischargeProfileRate(d.baseName || d.name))
                    tr.med = med; tr.rate = Charge.avgKnown(med) || measured || Charge.dischargeProfileRate(d.baseName || d.name)
                    // "~" = not from this device's own measurements yet
                    tr.estimated = measured <= 0 && (!useCurve || Charge.known(useCurve.med) === 0)
                    tr.setLabel = !rechargeable[key] && Object.keys(setsFor(key)).length > 1 && useSet >= 0 ? i18n("battery set %1", useSet + 1) : ""
                }
                const el = tr.started ? (now - tr.lastChange) / 60000 : 0
                const load = cfg.adaptToUsage && tr.load > 0 ? tr.load : 1     // < 1: heavier use than usual
                d.leftEstimated = tr.estimated
                d.leftMin = tr.plan ? Charge.etaFromPlan(Charge.scalePlan(tr.plan, load), el) : -1
                d.usage = Math.abs(load - 1) >= 0.15 ? 1 / load : 0
                d.setLabel = tr.setLabel || ""
                // between the device's own steps: count down from when this level was reported
                // (at 100%: from when it was first seen there)
                if (smooth && d.state !== "Charging" && (tr.started || d.percent >= 100)) {
                    const w = Charge.walkDown(d.percent, step, tr.med || [], tr.rate || 0, (now - tr.lastChange) / 60000 / load)
                    d.estPercent = w.q
                    // time left from the shown estimate, so "~3%" and the time agree
                    if (w.q < d.percent) {
                        const pl = Charge.planDown(w.q, tr.med || [], tr.rate || 0)
                        if (pl) d.leftMin = Charge.etaFromPlan(Charge.scalePlan(pl, load), w.e * load)
                    }
                }
            } else delete td[d.id]
            // show the estimate; tracking above always used the level the device reported
            if (d.estPercent !== undefined && d.estPercent !== d.percent) {
                d.reportedPercent = d.percent; d.percent = d.estPercent; d.percentEstimated = true
            }
          } catch (e) { console.warn("Battery Plus: tracking error for", d.name, ":", e, e.stack) }
        }
        for (const id in tc) if (!seen[id]) delete tc[id]
        for (const id in td) if (!seen[id]) delete td[id]
    }

    function chargeInfo(dev) {
        if (!dev) return ""
        const cfg = Plasmoid.configuration
        const parts = []
        if (dev.state === "Charging") {
            if (dev.holding) parts.push(i18n("holding at %1% (charge limit)", dev.percent))
            else if (cfg.showTimeToFull && dev.etaMin >= 0)
                parts.push(dev.etaMin === 0 ? i18n("almost full")
                           : (dev.rateMeasured ? "" : "~") + i18n("%1 to full", Charge.format(dev.etaMin, cfg.timeFormat)))
            if (cfg.showChargeSpeed && dev.minPerPct > 0)
                parts.push((dev.rateMeasured ? "" : "~") + i18n("%1 min/%", dev.minPerPct.toFixed(1)))
        } else if (dev.state === "Discharging" && cfg.showTimeLeft && dev.leftMin >= 0) {
            parts.push((dev.leftEstimated ? "~" : "") + i18n("%1 left", Charge.format(dev.leftMin, cfg.timeFormat)))
            if (dev.usage) parts.push(i18n("usage ×%1", dev.usage.toFixed(1)))
            if (dev.setLabel) parts.push(dev.setLabel)
        }
        return parts.join(" · ")
    }

    // ---------- selection (multiple) ----------
    function isSelected(id) { return Plasmoid.configuration.selectedDevices.indexOf(id) !== -1 }
    function isShown(id) { return shown.some(d => d.id === id) }
    function toggle(id) {
        // keep stored selections of devices that are disconnected right now,
        // plus what is on screen (the default device if nothing was ticked yet)
        const list = Plasmoid.configuration.selectedDevices.slice()
        for (const d of shown) if (list.indexOf(d.id) === -1) list.push(d.id)
        const i = list.indexOf(id)
        if (i === -1) list.push(id)
        else if (shown.length > 1 || !isShown(id)) list.splice(i, 1)   // keep at least one visible
        Plasmoid.configuration.selectedDevices = list
    }
    readonly property var shown: {
        // alphabetical, not upower's list order: upower appends a device that
        // reconnects at the end, which made it jump to the bottom
        const sel = devices.filter(d => isSelected(d.id))
                           .sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base", numeric: true }))
        return sel.length ? sel : devices.slice(0, 1)   // nothing ticked → first device
    }

    function iconFor(dev) {
        if (!dev) return "battery-missing"
        if (Plasmoid.configuration.useCustomIcons) {
            const c = customIconFor(dev)
            if (c) return c
        }
        switch (dev.type) {
        case "Mouse": return "input-mouse"
        case "Keyboard": return "input-keyboard"
        case "Headset": case "Headphones": return "audio-headset"
        case "Phone": return "smartphone"
        case "GamingInput": return "input-gaming"
        case "Tablet": return "input-tablet"
        case "Pen": return "draw-freehand"
        }
        const lvl = String(Math.min(100, Math.round(dev.percent / 10) * 10)).padStart(3, "0")
        return "battery-" + lvl + (dev.state === "Charging" ? "-charging" : "")
    }

    // "57%", or the level word for devices that only report a level
    function pctText(dev) {
        if (!dev) return ""
        if (dev.levelOnly) {
            const names = { unknown: i18n("No battery info"), critical: i18n("Critical"), low: i18n("Low"), normal: i18n("Normal"), high: i18n("High"), full: i18n("Full") }
            return names[dev.level] || dev.level
        }
        return (dev.percentEstimated ? "~" : "") + dev.percent + "%"
    }
    // "Discharging · 21h left", or on two lines for the device tiles
    function stateText(dev, twoLines) {
        if (!dev) return ""
        const extra = chargeInfo(dev)
        const base = dev.state === "Charging" ? i18n("Charging")
                   : dev.state === "FullyCharged" ? i18n("Full")
                   : dev.state === "Discharging" ? i18n("Discharging") : ""
        if (!base) return ""
        return extra ? base + (twoLines ? "\n" : " · ") + extra : base
    }


    toolTipMainText: shown.length ? shown.map(d => d.name).join(", ") : i18n("No battery devices")
    // full status per device (also shows the time estimate when the widget has no room for it)
    toolTipSubText: shown.map(d => (shown.length > 1 ? d.name + ": " : "") + pctText(d)
                                   + (stateText(d) ? " · " + stateText(d) : "")).join("\n")
                    + (noSqlite ? "\n" + i18n("Install sqlite (sqlite3) to learn charging/discharging curves") : "")

    // ---------- panel (compact) ----------
    compactRepresentation: MouseArea {
        Layout.minimumWidth: row.implicitWidth
        onClicked: root.expanded = !root.expanded
        RowLayout {
            id: row
            anchors.fill: parent
            Repeater {
                model: root.shown
                RowLayout {
                    Layout.fillHeight: true
                    DeviceIcon { visible: Plasmoid.configuration.showIcons; source: root.iconFor(modelData); Layout.fillHeight: true; Layout.preferredWidth: height }
                    PC.Label { visible: Plasmoid.configuration.showNames && root.shown.length === 1; text: modelData.name }
                    BatteryGauge { visible: Plasmoid.configuration.showBatteryGauge; percent: modelData.percent; charging: modelData.state === "Charging"; Layout.alignment: Qt.AlignVCenter }
                    PC.Label { visible: Plasmoid.configuration.showPercent; text: root.pctText(modelData) }
                }
            }
        }
    }

    // ---------- desktop / popup (full) ----------
    fullRepresentation: Item {
        id: outer
        // Automatic: exact size that fits the devices. Manual: drag to any size
        // (the automatic size is the starting size), contents scale to fill it.
        readonly property bool manual: Plasmoid.configuration.sizeMode === 1
        Layout.minimumWidth: manual ? Kirigami.Units.gridUnit * 6 : full.boxW
        Layout.preferredWidth: full.boxW
        Layout.minimumHeight: manual ? Kirigami.Units.gridUnit * 4 : full.boxH
        Layout.preferredHeight: full.boxH

      Item {
        id: full
        // the visible box: exact size, pinned to the top-left of whatever area Plasma gives us
        readonly property real padL: root.onDesktop ? bg.margins.left : 0
        readonly property real padR: root.onDesktop ? bg.margins.right : 0
        readonly property real padT: root.onDesktop ? bg.margins.top : 0
        readonly property real padB: root.onDesktop ? bg.margins.bottom : 0
        readonly property real boxW: inner.fullW + padL + padR
        readonly property real boxH: inner.fullH + padT + padB
        width: root.onDesktop && !outer.manual ? boxW : outer.width
        height: root.onDesktop && !outer.manual ? boxH : outer.height

        KSvg.FrameSvgItem {
            id: bg
            visible: root.onDesktop
            anchors.fill: parent
            imagePath: "widgets/background"
            z: -1
        }

      Item {
        id: inner
        clip: true   // never draw outside the widget
        anchors { fill: parent; leftMargin: full.padL; rightMargin: full.padR; topMargin: full.padT; bottomMargin: full.padB }
        // ---- automatic sizing ----
        // Each device gets the same space a single device has; the widget grows
        // down (vertical) or sideways (horizontal) by one device per extra device.
        readonly property bool listMode: Plasmoid.configuration.listMode
        readonly property int count: Math.max(1, listMode ? root.devices.length : root.shown.length)
        readonly property real gu: Kirigami.Units.gridUnit
        readonly property real fixedIcon: [0, 48, 96, 144, 192, 256][Plasmoid.configuration.iconSize] || 0
        readonly property real iconPx: fixedIcon > 0 ? fixedIcon : 96          // "Automatic" sizes the widget for a 96px icon
        readonly property real headerH: gu * 2.2
        readonly property real sm: Kirigami.Units.smallSpacing
        readonly property int pos: Plasmoid.configuration.percentPosition
        readonly property bool sideBySide: pos === 0 || pos === 1
        readonly property real textW: tileGrid.maxTextW
        readonly property real textH: tileGrid.maxTextH
        // size of one device tile, worked out from the icon size + its text
        readonly property real tileW: listMode ? gu * 14
                                    : (sideBySide ? iconPx + textW + sm * 6 : Math.max(iconPx, textW) + sm * 4)
        readonly property real tileH: listMode ? Math.max(fixedIcon || 32, gu * 1.5) + sm
                                    : (sideBySide ? Math.max(iconPx, textH) + sm * 4 : iconPx + textH + sm * 4)
        readonly property real spacingPx: listMode ? Kirigami.Units.smallSpacing : Kirigami.Units.largeSpacing
        readonly property real stackW: count * tileW + (count - 1) * spacingPx + gu
        // width of one tile for a given text width (same formula as tileW)
        function tileWFor(tw) { return sideBySide ? iconPx + tw + sm * 6 : Math.max(iconPx, tw) + sm * 4 }
        // grid / horizontal: each column only as wide as its own widest text
        readonly property real colsW: {
            const ws = tileGrid.colTextWs; let w = 0
            for (let c = 0; c < ws.length; c++) w += tileWFor(ws[c])
            return w + Math.max(0, ws.length - 1) * spacingPx
        }
        readonly property real stackH: headerH + count * tileH + (count - 1) * spacingPx + gu

        // fixed size: one tile across, one tile per device in the stacking direction
        // (grid: gridCols tiles across, gridRows down; list mode is always a list)
        readonly property bool gridLayout: root.grid && !listMode
        readonly property real fullW: gridLayout || (root.horizontal && !listMode) ? colsW + gu
                                    : root.horizontal ? stackW : tileW + gu
        readonly property real fullH: gridLayout ? headerH + root.gridRows * tileH + (root.gridRows - 1) * spacingPx + gu
                                    : root.horizontal ? headerH + tileH + gu : stackH

        HoverHandler { id: hover }

        // ----- top bar: device picker (left) + settings menu (right) -----
        RowLayout {
            id: topBar
            z: 10
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: Kirigami.Units.smallSpacing }

            PC.ToolButton {
                id: pickBtn
                visible: !Plasmoid.configuration.listMode && root.devices.length > 0
                // dimmed until you hover the widget, fully visible while hovered/open
                opacity: hover.hovered || picker.visible ? 1 : 0.5
                text: i18np("%1 device", "%1 devices", root.shown.length)
                icon.name: "arrow-down"
                Layout.fillWidth: true
                Layout.maximumWidth: implicitWidth
                onClicked: picker.visible ? picker.close() : picker.open()
                PC.ToolTip.text: i18n("Choose devices")
                PC.ToolTip.visible: hovered && !picker.visible
            }
            // widget title, next to the device picker
            PC.Label {
                visible: Plasmoid.configuration.showTitle
                text: i18n("Battery Plus")
                font.bold: true
                elide: Text.ElideRight
                Layout.fillWidth: !pickBtn.visible && !Plasmoid.configuration.listMode
                Layout.minimumWidth: 0
            }
            PC.Label {
                visible: Plasmoid.configuration.listMode
                text: i18n("All devices")
                font.bold: true
                Layout.fillWidth: true
            }
            Item { Layout.fillWidth: true; visible: pickBtn.visible }
        }

        // ----- device picker: click to open, tick as many as you like -----
        PC.Popup {
            id: picker
            x: pickBtn.x + topBar.x
            y: topBar.y + topBar.height
            width: Math.min(inner.width, Kirigami.Units.gridUnit * 16)
            height: Math.min(pickList.contentHeight + topPadding + bottomPadding, Kirigami.Units.gridUnit * 14)
            closePolicy: PC.Popup.CloseOnEscape | PC.Popup.CloseOnPressOutside
            ListView {
                id: pickList
                anchors.fill: parent
                clip: true
                model: root.devices
                delegate: PC.CheckDelegate {
                    width: ListView.view.width
                    checked: root.isShown(modelData.id)
                    onToggled: { root.toggle(modelData.id); checked = Qt.binding(() => root.isShown(modelData.id)) }
                    contentItem: RowLayout {
                        DeviceIcon { source: root.iconFor(modelData); implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth }
                        PC.Label { text: modelData.name; elide: Text.ElideRight; Layout.fillWidth: true }
                        PC.Label { text: root.pctText(modelData); opacity: 0.7; Layout.rightMargin: Kirigami.Units.gridUnit * 1.5 }
                    }
                }
            }
        }

        PC.Label {
            anchors.centerIn: parent
            visible: root.devices.length === 0
            text: i18n("No battery devices found")
        }

        // ===== selected devices view =====
        GridLayout {
            visible: !Plasmoid.configuration.listMode && root.devices.length > 0
            anchors { fill: parent; topMargin: topBar.y + topBar.height + Kirigami.Units.smallSpacing; margins: Kirigami.Units.smallSpacing }
            flow: root.horizontal || root.grid ? GridLayout.LeftToRight : GridLayout.TopToBottom
            columns: root.grid ? root.gridCols : root.horizontal ? Math.max(1, root.shown.length) : 1
            rows: root.grid ? root.gridRows : root.horizontal ? 1 : Math.max(1, root.shown.length)
            rowSpacing: Kirigami.Units.largeSpacing
            columnSpacing: Kirigami.Units.largeSpacing
            id: tileGrid
            // shared text size so all icons line up on their centres
            readonly property real maxTextW: { let m = 0; for (let i = 0; i < tiles.count; i++) { const t = tiles.itemAt(i); if (t) m = Math.max(m, t.ownTextW) } return m }
            // text width shared per column (icons in one column still line up), so a column
            // of short names isn't as wide as the longest name elsewhere in the widget
            readonly property int nCols: columns
            function colOf(i) { return root.grid ? i % root.gridCols : root.horizontal ? i : 0 }
            readonly property var colTextWs: {
                const a = []; for (let c = 0; c < nCols; c++) a.push(0)
                for (let i = 0; i < tiles.count; i++) {
                    const t = tiles.itemAt(i), c = colOf(i)
                    if (t && c < a.length) a[c] = Math.max(a[c], t.ownTextW)
                }
                return a
            }
            readonly property real maxTextH: { let m = 0; for (let i = 0; i < tiles.count; i++) { const t = tiles.itemAt(i); if (t) m = Math.max(m, t.ownTextH) } return m }
            Repeater {
                id: tiles
                model: root.shown
                DeviceTile {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    device: modelData
                    iconName: root.iconFor(modelData)
                    pctText: root.pctText(modelData)
                    sharedTextW: tileGrid.colTextWs[tileGrid.colOf(index)] || 0
                    Layout.preferredWidth: inner.tileWFor(sharedTextW)
                    sharedTextH: tileGrid.maxTextH
                    stateText: root.stateText(modelData, true)
                }
            }
        }

        // ===== list mode: name left, percentage right =====
        ListView {
            anchors { fill: parent; topMargin: topBar.y + topBar.height + Kirigami.Units.smallSpacing; margins: Kirigami.Units.smallSpacing }
            visible: Plasmoid.configuration.listMode
            clip: true
            orientation: root.horizontal ? ListView.Horizontal : ListView.Vertical
            model: root.devices
            spacing: root.horizontal ? Kirigami.Units.largeSpacing : Kirigami.Units.smallSpacing
            delegate: RowLayout {
                width: root.horizontal ? implicitWidth : ListView.view.width
                height: root.horizontal ? ListView.view.height : implicitHeight
                DeviceIcon { visible: Plasmoid.configuration.showIcons; source: root.iconFor(modelData); implicitWidth: [32, 32, 48, 64, 96, 128][Plasmoid.configuration.iconSize] || 32; implicitHeight: implicitWidth }
                PC.Label { visible: Plasmoid.configuration.showNames; text: modelData.name;
                           font.family: Plasmoid.configuration.nameFontFamily || Kirigami.Theme.defaultFont.family
                           font.pointSize: Plasmoid.configuration.nameFontSize > 0 ? Plasmoid.configuration.nameFontSize : Kirigami.Theme.defaultFont.pointSize; elide: root.horizontal ? Text.ElideNone : Text.ElideRight; Layout.fillWidth: !root.horizontal }
                Item { Layout.fillWidth: !root.horizontal && !Plasmoid.configuration.showNames }
                BatteryGauge { visible: Plasmoid.configuration.showBatteryGauge; percent: modelData.percent; charging: modelData.state === "Charging" }
                PC.Label { visible: Plasmoid.configuration.showPercent; text: root.pctText(modelData); font.bold: true; horizontalAlignment: Text.AlignRight
                           readonly property var c: Plasmoid.configuration
                           font.family: (c.sameFont ? c.nameFontFamily : c.pctFontFamily) || Kirigami.Theme.defaultFont.family
                           font.pointSize: (c.sameFont ? c.nameFontSize : c.pctFontSize) > 0 ? (c.sameFont ? c.nameFontSize : c.pctFontSize) : Kirigami.Theme.defaultFont.pointSize }
            }
        }
    }
      }
    }

}
