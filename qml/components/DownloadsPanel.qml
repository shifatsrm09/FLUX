import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "MediaFormatter.js" as Formatter

// Downloads popup (opened from the download button in the title bar).
// Shows active downloads and history with 1-click play, resume, and remove actions.
Popup {
    id: panel

    // Ask the app to open the Library page
    signal libraryRequested(string rel)
    // Ask the app to play a completed download file
    signal playRequested(string url, string title)

    // Distance from the window edge (matches the title bar position)
    property real edgeMargin: 16
    property real panelTopMargin: 44

    readonly property real maxHeight: (parent ? parent.height : 600) - panelTopMargin - 40
    readonly property int activeCount: fluxDownloads ? fluxDownloads.activeCount : 0
    readonly property int historyCount: (fluxDownloads && fluxDownloads.history) ? fluxDownloads.history.length : 0
    readonly property bool hasItems: activeCount > 0 || historyCount > 0

    // Shared FLUX palette
    readonly property color cSidebarBg: Theme.bg
    readonly property color cContentBg: Theme.bgRaised
    readonly property color cBorder: Theme.border
    readonly property color cCardBg: Theme.surface
    readonly property color cCardBorder: Theme.border
    readonly property color cAccent: Theme.accent
    readonly property color cTextWhite: Theme.text
    readonly property color cTextDim: Theme.textDim
    readonly property color cTextMute: Theme.textMute

    parent: Overlay.overlay
    x: parent ? Math.max(16, parent.width - width - edgeMargin) : 0
    y: panelTopMargin
    width: Math.min(hasItems ? 460 : 320, (parent ? parent.width : 460) - 2 * edgeMargin)
    height: Math.min(header.implicitHeight + 28 + (hasItems ? scrollContent.implicitHeight + 8 : emptyState.implicitHeight + 20), maxHeight)
    modal: false
    focus: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 }
        NumberAnimation { property: "y"; from: panel.y - 8; to: panel.y; duration: 160; easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 90 }
    }

    // Settings-style Square Border Background
    background: Rectangle {
        radius: 0
        color: panel.cContentBg
        border.width: 1
        border.color: panel.cBorder
    }

    component SquareIconButton: Rectangle {
        id: sibRoot
        property string iconName: ""
        property int iconSize: 14
        property color iconColor: panel.cTextWhite
        property string tip: ""
        signal clicked()

        implicitWidth: 28
        implicitHeight: 28
        radius: 0
        color: sibMouse.pressed ? Theme.secondaryPressed
             : sibMouse.containsMouse ? Theme.secondaryHover : "transparent"

        Behavior on color { ColorAnimation { duration: 100 } }

        FluxIcon {
            anchors.centerIn: parent
            name: sibRoot.iconName
            size: sibRoot.iconSize
            color: sibRoot.iconColor
        }

        FluxToolTip {
            visible: sibMouse.containsMouse && sibRoot.tip !== ""
            text: sibRoot.tip
        }

        MouseArea {
            id: sibMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sibRoot.clicked()
        }
    }

    contentItem: ColumnLayout {
        spacing: 0

        // ---- Header ----
        RowLayout {
            id: header
            Layout.fillWidth: true
            Layout.leftMargin: 20
            Layout.rightMargin: 16
            Layout.topMargin: 16
            Layout.bottomMargin: 12
            spacing: 10

            FluxIcon {
                name: "download"
                size: 22
                Layout.preferredWidth: size
                Layout.preferredHeight: size
                color: panel.cAccent
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "Downloads"
                color: panel.cTextWhite
                font.family: Theme.fontFamily
                font.pixelSize: 18
                font.weight: Font.Bold
                Layout.alignment: Qt.AlignVCenter
            }

            Rectangle {
                visible: panel.activeCount > 0
                implicitWidth: Math.max(18, countLabel.implicitWidth + 8)
                implicitHeight: 18
                radius: 0
                color: Theme.primary
                Layout.alignment: Qt.AlignVCenter

                Text {
                    id: countLabel
                    anchors.centerIn: parent
                    text: panel.activeCount
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }
            }

            Item { Layout.fillWidth: true }

            FluxButton {
                visible: panel.historyCount > 0
                text: "Clear all"
                variant: "ghost"
                leftPadding: 10
                rightPadding: 10
                implicitHeight: 28
                onClicked: {
                    if (fluxDownloads) fluxDownloads.clearHistory()
                }
            }

            SquareIconButton {
                iconName: "close"
                iconSize: 14
                iconColor: panel.cTextDim
                implicitWidth: 28
                implicitHeight: 28
                tip: "Close"
                onClicked: panel.close()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                id: emptyState
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 16
                visible: !panel.hasItems

                Text {
                    Layout.fillWidth: true
                    text: "No downloads yet"
                    color: Theme.textDim
                    font.pixelSize: 13
                }

                FluxButton {
                    Layout.fillWidth: true
                    text: "Open Library"
                    implicitHeight: 38
                    enabled: !(fluxTeleparty && fluxTeleparty.active)
                    onClicked: panel.libraryRequested("")
                }
            }

            // Scrollable list when items exist
            Flickable {
                anchors.fill: parent
                clip: true
                visible: panel.hasItems
                contentWidth: width
                contentHeight: scrollContent.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: FluxScrollBar { }

                ColumnLayout {
                    id: scrollContent
                    width: parent.width
                    spacing: 0

                    // ---- Active Downloads ----
                    Repeater {
                        model: fluxDownloads
                        delegate: Item {
                            id: row

                            required property int jobId
                            required property string jobTitle
                            required property string kind
                            required property string category
                            required property string status
                            required property real progress
                            required property string detail
                            required property bool isActive

                            width: scrollContent.width
                            height: row.isActive ? 76 : 0
                            visible: height > 0
                            opacity: row.isActive ? 1.0 : 0.0
                            clip: true

                            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 150 } }

                            Rectangle {
                                anchors.fill: parent
                                color: rowHover.hovered ? panel.cCardBg : "transparent"
                            }

                            HoverHandler { id: rowHover }

                            RowLayout {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 16
                                anchors.rightMargin: 12
                                spacing: 12

                                // Kind badge
                                Rectangle {
                                    implicitWidth: 36
                                    implicitHeight: 36
                                    radius: 0
                                    color: panel.cSidebarBg
                                    border.width: 1
                                    border.color: panel.cCardBorder
                                    Layout.alignment: Qt.AlignVCenter

                                    FluxIcon {
                                        anchors.centerIn: parent
                                        name: row.kind === "pack" ? "folder" : "download"
                                        size: 16
                                        color: panel.cAccent
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Text {
                                            text: Formatter.display(fluxUser, row.jobTitle, "", false)
                                            color: panel.cTextWhite
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideMiddle
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: row.category
                                            color: panel.cTextMute
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            font.letterSpacing: 0.8
                                        }
                                    }

                                    Text {
                                        text: row.detail
                                        color: panel.cTextDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    // Progress bar
                                    Rectangle {
                                        id: track

                                        Layout.fillWidth: true
                                        implicitHeight: 4
                                        radius: 0
                                        color: panel.cSidebarBg
                                        border.width: 1
                                        border.color: panel.cCardBorder

                                        Rectangle {
                                            width: row.status === "scanning" ? 0 : parent.width * Math.max(0, Math.min(1, row.progress))
                                            height: parent.height
                                            radius: 0
                                            color: row.status === "paused" ? panel.cTextDim : Theme.primary

                                            Behavior on width { NumberAnimation { duration: 180 } }
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                        }

                                        // Indeterminate shimmer while scanning a folder
                                        Rectangle {
                                            visible: row.status === "scanning"
                                            width: parent.width * 0.3
                                            height: parent.height
                                            radius: 0
                                            color: Theme.primary

                                            SequentialAnimation on x {
                                                running: row.status === "scanning" && row.isActive
                                                loops: Animation.Infinite

                                                NumberAnimation { from: 0; to: track.width * 0.7; duration: 900; easing.type: Easing.InOutSine }
                                                NumberAnimation { from: track.width * 0.7; to: 0; duration: 900; easing.type: Easing.InOutSine }
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    spacing: 4
                                    Layout.alignment: Qt.AlignVCenter

                                    SquareIconButton {
                                        iconName: row.status === "paused" ? "play" : "pause"
                                        iconSize: 13
                                        iconColor: panel.cTextWhite
                                        implicitWidth: 28
                                        implicitHeight: 28
                                        tip: row.status === "paused" ? "Resume" : "Pause"
                                        onClicked: fluxDownloads.togglePause(row.jobId)
                                    }

                                    SquareIconButton {
                                        iconName: "close"
                                        iconSize: 13
                                        iconColor: panel.cTextWhite
                                        implicitWidth: 28
                                        implicitHeight: 28
                                        tip: "Cancel"
                                        onClicked: fluxDownloads.cancel(row.jobId)
                                    }
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 16
                                height: 1
                                color: panel.cBorder
                            }
                        }
                    }

                    // Section separator if active downloads exist above history
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32
                        color: "transparent"
                        visible: panel.activeCount > 0 && panel.historyCount > 0

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Downloads & History"
                            color: panel.cAccent
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 0.7
                        }
                    }

                    // ---- Completed & Unfinished History ----
                    Repeater {
                        model: fluxDownloads ? fluxDownloads.history : []
                        delegate: Item {
                            id: histItem
                            required property var modelData

                            readonly property bool isDone: modelData.status === "done"
                            readonly property bool isPack: modelData.kind === "pack" || modelData.isPack === true

                            function activateItem() {
                                if (histItem.isDone) {
                                    if (histItem.isPack) {
                                        var rel = modelData.libraryRel || (fluxDownloads ? fluxDownloads.offlineRelForPath(modelData.destination) : "")
                                        panel.libraryRequested(rel)
                                    } else {
                                        var fullPath = modelData.filePath || (modelData.destination + "/" + (modelData.fileName || ""))
                                        var url = modelData.fileUrl || ("file:///" + fullPath.split("\\").join("/"))
                                        panel.playRequested(url, modelData.title || "")
                                    }
                                } else {
                                    fluxDownloads.resumeHistory(modelData.key)
                                }
                            }

                            width: scrollContent.width
                            height: 62

                            Rectangle {
                                anchors.fill: parent
                                color: histHover.hovered ? panel.cCardBg : "transparent"
                            }

                            HoverHandler {
                                id: histHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                acceptedButtons: Qt.LeftButton
                                onTapped: histItem.activateItem()
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 12
                                spacing: 12

                                Rectangle {
                                    implicitWidth: 36
                                    implicitHeight: 36
                                    radius: 0
                                    color: histItem.isDone ? Theme.alpha(Theme.success, 0.13) : panel.cSidebarBg
                                    border.width: 1
                                    border.color: histItem.isDone ? Theme.success : panel.cCardBorder
                                    Layout.alignment: Qt.AlignVCenter

                                    FluxIcon {
                                        anchors.centerIn: parent
                                        name: histItem.isPack ? "folder" : (histItem.isDone ? "check" : "download")
                                        size: 16
                                        color: histItem.isDone ? Theme.success : panel.cTextDim
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 3

                                    Text {
                                        text: Formatter.display(fluxUser, modelData.title, modelData.fileUrl || modelData.filePath, false) || "Download"
                                        color: panel.cTextWhite
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideMiddle
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: {
                                            var st = (histItem.isDone ? "Completed" :
                                                      modelData.status === "interrupted" ? "Interrupted" :
                                                      modelData.status === "failed" ? "Failed" :
                                                      modelData.status === "cancelled" ? "Cancelled" : modelData.status)
                                            return st + (modelData.detail ? (" \u00B7 " + modelData.detail) : "")
                                        }
                                        color: histItem.isDone ? panel.cTextMute : panel.cTextDim
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                RowLayout {
                                    spacing: 4
                                    Layout.alignment: Qt.AlignVCenter

                                    // Action button: Play (if done) or Resume (if unfinished)
                                    SquareIconButton {
                                        iconName: "play"
                                        iconSize: 13
                                        iconColor: histItem.isDone ? Theme.success : panel.cTextWhite
                                        implicitWidth: 28
                                        implicitHeight: 28
                                        tip: histItem.isDone ? (histItem.isPack ? "Open folder in Library" : "Play") : "Resume download"
                                        onClicked: histItem.activateItem()
                                    }

                                    // Cross button: Remove from log / history
                                    SquareIconButton {
                                        iconName: "close"
                                        iconSize: 13
                                        iconColor: panel.cTextDim
                                        implicitWidth: 28
                                        implicitHeight: 28
                                        tip: "Remove from list"
                                        onClicked: fluxDownloads.removeHistory(modelData.key)
                                    }
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 16
                                height: 1
                                color: panel.cBorder
                            }
                        }
                    }
                }
            }
        }
    }
}
