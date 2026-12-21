import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

Popup {
    id: menu

    readonly property string st: fluxTeleparty ? fluxTeleparty.state : "idle"
    readonly property bool inSession: st === "joined" || st === "reconnecting"

    // Idle state: false = Host / Join choice, true = code entry
    property bool joining: false
    // Briefly true after the code was copied
    property bool copied: false

    width: 320
    padding: 20
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 }
        NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 160; easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 90 }
    }

    onOpened: {
        if (fluxTeleparty) fluxTeleparty.clearError()
    }

    onClosed: {
        menu.joining = false
        menu.copied = false
        codeField.text = ""
        if (fluxTeleparty) fluxTeleparty.clearError()
    }

    // Back to the plain choice whenever a session starts or ends
    Connections {
        target: fluxTeleparty

        function onStateChanged() {
            menu.joining = false
            menu.copied = false
            codeField.text = ""
        }
    }

    Timer {
        id: copiedTimer
        interval: 1600
        onTriggered: menu.copied = false
    }

    function submitJoin() {
        if (!fluxTeleparty) return
        var code = codeField.text.trim()
        if (code.length < 3) return
        Qt.callLater(function() {
            fluxTeleparty.join(code)
        })
    }

    background: Rectangle {
        color: Theme.bgRaised
        border.color: Theme.border
    }

    contentItem: ColumnLayout {
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            FluxIcon {
                name: menu.st === "joined" ? "peopleFilled" : "people"
                size: 22
                Layout.preferredWidth: size
                Layout.preferredHeight: size
                color: menu.st === "joined" ? Theme.success : Theme.accent
            }

            Text {
                Layout.fillWidth: true
                text: "Teleparty"
                color: Theme.text
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Text {
                visible: menu.inSession
                text: menu.st === "joined" ? "Connected" : "Reconnecting"
                color: menu.st === "joined" ? Theme.success : Theme.warning
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: -8
            visible: menu.st === "idle"
            text: menu.joining ? "Enter the host's party code." : "Watch a stream or Library video together."
            color: Theme.textDim
            font.pixelSize: 13
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.fillWidth: true
            visible: menu.st === "idle" && !menu.joining
            spacing: 10

            FluxButton {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 38
                text: "Host"
                onClicked: Qt.callLater(function() {
                    if (fluxTeleparty) fluxTeleparty.host()
                })
            }

            FluxButton {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 38
                variant: "secondary"
                text: "Join"
                onClicked: {
                    if (fluxTeleparty) fluxTeleparty.clearError()
                    menu.joining = true
                    codeField.forceActiveFocus()
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: menu.st === "idle" && menu.joining
            spacing: 12

            // Square code input box
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 44
                radius: 0
                color: Theme.bg
                border.width: 1
                border.color: codeField.activeFocus ? Theme.accent : Theme.border

                Behavior on border.color { ColorAnimation { duration: 120 } }

                TextField {
                    id: codeField

                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    placeholderText: "Party code"
                    placeholderTextColor: Theme.textMute
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    font.letterSpacing: text.length > 0 ? 2 : 0
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    maximumLength: 16
                    selectByMouse: true
                    background: null
                    validator: RegularExpressionValidator { regularExpression: /^[a-zA-Z0-9_-]{0,16}$/ }

                    onTextChanged: {
                        if (fluxTeleparty && fluxTeleparty.errorText.length > 0) fluxTeleparty.clearError()
                    }
                    onAccepted: menu.submitJoin()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                FluxButton {
                    implicitHeight: 36
                    implicitWidth: 82
                    variant: "ghost"
                    text: "Back"
                    onClicked: {
                        menu.joining = false
                        codeField.text = ""
                        if (fluxTeleparty) fluxTeleparty.clearError()
                    }
                }

                FluxButton {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    variant: "primary"
                    text: "Join party"
                    enabled: codeField.text.trim().length >= 3
                    onClicked: menu.submitJoin()
                }
            }
        }

        // Error from the last attempt (bad code, no session, no connection...)
        Text {
            Layout.fillWidth: true
            visible: menu.st === "idle" && !!fluxTeleparty && fluxTeleparty.errorText.length > 0
            text: fluxTeleparty ? fluxTeleparty.errorText : ""
            color: Theme.danger
            font.family: Theme.fontFamily
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }

        // ===== Connecting =====
        ColumnLayout {
            Layout.fillWidth: true
            visible: menu.st === "connecting"
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                FluxSpinner {
                    size: 20
                    thickness: 3
                    running: menu.st === "connecting" && menu.visible
                    Layout.alignment: Qt.AlignVCenter
                }

                Text {
                    Layout.fillWidth: true
                    text: (fluxTeleparty && fluxTeleparty.isHost) ? "Creating your party\u2026" : "Looking for the party\u2026"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
            }

            FluxButton {
                Layout.fillWidth: true
                implicitHeight: 34
                variant: "secondary"
                text: "Cancel"
                onClicked: if (fluxTeleparty) fluxTeleparty.leave()
            }
        }

        // ===== In a session =====
        ColumnLayout {
            Layout.fillWidth: true
            visible: menu.inSession
            spacing: 12

            // The code card, square
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 60
                radius: 0
                color: Theme.surface
                border.width: 1
                border.color: Theme.border

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    Text {
                        text: "Party code"
                        color: Theme.textMute
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 0.3
                    }

                    Text {
                        text: fluxTeleparty ? fluxTeleparty.code : ""
                        color: Theme.text
                        font.family: Theme.fontFamily
                        Layout.preferredWidth: 160
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 10
                    }
                }

                FluxButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 30
                    implicitWidth: 82
                    leftPadding: 8
                    rightPadding: 8
                    variant: "secondary"
                    text: menu.copied ? "Copied" : "Copy"
                    onClicked: {
                        if (!fluxTeleparty) return
                        fluxTeleparty.copyCode()
                        menu.copied = true
                        copiedTimer.restart()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                readonly property int n: fluxTeleparty ? fluxTeleparty.memberCount : 0
                text: n <= 1 ? "Only you so far. Share the code with friends."
                             : (n + " people in this party")
                color: Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            Text {
                Layout.fillWidth: true
                visible: !!fluxSync && fluxSync.localMode && fluxSync.localStatusText.length > 0
                text: fluxSync ? fluxSync.localStatusText : ""
                color: fluxSync && fluxSync.localVerificationState === "WaitingForLocalSelection"
                       ? Theme.danger : Theme.textDim
                font.family: Theme.fontFamily
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }

            FluxButton {
                Layout.fillWidth: true
                implicitHeight: 36
                variant: "danger"
                text: "Leave session"
                onClicked: {
                    if (fluxTeleparty) {
                        Qt.callLater(function() {
                            fluxTeleparty.leave()
                        })
                    }
                }
            }
        }
    }
}
