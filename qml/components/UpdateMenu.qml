import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// The "..." menu in the title bar: shows the running version and handles updates.
Popup {
    id: menu
    signal whatsNewRequested()

    readonly property string st: fluxUpdater ? fluxUpdater.state : "idle"

    // The "Check for updates" row is shown whenever there's no update waiting
    readonly property bool showCheck: st === "idle" || st === "checking" || st === "upToDate" || st === "error"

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

    background: Rectangle { color: "#F5121212" }

    contentItem: ColumnLayout {
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "FLUX"
                color: Theme.text
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Text {
                text: "v" + (fluxUpdater ? fluxUpdater.currentVersion : Qt.application.version)
                color: Theme.accent
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: fluxUpdater ? (fluxUpdater.portable ? "Portable build" : "Installed build")
                                  : Qt.platform.os === "windows" ? "MSIX" : "Linux x86_64"
                color: Theme.textDim
                font.pixelSize: 12
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

            FluxButton {
                visible: !fluxUpdater && Qt.platform.os === "linux"
                Layout.fillWidth: true
                implicitHeight: 38
                text: "View Linux releases"
                onClicked: Qt.openUrlExternally("https://github.com/shifatsrm09/FLUX/releases/latest")
            }

            Text {
                visible: !fluxUpdater
                Layout.fillWidth: true
                color: Theme.textDim
                font.pixelSize: 12
                wrapMode: Text.Wrap
                text: Qt.platform.os === "windows"
                      ? "Store installs update through Microsoft Store. For a sideloaded copy, install the newer MSIX manually."
                      : "To update, download the latest AppImage and allow it to run as a program."
            }

            // Check for updates
            FluxButton {
                visible: !!fluxUpdater && menu.showCheck
                Layout.fillWidth: true
                implicitHeight: 38
                enabled: menu.st !== "checking"
                text: menu.st === "checking" ? "Checking\u2026" : "Check for updates"
                onClicked: if (fluxUpdater) fluxUpdater.checkForUpdates(false)
            }

            Text {
                Layout.fillWidth: true
                visible: menu.st === "upToDate"
                horizontalAlignment: Text.AlignHCenter
                text: "FLUX is up to date."
                color: Theme.success
                font.family: Theme.fontFamily
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            Text {
                Layout.fillWidth: true
                visible: menu.st === "error"
                text: fluxUpdater ? fluxUpdater.errorText : ""
                color: Theme.danger
                font.family: Theme.fontFamily
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            // Update available
            ColumnLayout {
                Layout.fillWidth: true
                visible: menu.st === "available"
                spacing: 8

                Text {
                    text: "Update available"
                    color: Theme.success
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }

                Text {
                    Layout.fillWidth: true
                    text: "FLUX v" + (fluxUpdater ? fluxUpdater.latestVersion : "")
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: fluxUpdater ? fluxUpdater.releaseNotes.replace(/^#{1,6}\s*/gm, "\u2022 ") : ""
                    color: Theme.textDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    maximumLineCount: 6
                    elide: Text.ElideRight
                }

                FluxButton {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    implicitHeight: 38
                    text: "Update now"
                    onClicked: if (fluxUpdater) fluxUpdater.startUpdate()
                }

                Text {
                    Layout.fillWidth: true
                    text: "FLUX will download the update, install it and restart."
                    color: Theme.textDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }

                Text {
                    text: "View release on GitHub"
                    color: linkMouse.containsMouse ? Theme.accentHover : Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.underline: linkMouse.containsMouse

                    MouseArea {
                        id: linkMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (fluxUpdater) fluxUpdater.openReleasePage()
                    }
                }
            }

            // Downloading
            ColumnLayout {
                Layout.fillWidth: true
                visible: menu.st === "downloading"
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Downloading v" + (fluxUpdater ? fluxUpdater.latestVersion : "") + "\u2026"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                // Square progress track
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 6
                    radius: 0
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border

                    Rectangle {
                        width: parent.width * (fluxUpdater ? fluxUpdater.progress : 0)
                        height: parent.height
                        radius: 0
                        color: Theme.primary

                        Behavior on width { NumberAnimation { duration: 120 } }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: fluxUpdater ? fluxUpdater.progressText : ""
                        color: Theme.textDim
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        Layout.fillWidth: true
                    }

                    FluxButton {
                        text: "Cancel"
                        variant: "ghost"
                        implicitHeight: 32
                        leftPadding: 14
                        rightPadding: 14
                        onClicked: if (fluxUpdater) fluxUpdater.cancel()
                    }
                }
            }

            // Installing
            ColumnLayout {
                Layout.fillWidth: true
                visible: menu.st === "installing"
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: "Installing update\u2026"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.fillWidth: true
                    text: "FLUX will close and restart in a moment."
                    color: Theme.textDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 180
                spacing: 2
                Text {
                    text: "Viewing cache"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Text {
                    text: fluxCache ? fluxCache.sizeText : "0.00 GB of 10 GB"
                    color: Theme.textDim
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }
            }

            FluxButton {
                text: "Clear"
                variant: "secondary"
                implicitHeight: 32
                leftPadding: 14
                rightPadding: 14
                enabled: !!fluxCache && fluxCache.sizeBytes > 0
                onClicked: fluxCache.clearCache()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 12
            Layout.leftMargin: -menu.leftPadding
            Layout.rightMargin: -menu.rightPadding
            Layout.bottomMargin: -menu.bottomPadding
            spacing: 0

            Text {
                id: notificationsTitle
                Layout.leftMargin: 20
                text: "Notifications"
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Rectangle {
                Layout.leftMargin: 20
                Layout.topMargin: 6
                Layout.bottomMargin: 6
                implicitWidth: notificationsTitle.implicitWidth
                implicitHeight: 2
                color: Theme.accent
            }

            ItemDelegate {
                id: news
                Layout.fillWidth: true
                implicitHeight: 50
                leftPadding: 20
                rightPadding: 16
                hoverEnabled: true
                text: "What’s New in v" + Qt.application.version
                onClicked: {
                    menu.close()
                    menu.whatsNewRequested()
                }
                background: Rectangle {
                    color: news.down ? "#252525" : news.hovered || news.visualFocus ? "#1D1D1D" : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                contentItem: RowLayout {
                    Text {
                        Layout.fillWidth: true
                        text: news.text
                        font.family: Theme.fontFamily
                        color: news.hovered || news.visualFocus ? "#FFFFFF" : "#CCCCCC"
                        font.pixelSize: 15
                        elide: Text.ElideMiddle
                    }
                    FluxIcon {
                        name: "chevronRight"
                        size: 16
                        Layout.preferredWidth: size
                        Layout.preferredHeight: size
                        color: news.hovered || news.visualFocus ? "#FFFFFF" : Theme.textMute
                    }
                }
            }
        }
    }
}
