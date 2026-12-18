// SPDX-FileCopyrightText: 2026 duckers
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import org.kde.kirigami as Kirigami

// Device icon: a theme icon name, a still image, or an animated GIF/WebP custom icon
Item {
    id: di
    property string source
    readonly property bool animated: /^file:.*\.(gif|webp)$/i.test(source)
    implicitWidth: Kirigami.Units.iconSizes.medium
    implicitHeight: implicitWidth

    Kirigami.Icon {
        anchors.fill: parent
        visible: !di.animated
        source: di.animated ? "" : di.source
    }
    AnimatedImage {
        anchors.fill: parent
        visible: di.animated
        source: di.animated ? di.source : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        playing: visible && di.visible && status === AnimatedImage.Ready
        cache: false
    }
}
