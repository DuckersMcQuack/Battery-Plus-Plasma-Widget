// SPDX-FileCopyrightText: 2026 duckers
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

// A small battery drawing whose fill follows the exact percentage
Item {
    id: g
    property int percent: 0
    property bool charging: false
    // fill moves in steps of 1, 5 or 10 % (colours still use the exact percentage)
    readonly property int step: [1, 5, 10][Plasmoid.configuration.gaugeStep] || 1
    readonly property int shown: percent >= 100 ? 100 : Math.floor(percent / step) * step
    implicitHeight: Kirigami.Units.iconSizes.small
    implicitWidth: implicitHeight * 2

    readonly property color fillColor: charging ? Kirigami.Theme.positiveTextColor
                                     : percent <= 15 ? Kirigami.Theme.negativeTextColor
                                     : percent <= 30 ? Kirigami.Theme.neutralTextColor
                                     : Kirigami.Theme.textColor
    readonly property real bw: Math.max(1, Math.round(height / 12))

    Rectangle {               // body
        id: body
        x: 0; y: 0
        width: g.width - nub.width
        height: g.height
        radius: g.bw * 2
        color: "transparent"
        border.width: g.bw
        border.color: Kirigami.Theme.textColor
        Rectangle {           // fill
            x: g.bw * 2; y: g.bw * 2
            height: parent.height - g.bw * 4
            width: Math.max(0, (parent.width - g.bw * 4) * Math.min(100, g.shown) / 100)
            radius: g.bw
            color: g.fillColor
        }
    }
    Rectangle {               // terminal nub
        id: nub
        width: Math.max(2, g.bw * 2)
        height: g.height * 0.4
        anchors { left: body.right; verticalCenter: body.verticalCenter }
        color: Kirigami.Theme.textColor
        radius: width / 2
    }
}
