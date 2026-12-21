// SPDX-FileCopyrightText: 2026 duckers
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support
import "../code/upower.js" as Upower

// Two-step window: 1) drop an image  2) pick which device it belongs to
Window {
    id: win
    title: i18n("Add custom icon")
    width: Kirigami.Units.gridUnit * 24
    height: Kirigami.Units.gridUnit * 22
    minimumWidth: Kirigami.Units.gridUnit * 18
    minimumHeight: Kirigami.Units.gridUnit * 16
    modality: Qt.ApplicationModal
    color: Kirigami.Theme.backgroundColor

    property var devices: []
    property string iconDir: ""
    property string file: ""           // local path of the chosen image
    property string status: ""
    property bool busy: false
    signal saved(string deviceName)

    readonly property string scriptPath: decodeURIComponent(Qt.resolvedUrl("../code/add-icon.sh").toString().replace(/^file:\/\//, ""))
    readonly property string rgbScript: decodeURIComponent(Qt.resolvedUrl("../code/rgb-live.py").toString().replace(/^file:\/\//, ""))
    readonly property var exts: ["png", "jpg", "jpeg", "webp", "avif", "bmp"]

    function start() { file = ""; status = ""; busy = false; deviceList.currentIndex = 0; show(); raise(); requestActivate() }
    function useUrl(u) {
        const p = decodeURIComponent(String(u).replace(/^file:\/\//, ""))
        const ext = p.split(".").pop().toLowerCase()
        if (exts.indexOf(ext) === -1) { status = i18n("That isn't a supported image (png, jpg, webp, avif, bmp)."); return }
        file = p; status = ""
    }

    Loader {                      // file dialog only built when "Browse…" is clicked
        id: browseLoader
        active: false
        sourceComponent: FileDialog {
            title: i18n("Choose an image")
            nameFilters: [i18n("Images (*.png *.jpg *.jpeg *.webp *.avif *.bmp)")]
            onAccepted: win.useUrl(selectedFile)
        }
    }


    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: (source, data) => {
            disconnectSource(source)
            win.busy = false
            const outp = ((data["stdout"] || "") + (data["stderr"] || "")).trim()
            if (outp.indexOf("OK") !== -1) {
                win.saved(win.devices[deviceList.currentIndex].name)
                win.close()
            } else {
                win.status = outp || i18n("Something went wrong.")
            }
        }
    }
    function save() {
        const dev = devices[deviceList.currentIndex]
        if (!dev || !file) return
        // bound to this exact device by serial when it has one, otherwise by name.
        // Full resolution goes to original/; the widget makes thumbnails from it.
        // Any earlier image for this device (here or in the top folder) is replaced.
        const name = Upower.slug(dev.serial || dev.baseName || dev.name)
        const base = iconDir + "/original/" + name
        const exts = ["svg", "png", "jpg", "jpeg", "webp", "gif", "avif", "bmp"]
        const clearOld = "mkdir -p " + Upower.shq(iconDir + "/original") + "; rm -f "
            + exts.reduce((l, e) => l.concat([iconDir + "/" + name + "." + e, base + "." + e]), [])
                  .filter(p => p !== file)              // never delete the image being added
                  .map(p => Upower.shq(p)).join(" ") + "; "
        if (liveRgb.checked) {
            busy = true; status = i18n("Finding the RGB lighting and rendering the animation… (a few seconds)")
            runner.connectSource(clearOld
                + "python3 -I " + Upower.shq(rgbScript) + " " + Upower.shq(file) + " " + Upower.shq(base + ".webp") + " 320 2>&1; true #" + Date.now())
        } else {
            busy = true; status = i18n("Cropping and saving…")
            runner.connectSource(clearOld + "sh " + Upower.shq(scriptPath) + " " + Upower.shq(file) + " " + Upower.shq(base + ".png") + " 2>&1; true #" + Date.now())
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        // ================= step 1: drop =================
        Rectangle {
            visible: win.file === ""
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Kirigami.Units.cornerRadius * 2
            color: drop.containsDrag ? Qt.alpha(Kirigami.Theme.highlightColor, 0.2) : "transparent"
            border.width: 2
            border.color: drop.containsDrag ? Kirigami.Theme.highlightColor
                                            : Qt.alpha(Kirigami.Theme.textColor, 0.3)

            DropArea {
                id: drop
                anchors.fill: parent
                keys: ["text/uri-list"]
                onDropped: (ev) => { if (ev.hasUrls && ev.urls.length) win.useUrl(ev.urls[0]) }
            }
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: "document-import"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                    Layout.preferredHeight: Kirigami.Units.iconSizes.huge
                    Layout.alignment: Qt.AlignHCenter
                    opacity: 0.6
                }
                Kirigami.Heading { level: 3; text: i18n("Drag and drop image here"); Layout.alignment: Qt.AlignHCenter }
                QQC2.Label { text: i18n("or"); opacity: 0.6; Layout.alignment: Qt.AlignHCenter }
                QQC2.Button {
                    text: i18n("Browse…")
                    icon.name: "document-open"
                    Layout.alignment: Qt.AlignHCenter
                    onClicked: { browseLoader.active = true; browseLoader.item.open() }
                }
                QQC2.Label {
                    text: i18n("Transparent edges are trimmed automatically.")
                    opacity: 0.6; font: Kirigami.Theme.smallFont
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }

        // ================= step 2: which device =================
        ColumnLayout {
            visible: win.file !== ""
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Heading { level: 2; text: i18n("Which device is this?") }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Kirigami.Units.largeSpacing
                Image {
                    source: win.file ? "file://" + win.file : ""
                    sourceSize.width: Kirigami.Units.iconSizes.enormous
                    sourceSize.height: Kirigami.Units.iconSizes.enormous
                    fillMode: Image.PreserveAspectFit
                    Layout.preferredWidth: Kirigami.Units.iconSizes.enormous
                    Layout.preferredHeight: Kirigami.Units.iconSizes.enormous
                    Layout.alignment: Qt.AlignTop
                }
                QQC2.ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    ListView {
                        id: deviceList
                        model: win.devices
                        clip: true
                        delegate: QQC2.RadioDelegate {
                            width: ListView.view.width
                            text: modelData.serial ? modelData.name + "  ·  " + modelData.serial : modelData.name
                            checked: ListView.isCurrentItem
                            onClicked: deviceList.currentIndex = index
                        }
                    }
                }
            }
            QQC2.CheckBox {
                id: liveRgb
                text: i18n("Live RGB: find the RGB lighting and animate it")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: i18n("Detects light strips automatically and renders a flowing rainbow wave (animated WebP). Needs python-numpy, python-scipy, python-pillow and python-scikit-image.")
            }
            RowLayout {
                QQC2.Button { text: i18n("Back"); icon.name: "go-previous"; enabled: !win.busy; onClicked: { win.file = ""; win.status = "" } }
                Item { Layout.fillWidth: true }
                QQC2.Button { text: i18n("Cancel"); enabled: !win.busy; onClicked: win.close() }
                QQC2.Button {
                    text: i18n("Save icon"); icon.name: "document-save"
                    enabled: !win.busy && win.devices.length > 0
                    highlighted: true
                    onClicked: win.save()
                }
            }
        }

        QQC2.Label {
            visible: win.status !== ""
            text: win.status
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
