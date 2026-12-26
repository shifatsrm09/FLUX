import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "components"
import "components/Theme.js" as Theme

Rectangle {
    id: panel

    property bool active: false
    signal backRequested()
    signal previewNotes()
    readonly property string notesDraftKey: "developer/releaseDraft/" + Qt.application.version
    function currentNotes() {
        if (!fluxUser) return ""
        const published = fluxUser.releaseNotes()
        return fluxUser.devModeUnlocked ? fluxUser.value(notesDraftKey, published) : published
    }

    color: Theme.bg
    enabled: active
    visible: opacity > 0
    opacity: active ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    property string errorText: ""
    property string targetErrorText: ""
    property string serverTestStatus: ""
    property bool serverTesting: false
    property bool serverTestSuccess: false

    property bool server1Testing: false
    property string server1Status: ""
    property bool server1Success: false

    property bool server2Testing: false
    property string server2Status: ""
    property bool server2Success: false

    property bool server3Testing: false
    property string server3Status: ""
    property bool server3Success: false
    property bool showPinPrompt: false
    property string devPinErrorText: ""
    property string customCodeSavedText: ""
    property string vlsubKeyStatus: ""
    property bool vlsubKeyStatusError: false

    // Active category in left sidebar
    property string currentTab: "server"

    // Match the neutral surfaces and selection states in the episode drawer.
    readonly property color settingsAccent: "#5B4FD6"
    readonly property color cSidebarBg: "#121212"
    readonly property color cContentBg: Theme.bg
    readonly property color cItemHover: "#1D1D1D"
    readonly property color cItemActive: "#252525"
    readonly property color cTextWhite: "#FFFFFF"
    readonly property color cTextDim: "#CCCCCC"
    readonly property color cTextMute: "#A5A5A5"

    function saveVlsubKey() {
        var key = vlsubApiKeyInput.text.trim()
        if (!key) {
            vlsubKeyStatus = "Enter your OpenSubtitles API key."
            vlsubKeyStatusError = true
            return
        }
        if (!fluxPlayer) return
        fluxPlayer.setVlsubApiKey(key)
        vlsubKeyStatus = "API key saved. VLSub is unlocked on this account."
        vlsubKeyStatusError = false
    }

    function removeVlsubKey() {
        if (!fluxPlayer) return
        fluxPlayer.setVlsubApiKey("")
        vlsubApiKeyInput.clear()
        vlsubKeyStatus = "API key removed. VLSub is locked."
        vlsubKeyStatusError = false
    }

    function unlockDevMode() {
        if (!fluxUser) return
        if (fluxUser.verifyDevPin(devPinInput.text.trim())) {
            devPinErrorText = ""
            devPinInput.text = ""
            panel.showPinPrompt = false
        } else {
            devPinErrorText = "Incorrect 4-digit PIN."
        }
    }

    function testServer(num) {
        var targetUrl = ""
        if (num === 1) {
            targetUrl = "http://172.16.50.14/"
            server1Testing = true
            server1Status = "Checking server response..."
        } else if (num === 2) {
            targetUrl = "http://10.16.100.244/login.php"
            server2Testing = true
            server2Status = "Checking server response..."
        } else if (num === 3) {
            targetUrl = "http://new.circleftp.net:5000/api/categories"
            server3Testing = true
            server3Status = "Checking server response..."
        }

        var xhr = new XMLHttpRequest()
        var startTime = Date.now()
        xhr.open("GET", targetUrl, true)
        xhr.timeout = 3500

        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                var elapsed = Date.now() - startTime
                var success = (xhr.status >= 200 && xhr.status < 400)
                var statusMsg = success
                    ? ("Online · Latency " + elapsed + " ms")
                    : ("Server unreachable (" + (xhr.status > 0 ? ("HTTP " + xhr.status) : "timeout / network error") + ")")

                if (num === 1) {
                    server1Testing = false
                    server1Success = success
                    server1Status = statusMsg
                } else if (num === 2) {
                    server2Testing = false
                    server2Success = success
                    server2Status = statusMsg
                } else if (num === 3) {
                    server3Testing = false
                    server3Success = success
                    server3Status = statusMsg
                }
            }
        }

        xhr.ontimeout = function() {
            var timeoutMsg = "Request timed out (> 3.5s)"
            if (num === 1) {
                server1Testing = false
                server1Success = false
                server1Status = timeoutMsg
            } else if (num === 2) {
                server2Testing = false
                server2Success = false
                server2Status = timeoutMsg
            } else if (num === 3) {
                server3Testing = false
                server3Success = false
                server3Status = timeoutMsg
            }
        }

        xhr.onerror = function() {
            var errMsg = "Connection failed"
            if (num === 1) {
                server1Testing = false
                server1Success = false
                server1Status = errMsg
            } else if (num === 2) {
                server2Testing = false
                server2Success = false
                server2Status = errMsg
            } else if (num === 3) {
                server3Testing = false
                server3Success = false
                server3Status = errMsg
            }
        }

        xhr.send()
    }

    function toggleServer(num, targetState) {
        if (!fluxUser) return
        if (!targetState) {
            fluxUser.setServerEnabled(num, false)
            if (num === 1) server1Status = "Server turned off."
            else if (num === 2) server2Status = "Server turned off."
            else if (num === 3) server3Status = "Server turned off."
            return
        }

        if (num === 1) {
            server1Testing = true
            server1Status = "Testing connection to Dhaka Flix..."
        } else if (num === 2) {
            server2Testing = true
            server2Status = "Testing connection to ICC Flix..."
        } else if (num === 3) {
            server3Testing = true
            server3Status = "Testing connection to Circle FTP..."
        }

        var targetUrl = ""
        if (num === 1) {
            targetUrl = "http://172.16.50.14/"
        } else if (num === 2) {
            targetUrl = "http://10.16.100.244/login.php"
        } else if (num === 3) {
            targetUrl = "http://new.circleftp.net:5000/api/categories"
        }

        var xhr = new XMLHttpRequest()
        var startTime = Date.now()
        xhr.open("GET", targetUrl, true)
        xhr.timeout = 3500

        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                var elapsed = Date.now() - startTime
                var success = (xhr.status >= 200 && xhr.status < 400)
                var statusMsg = success
                    ? ("Online · Latency " + elapsed + " ms")
                    : ("Server unreachable (" + (xhr.status > 0 ? ("HTTP " + xhr.status) : "timeout / network error") + "). Cannot turn on.")

                if (num === 1) {
                    server1Testing = false
                    server1Success = success
                    server1Status = statusMsg
                } else if (num === 2) {
                    server2Testing = false
                    server2Success = success
                    server2Status = statusMsg
                } else if (num === 3) {
                    server3Testing = false
                    server3Success = success
                    server3Status = statusMsg
                }

                if (success) {
                    fluxUser.setServerEnabled(num, true)
                } else {
                    fluxUser.setServerEnabled(num, false)
                }
            }
        }

        xhr.ontimeout = function() {
            var timeoutMsg = "Request timed out (> 3.5s). Cannot turn on."
            if (num === 1) {
                server1Testing = false
                server1Success = false
                server1Status = timeoutMsg
            } else if (num === 2) {
                server2Testing = false
                server2Success = false
                server2Status = timeoutMsg
            } else if (num === 3) {
                server3Testing = false
                server3Success = false
                server3Status = timeoutMsg
            }
            fluxUser.setServerEnabled(num, false)
        }

        xhr.onerror = function() {
            var errMsg = "Connection failed / network unsupported. Cannot turn on."
            if (num === 1) {
                server1Testing = false
                server1Success = false
                server1Status = errMsg
            } else if (num === 2) {
                server2Testing = false
                server2Success = false
                server2Status = errMsg
            } else if (num === 3) {
                server3Testing = false
                server3Success = false
                server3Status = errMsg
            }
            fluxUser.setServerEnabled(num, false)
        }

        xhr.send()
    }

    Timer {
        id: customCodeSavedTimer
        interval: 2500
        repeat: false
        onTriggered: panel.customCodeSavedText = ""
    }

    readonly property bool atDefaultLocation: !!fluxDownloads
        && fluxDownloads.downloadLocation.toLowerCase() === fluxDownloads.defaultLocation.toLowerCase()

    // Escape dismisses nested controls before leaving Settings.
    function goBack() {
        if (srvDropdownPopup && srvDropdownPopup.visible) srvDropdownPopup.close()
        else if (targetPicker.visible) targetPicker.close()
        else if (picker.visible) picker.close()
        else panel.backRequested()
    }

    onCurrentTabChanged: {
        if (bodyScroller) {
            bodyScroller.cancelFlick()
            bodyScroller.contentY = bodyScroller.originY
        }
        if (srvDropdownPopup && srvDropdownPopup.visible) srvDropdownPopup.close()
        if (currentTab === "vlsub" && fluxPlayer) vlsubApiKeyInput.text = fluxPlayer.vlsubApiKey
    }

    onActiveChanged: {
        if (!active) {
            srvDropdownPopup.close()
            targetPicker.close()
            picker.close()
            return
        }
        forceActiveFocus()
        errorText = ""
        targetErrorText = ""
        serverTestStatus = ""
        serverTesting = false
        serverTestSuccess = false
        server1Testing = false
        server1Status = ""
        server1Success = false
        server2Testing = false
        server2Status = ""
        server2Success = false
        server3Testing = false
        server3Status = ""
        server3Success = false
        if (currentTab === "") currentTab = "server"
        if (currentTab === "vlsub" && fluxPlayer) vlsubApiKeyInput.text = fluxPlayer.vlsubApiKey
    }

    Connections {
        target: fluxDownloads

        function onLocationError(message) { panel.errorText = message }
        function onLocationChanged() { panel.errorText = "" }
        function onTargetError(message) { panel.targetErrorText = message }
        function onTargetsChanged() { panel.targetErrorText = "" }
    }

    // Picker for the download location
    FolderPicker {
        id: picker

        onChosen: function(path) {
            if (fluxDownloads) fluxDownloads.changeLocation(path)
        }
    }

    // Picker for extra library targets
    FolderPicker {
        id: targetPicker

        title: "Add a folder to scan"

        onChosen: function(path) {
            if (fluxDownloads) fluxDownloads.addTarget(path)
        }
    }

    component SettingsToggle: Item {
        id: stRoot

        property bool checked: false
        signal toggled(bool value)

        implicitWidth: 42
        implicitHeight: 22

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: stRoot.checked ? panel.settingsAccent : "#414141"

            Behavior on color { ColorAnimation { duration: 160 } }

            Rectangle {
                width: 16
                height: 16
                radius: height / 2
                y: 3
                x: stRoot.checked ? parent.width - width - 3 : 3
                color: "#FFFFFF"

                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: stRoot.toggled(!stRoot.checked)
        }
    }

    component SettingsButton: Rectangle {
        id: btnRoot

        property string text: ""
        property string iconName: ""
        property bool primaryAction: false
        property color actionColor: panel.settingsAccent
        signal clicked()

        implicitWidth: Math.max(88, btnRow.implicitWidth + 24)
        implicitHeight: 36
        readonly property color foreground: primaryAction ? "#FFFFFF" : Qt.lighter(panel.settingsAccent, 1.65)
        color: primaryAction
             ? (btnMouse.pressed ? Qt.darker(actionColor, 1.15)
                : btnMouse.containsMouse ? Qt.lighter(actionColor, 1.12) : actionColor)
             : (btnMouse.pressed ? Theme.alpha(panel.settingsAccent, 0.3) : btnMouse.containsMouse ? "#303030" : "#202020")

        Behavior on color { ColorAnimation { duration: 120 } }

        RowLayout {
            id: btnRow
            anchors.centerIn: parent
            spacing: 6

            FluxIcon {
                visible: btnRoot.iconName !== ""
                name: btnRoot.iconName
                size: 14
                color: btnRoot.foreground
            }

            Text {
                text: btnRoot.text
                color: btnRoot.foreground
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btnRoot.clicked()
        }
    }

    // Give descriptions the same measure across tabs. Only the text column
    // shrinks when the window cannot fit the full row of actions.
    readonly property int controlOffset: 448

    component ControlRow: RowLayout {
        Layout.alignment: Qt.AlignLeft
        Layout.fillWidth: true
        Layout.maximumWidth: implicitWidth
        spacing: 16
    }

    component ControlDescription: ColumnLayout {
        Layout.fillWidth: true
        Layout.preferredWidth: panel.controlOffset - parent.spacing
        Layout.minimumWidth: 0
    }

    component SettingsRow: Rectangle {
        default property alias content: cardLayout.children
        property alias rowSpacing: cardLayout.spacing

        Layout.fillWidth: true
        implicitHeight: cardLayout.implicitHeight + 32
        color: rowHover.hovered ? panel.cItemHover : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }

        ColumnLayout {
            id: cardLayout
            HoverHandler { id: rowHover; parent: cardLayout.parent }
            anchors.fill: parent
            anchors.margins: 16
            spacing: 8
        }
    }

    component SectionHeading: Text {
        color: panel.cTextWhite
        font.pixelSize: 17
        font.weight: Font.DemiBold
        Layout.leftMargin: 16
        Layout.topMargin: 20
        Layout.bottomMargin: 4
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ====================================================================
        // Settings navigation
        // ====================================================================
        Rectangle {
            Layout.preferredWidth: Math.max(220, Math.min(280, panel.width * 0.2))
            Layout.fillHeight: true
            color: panel.cSidebarBg
            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Header: "Settings"
                Item {
                    Layout.fillWidth: true
                    implicitHeight: 68

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Settings"
                        color: panel.cTextWhite
                        font.pixelSize: 22
                        font.weight: Font.Bold
                    }
                }

                // Nav Items List
                ListView {
                    id: navList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 0
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds

                    model: [
                        { id: "server",    label: "Media Server",       icon: "server" },
                        { id: "downloads", label: "Downloads",          icon: "download" },
                        { id: "playback",  label: "Playback",           icon: "film" },
                        { id: "storage",   label: "Library & Storage",  icon: "storage" },
                        { id: "system",    label: "System",             icon: "settings" },
                        { id: "devices",   label: "Sync Devices",       icon: "refresh" },
                        { id: "developer", label: "Developer",          icon: "shield" },
                        { id: "vlsub",     label: "VLSUB",              icon: "subtitles" },
                        { id: "about",     label: "About",              icon: "info" }
                    ]

                    delegate: Item {
                        width: navList.width
                        height: 52

                        readonly property bool isSelected: panel.currentTab === modelData.id

                        Rectangle {
                            anchors.fill: parent
                            color: isSelected ? panel.cItemActive
                                 : navMouse.containsMouse ? panel.cItemHover
                                 : "transparent"

                            Behavior on color { ColorAnimation { duration: 100 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 20
                                anchors.rightMargin: 12
                                spacing: 12

                                FluxIcon {
                                    name: modelData.icon
                                    size: 18
                                    color: isSelected ? "#FFFFFF"
                                         : navMouse.containsMouse ? panel.cTextWhite
                                         : panel.cTextMute
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text: modelData.label
                                    color: isSelected ? "#FFFFFF"
                                         : navMouse.containsMouse ? panel.cTextWhite
                                         : panel.cTextDim
                                    font.pixelSize: 16
                                    font.weight: isSelected ? Font.DemiBold : Font.Normal
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }

                            MouseArea {
                                id: navMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panel.currentTab = modelData.id
                            }
                        }
                    }
                }

                // Footer build version string
                Item {
                    Layout.fillWidth: true
                    implicitHeight: 38

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: "FLUX v" + Qt.application.version
                        color: Theme.textMute
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }
            }
        }

        // ====================================================================
        // RIGHT MAIN CONTENT PANE
        // ====================================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: panel.cContentBg

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Current category
                Item {
                    Layout.fillWidth: true
                    implicitHeight: 68

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 32
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            switch (panel.currentTab) {
                                case "server":    return "Media Server"
                                case "downloads": return "Downloads"
                                case "playback":  return "Playback"
                                case "storage":   return "Library & Storage"
                                case "system":    return "System & Startup"
                                case "devices":   return "Sync Devices"
                                case "developer": return "Developer Options"
                                case "vlsub":     return "VLSUB"
                                case "about":     return "About FLUX"
                                default:          return "Settings"
                            }
                        }
                        color: panel.cTextWhite
                        font.pixelSize: 22
                        font.weight: Font.Bold
                    }
                }

                // Scrollable Content Stack
                Flickable {
                    id: bodyScroller
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: contentCol.implicitHeight + 40
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ScrollBar.vertical: FluxScrollBar { }

                    ColumnLayout {
                        id: contentCol
                        width: Math.max(0, bodyScroller.width - 32)
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 0

                        // ====================================================
                        // 1. MEDIA SERVER TAB
                        // ====================================================
                        ColumnLayout {
                            visible: panel.currentTab === "server"
                            Layout.fillWidth: true
                            spacing: 0

                            SectionHeading { text: "Active Server Mirror" }

                            SettingsRow {
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 16

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: "Primary Media Server"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            text: "Select the BDIX streaming mirror for browsing movies, series, and Popular on FLUX."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }

                                    // Server Selector Dropdown
                                    Item {
                                        id: srvDropdownContainer
                                        implicitWidth: 226
                                        implicitHeight: 40

                                        Rectangle {
                                            id: srvBtn
                                            radius: height / 2
                                            anchors.fill: parent
                                            color: srvMouse.containsMouse || srvDropdownPopup.visible ? "#333333" : panel.cItemActive

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 10

                                                Text {
                                                    text: {
                                                         if (!fluxUser || fluxUser.enabledServerCount === 0) return "No Servers Enabled"
                                                         if (fluxUser.activeServer === 1) return "Server 1 (Dhaka Flix)"
                                                         if (fluxUser.activeServer === 2) return "Server 2 (ICC Flix)"
                                                         if (fluxUser.activeServer === 3) return "Server 3 (Circle FTP)"
                                                         return "Select Server"
                                                     }
                                                    color: panel.cTextWhite
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                    Layout.fillWidth: true
                                                }

                                                FluxIcon {
                                                    name: "chevronDown"
                                                    size: 12
                                                    color: panel.cTextWhite
                                                    rotation: srvDropdownPopup.visible ? 180 : 0
                                                    Behavior on rotation { NumberAnimation { duration: 150 } }
                                                }
                                            }

                                            MouseArea {
                                                id: srvMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (srvDropdownPopup.visible) {
                                                        srvDropdownPopup.close()
                                                    } else {
                                                        srvDropdownPopup.open()
                                                    }
                                                }
                                            }
                                        }

                                        // Dropdown menu popup (QtQuick.Controls Popup overlays above all layout cards)
                                        Popup {
                                            id: srvDropdownPopup
                                            parent: srvBtn
                                            x: 0
                                            y: srvBtn.height + 4
                                            width: srvBtn.width
                                            padding: 0
                                            modal: false
                                            focus: true
                                            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                                            enter: Transition {
                                                NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 120 }
                                                NumberAnimation { property: "scale"; from: 0.98; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
                                            }
                                            exit: Transition {
                                                NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 90 }
                                            }

                                            background: Rectangle {
                                                color: panel.cSidebarBg
                                            }

                                            contentItem: ColumnLayout {
                                                spacing: 0

                                                // Option 1: Dhaka Flix
                                                Rectangle {
                                                    visible: fluxUser ? (fluxUser.server1Enabled && fluxUser.server1Available) : true
                                                    Layout.fillWidth: true
                                                    implicitHeight: 44
                                                    color: fluxUser && fluxUser.activeServer === 1 ? panel.cItemActive : opt1Mouse.containsMouse ? panel.cItemHover : "transparent"

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 10
                                                        anchors.rightMargin: 10
                                                        spacing: 8

                                                        Text {
                                                            text: (fluxUser && fluxUser.activeServer === 1) ? "\u2713" : ""
                                                            color: panel.cTextWhite
                                                            font.pixelSize: 13
                                                            font.weight: Font.Bold
                                                            Layout.preferredWidth: 12
                                                        }

                                                        Text {
                                                            text: "Server 1 (Dhaka Flix)"
                                                            color: (fluxUser && fluxUser.activeServer === 1) ? panel.cTextWhite : panel.cTextDim
                                                            font.pixelSize: 13
                                                            font.weight: (fluxUser && fluxUser.activeServer === 1) ? Font.DemiBold : Font.Normal
                                                            Layout.fillWidth: true
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: opt1Mouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (fluxUser) fluxUser.activeServer = 1
                                                            srvDropdownPopup.close()
                                                            panel.serverTestStatus = ""
                                                        }
                                                    }
                                                }

                                                // Option 2: ICC Flix
                                                Rectangle {
                                                    visible: fluxUser ? (fluxUser.server2Enabled && fluxUser.server2Available) : true
                                                    Layout.fillWidth: true
                                                    implicitHeight: 44
                                                    color: fluxUser && fluxUser.activeServer === 2 ? panel.cItemActive : opt2Mouse.containsMouse ? panel.cItemHover : "transparent"

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 10
                                                        anchors.rightMargin: 10
                                                        spacing: 8

                                                        Text {
                                                            text: (fluxUser && fluxUser.activeServer === 2) ? "\u2713" : ""
                                                            color: panel.cTextWhite
                                                            font.pixelSize: 13
                                                            font.weight: Font.Bold
                                                            Layout.preferredWidth: 12
                                                        }

                                                        Text {
                                                            text: "Server 2 (ICC Flix)"
                                                            color: (fluxUser && fluxUser.activeServer === 2) ? panel.cTextWhite : panel.cTextDim
                                                            font.pixelSize: 13
                                                            font.weight: (fluxUser && fluxUser.activeServer === 2) ? Font.DemiBold : Font.Normal
                                                            Layout.fillWidth: true
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: opt2Mouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (fluxUser) fluxUser.activeServer = 2
                                                            srvDropdownPopup.close()
                                                            panel.serverTestStatus = ""
                                                        }
                                                    }
                                                }

                                                // Option 3: Circle FTP
                                                Rectangle {
                                                    visible: fluxUser ? (fluxUser.server3Enabled && fluxUser.server3Available) : true
                                                    Layout.fillWidth: true
                                                    implicitHeight: 44
                                                    color: fluxUser && fluxUser.activeServer === 3 ? panel.cItemActive : opt3Mouse.containsMouse ? panel.cItemHover : "transparent"

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 10
                                                        anchors.rightMargin: 10
                                                        spacing: 8

                                                        Text {
                                                            text: (fluxUser && fluxUser.activeServer === 3) ? "\u2713" : ""
                                                            color: panel.cTextWhite
                                                            font.pixelSize: 13
                                                            font.weight: Font.Bold
                                                            Layout.preferredWidth: 12
                                                        }

                                                        Text {
                                                            text: "Server 3 (Circle FTP)"
                                                            color: (fluxUser && fluxUser.activeServer === 3) ? panel.cTextWhite : panel.cTextDim
                                                            font.pixelSize: 13
                                                            font.weight: (fluxUser && fluxUser.activeServer === 3) ? Font.DemiBold : Font.Normal
                                                            Layout.fillWidth: true
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: opt3Mouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (fluxUser) fluxUser.activeServer = 3
                                                            srvDropdownPopup.close()
                                                            panel.serverTestStatus = ""
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Host addresses info card
                            SettingsRow {
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 16

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        RowLayout {
                                            spacing: 8
                                            Rectangle { width: 6; height: 6; color: (fluxUser && fluxUser.activeServer === 1) ? panel.cTextWhite : panel.cTextMute }
                                            Text { text: "Server 1: Dhaka Flix"; color: panel.cTextWhite; font.pixelSize: 13; font.weight: Font.DemiBold }
                                            Text { text: "http://172.16.50.14/"; color: panel.cTextMute; font.family: Theme.monoFamily; font.pixelSize: 12 }
                                        }

                                        RowLayout {
                                            spacing: 8
                                            Rectangle { width: 6; height: 6; color: (fluxUser && fluxUser.activeServer === 2) ? panel.cTextWhite : panel.cTextMute }
                                            Text { text: "Server 2: ICC Flix"; color: panel.cTextWhite; font.pixelSize: 13; font.weight: Font.DemiBold }
                                            Text { text: "http://10.16.100.244/"; color: panel.cTextMute; font.family: Theme.monoFamily; font.pixelSize: 12 }
                                        }

                                        RowLayout {
                                            spacing: 8
                                            Rectangle { width: 6; height: 6; color: (fluxUser && fluxUser.activeServer === 3) ? panel.cTextWhite : panel.cTextMute }
                                            Text { text: "Server 3: Circle FTP"; color: panel.cTextWhite; font.pixelSize: 13; font.weight: Font.DemiBold }
                                            Text { text: "http://new.circleftp.net/"; color: panel.cTextMute; font.family: Theme.monoFamily; font.pixelSize: 12 }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                SectionHeading {
                                    text: "Connection & Latency Diagnostic"
                                    Layout.fillWidth: true
                                }
                                SettingsButton {
                                    text: (panel.server1Testing || panel.server2Testing || panel.server3Testing) ? "Testing..." : "Test All"
                                    iconName: "refresh"
                                    primaryAction: true
                                    radius: height / 2
                                    onClicked: {
                                        panel.testServer(1)
                                        panel.testServer(2)
                                        panel.testServer(3)
                                    }
                                }
                            }

                            SettingsRow {
                                // Row 1: Server 1 (Dhaka Flix)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 14

                                    Rectangle {
                                        width: 8
                                        height: 8
                                        color: !(fluxUser && fluxUser.server1Enabled) ? panel.cTextMute
                                             : panel.server1Status === "" ? Theme.success
                                             : panel.server1Success ? Theme.success
                                             : Theme.danger
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        RowLayout {
                                            spacing: 8
                                            Text {
                                                text: "Server 1: Dhaka Flix"
                                                color: (fluxUser && fluxUser.server1Enabled) ? panel.cTextWhite : panel.cTextDim
                                                font.pixelSize: 15
                                                font.weight: Font.DemiBold
                                            }

                                            Text {
                                                text: "http://172.16.50.14/"
                                                color: panel.cTextMute
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 12
                                            }
                                        }

                                        Text {
                                            text: panel.server1Status !== "" ? panel.server1Status
                                                : (!(fluxUser && fluxUser.server1Enabled) ? "Server turned off." : "Online · Ready for streaming and search.")
                                            color: !(fluxUser && fluxUser.server1Enabled) ? panel.cTextMute
                                                 : panel.server1Status === "" ? Theme.accent
                                                 : panel.server1Success ? Theme.accent
                                                 : Theme.danger
                                            font.pixelSize: 13
                                            font.weight: panel.server1Status !== "" ? Font.DemiBold : Font.Normal
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }

                                    SettingsButton {
                                        text: panel.server1Testing ? "Testing..." : "Test Latency"
                                        iconName: panel.server1Testing ? "refresh" : "swap"
                                        primaryAction: true
                                        actionColor: "#383838"
                                        radius: height / 2
                                        onClicked: panel.testServer(1)
                                    }

                                    SettingsToggle {
                                        checked: fluxUser ? fluxUser.server1Enabled : false
                                        enabled: !panel.server1Testing
                                        onToggled: function(val) {
                                            panel.toggleServer(1, val)
                                        }
                                    }
                                }

                                // Separator
                                Item { implicitHeight: 12 }

                                // Row 2: Server 2 (ICC Flix)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 14

                                    Rectangle {
                                        width: 8
                                        height: 8
                                        color: !(fluxUser && fluxUser.server2Enabled) ? panel.cTextMute
                                             : panel.server2Status === "" ? Theme.success
                                             : panel.server2Success ? Theme.success
                                             : Theme.danger
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        RowLayout {
                                            spacing: 8
                                            Text {
                                                text: "Server 2: ICC Flix"
                                                color: (fluxUser && fluxUser.server2Enabled) ? panel.cTextWhite : panel.cTextDim
                                                font.pixelSize: 15
                                                font.weight: Font.DemiBold
                                            }

                                            Text {
                                                text: "http://10.16.100.244/"
                                                color: panel.cTextMute
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 12
                                            }
                                        }

                                        Text {
                                            text: panel.server2Status !== "" ? panel.server2Status
                                                : (!(fluxUser && fluxUser.server2Enabled) ? "Server turned off." : "Online · Ready for streaming and search.")
                                            color: !(fluxUser && fluxUser.server2Enabled) ? panel.cTextMute
                                                 : panel.server2Status === "" ? Theme.accent
                                                 : panel.server2Success ? Theme.accent
                                                 : Theme.danger
                                            font.pixelSize: 13
                                            font.weight: panel.server2Status !== "" ? Font.DemiBold : Font.Normal
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }

                                    SettingsButton {
                                        text: panel.server2Testing ? "Testing..." : "Test Latency"
                                        iconName: panel.server2Testing ? "refresh" : "swap"
                                        primaryAction: true
                                        actionColor: "#383838"
                                        radius: height / 2
                                        onClicked: panel.testServer(2)
                                    }

                                    SettingsToggle {
                                        checked: fluxUser ? fluxUser.server2Enabled : false
                                        enabled: !panel.server2Testing
                                        onToggled: function(val) {
                                            panel.toggleServer(2, val)
                                        }
                                    }
                                }

                                // Separator
                                Item { implicitHeight: 12 }

                                // Row 3: Server 3 (Circle FTP)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 14

                                    Rectangle {
                                        width: 8
                                        height: 8
                                        color: !(fluxUser && fluxUser.server3Enabled) ? panel.cTextMute
                                             : panel.server3Status === "" ? Theme.success
                                             : panel.server3Success ? Theme.success
                                             : Theme.danger
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        RowLayout {
                                            spacing: 8
                                            Text {
                                                text: "Server 3: Circle FTP"
                                                color: (fluxUser && fluxUser.server3Enabled) ? panel.cTextWhite : panel.cTextDim
                                                font.pixelSize: 15
                                                font.weight: Font.DemiBold
                                            }

                                            Text {
                                                text: "http://new.circleftp.net/"
                                                color: panel.cTextMute
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 12
                                            }
                                        }

                                        Text {
                                            text: panel.server3Status !== "" ? panel.server3Status
                                                : (!(fluxUser && fluxUser.server3Enabled) ? "Server turned off." : "Online · Ready for streaming and search.")
                                            color: !(fluxUser && fluxUser.server3Enabled) ? panel.cTextMute
                                                 : panel.server3Status === "" ? Theme.accent
                                                 : panel.server3Success ? Theme.accent
                                                 : Theme.danger
                                            font.pixelSize: 13
                                            font.weight: panel.server3Status !== "" ? Font.DemiBold : Font.Normal
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }

                                    SettingsButton {
                                        text: panel.server3Testing ? "Testing..." : "Test Latency"
                                        iconName: panel.server3Testing ? "refresh" : "swap"
                                        primaryAction: true
                                        actionColor: "#383838"
                                        radius: height / 2
                                        onClicked: panel.testServer(3)
                                    }

                                    SettingsToggle {
                                        checked: fluxUser ? fluxUser.server3Enabled : false
                                        enabled: !panel.server3Testing
                                        onToggled: function(val) {
                                            panel.toggleServer(3, val)
                                        }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // 2. DOWNLOADS TAB
                        // ====================================================
                        ColumnLayout {
                            visible: panel.currentTab === "downloads"
                            Layout.fillWidth: true
                            spacing: 0

                            SectionHeading { text: "Download Location" }

                            SettingsRow {
                                ControlRow {

                                    ControlDescription {
                                        spacing: 6

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Downloads folder"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        // Monospace path preview box
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: 32
                                            color: panel.cSidebarBg
                                            border.width: panel.errorText !== "" ? 1 : 0
                                            border.color: Theme.danger

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10

                                                Text {
                                                    text: fluxDownloads ? fluxDownloads.downloadLocation : "C:\\Users\\Downloads"
                                                    color: panel.cTextWhite
                                                    font.family: Theme.monoFamily
                                                    font.pixelSize: 12
                                                    elide: Text.ElideMiddle
                                                    Layout.fillWidth: true
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            visible: panel.errorText !== ""
                                            text: panel.errorText
                                            color: Theme.danger
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    ColumnLayout {
                                        spacing: 6
                                        Layout.alignment: Qt.AlignBottom

                                        RowLayout {
                                            spacing: 8

                                            SettingsButton {
                                                text: "Change..."
                                                iconName: "folder"
                                                onClicked: {
                                                    if (fluxDownloads) {
                                                        var p = fluxDownloads.browseFolder("Select Downloads Folder")
                                                        if (p) fluxDownloads.changeLocation(p)
                                                    }
                                                }
                                            }

                                            SettingsButton {
                                                visible: !panel.atDefaultLocation
                                                text: "Reset"
                                                onClicked: {
                                                    if (fluxDownloads) fluxDownloads.resetLocation()
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Subfolder Structure
                            SettingsRow {
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 16

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Text {
                                            text: "Automated Subfolder Sorting"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            text: "Downloaded media is automatically routed into dedicated subfolders:"
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }

                                        RowLayout {
                                            spacing: 8
                                            Text { text: "Series:"; color: panel.cTextDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                                            Text { text: (fluxDownloads ? fluxDownloads.downloadLocation : "") + "\\Series"; color: panel.cTextWhite; font.family: Theme.monoFamily; font.pixelSize: 12; elide: Text.ElideMiddle }
                                        }

                                        RowLayout {
                                            spacing: 8
                                            Text { text: "Movies:"; color: panel.cTextDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                                            Text { text: (fluxDownloads ? fluxDownloads.downloadLocation : "") + "\\Movies"; color: panel.cTextWhite; font.family: Theme.monoFamily; font.pixelSize: 12; elide: Text.ElideMiddle }
                                        }
                                    }
                                }
                            }

                            SectionHeading { text: "Download Options" }

                            SettingsRow {
                                ControlRow {

                                    ControlDescription {
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Display download rates in bits per second"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Show speeds in Mbps rather than MB/s in the download manager."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }
                                    }

                                    SettingsToggle {
                                        checked: false
                                        onToggled: function(val) { checked = val }
                                    }
                                }
                            }

                            SettingsRow {
                                ControlRow {

                                    ControlDescription {
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Throttle downloads while streaming"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Limit background file transfers so active video playback maintains high bandwidth."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }
                                    }

                                    SettingsToggle {
                                        checked: true
                                        onToggled: function(val) { checked = val }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // 3. PLAYBACK TAB
                        // ====================================================
                        ColumnLayout {
                            visible: panel.currentTab === "playback"
                            Layout.fillWidth: true
                            spacing: 0

                            SectionHeading { text: "Playback Behavior" }

                            SettingsRow {
                                ControlRow {
                                    ControlDescription {
                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Media Title Normalization"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Hide release tags and show episode numbers as S01E02. File names stay unchanged."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }
                                    }
                                    SettingsToggle {
                                        checked: fluxUser ? fluxUser.mediaTitleNormalization : true
                                        onToggled: function(val) {
                                            if (fluxUser) fluxUser.mediaTitleNormalization = val
                                        }
                                    }
                                }
                            }

                            SettingsRow {
                                ControlRow {

                                    ControlDescription {
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Autoplay next episode"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Continue with the next available episode in the folder when the current one ends."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }
                                    }

                                    SettingsToggle {
                                        checked: fluxUser ? fluxUser.autoplayNext : true
                                        onToggled: function(val) {
                                            if (fluxUser) fluxUser.autoplayNext = val
                                        }
                                    }
                                }
                            }

                            SectionHeading { text: "Dialogue & Subtitle Preference" }

                            SettingsRow {
                                ControlRow {

                                    ControlDescription {
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Prioritize full dialogue tracks over signs"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Automatically prefer main English dialogue subtitles over auxiliary Songs & Signs."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }
                                    }

                                    SettingsToggle {
                                        checked: true
                                        onToggled: function(val) { checked = val }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // 4. LIBRARY & STORAGE TAB
                        // ====================================================
                        ColumnLayout {
                            visible: panel.currentTab === "storage"
                            Layout.fillWidth: true
                            spacing: 0

                            SectionHeading { text: "Local Scanned Folders" }

                            SettingsRow {
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    ControlRow {

                                        ControlDescription {
                                            spacing: 2

                                            Text {
                                                Layout.fillWidth: true
                                                wrapMode: Text.WordWrap
                                                text: "Additional Library Targets"
                                                color: panel.cTextWhite
                                                font.pixelSize: 15
                                                font.weight: Font.DemiBold
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                wrapMode: Text.WordWrap
                                                text: "Folders on this PC scanned for local offline movies and series."
                                                color: panel.cTextMute
                                                font.pixelSize: 13
                                            }
                                        }

                                        SettingsButton {
                                            text: "Add Folder..."
                                            iconName: "folder"
                                            onClicked: {
                                                if (fluxDownloads) fluxDownloads.promptAddTarget()
                                            }
                                        }
                                    }

                                    Text {
                                        visible: panel.targetErrorText !== ""
                                        text: panel.targetErrorText
                                        color: Theme.danger
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }

                                    // List of targets
                                    ListView {
                                        id: targetList
                                        Layout.fillWidth: true
                                        implicitHeight: Math.min(180, contentHeight)
                                        clip: true
                                        spacing: 6
                                        model: fluxDownloads ? fluxDownloads.targets : []

                                        delegate: Rectangle {
                                            width: targetList.width
                                            height: 36
                                            color: panel.cSidebarBg

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 8
                                                spacing: 8

                                                FluxIcon {
                                                    name: "folder"
                                                    size: 14
                                                    color: panel.cTextWhite
                                                }

                                                Text {
                                                    text: modelData
                                                    color: panel.cTextWhite
                                                    font.family: Theme.monoFamily
                                                    font.pixelSize: 12
                                                    elide: Text.ElideMiddle
                                                    Layout.fillWidth: true
                                                }

                                                Rectangle {
                                                    width: 26
                                                    height: 26
                                                    color: delMouse.containsMouse ? Theme.alpha(Theme.danger, 0.15) : "transparent"

                                                    FluxIcon {
                                                        anchors.centerIn: parent
                                                        name: "close"
                                                        size: 12
                                                        color: delMouse.containsMouse ? Theme.danger : panel.cTextMute
                                                    }

                                                    MouseArea {
                                                        id: delMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            if (fluxDownloads) fluxDownloads.removeTarget(modelData)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        visible: !fluxDownloads || !fluxDownloads.targets || fluxDownloads.targets.length === 0
                                        text: "No extra folders added yet."
                                        color: panel.cTextMute
                                        font.pixelSize: 13
                                        font.italic: true
                                        Layout.topMargin: 4
                                    }
                                }
                            }

                            SectionHeading { text: "Cache & Temporary Files" }

                            SettingsRow {
                                ControlRow {

                                    ControlDescription {
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Stream & Thumbnail Cache"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Storage used: " + (fluxCache ? fluxCache.sizeText : "0 B")
                                            color: panel.cTextWhite
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            text: fluxDownloads ? (fluxDownloads.downloadLocation + "\\.cache") : ""
                                            color: panel.cTextMute
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 12
                                            elide: Text.ElideMiddle
                                            Layout.fillWidth: true
                                        }
                                    }

                                    SettingsButton {
                                        text: "Clear Cache"
                                        iconName: "refresh"
                                        onClicked: {
                                            if (fluxCache) fluxCache.clearCache()
                                        }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // 5. SYSTEM TAB
                        // ====================================================
                        ColumnLayout {
                            visible: panel.currentTab === "system"
                            Layout.fillWidth: true
                            spacing: 0

                            SectionHeading { text: "Startup & Window Behavior" }

                            SettingsRow {
                                visible: Qt.platform.os === "windows"
                                ControlRow {

                                    ControlDescription {
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Start FLUX when Windows boots up"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Automatically launch FLUX into the system tray when Windows starts."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }
                                    }

                                    SettingsToggle {
                                        checked: !!fluxSystem && fluxSystem.autostart
                                        onToggled: function(val) {
                                            if (fluxSystem) fluxSystem.autostart = val
                                        }
                                    }
                                }
                            }

                            SettingsRow {
                                ControlRow {

                                    ControlDescription {
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Keep FLUX running in tray when closed"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Clicking the close button keeps FLUX running in the system tray."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }
                                    }

                                    SettingsToggle {
                                        checked: !fluxSystem || fluxSystem.closeToTray
                                        onToggled: function(val) {
                                            if (fluxSystem) fluxSystem.closeToTray = val
                                        }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            id: syncPage
                            visible: panel.currentTab === "devices"
                            Layout.fillWidth: true
                            spacing: 0
                            property string removing: ""
                            readonly property bool busy: !!fluxDevices && fluxDevices.busy
                            readonly property bool linked: !!fluxDevices && fluxDevices.linked
                            readonly property bool leaving: linked && removing === fluxDevices.deviceId
                            readonly property bool comparing: !!fluxDevices && fluxDevices.check.length > 0
                            onVisibleChanged: if (!visible) {
                                removing = ""
                                joinCode.clear()
                                if (busy && fluxDevices) fluxDevices.cancelPair()
                            }

                            SettingsRow {
                                visible: !!fluxDevices && !syncPage.busy
                                ControlRow {
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: panel.controlOffset - 16
                                        Layout.minimumWidth: 0
                                        wrapMode: Text.WordWrap
                                        text: syncPage.leaving
                                              ? (fluxDevices.devices.length === 1 ? "Leave and delete the last cloud copy? Local data stays." : "Leave this group? Local data stays.")
                                              : syncPage.linked ? "This device is linked" : "Start a new sync group"
                                        font.pixelSize: 15
                                        color: panel.cTextDim
                                    }
                                    SettingsButton {
                                        visible: syncPage.linked
                                        text: syncPage.leaving ? "Cancel" : "Sync now"
                                        iconName: syncPage.leaving ? "" : "refresh"
                                        onClicked: {
                                            if (syncPage.leaving) syncPage.removing = ""
                                            else fluxDevices.syncNow()
                                        }
                                    }
                                    SettingsButton {
                                        text: syncPage.leaving ? "Confirm leave" : syncPage.linked ? "Leave" : "Start"
                                        primaryAction: !syncPage.linked
                                        onClicked: {
                                            if (!syncPage.linked) fluxDevices.link("")
                                            else if (!syncPage.leaving) syncPage.removing = fluxDevices.deviceId
                                            else {
                                                syncPage.removing = ""
                                                fluxDevices.unlinkDevice(fluxDevices.deviceId)
                                            }
                                        }
                                    }
                                }
                            }

                            SettingsRow {
                                visible: syncPage.linked && !syncPage.busy && !syncPage.leaving
                                ControlRow {
                                    ControlDescription {
                                        Text {
                                            text: "Link another device"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            text: "Create a new QR code and 10-digit pairing code."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                    SettingsButton {
                                        text: "Generate code"
                                        primaryAction: true
                                        onClicked: {
                                            syncPage.removing = ""
                                            fluxDevices.link("")
                                        }
                                    }
                                }
                            }

                            SettingsRow {
                                visible: !!fluxDevices && !syncPage.linked && !syncPage.busy
                                ControlRow {
                                    spacing: 10
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: panel.controlOffset - joinCode.implicitWidth - 20
                                        Layout.minimumWidth: 0
                                        text: "Join with a code from another device"
                                        wrapMode: Text.WordWrap
                                        font.pixelSize: 15
                                        color: panel.cTextDim
                                    }
                                    TextField {
                                        id: joinCode
                                        implicitWidth: 156
                                        implicitHeight: 38
                                        inputMask: "999 999 9999; "
                                        readonly property string digits: text.replace(/\D/g, "")
                                        placeholderText: "10-digit code"
                                        placeholderTextColor: panel.cTextMute
                                        horizontalAlignment: TextInput.AlignHCenter
                                        color: panel.cTextWhite
                                        font.pixelSize: 15
                                        selectByMouse: true
                                        background: Rectangle {
                                            color: joinCode.activeFocus ? panel.cItemActive : panel.cSidebarBg
                                        }
                                        onAccepted: if (join.enabled) join.clickJoin()
                                    }
                                    SettingsButton {
                                        text: "Paste QR"
                                        onClicked: fluxDevices.pasteQr()
                                    }
                                    SettingsButton {
                                        id: join
                                        text: "Join"
                                        enabled: joinCode.digits.length === 10
                                        opacity: enabled ? 1 : 0.45
                                        primaryAction: true
                                        function clickJoin() {
                                            fluxDevices.link(joinCode.digits)
                                            joinCode.clear()
                                        }
                                        onClicked: clickJoin()
                                    }
                                }
                            }

                            SettingsRow {
                                visible: syncPage.busy
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 20
                                    Image {
                                        visible: !!fluxDevices && !syncPage.comparing && fluxDevices.qr.length > 0
                                        source: visible ? fluxDevices.qr : ""
                                        Layout.preferredWidth: syncPage.width >= 700 ? 259 : 222
                                        Layout.preferredHeight: Layout.preferredWidth
                                        smooth: false
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        RowLayout {
                                            visible: pairValue.text.length > 0
                                            spacing: 6
                                            Text {
                                                id: pairValue
                                                text: !fluxDevices ? "" : syncPage.comparing ? fluxDevices.check
                                                      : fluxDevices.hosting && fluxDevices.qr.length ? fluxDevices.code.replace(/^(\d{3})(\d{3})(\d{4})$/, "$1 $2 $3") : ""
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 22
                                                font.weight: Font.DemiBold
                                                color: panel.cTextWhite
                                            }
                                            ToolButton {
                                                id: copyPin
                                                visible: !syncPage.comparing && !!fluxDevices && fluxDevices.code.length === 10
                                                implicitWidth: 34
                                                implicitHeight: 34
                                                Accessible.name: "Copy pairing code"
                                                ToolTip.visible: hovered
                                                ToolTip.text: copied.running ? "Copied" : "Copy code"
                                                background: Rectangle {
                                                    color: copyPin.hovered ? panel.cItemHover : "transparent"
                                                }
                                                FluxIcon {
                                                    anchors.centerIn: parent
                                                    name: copied.running ? "check" : "copy"
                                                    size: 19
                                                    color: copyPin.hovered || copied.running ? panel.cTextWhite : panel.cTextDim
                                                }
                                                Timer { id: copied; interval: 1500 }
                                                onVisibleChanged: if (!visible) copied.stop()
                                                onClicked: {
                                                    fluxDevices.copyCode()
                                                    copied.restart()
                                                }
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: syncPage.comparing ? (fluxDevices.hosting ? "Check the code on the joining device. Cancel if you didn’t request this." : "Confirm only if both codes match.")
                                                  : fluxDevices && fluxDevices.hosting
                                                  ? "Scan with iPhone Camera or enter the code in Sync Devices. Keep this code private. Anyone with it can join."
                                                  : "Waiting for the other device…"
                                            font.pixelSize: 13
                                            color: panel.cTextDim
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                    SettingsButton {
                                        visible: syncPage.comparing && !!fluxDevices && fluxDevices.canConfirm
                                        primaryAction: true
                                        text: "Codes match"
                                        onClicked: fluxDevices.approve()
                                    }
                                    SettingsButton {
                                        text: "Cancel"
                                        onClicked: fluxDevices.cancelPair()
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.leftMargin: 16
                                Layout.rightMargin: 16
                                Layout.bottomMargin: visible ? 12 : 0
                                text: fluxDevices ? fluxDevices.status : "Open the main FLUX window to manage sync."
                                visible: text.length > 0 && text !== "Sync is off" && text !== "Pairing cancelled."
                                color: panel.cTextDim
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                            }

                            SectionHeading { visible: syncPage.linked; text: "Linked devices" }
                            Repeater {
                                model: syncPage.linked ? fluxDevices.devices : []
                                delegate: SettingsRow {
                                    id: device
                                    required property var modelData
                                    readonly property bool self: !!fluxDevices && modelData.id === fluxDevices.deviceId
                                    readonly property bool confirming: !device.self && syncPage.removing === device.modelData.id
                                    ControlRow {
                                        spacing: 10
                                        ControlDescription {
                                            Text {
                                                Layout.fillWidth: true
                                                wrapMode: Text.WordWrap
                                                text: (device.self ? "This PC" : "Device") + " · " + device.modelData.id.slice(0,8).toUpperCase()
                                                font.pixelSize: 15
                                                color: panel.cTextWhite
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: device.confirming
                                                      ? "Disconnect this device? Its local data stays."
                                                      : "Linked " + Qt.formatDateTime(new Date(device.modelData.added), "dd MMM yyyy")
                                                font.pixelSize: 13
                                                color: panel.cTextMute
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                        SettingsButton {
                                            visible: device.confirming
                                            text: "Cancel"
                                            onClicked: syncPage.removing = ""
                                        }
                                        SettingsButton {
                                            visible: !device.self && !syncPage.busy && !syncPage.leaving
                                            text: device.confirming ? "Confirm" : "Unlink"
                                            onClicked: {
                                                if (device.confirming) {
                                                    fluxDevices.unlinkDevice(device.modelData.id)
                                                    syncPage.removing = ""
                                                } else syncPage.removing = device.modelData.id
                                            }
                                        }
                                    }
                                }
                            }

                            Text {
                                Layout.topMargin: 18
                                Layout.leftMargin: 16
                                Layout.rightMargin: 16
                                Layout.fillWidth: true
                                color: panel.cTextMute
                                font.pixelSize: 13
                                wrapMode: Text.WordWrap
                                text: "Media records are encrypted on your PC before upload. Downloads and local file paths stay on this device. Keep at least one linked device to retain access."
                            }
                        }

                        // ====================================================
                        // 6. DEVELOPER TAB
                        // ====================================================
                        ColumnLayout {
                            visible: panel.currentTab === "developer"
                            Layout.fillWidth: true
                            spacing: 0

                            SectionHeading { text: "Developer Security" }

                            SettingsRow {
                                ControlRow {

                                    ControlDescription {
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: "Developer Mode"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.WordWrap
                                            text: (fluxUser && fluxUser.devModeUnlocked)
                                                ? "Developer mode unlocked. Diagnostic tools and room code overrides active."
                                                : "Protected mode. Enter 4-digit PIN to access internal diagnostics."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                        }
                                    }

                                    SettingsToggle {
                                        checked: !!fluxUser && fluxUser.devModeUnlocked
                                        onToggled: function(val) {
                                            if (!val) {
                                                if (fluxUser) fluxUser.devModeUnlocked = false
                                                panel.showPinPrompt = false
                                            } else {
                                                panel.showPinPrompt = true
                                                panel.devPinErrorText = ""
                                            }
                                        }
                                    }
                                }
                            }

                            // PIN prompt card
                            SettingsRow {
                                visible: (!fluxUser || !fluxUser.devModeUnlocked) && panel.showPinPrompt

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Text {
                                            text: "Enter 4-Digit Developer PIN"
                                            color: panel.cTextWhite
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                        }

                                        ControlRow {
                                            spacing: 8

                                            Rectangle {
                                                Layout.preferredWidth: panel.controlOffset - 8
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 120
                                                height: 32
                                                color: devPinInput.activeFocus ? panel.cItemActive : panel.cSidebarBg
                                                border.width: panel.devPinErrorText !== "" ? 1 : 0
                                                border.color: Theme.danger

                                                TextInput {
                                                    id: devPinInput
                                                    selectionColor: "#505050"
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    color: panel.cTextWhite
                                                    echoMode: TextInput.Password
                                                    maximumLength: 4
                                                    font.pixelSize: 14
                                                    font.family: Theme.monoFamily
                                                    onAccepted: panel.unlockDevMode()
                                                }
                                            }

                                            SettingsButton {
                                                text: "Unlock"
                                                primaryAction: true
                                                onClicked: panel.unlockDevMode()
                                            }

                                            SettingsButton {
                                                text: "Cancel"
                                                onClicked: panel.showPinPrompt = false
                                            }
                                        }

                                        Text {
                                            visible: panel.devPinErrorText !== ""
                                            text: panel.devPinErrorText
                                            color: Theme.danger
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }
                            }

                            // Unlocked developer settings
                            ColumnLayout {
                                visible: !!fluxUser && fluxUser.devModeUnlocked
                                Layout.fillWidth: true
                                spacing: 12

                                SectionHeading { text: "What’s New" }

                                Loader {
                                    Layout.fillWidth: true
                                    active: !!fluxUser && fluxUser.devModeUnlocked
                                    sourceComponent: ColumnLayout {
                                        id: editor
                                        spacing: 10
                                        readonly property bool canPublish: fluxUser.canEditReleaseNotes()
                                        property string feedback: ""
                                        property bool failed: false

                                        Text {
                                            Layout.fillWidth: true
                                            text: "Write each title above its description. Separate highlights with a blank line. Edit the text in brackets on the last line to rename the download link."
                                            color: Theme.textDim
                                            font.pixelSize: 13
                                            wrapMode: Text.Wrap
                                        }

                                        TextArea {
                                            id: draft
                                            Layout.fillWidth: true
                                            Layout.minimumHeight: 120
                                            padding: 14
                                            color: "#CCCCCC"
                                            font.pixelSize: 15
                                            wrapMode: TextEdit.Wrap
                                            textFormat: TextEdit.PlainText
                                            selectByMouse: true
                                            placeholderText: "Write a highlight…"
                                            placeholderTextColor: Theme.textMute
                                            background: Rectangle {
                                                color: draft.activeFocus ? "#252525" : "#1D1D1D"
                                            }
                                            Component.onCompleted: {
                                                text = panel.currentNotes()
                                                cursorPosition = 0
                                            }
                                            onTextChanged: {
                                                editor.feedback = ""
                                                if (fluxUser && fluxUser.devModeUnlocked)
                                                    fluxUser.setValue(panel.notesDraftKey, text)
                                            }
                                        }

                                        RowLayout {
                                            spacing: 10
                                            SettingsButton {
                                                text: "Preview"
                                                primaryAction: true
                                                enabled: draft.text.trim().length > 0
                                                opacity: enabled ? 1 : 0.5
                                                onClicked: panel.previewNotes()
                                            }
                                            SettingsButton {
                                                text: "Save for release"
                                                visible: editor.canPublish
                                                enabled: draft.text.trim().length > 0
                                                opacity: enabled ? 1 : 0.5
                                                onClicked: {
                                                    const error = fluxUser.saveReleaseNotes(draft.text)
                                                    editor.failed = !!error
                                                    editor.feedback = error || "Saved to resources/whats-new.txt. The next build will include these highlights."
                                                }
                                            }
                                            SettingsButton {
                                                text: "Load template"
                                                onClicked: draft.text = fluxUser.releaseNotes()
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            color: !editor.feedback ? Theme.textMute : editor.failed ? Theme.danger : Theme.accent
                                            font.pixelSize: 13
                                            text: editor.feedback || (editor.canPublish
                                                  ? "Preview and Notifications show this draft while Developer Mode is on. Preview restores the badge."
                                                  : "Drafts stay on this PC. Use run.bat from the project to save for release.")
                                        }
                                    }
                                }

                                SectionHeading { text: "Teleparty Room Code Overrides" }

                                SettingsRow {
                                    ControlRow {

                                        ControlDescription {
                                            spacing: 2

                                            Text {
                                                Layout.fillWidth: true
                                                wrapMode: Text.WordWrap
                                                text: "Use Personal Custom Room Code"
                                                color: panel.cTextWhite
                                                font.pixelSize: 15
                                                font.weight: Font.DemiBold
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                wrapMode: Text.WordWrap
                                                text: "Host Teleparty sessions with your fixed vanity code instead of random generation."
                                                color: panel.cTextMute
                                                font.pixelSize: 13
                                            }
                                        }

                                        SettingsToggle {
                                            checked: fluxUser ? fluxUser.useCustomTelepartyCode : false
                                            onToggled: function(val) {
                                                if (fluxUser) fluxUser.useCustomTelepartyCode = val
                                            }
                                        }
                                    }
                                }

                                SettingsRow {
                                    visible: !!fluxUser && fluxUser.useCustomTelepartyCode

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 12

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            Text {
                                                text: "Personal Room Code"
                                                color: panel.cTextWhite
                                                font.pixelSize: 15
                                                font.weight: Font.DemiBold
                                            }

                                            ControlRow {
                                                spacing: 8

                                                Rectangle {
                                                    Layout.preferredWidth: panel.controlOffset - 8
                                                    Layout.fillWidth: true
                                                    Layout.minimumWidth: 120
                                                    height: 32
                                                    color: customCodeInput.activeFocus ? panel.cItemActive : panel.cSidebarBg

                                                    TextInput {
                                                        id: customCodeInput
                                                        selectionColor: "#505050"
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 8
                                                        anchors.rightMargin: 8
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        color: panel.cTextWhite
                                                        text: fluxUser ? fluxUser.customTelepartyCode : ""
                                                        maximumLength: 12
                                                        font.pixelSize: 15
                                                        font.family: Theme.monoFamily
                                                        font.capitalization: Font.AllUppercase
                                                        onAccepted: {
                                                            if (fluxUser) {
                                                                fluxUser.customTelepartyCode = text.trim().toUpperCase()
                                                                panel.customCodeSavedText = "Code saved: " + fluxUser.customTelepartyCode
                                                                customCodeSavedTimer.restart()
                                                            }
                                                        }
                                                    }
                                                }

                                                SettingsButton {
                                                    text: "Save Code"
                                                    primaryAction: true
                                                    onClicked: {
                                                        if (fluxUser) {
                                                            fluxUser.customTelepartyCode = customCodeInput.text.trim().toUpperCase()
                                                            panel.customCodeSavedText = "Code saved: " + fluxUser.customTelepartyCode
                                                            customCodeSavedTimer.restart()
                                                        }
                                                    }
                                                }
                                            }

                                            Text {
                                                visible: panel.customCodeSavedText !== ""
                                                text: panel.customCodeSavedText
                                                color: panel.cTextWhite
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // 7. VLSUB SETTINGS
                        // ====================================================
                        ColumnLayout {
                            visible: panel.currentTab === "vlsub"
                            Layout.fillWidth: true
                            spacing: 0

                            SectionHeading { text: "OpenSubtitles API" }

                            SettingsRow {
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        text: "OpenSubtitles API key"
                                        color: panel.cTextWhite
                                        font.pixelSize: 15
                                        font.weight: Font.DemiBold
                                    }

                                    Text {
                                        text: "Enter your application API key to unlock subtitle search and downloads. FLUX stores it in your local settings; your OpenSubtitles username and password are not needed."
                                        color: panel.cTextMute
                                        font.pixelSize: 13
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }

                                    ControlRow {
                                        spacing: 8
                                        TextField {
                                            Layout.preferredWidth: panel.controlOffset - 8
                                            Layout.minimumWidth: 120
                                            id: vlsubApiKeyInput
                                            Layout.fillWidth: true
                                            implicitHeight: 36
                                            echoMode: TextInput.Normal
                                            placeholderText: "Paste API key"
                                            color: panel.cTextWhite
                                            placeholderTextColor: panel.cTextMute
                                            selectionColor: "#505050"
                                            selectedTextColor: "#FFFFFF"
                                            font.pixelSize: 15
                                            background: Rectangle {
                                                color: vlsubApiKeyInput.activeFocus ? panel.cItemActive : panel.cSidebarBg
                                            }
                                            onAccepted: panel.saveVlsubKey()
                                        }

                                        SettingsButton {
                                            text: "Save API Key"
                                            primaryAction: true
                                            onClicked: panel.saveVlsubKey()
                                        }
                                        SettingsButton {
                                            visible: !!fluxPlayer && fluxPlayer.vlsubApiKeyConfigured
                                            text: "Remove Key"
                                            onClicked: panel.removeVlsubKey()
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: fluxPlayer && fluxPlayer.vlsubApiKeyConfigured
                                              ? "A key is saved. Enter another above to replace it."
                                              : "No key saved. VLSub is locked until you add one."
                                        color: fluxPlayer && fluxPlayer.vlsubApiKeyConfigured ? Theme.accent : panel.cTextMute
                                        font.pixelSize: 12
                                    }

                                    Text {
                                        visible: panel.vlsubKeyStatus !== ""
                                        text: panel.vlsubKeyStatus
                                        color: panel.vlsubKeyStatusError ? Theme.danger : Theme.accent
                                        font.pixelSize: 12
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            SettingsRow {
                                Text {
                                    textFormat: Text.RichText
                                    text: "Get an API key from <a href=\"https://www.opensubtitles.com/consumers\">OpenSubtitles API Consumers</a>."
                                    color: panel.cTextMute
                                    font.pixelSize: 13
                                    onLinkActivated: function(link) { Qt.openUrlExternally(link) }
                                }
                            }
                        }

                        // ====================================================
                        // 8. ABOUT TAB
                        // ====================================================
                        ColumnLayout {
                            visible: panel.currentTab === "about"
                            Layout.fillWidth: true
                            spacing: 0

                            SettingsRow {
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 16

                                    Image {
                                        source: "qrc:/FLUX/resources/flux.png"
                                        width: 52
                                        height: 52
                                        sourceSize: Qt.size(104, 104)
                                        fillMode: Image.PreserveAspectFit
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: "FLUX Media Player"
                                            color: panel.cTextWhite
                                            font.pixelSize: 16
                                            font.weight: Font.Bold
                                        }

                                        Text {
                                            text: "Version " + Qt.application.version + (Qt.platform.os === "linux" ? " (Linux x86_64)" : " (Windows x64)")
                                            color: panel.cTextWhite
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            text: "High-performance BDIX media player with Teleparty, Syncplay, and hardware-accelerated streaming."
                                            color: panel.cTextMute
                                            font.pixelSize: 13
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }
                                }
                            }

                            SettingsRow {
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 16

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Text { text: "Engine & Core Technologies"; color: panel.cTextWhite; font.pixelSize: 15; font.weight: Font.DemiBold }
                                        Text { text: "• LibVLC 3.0.21 Multimedia Pipeline with FreeType text scaler"; color: panel.cTextMute; font.pixelSize: 12 }
                                        Text { text: "• Qt 6.5.3 Quick Controls with C++ Accelerated QML Engine"; color: panel.cTextMute; font.pixelSize: 12 }
                                        Text { text: "• Discord & Steam Hybrid Design Language"; color: panel.cTextMute; font.pixelSize: 12 }

                                        Text {
                                            Layout.topMargin: 20
                                            text: "Developed by CFAT"
                                            color: panel.cTextWhite
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 18
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }
                            }
                        }

                        Item { implicitHeight: 24 }
                    }
                }
            }
        }
    }
}
