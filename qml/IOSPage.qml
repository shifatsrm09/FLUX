import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "components/Theme.js" as Theme

Rectangle {
    id: page
    color: Theme.bg
    readonly property bool busy: fluxIOS.task !== ""
    readonly property bool ready: fluxIOS.checks.itunes === true && fluxIOS.checks.alt === true
    Component.onCompleted: if (!busy && !fluxIOS.message) fluxIOS.run("check")

    component Copy: Text {
        Layout.fillWidth: true
        font.family: Theme.fontFamily
        font.pixelSize: 14
        color: Theme.textDim
        wrapMode: Text.WordWrap
    }
    component Action: Button {
        id: button
        property bool primary: false
        implicitHeight: 40
        horizontalPadding: 18
        opacity: enabled ? 1 : 0.55
        contentItem: Text {
            text: button.text
            color: Theme.text
            font.weight: Font.DemiBold
            font.pixelSize: 14
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 8
            color: button.primary ? (button.hovered ? Theme.accentHover : Theme.accent)
                                  : (button.hovered ? Theme.surfaceHi : Theme.surface)
        }
    }

    Flickable {
        anchors.fill: parent
        clip: true
        contentHeight: body.implicitHeight + 84
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        ColumnLayout {
            id: body
            y: 36
            width: Math.min(680, parent.width - 64)
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 16
            Copy { text: "FLUX for iOS"; font.pixelSize: 34; font.bold: true; color: Theme.text }
            Copy { text: "Install v0.1.0 on an iPhone running iOS 16 or later. Enable Developer Mode before starting." }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: rows.implicitHeight + 32
                color: Theme.bgRaised
                radius: 14
                ColumnLayout {
                    id: rows
                    anchors.centerIn: parent
                    width: parent.width - 44
                    spacing: 16
                    Repeater {
                        model: ["itunes", "alt", "phone"]
                        delegate: RowLayout {
                            required property string modelData
                            required property int index
                            readonly property var result: fluxIOS.checks[modelData]
                            Layout.fillWidth: true
                            Copy { text: ["iTunes (Microsoft Store)", "AltServer for Windows", "iPhone over USB"][index]; color: Theme.text }
                            Text {
                                text: fluxIOS.task === "check" ? "Checking…" : result == null ? "Unknown" : result ? "Detected" : "Not detected"
                                color: result ? Theme.success : Theme.textDim
                                font.pixelSize: 14
                            }
                        }
                    }
                }
            }
            Copy { text: "Setup opens Microsoft Store for missing iTunes and downloads AltServer if needed. Finish both installers, then connect and unlock your iPhone. Tap Trust and check again." }
            RowLayout {
                spacing: 10
                Action {
                    primary: true
                    enabled: !page.busy
                    text: page.ready ? "Download FLUX.ipa" : "Download required dependencies"
                    onClicked: fluxIOS.run(page.ready ? "ipa" : "dependencies")
                }
                Action { text: "Check again"; enabled: !page.busy; onClicked: fluxIOS.run("check") }
                Action { visible: !page.ready; text: "Download IPA"; enabled: !page.busy; onClicked: fluxIOS.run("ipa") }
                Action { text: "Windows setup guide"; onClicked: Qt.openUrlExternally("https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows") }
            }
            Copy {
                visible: text.length > 0
                color: Theme.text
                text: page.busy ? (fluxIOS.task === "ipa" ? "Downloading and verifying FLUX.ipa…" :
                      fluxIOS.task === "check" ? "Checking Windows devices and apps…" : "Preparing installers…") : fluxIOS.message
            }
            Copy { text: "Finish in AltServer"; font.pixelSize: 20; font.bold: true; color: Theme.text; Layout.topMargin: 8 }
            Copy { text: "1. Sign in to iTunes and start AltServer. Hold Shift and click its Windows tray icon.\n2. Choose Sideload .ipa, select your iPhone and open the downloaded FLUX.ipa.\n3. Sign in through AltServer. On iPhone, trust your profile under Settings → General → VPN & Device Management, then open FLUX."; lineHeight: 1.4 }
            Copy { text: "With a free Apple Account, repeat the AltServer installation every seven days."; color: Theme.warning }
        }
    }
}
