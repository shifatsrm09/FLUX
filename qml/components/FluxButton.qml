import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme

// Button variants: primary, secondary, danger and ghost.
//   FluxButton { text: "Search"; iconName: "search"; onClicked: ... }
Button {
    id: control

    property string iconName: ""
    property string variant: "primary"
    property real iconSize: 20

    hoverEnabled: true
    focusPolicy: Qt.NoFocus
    implicitHeight: 44
    implicitWidth: Math.max(implicitHeight, buttonRow.implicitWidth + leftPadding + rightPadding)
    leftPadding: control.text.length > 0 ? 22 : 12
    rightPadding: control.text.length > 0 ? 22 : 12
    opacity: control.enabled ? 1.0 : 0.45
    scale: control.down ? 0.97 : 1.0

    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

    background: Rectangle {
        color: {
            if (control.variant === "primary") {
                return control.down ? Theme.primaryPressed
                                    : (control.hovered ? Theme.primaryHover : Theme.primary)
            }
            if (control.variant === "danger") {
                return control.down ? Theme.dangerPressed
                                    : (control.hovered ? Theme.dangerHover : Theme.dangerFill)
            }
            if (control.variant === "secondary") {
                return control.down ? Theme.secondaryPressed : (control.hovered ? Theme.secondaryHover : Theme.secondary)
            }
            return control.hovered ? "#1FFFFFFF" : "transparent"
        }

        Behavior on color { ColorAnimation { duration: 120 } }
    }

    contentItem: Item {
        implicitWidth: buttonRow.implicitWidth
        implicitHeight: buttonRow.implicitHeight

        RowLayout {
            id: buttonRow
            anchors.centerIn: parent
            spacing: 8

            FluxIcon {
                visible: control.iconName.length > 0
                name: control.iconName
                size: control.iconSize
                color: "#FFFFFF"
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                visible: control.text.length > 0
                text: control.text
                color: "#FFFFFF"
                font.pixelSize: 14
                font.weight: Font.DemiBold
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }
}
