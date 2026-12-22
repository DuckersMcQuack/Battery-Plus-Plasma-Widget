// SPDX-FileCopyrightText: 2026 duckers
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtCore
import QtQuick.Layouts
import org.kde.plasma.plasma5support as P5Support
import "../code/upower.js" as Upower
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: page
    property alias cfg_orientation: orientationBox.currentIndex
    property alias cfg_percentPosition: positionBox.currentIndex
    property alias cfg_listMode: listModeCheck.checked
    property alias cfg_useCustomIcons: customIconsCheck.checked
    // icon resolution: 0 = original, otherwise thumbnail size in px
    readonly property var resValues: [0, 64, 128, 256, 512, 1024, 2048, 4096, 8192]
    property int cfg_iconResolution: 512
    property alias cfg_showTimeToFull: ttfCheck.checked
    property alias cfg_showChargeSpeed: speedCheck.checked
    property var cfg_chargeCurves: []
    property alias cfg_showTimeLeft: leftCheck.checked
    property alias cfg_adaptToUsage: usageCheck.checked
    property alias cfg_estimateSteps: stepsCheck.checked
    property alias cfg_detectBatterySets: setsCheck.checked
    property alias cfg_timeFormat: timeFormatBox.currentIndex
    property string cfg_curveReset
    property alias cfg_showBatteryGauge: gaugeCheck.checked
    property alias cfg_gaugeStep: gaugeStepBox.currentIndex
    property alias cfg_sameFont: sameFontCheck.checked
    property string cfg_nameFontFamily
    property alias cfg_nameFontSize: nameSizeBox.value
    property string cfg_pctFontFamily
    property alias cfg_pctFontSize: pctSizeBox.value
    // installed fonts are only listed when a font dropdown is first opened
    property var fontList: [i18n("Default")]
    function loadFonts() { if (fontList.length <= 1) fontList = [i18n("Default")].concat(Qt.fontFamilies()) }
    function famIndex(f) { const i = fontList.indexOf(f); return f && i > 0 ? i : 0 }
    function fontLabel(f) { return f ? f : i18n("Default") }
    property alias cfg_iconSize: iconSizeBox.currentIndex
    property alias cfg_sizeMode: sizeModeBox.currentIndex
    property alias cfg_showTitle: titleCheck.checked
    property alias cfg_autoAddDevices: autoAddCheck.checked
    property alias cfg_showNames: namesCheck.checked
    property alias cfg_showIcons: iconsCheck.checked
    property alias cfg_showPercent: percentCheck.checked

    readonly property string iconDirUrl: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/battery-plus/icons"
    readonly property string iconDir: decodeURIComponent(iconDirUrl.toString().replace(/^file:\/\//, ""))

    property var cfg_typeOverrides: []
    property var cfg_deviceNames: []
    property bool renameOpen: false
    function nameFor(id) { return Upower.nameMap(cfg_deviceNames)[id] || "" }
    // connected devices, plus renamed ones that aren't connected right now (so their name can still be changed)
    // names as they were when the list was opened: typing doesn't rebuild the list (and lose the cursor)
    property var namesWhenOpened: []
    readonly property var renameList: {
        const l = foundDevices.map(d => ({ id: d.id, name: d.name, connected: true }))
        const m = Upower.nameMap(namesWhenOpened)
        for (const id in m) if (!l.some(d => d.id === id)) l.push({ id: id, name: m[id], connected: false })
        return l
    }
    function setName(id, name) {
        const list = cfg_deviceNames.filter(e => e.indexOf("=") <= 0 || e.slice(0, e.indexOf("=")) !== id)
        if (name.trim()) list.push(id + "=" + name.trim())
        cfg_deviceNames = list
    }
    property var foundDevices: []
    readonly property var typeKeys:  ["", "Battery", "Mouse", "Keyboard", "Headset", "Phone", "GamingInput", "Tablet", "Pen"]
    readonly property var typeNames: [i18n("Automatic"), i18n("Battery"), i18n("Mouse"), i18n("Keyboard"), i18n("Headset"), i18n("Phone"), i18n("Gamepad"), i18n("Tablet"), i18n("Pen")]
    function overrideFor(name) {
        for (const e of cfg_typeOverrides) if (e.startsWith(name + "=")) return e.slice(name.length + 1)
        return ""
    }
    function setOverride(name, type) {
        const list = cfg_typeOverrides.filter(e => !e.startsWith(name + "="))
        if (type) list.push(name + "=" + type)
        cfg_typeOverrides = list
    }
    P5Support.DataSource {
        id: lister
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            const list = Upower.parse(data["stdout"] || "", [], i18n("Laptop battery"))
            // only replace the list when the devices changed, so the rename/type fields
            // aren't rebuilt (and lose the cursor) on every refresh
            const key = l => l.map(d => d.id + "|" + d.name + "|" + d.detectedType).join(",")
            if (key(list) !== key(foundDevices)) foundDevices = list
        }
    }
    // re-read the devices while the page is open: a controller that was asleep or
    // reconnecting when the page opened shows up as soon as upower reports it
    Timer {
        interval: 5000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: lister.connectSource("LC_ALL=C upower --dump #" + Date.now())
    }
    property string addStatus: ""
    // The add-icon window (and its file dialog) is only built when it's first needed:
    // creating a file dialog loads KDE's whole file-dialog stack, which froze
    // plasmashell for seconds when the settings page opened.
    Loader {
        id: addWinLoader
        active: false
        sourceComponent: AddIconWindow {
            devices: page.foundDevices
            iconDir: page.iconDir
            onSaved: (name) => {
                customIconsCheck.checked = true
                page.addStatus = i18n("Icon saved for %1. Custom images are switched on — press Apply or OK.", name)
            }
        }
    }
    function openAddIcon() {
        addWinLoader.active = true
        addWinLoader.item.start()
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => { disconnectSource(source); Qt.openUrlExternally(iconDirUrl) }
    }

    Kirigami.FormLayout {
        QQC2.CheckBox {
            id: autoAddCheck
            Kirigami.FormData.label: i18n("New devices:")
            text: i18n("Show automatically when they connect")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.text: i18n("Every device that connects, new or known, is ticked in the device picker. If you untick one, it stays hidden until it disconnects (or Plasma restarts) and shows again the next time it connects.")
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.CheckBox { id: titleCheck; Kirigami.FormData.label: i18n("Show:"); text: i18n("\"Battery Plus\" title") }
        QQC2.CheckBox { id: namesCheck; text: i18n("Device names") }
        QQC2.CheckBox { id: iconsCheck; text: i18n("Device icons") }
        QQC2.CheckBox { id: percentCheck; text: i18n("Battery percentage") }
        QQC2.CheckBox { id: gaugeCheck; text: i18n("Battery level gauge") }
        QQC2.ComboBox {
            id: gaugeStepBox
            Kirigami.FormData.label: i18n("Gauge changes every:")
            enabled: gaugeCheck.checked
            model: [i18n("1%"), i18n("5%"), i18n("10%")]
        }
        QQC2.CheckBox {
            id: stepsCheck
            text: i18n("Estimate every 1% for devices that report in 10% or 5% steps")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.text: i18n("Some devices (many Bluetooth headphones) only report 100, 90, 80 ... A device counts as one after it has dropped by exactly 10% (or 5%) twice while connected; a big drop while it was disconnected doesn't count. The levels in between are estimated from the learned curve and shown with \"~\".")
        }
        Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Battery time") }
        QQC2.CheckBox {
            id: ttfCheck
            Kirigami.FormData.label: i18n("Charging:")
            text: i18n("Show time until full (and keep learning the charging curve)")
        }
        QQC2.Label {
            visible: ttfCheck.checked
            text: i18n("Learns from your own charging habits: every charge adds the steps it passes through. Tip: one charge from nearly empty to 100% fills in the whole curve right away, including the slow part near the end.")
            opacity: 0.7; font: Kirigami.Theme.smallFont; wrapMode: Text.WordWrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }
        QQC2.CheckBox { id: speedCheck; text: i18n("Show charging speed (minutes per 1%)"); enabled: ttfCheck.checked }
        QQC2.Button {
            text: i18n("Forget charging curves")
            icon.name: "edit-clear-history"
            onClicked: cfg_curveReset = "charge:" + Date.now()
        }
        QQC2.CheckBox {
            id: leftCheck
            Kirigami.FormData.label: i18n("On battery:")
            text: i18n("Show time left (and learn a discharging curve)")
        }
        QQC2.Label {
            visible: leftCheck.checked
            text: i18n("Learns from how you use your devices: every drop in % is timed and added, so partial use fills it in over time. Tip: using a device from 100% until it is nearly empty once fills in the whole curve right away.")
            opacity: 0.7; font: Kirigami.Theme.smallFont; wrapMode: Text.WordWrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }
        QQC2.CheckBox {
            id: usageCheck
            enabled: leftCheck.checked
            text: i18n("Adjust time left to current usage")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.text: i18n("Compares each drop with the learned curve. Heavy use (gaming with rumble, loud music) shortens the time left, light use lengthens it, like a laptop's battery estimate. Shown as \"usage ×1.5\" (1.5 times the usual drain). Resets when the device disconnects or charges.")
        }
        QQC2.CheckBox {
            id: setsCheck
            enabled: leftCheck.checked
            text: i18n("Detect battery sets (separate curves for different batteries)")
        }
        QQC2.Label {
            visible: setsCheck.checked && leftCheck.checked
            text: i18n("For devices with replaceable batteries (e.g. AA in Xbox controllers). After a battery swap or a charge, the first few drops are compared with earlier sets; the closest one is used, or a new set is started.")
            opacity: 0.7; font: Kirigami.Theme.smallFont; wrapMode: Text.WordWrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }
        QQC2.Button {
            text: i18n("Forget discharging curves")
            icon.name: "edit-clear-history"
            onClicked: cfg_curveReset = "discharge:" + Date.now()
        }
        QQC2.ComboBox {
            id: timeFormatBox
            Kirigami.FormData.label: i18n("Time format:")
            model: [i18n("Automatic (45m · 3h 20m · 2d 4h)"), i18n("Hours and minutes (52h 10m)"),
                    i18n("Hours (52 hours)"), i18n("Days and hours (2 days 4 hours)")]
        }
        QQC2.Label {
            text: i18n("Turning a setting off stops learning, but keeps the curve learned so far. Changes to \"Forget\" apply when you press Apply.")
            opacity: 0.7; wrapMode: Text.WordWrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }
        Item { Kirigami.FormData.isSection: true }

        Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Fonts") }
        QQC2.CheckBox {
            id: sameFontCheck
            Kirigami.FormData.label: i18n("Fonts:")
            text: i18n("Use one font and size for name and percentage")
        }
        RowLayout {
            Kirigami.FormData.label: sameFontCheck.checked ? i18n("Name & percentage:") : i18n("Device name:")
            QQC2.ComboBox {
                // until the list is loaded, show just the saved font
                model: fontList.length > 1 ? fontList : [fontLabel(cfg_nameFontFamily)]
                currentIndex: fontList.length > 1 ? famIndex(cfg_nameFontFamily) : 0
                onPressedChanged: if (pressed) page.loadFonts()
                onActiveFocusChanged: if (activeFocus) page.loadFonts()
                onActivated: cfg_nameFontFamily = currentIndex > 0 ? currentText : ""
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
            }
            QQC2.SpinBox {
                id: nameSizeBox
                from: 0; to: 72
                textFromValue: (v) => v === 0 ? i18n("Default") : v + " pt"
                valueFromText: (t) => parseInt(t) || 0
            }
        }
        RowLayout {
            visible: !sameFontCheck.checked
            Kirigami.FormData.label: i18n("Percentage:")
            QQC2.ComboBox {
                // until the list is loaded, show just the saved font
                model: fontList.length > 1 ? fontList : [fontLabel(cfg_pctFontFamily)]
                currentIndex: fontList.length > 1 ? famIndex(cfg_pctFontFamily) : 0
                onPressedChanged: if (pressed) page.loadFonts()
                onActiveFocusChanged: if (activeFocus) page.loadFonts()
                onActivated: cfg_pctFontFamily = currentIndex > 0 ? currentText : ""
                Layout.preferredWidth: Kirigami.Units.gridUnit * 12
            }
            QQC2.SpinBox {
                id: pctSizeBox
                from: 0; to: 72
                textFromValue: (v) => v === 0 ? i18n("Default") : v + " pt"
                valueFromText: (t) => parseInt(t) || 0
            }
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.ComboBox {
            id: sizeModeBox
            Kirigami.FormData.label: i18n("Widget size:")
            model: [i18n("Automatic (fits the devices)"), i18n("Manual (drag the widget's edges to resize)")]
        }
        QQC2.ComboBox {
            id: iconSizeBox
            Kirigami.FormData.label: i18n("Icon size:")
            model: [i18n("Automatic (fill space)"), i18n("Small (48 px)"), i18n("Medium (96 px)"), i18n("Large (144 px)"), i18n("Extra large (192 px)"), i18n("Huge (256 px)")]
        }
        Item { Kirigami.FormData.isSection: true }
        QQC2.ComboBox {
            id: orientationBox
            Kirigami.FormData.label: i18n("Arrange devices:")
            model: [i18n("Vertically"), i18n("Horizontally"), i18n("Grid (2×2, 3×3, …)")]
        }
        QQC2.ComboBox {
            id: positionBox
            Kirigami.FormData.label: i18n("Percentage position:")
            model: [i18n("Left of icon"), i18n("Right of icon"), i18n("Above icon"), i18n("Below icon")]
        }
        QQC2.CheckBox {
            id: listModeCheck
            Kirigami.FormData.label: i18n("View:")
            text: i18n("Show all devices as a list")
        }
        QQC2.ButtonGroup { id: iconGroup }
        QQC2.RadioButton {
            Kirigami.FormData.label: i18n("Icons:")
            text: i18n("Generic device icons")
            checked: !customIconsCheck.checked
            QQC2.ButtonGroup.group: iconGroup
        }
        QQC2.RadioButton {
            id: customIconsCheck
            text: i18n("Use custom images")
            QQC2.ButtonGroup.group: iconGroup
        }
        QQC2.ComboBox {
            id: resBox
            Kirigami.FormData.label: i18n("Icon resolution:")
            enabled: customIconsCheck.checked
            model: page.resValues.map(v => v === 0 ? i18n("Original (full size)") : i18n("%1 × %1", v))
            currentIndex: Math.max(0, page.resValues.indexOf(page.cfg_iconResolution))
            onActivated: (i) => page.cfg_iconResolution = page.resValues[i]
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.text: i18n("Custom images are shown from a thumbnail of this size, made from the full-resolution original when you press Apply. Images already smaller than this are shown at their own size. Lower uses less memory; Original uses the full image.")
        }
        QQC2.Button {
            text: i18n("Add custom icon…")
            icon.name: "list-add"
            enabled: foundDevices.length > 0
            onClicked: page.openAddIcon()
        }
        QQC2.Label {
            visible: addStatus !== ""
            text: addStatus
            wrapMode: Text.WordWrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }
        QQC2.Button {
            text: i18n("Open icon folder")
            icon.name: "folder-open"
            onClicked: exec.connectSource("mkdir -p '" + iconDir.replace(/'/g, "'\\''") + "'")
        }
        QQC2.Label {
            text: i18n("See README.txt in that folder for how to name your images.\nIt lists your connected devices and updates automatically.")
            opacity: 0.7
            wrapMode: Text.WordWrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }
        Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Device names") }
        QQC2.Button {
            text: page.renameOpen ? i18n("Done renaming") : i18n("Rename devices…")
            icon.name: "edit-rename"
            enabled: page.renameList.length > 0
            onClicked: { page.namesWhenOpened = page.cfg_deviceNames.slice(); page.renameOpen = !page.renameOpen }
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.text: i18n("Give devices your own names (e.g. \"PS5 controller\"). The widget resizes to fit. Leave a field empty to use the device's own name.")
        }
        // one block, so fields added later (a device that connects while the page is
        // open) stay here instead of being placed at the end of the form
        ColumnLayout {
            visible: page.renameOpen
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: page.renameOpen ? page.renameList : []
                RowLayout {
                    QQC2.Label {
                        text: modelData.connected ? modelData.name : i18n("%1 (not connected)", modelData.name)
                        elide: Text.ElideRight
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                        horizontalAlignment: Text.AlignRight
                        opacity: modelData.connected ? 1 : 0.6
                    }
                    QQC2.TextField {
                        // filled once, not bound: a binding would re-read the saved (trimmed)
                        // name on every key press and eat the space just typed
                        Component.onCompleted: text = page.nameFor(modelData.id)
                        placeholderText: modelData.name
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                        onTextEdited: page.setName(modelData.id, text)
                    }
                }
            }
        }

        Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Device types") }
        QQC2.Label {
            text: i18n("If a device shows the wrong type (e.g. a mouse listed as a keyboard), change it here.")
            opacity: 0.7
            wrapMode: Text.WordWrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }
        QQC2.Label {
            visible: foundDevices.length === 0
            text: i18n("No devices found right now.")
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: foundDevices
                RowLayout {
                    QQC2.Label {
                        text: modelData.name
                        elide: Text.ElideRight
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                        horizontalAlignment: Text.AlignRight
                    }
                    QQC2.ComboBox {
                        model: [i18n("Automatic (%1)", typeNames[Math.max(1, typeKeys.indexOf(modelData.detectedType))] || modelData.detectedType)].concat(typeNames.slice(1))
                        currentIndex: Math.max(0, typeKeys.indexOf(overrideFor(modelData.name)))
                        onActivated: setOverride(modelData.name, typeKeys[currentIndex])
                    }
                }
            }
        }
    }
}
