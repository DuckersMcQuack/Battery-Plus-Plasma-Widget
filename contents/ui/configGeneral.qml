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
    property alias cfg_showTimeToFull: ttfCheck.checked
    property alias cfg_showChargeSpeed: speedCheck.checked
    property var cfg_chargeCurves: []
    property alias cfg_showTimeLeft: leftCheck.checked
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
    property alias cfg_showNames: namesCheck.checked
    property alias cfg_showIcons: iconsCheck.checked
    property alias cfg_showPercent: percentCheck.checked

    readonly property string iconDirUrl: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/battery-plus/icons"
    readonly property string iconDir: decodeURIComponent(iconDirUrl.toString().replace(/^file:\/\//, ""))

    property var cfg_typeOverrides: []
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
        onNewData: (source, data) => { disconnectSource(source); foundDevices = Upower.parse(data["stdout"] || "", [], i18n("Laptop battery")) }
        Component.onCompleted: connectSource("LC_ALL=C upower --dump")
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
            model: [i18n("Vertically"), i18n("Horizontally")]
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
        Repeater {
            model: foundDevices
            QQC2.ComboBox {
                Kirigami.FormData.label: modelData.name + ":"
                model: [i18n("Automatic (%1)", typeNames[Math.max(1, typeKeys.indexOf(modelData.detectedType))] || modelData.detectedType)].concat(typeNames.slice(1))
                currentIndex: Math.max(0, typeKeys.indexOf(overrideFor(modelData.name)))
                onActivated: setOverride(modelData.name, typeKeys[currentIndex])
            }
        }
    }
}
