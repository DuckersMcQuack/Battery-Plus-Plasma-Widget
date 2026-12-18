// SPDX-FileCopyrightText: 2026 duckers
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC
import org.kde.kirigami as Kirigami

// One device. Left/right: the icon uses the full tile height, with the name,
// percentage and status next to it. Above/below: the name sits on top.
Item {
    id: tile
    property var device
    property string iconName
    property string stateText
    property string pctText          // level word for level-only devices
    // widest / tallest text block among all shown devices (set by main.qml),
    // so every icon centre lands on the same line
    property real sharedTextW: ownTextW
    property real sharedTextH: ownTextH
    // sizing always counts the full text incl. the status lines (even while they're
    // hidden for lack of room), so the widget makes room for them
    readonly property real ownTextW: showText ? Math.max(cfg.showNames ? nameLabel.implicitWidth : 0,
                                                         pctRow.implicitWidth,
                                                         stateText !== "" ? stateLabel.implicitWidth : 0) : 0
    readonly property real ownTextH: showText ? (cfg.showNames ? nameLabel.implicitHeight : 0)
                                                + ((cfg.showPercent || cfg.showBatteryGauge) ? pctRow.implicitHeight : 0)
                                                + (stateText !== "" ? stateLabel.implicitHeight : 0) : 0

    readonly property var cfg: Plasmoid.configuration
    readonly property int pos: cfg.percentPosition      // 0 L, 1 R, 2 above, 3 below
    readonly property bool sideBySide: pos === 0 || pos === 1
    readonly property real gap: Kirigami.Units.smallSpacing
    readonly property bool showText: cfg.showNames || cfg.showPercent || cfg.showBatteryGauge
    // fonts (percentage uses the name settings when "same font for both" is on)
    readonly property string nameFam: cfg.nameFontFamily
    readonly property int nameSize: cfg.nameFontSize
    readonly property string pctFam: cfg.sameFont ? cfg.nameFontFamily : cfg.pctFontFamily
    readonly property int pctSize: cfg.sameFont ? cfg.nameFontSize : cfg.pctFontSize

    readonly property real nameH: cfg.showNames ? nameLabel.implicitHeight : 0
    readonly property real pctRowH: (cfg.showPercent || cfg.showBatteryGauge) ? pctRow.implicitHeight : 0
    readonly property bool showState: stateText !== "" && (sideBySide
        ? height >= nameH + pctRowH + stateLabel.implicitHeight
        : height - nameH - pctRowH - stateLabel.implicitHeight >= Kirigami.Units.iconSizes.medium)

    readonly property var fixedSizes: [0, 48, 96, 144, 192, 256]
    readonly property real fixedSize: fixedSizes[cfg.iconSize] || 0
    readonly property real maxTextW: Kirigami.Units.gridUnit * 14
    readonly property real colW: Math.min(sharedTextW, maxTextW)
    readonly property real iconSize: Math.floor(fixedSize > 0 ? fixedSize : Math.max(Kirigami.Units.iconSizes.small,
        sideBySide ? Math.min(height - gap * 2, width - (showText ? colW + gap * 4 : gap * 2))
                   : Math.min(height - (showText ? sharedTextH : 0) - gap * 2, width - gap * 2)))

    // the icon + text block, centred in the tile
    readonly property real iconW: cfg.showIcons ? iconSize : 0
    readonly property real spacer: cfg.showIcons && showText ? gap * 2 : 0
    readonly property real blockX: Math.round((width - (iconW + spacer + (showText ? colW : 0))) / 2)
    readonly property real blockY: Math.round((height - (iconW + (showText ? sharedTextH : 0))) / 2)

    implicitWidth: Kirigami.Units.gridUnit * 2
    implicitHeight: Kirigami.Units.gridUnit * 2
    clip: true

    // ---- icon ----
    DeviceIcon {
        id: icon
        visible: tile.cfg.showIcons
        source: tile.iconName
        width: tile.iconSize
        height: tile.iconSize
        x: !tile.sideBySide ? Math.round((tile.width - width) / 2)
           : tile.pos === 1 ? tile.blockX                                   // icon left, text right
           : tile.blockX + (tile.showText ? tile.colW : 0) + tile.spacer     // text left, icon right
        y: tile.sideBySide ? Math.round((tile.height - height) / 2)
           : tile.pos === 3 ? tile.blockY                                   // icon above text
           : tile.blockY + tile.sharedTextH                                 // text above icon
    }

    // ---- name / percentage / status ----
    ColumnLayout {
        id: textCol
        spacing: 0
        readonly property real maxW: tile.maxTextW
        width: Math.min(implicitWidth, maxW)
        visible: tile.showText
        x: !tile.sideBySide ? Math.round((tile.width - width) / 2)
           : tile.pos === 1 ? tile.blockX + tile.iconW + tile.spacer
           : tile.blockX + tile.colW - width
        y: tile.sideBySide ? Math.round((tile.height - height) / 2)
           : tile.pos === 3 ? tile.blockY + tile.iconW
           : tile.blockY + tile.sharedTextH - height
        readonly property int align: !tile.sideBySide || !tile.cfg.showIcons ? Qt.AlignHCenter
                                   : tile.pos === 1 ? Qt.AlignLeft : Qt.AlignRight

        PC.Label {
            id: nameLabel
            visible: tile.cfg.showNames
            text: tile.device ? tile.device.name : ""
            font.bold: true
            font.family: tile.nameFam || Kirigami.Theme.defaultFont.family
            font.pointSize: tile.nameSize > 0 ? tile.nameSize : Kirigami.Theme.defaultFont.pointSize
            elide: Text.ElideRight
            Layout.maximumWidth: textCol.maxW
            Layout.alignment: textCol.align
        }
        RowLayout {
            id: pctRow
            visible: tile.cfg.showPercent || tile.cfg.showBatteryGauge
            spacing: tile.gap
            Layout.alignment: textCol.align
            BatteryGauge {
                visible: tile.cfg.showBatteryGauge && !(tile.device && tile.device.level === "unknown")
                percent: tile.device ? tile.device.percent : 0
                charging: tile.device ? tile.device.state === "Charging" : false
                implicitHeight: Math.round(pctLabel.implicitHeight * 0.6)
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                Layout.alignment: Qt.AlignVCenter
            }
            Kirigami.Heading {
                id: pctLabel
                visible: tile.cfg.showPercent
                level: 2
                text: !tile.device ? "" : tile.device.levelOnly ? tile.pctText : tile.device.percent + "%"
                font.family: tile.pctFam || Kirigami.Theme.defaultFont.family
                font.pointSize: tile.pctSize > 0 ? tile.pctSize : Math.round(Kirigami.Theme.defaultFont.pointSize * 1.3)
            }
        }
        PC.Label {
            id: stateLabel
            visible: tile.showState
            text: tile.stateText
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            Layout.alignment: textCol.align
        }
    }
}
