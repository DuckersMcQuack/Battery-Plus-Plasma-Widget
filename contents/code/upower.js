.pragma library
// SPDX-FileCopyrightText: 2026 duckers
// SPDX-License-Identifier: GPL-3.0-or-later
// Shared upower --dump parser (used by the widget and the settings page)

var typeMap = {
    "battery": "Battery", "mouse": "Mouse", "keyboard": "Keyboard",
    "headset": "Headset", "headphones": "Headphones", "phone": "Phone",
    "gaming-input": "GamingInput", "tablet": "Tablet", "pen": "Pen",
    "ups": "UPS", "touchpad": "Mouse", "speakers": "Headset"
}

// rough fill for level-only devices (used for the gauge / status icon only)
var levelPercent = { "unknown": 0, "critical": 5, "low": 20, "normal": 55, "high": 80, "full": 100 }

// overrides: array of "Device name=Type" strings
// Text after a "##SYSFS" line holds "<power_supply name>=<kernel status>" lines,
// used when upower leaves out the state (seen with Sony/Nintendo controllers).
function parse(text, overrides, laptopLabel) {
    var sys = {}
    var cut = text.indexOf("##SYSFS")
    if (cut !== -1) {
        var lines = text.slice(cut + 7).split("\n")
        for (var li = 0; li < lines.length; li++) {
            var eq = lines[li].lastIndexOf("=")
            if (eq > 0) sys[lines[li].slice(0, eq).trim()] = lines[li].slice(eq + 1).trim()
        }
        text = text.slice(0, cut)
    }
    var ov = {}
    for (var j = 0; j < (overrides || []).length; j++) {
        var e = String(overrides[j]); var k = e.lastIndexOf("=")
        if (k > 0) ov[e.slice(0, k)] = e.slice(k + 1)
    }
    var out = []
    var blocks = text.split(/\n(?=Device: )/)
    for (var bi = 0; bi < blocks.length; bi++) {
        var b = blocks[bi]
        var path = (b.match(/^Device:\s*(\S+)/) || [])[1]
        if (!path || path.indexOf("DisplayDevice") !== -1) continue
        var pct = b.match(/^\s*percentage:\s*([\d.]+)%(.*)$/m)
        if (!pct) continue
        // some devices (e.g. Switch Pro Controller) only report a coarse level;
        // upower then marks the percentage "(should be ignored)"
        var lvl = ((b.match(/^\s*battery-level:\s*(\S+)/m) || [])[1] || "").toLowerCase()
        // "(should be ignored)" = the percentage is a placeholder; if there is no real
        // level either (e.g. Xbox controller without batteries) the battery is unknown
        var levelOnly = /ignored/i.test(pct[2] || "")
        if (levelOnly && (lvl === "" || lvl === "none")) lvl = "unknown"
        if (/^\s*line-power\s*$/m.test(b)) continue
        var present = (b.match(/^\s*present:\s*(\S+)/m) || [])[1]
        if (present === "no") continue
        var type = "Battery"
        for (var key in typeMap) {
            if (new RegExp("^\\s+" + key + "\\s*$", "m").test(b)) { type = typeMap[key]; break }
        }
        var model = ((b.match(/^\s*model:\s*(.+)$/m) || [])[1] || "").trim()
        var vendor = ((b.match(/^\s*vendor:\s*(.+)$/m) || [])[1] || "").trim()
        var st = ((b.match(/^\s*state:\s*(\S+)/m) || [])[1] || "")
        if (!st || st === "unknown") {
            var np = ((b.match(/^\s*native-path:\s*(\S+)/m) || [])[1] || "")
            var ks = sys[np] || ""
            st = ks === "Charging" ? "charging" : ks === "Discharging" ? "discharging" : ks === "Full" ? "fully-charged" : st
        }
        var stateMap = { "charging": "Charging", "discharging": "Discharging", "fully-charged": "FullyCharged" }
        // upower's own estimate, if the device reports one (minutes)
        var ttf = b.match(/^\s*time to full:\s*([\d.,]+)\s*(\w+)/m)
        var ttfMin = 0
        if (ttf) { var v = parseFloat(ttf[1].replace(",", ".")); ttfMin = /^h/.test(ttf[2]) ? v * 60 : /^s/.test(ttf[2]) ? v / 60 : v }
        // how long ago upower last heard from the device ("updated: ... (7 seconds ago)")
        var upd = b.match(/^\s*updated:.*\((\d+)\s+(second|minute|hour|day)s?\s+ago\)/m)
        var ageSec = upd ? parseInt(upd[1]) * ({ second: 1, minute: 60, hour: 3600, day: 86400 })[upd[2]] : 1e9
        var serial = ((b.match(/^\s*serial:\s*(.+)$/m) || [])[1] || "").trim()
        var name = cleanName(model, vendor) || vendor || path.split("/").pop()
        if (type === "Battery" && /^\s*power supply:\s*yes/m.test(b)) name = laptopLabel || "Laptop battery"
        // same physical device can show up twice (wireless receiver vs USB cable);
        // identify it by serial number when there is one, otherwise by name
        var key = serial ? "serial:" + serial.toLowerCase() : "name:" + name.toLowerCase()
        var dup = -1
        for (var di = 0; di < out.length; di++) {
            if (out[di].id === key) { dup = di; break }
            // same name only counts as the same device if one of them has no serial
            // (wired/wireless pair); two serials that differ are two devices
            if ((!serial || !out[di].serial) && out[di].name.toLowerCase() === name.toLowerCase()) dup = di
        }
        var entry = {
            id: key,
            path: path, name: name, serial: serial,
            detectedType: type,
            type: ov[name] || type,
            percent: levelOnly ? (levelPercent[lvl] !== undefined ? levelPercent[lvl] : Math.round(parseFloat(pct[1])))
                               : Math.round(parseFloat(pct[1])),
            levelOnly: levelOnly,
            level: levelOnly ? lvl : "",
            state: stateMap[st] || "",
            upowerTtf: ttfMin,
            ageSec: ageSec
        }
        if (dup === -1) out.push(entry)
        // keep the entry upower updated most recently; a cable or receiver that was
        // just disconnected can leave a stale entry behind (e.g. stuck at 100% / full)
        else if (entry.ageSec < out[dup].ageSec
                 || (entry.ageSec === out[dup].ageSec && entry.state === "Charging")) out[dup] = entry
    }
    // identical devices (e.g. two Xbox controllers): tag the name with the end of the serial
    var count = {}
    for (var ci = 0; ci < out.length; ci++) count[out[ci].name] = (count[out[ci].name] || 0) + 1
    for (var cj = 0; cj < out.length; cj++) {
        var e = out[cj]
        e.baseName = e.name
        if (count[e.name] > 1 && e.serial) e.name = e.name + " (" + e.serial.replace(/[^0-9a-zA-Z]/g, "").slice(-4).toUpperCase() + ")"
    }
    return out
}

// "Rename devices" entries: ["<device id>=<name>", ...] -> { id: name }
// (split at the first "=", so a name may contain "=")
function nameMap(list) {
    var m = {}
    for (var i = 0; i < (list || []).length; i++) {
        var e = String(list[i]), k = e.indexOf("=")
        if (k > 0 && e.slice(k + 1).trim()) m[e.slice(0, k)] = e.slice(k + 1).trim()
    }
    return m
}

// file-name form of a device name: "G502 X PLUS" -> "g502-x-plus"
function slug(t) { return String(t).toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "") }
function shq(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }

// "Logitech G502 X PLUS" -> "G502 X PLUS", so wired and wireless entries share one name
// longest first, so "sony interactive entertainment" wins over "sony"
var knownBrands = ["sony interactive entertainment", "nintendo co., ltd.", "microsoft corporation",
                   "logitech", "logi", "razer", "steelseries", "corsair", "sony", "nintendo",
                   "bose", "apple", "samsung", "jabra", "hyperx", "microsoft", "8bitdo"]
function cleanName(model, vendor) {
    var m = String(model || "").trim()
    var lower = m.toLowerCase()
    var brands = knownBrands.slice()
    if (vendor) brands.unshift(String(vendor).toLowerCase().trim())
    for (var i = 0; i < brands.length; i++) {
        var b = brands[i]
        if (b && lower.indexOf(b + " ") === 0 && m.length > b.length + 1) return m.slice(b.length + 1).trim()
    }
    return m
}
