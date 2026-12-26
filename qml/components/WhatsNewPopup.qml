import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Popup {
    id: popup

    property string previewText: ""
    readonly property bool previewing: previewText.length > 0
    readonly property string sourceText: (previewing ? previewText : (fluxUser ? fluxUser.releaseNotes() : "")).trim()
    // Only the official download link is interactive. All other notes stay plain text.
    readonly property var downloadLink: sourceText.match(/(?:^|\n)\[([^\]\n]+)\]\(https:\/\/flux\.cfat\.site\/?\)$/)
    readonly property var highlights: {
        const body = downloadLink ? sourceText.slice(0, downloadLink.index).trim() : sourceText
        if (!body) return []
        return body.split(/\n[ \t]*\n+/).map(function(block) {
            const lines = block.trim().split("\n")
            return { title: lines.shift().trim(), detail: lines.join("\n").trim() }
        })
    }

    parent: Overlay.overlay
    anchors.centerIn: Overlay.overlay
    width: Math.min(760, parent ? parent.width - 48 : 760)
    font.family: Theme.fontFamily
    padding: 0
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle { color: "#F5121212" }
    Overlay.modal: Rectangle { color: "#66000000" }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 100 } }
    onAboutToShow: scroll.contentY = 0
    onOpened: doneButton.forceActiveFocus()

    contentItem: ColumnLayout {
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 28
            Layout.rightMargin: 28
            Layout.topMargin: 26
            Layout.bottomMargin: 14
            Text {
                Layout.fillWidth: true
                text: "What’s New?"
                color: "#FFFFFF"
                font.pixelSize: 26
                font.weight: Font.Bold
            }
            Text {
                text: "FLUX v" + Qt.application.version
                color: Theme.textMute
                font.pixelSize: 15
            }
        }

        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(notes.implicitHeight, Math.max(120, (popup.parent ? popup.parent.height : 600) - 200))
            contentWidth: width
            contentHeight: notes.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: FluxScrollBar {}

            Column {
                id: notes
                width: parent.width
                spacing: 0
                Repeater {
                    model: popup.highlights
                    delegate: Rectangle {
                        id: highlight
                        required property var modelData
                        width: notes.width
                        height: Math.max(56, copy.implicitHeight + 30)
                        color: pointer.hovered ? "#1D1D1D" : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }
                        HoverHandler { id: pointer }

                        Column {
                            id: copy
                            anchors.verticalCenter: parent.verticalCenter
                            x: 28
                            width: parent.width - 56
                            spacing: 6
                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                text: highlight.modelData.title
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                color: pointer.hovered ? Theme.accentHover : Theme.accent
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                visible: text.length > 0
                                textFormat: Text.PlainText
                                text: highlight.modelData.detail
                                font.pixelSize: 15
                                lineHeight: 1.2
                                color: pointer.hovered ? "#CCCCCC" : Theme.textDim
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 28
            Layout.rightMargin: 28
            Layout.topMargin: 16
            Layout.bottomMargin: 24
            spacing: 16

            Button {
                id: download
                visible: !!popup.downloadLink
                Layout.maximumWidth: popup.width - 200
                Layout.preferredHeight: 40
                leftPadding: 20
                rightPadding: 20
                hoverEnabled: true
                text: popup.downloadLink ? popup.downloadLink[1] : ""
                background: Rectangle {
                    color: download.down ? "#383838"
                         : download.hovered || download.visualFocus ? "#303030" : "#252525"
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                contentItem: Text {
                    text: download.text
                    textFormat: Text.PlainText
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    color: download.hovered ? Theme.accentHover : Theme.accent
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: Qt.openUrlExternally("https://flux.cfat.site/")
            }
            Item { Layout.fillWidth: true }

            Button {
                id: doneButton
                Layout.preferredWidth: 110
                Layout.preferredHeight: 40
                text: "Got it"
                hoverEnabled: true
                background: Rectangle {
                    color: doneButton.down ? Theme.primaryPressed
                         : doneButton.hovered || doneButton.visualFocus ? Theme.primaryHover : "#5B4FD6"
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                contentItem: Text {
                    text: doneButton.text
                    color: "#FFFFFF"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onClicked: popup.close()
            }
        }
    }
}
