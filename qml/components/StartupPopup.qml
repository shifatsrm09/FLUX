import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "Theme.js" as Theme

Window {
    id: popup

    signal finished()

    property string phase: "checking"   // "checking" | "downloading" | "installing" | "starting" | "error"
    property bool doneEmitted: false
    readonly property int launchDuration: 100

    width: 300
    height: 350
    minimumWidth: 300
    maximumWidth: 300
    minimumHeight: 350
    maximumHeight: 350
    visible: true
    title: "FLUX"
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    transientParent: null

    x: Math.round((Screen.width - width) / 2)
    y: Math.round((Screen.height - height) / 2)

    function proceedToApp() {
        if (popup.doneEmitted || popup.phase === "downloading" || popup.phase === "installing") {
            return
        }
        safetyTimer.stop()
        popup.phase = "starting"
        launchTimer.start()
    }

    function evaluateUpdaterState() {
        if (!fluxUpdater || popup.doneEmitted || popup.phase === "starting") {
            return
        }
        var st = fluxUpdater.state
        if (st === "available") {
            safetyTimer.stop()
            popup.phase = "downloading"
            fluxUpdater.startUpdate()
        } else if (st === "downloading") {
            safetyTimer.stop()
            popup.phase = "downloading"
        } else if (st === "installing") {
            safetyTimer.stop()
            popup.phase = "installing"
        } else if (st === "upToDate") {
            popup.proceedToApp()
        } else if (st === "idle" && popup.phase === "checking") {
            popup.proceedToApp()
        } else if (st === "error") {
            safetyTimer.stop()
            if (popup.phase === "downloading" || popup.phase === "installing") {
                popup.phase = "error"
            } else {
                popup.proceedToApp()
            }
        }
    }

    Component.onCompleted: {
        if (!fluxUpdater) {
            popup.proceedToApp()
            return
        }
        // Application starts the request before loading QML. Reuse its result.
        safetyTimer.start()
        popup.evaluateUpdaterState()
    }

    Timer {
        id: safetyTimer
        // A slow check can finish in the background without blocking startup.
        interval: 1500
        repeat: false
        onTriggered: {
            if (popup.phase === "checking") {
                popup.proceedToApp()
            }
        }
    }

    Timer {
        id: launchTimer
        interval: popup.launchDuration
        repeat: false
        onTriggered: {
            if (!popup.doneEmitted) {
                popup.doneEmitted = true
                popup.finished()
            }
        }
    }

    // Checking ellipsis animation: "Checking for updates" -> "." -> ".." -> "..."
    property int dotCount: 3
    Timer {
        interval: 500
        running: popup.visible && popup.phase === "checking"
        repeat: true
        onTriggered: popup.dotCount = (popup.dotCount % 3) + 1
    }

    Connections {
        target: fluxUpdater

        function onStateChanged() {
            popup.evaluateUpdaterState()
        }
    }

    Rectangle {
        id: card
        anchors.fill: parent
        color: Theme.bg
        border.width: 1
        border.color: Theme.border
        clip: true

        // Drag anywhere on the popup card
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onPressed: function(mouse) {
                if (mouse.button === Qt.LeftButton) {
                    popup.startSystemMove()
                }
            }
        }

        // ---- Center Logo (FLUX v2.png logo centered like Discord Clyde) ----
        Item {
            id: logoContainer
            width: 72
            height: 72
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 96

            Image {
                id: logoImg
                anchors.fill: parent
                source: "qrc:/FLUX/resources/v2.png"
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }
        }

        // ---- Text Area ----
        Item {
            id: textArea
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: logoContainer.bottom
            anchors.topMargin: 38
            width: parent.width - 40
            height: 24

            // "Checking for updates..." (Plain sentence case, regular weight, 14px)
            Text {
                anchors.centerIn: parent
                visible: popup.phase === "checking"
                text: "Checking for updates" + ".".repeat(popup.dotCount)
                color: "#FFFFFF"
                font.family: "Segoe UI"
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }

            // "INSTALLING UPDATE 1 OF 1" (All-caps, italicized, bold, 13px)
            Text {
                anchors.centerIn: parent
                visible: popup.phase === "downloading" || popup.phase === "installing"
                text: "INSTALLING UPDATE 1 OF 1"
                color: Theme.text
                font.family: "Segoe UI"
                font.pixelSize: 13
                font.italic: true
                font.bold: true
                font.letterSpacing: 0.5
            }

            // "STARTING..."
            Text {
                anchors.centerIn: parent
                visible: popup.phase === "starting"
                text: "STARTING\u2026"
                color: Theme.text
                font.family: "Segoe UI"
                font.pixelSize: 13
                font.italic: true
                font.bold: true
                font.letterSpacing: 0.5
            }

            // Error state
            Text {
                anchors.centerIn: parent
                visible: popup.phase === "error"
                text: "Update Interrupted"
                color: Theme.danger
                font.family: "Segoe UI"
                font.pixelSize: 13
                font.bold: true
            }
        }


        // Checking has no measurable percentage. Downloads use the actual byte count.
        Rectangle {
            id: progressTrack
            width: 180
            height: 8
            color: Theme.border
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: textArea.bottom
            anchors.topMargin: 16
            visible: popup.phase !== "error"
            clip: true

            Rectangle {
                id: checkingFill
                visible: popup.phase === "checking"
                height: parent.height
                width: parent.width * 0.35
                color: Theme.primary

                SequentialAnimation {
                    running: popup.visible && checkingFill.visible
                    loops: Animation.Infinite
                    XAnimator {
                        target: checkingFill
                        from: 0
                        to: progressTrack.width - checkingFill.width
                        duration: 540
                        easing.type: Easing.InOutSine
                    }
                    XAnimator {
                        target: checkingFill
                        from: progressTrack.width - checkingFill.width
                        to: 0
                        duration: 540
                        easing.type: Easing.InOutSine
                    }
                }
            }

            Rectangle {
                visible: popup.phase === "starting"
                height: parent.height
                color: Theme.primary
                width: 0
                NumberAnimation on width {
                    running: popup.phase === "starting"
                    from: 0
                    to: progressTrack.width
                    duration: popup.launchDuration
                    easing.type: Easing.OutCubic
                }
            }

            Rectangle {
                visible: popup.phase === "downloading" || popup.phase === "installing"
                height: parent.height
                color: Theme.primary
                width: {
                    if (popup.phase === "downloading") {
                        var p = fluxUpdater ? fluxUpdater.progress : 0
                        return Math.max(8, parent.width * p)
                    }
                    return popup.phase === "installing" ? parent.width : 0
                }

                Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
        }

        // Error Retry / Skip Buttons
        RowLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: textArea.bottom
            anchors.topMargin: 12
            visible: popup.phase === "error"
            spacing: 8

            Rectangle {
                width: 76
                height: 28
                color: retryMouse.containsMouse ? Theme.primaryHover : Theme.primary
                Text {
                    anchors.centerIn: parent
                    text: "Retry"
                    color: "#FFFFFF"
                    font.family: "Segoe UI"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: retryMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (fluxUpdater) { popup.phase = "downloading"; fluxUpdater.startUpdate() }
                }
            }

            Rectangle {
                width: 86
                height: 28
                color: skipMouse.containsMouse ? Theme.secondaryHover : Theme.secondary
                Text {
                    anchors.centerIn: parent
                    text: "Continue"
                    color: Theme.textDim
                    font.family: "Segoe UI"
                    font.pixelSize: 12
                }
                MouseArea {
                    id: skipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popup.proceedToApp()
                }
            }
        }
    }
}
