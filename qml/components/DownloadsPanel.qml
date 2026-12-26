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

    background: Rectangle { color: "#F5121212" }

    component ActionIcon: ToolButton {
        id: actionButton
        required property string iconName
        required property string tip
        implicitWidth: 32
        implicitHeight: 32
        padding: 0
        hoverEnabled: true
        Accessible.name: tip
        background: Rectangle {
            color: actionButton.down ? "#353535" : actionButton.hovered || actionButton.visualFocus ? "#303030" : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        contentItem: Item {
            FluxIcon {
                anchors.centerIn: parent
                name: actionButton.iconName
                size: 16
                color: actionButton.hovered || actionButton.visualFocus ? "#FFFFFF" : "#CCCCCC"
            }
        }
        FluxToolTip {
            visible: actionButton.hovered
            text: actionButton.tip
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

            Text {
                text: "Downloads"
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 17
                font.weight: Font.Bold
            }

            Text {
                visible: panel.activeCount > 0
                text: panel.activeCount + " active"
                color: Theme.textMute
                font.family: Theme.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            Item { Layout.fillWidth: true }

            FluxButton {
                visible: panel.historyCount > 0
                text: "Clear all"
                variant: "ghost"
                implicitHeight: 32
                leftPadding: 10
                rightPadding: 10
                onClicked: {
                    if (fluxDownloads) fluxDownloads.clearHistory()
                }
            }

            ActionIcon {
                iconName: "close"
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
                            readonly property bool running: status === "running" || status === "scanning"
                            required property string status
                            required property real progress
                            required property string detail
                            required property bool isActive

                            Layout.fillWidth: true
                            implicitHeight: 72
                            visible: row.isActive
                            clip: true

                            Rectangle {
                                anchors.fill: parent
                                color: row.running ? "#252525" : rowHover.hovered ? "#1D1D1D" : "transparent"
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }

                            HoverHandler { id: rowHover }

                            RowLayout {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 14
                                anchors.rightMargin: 16
                                spacing: 12

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 3

                                    Text {
                                        text: Formatter.display(fluxUser, row.jobTitle, "", false)
                                        color: row.running || rowHover.hovered ? "#FFFFFF" : "#CCCCCC"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 15
                                        font.weight: row.running ? Font.DemiBold : Font.Normal
                                        elide: Text.ElideMiddle
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: row.detail
                                        color: Theme.textMute
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    // Progress bar
                                    Rectangle {
                                        id: track

                                        Layout.fillWidth: true
                                        implicitHeight: 4
                                        radius: 0
                                        color: "#414141"

                                        Rectangle {
                                            width: row.status === "scanning" ? 0 : parent.width * Math.max(0, Math.min(1, row.progress))
                                            height: parent.height
                                            radius: 0
                                            color: row.status === "paused" ? Theme.textDim : Theme.primary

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

                                    ActionIcon {
                                        iconName: row.status === "paused" ? "play" : "pause"
                                        tip: row.status === "paused" ? "Resume" : "Pause"
                                        onClicked: fluxDownloads.togglePause(row.jobId)
                                    }

                                    ActionIcon {
                                        iconName: "close"
                                        tip: "Cancel"
                                        onClicked: fluxDownloads.cancel(row.jobId)
                                    }
                                }
                            }

                        }
                    }

                    Text {
                        visible: panel.activeCount > 0 && panel.historyCount > 0
                        Layout.leftMargin: 14
                        Layout.topMargin: 14
                        Layout.bottomMargin: 6
                        text: "History"
                        color: Theme.textMute
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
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

                            Layout.fillWidth: true
                            implicitHeight: 56
                            activeFocusOnTab: true
                            Keys.onReturnPressed: activateItem()
                            Keys.onSpacePressed: activateItem()
                            Accessible.role: Accessible.Button
                            Accessible.name: historyTitle.text
                            Accessible.onPressAction: activateItem()

                            Rectangle {
                                anchors.fill: parent
                                color: histHover.hovered || histItem.activeFocus ? "#1D1D1D" : "transparent"
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }

                            HoverHandler {
                                id: histHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 16
                                spacing: 12

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 3

                                    Text {
                                        id: historyTitle
                                        text: Formatter.display(fluxUser, modelData.title, modelData.fileUrl || modelData.filePath, false) || "Download"
                                        color: histHover.hovered || histItem.activeFocus ? "#FFFFFF" : "#CCCCCC"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 15
                                        elide: Text.ElideMiddle
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: {
                                            var st = (histItem.isDone ? "Completed" :
                                                      modelData.status === "interrupted" ? "Interrupted" :
                                                      modelData.status === "failed" ? "Failed" :
                                                      modelData.status === "cancelled" ? "Cancelled" : modelData.status)
                                            const parts = (modelData.detail || "").split(/\s*·\s*/)
                                            return [st].concat(parts.filter(part => part && part.toLowerCase() !== st.toLowerCase()
                                                && part !== "0% completed" && !/^[\d.,]+\s*[KMGT]?i?B$/i.test(part))).join(" · ")
                                        }
                                        color: modelData.status === "failed" ? Theme.danger : Theme.textMute
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                RowLayout {
                                    id: historyActions
                                    spacing: 4
                                    Layout.alignment: Qt.AlignVCenter

                                    // Action button: Play (if done) or Resume (if unfinished)
                                    ActionIcon {
                                        iconName: "play"
                                        tip: histItem.isDone ? (histItem.isPack ? "Open folder in Library" : "Play") : "Resume download"
                                        onClicked: histItem.activateItem()
                                    }

                                    // Cross button: Remove from log / history
                                    ActionIcon {
                                        iconName: "close"
                                        tip: "Remove from list"
                                        onClicked: fluxDownloads.removeHistory(modelData.key)
                                    }
                                }
                            }

                            // Keep row activation separate from the remove button.
                            MouseArea {
                                anchors.fill: parent
                                anchors.rightMargin: historyActions.width + 16
                                cursorShape: Qt.PointingHandCursor
                                onClicked: histItem.activateItem()
                            }
                        }
                    }
                }
            }
        }
    }
}
