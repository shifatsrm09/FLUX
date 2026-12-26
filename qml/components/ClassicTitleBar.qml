import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "Theme.js" as Theme

// Frameless-window title bar styled as a streaming-service nav bar.
//  - black navigation bar with a sliding section indicator
//  - overlayMode (player): brand/nav fade out, only window controls remain
Item {
    id: root

    property var window: null
    property real backgroundOpacity: 1
    property bool blendIntoBanner: false
    property bool isMaximized: window ? window.visibility === Window.Maximized : false
    property bool showNowPlaying: false
    property bool nowPlayingNeedsMedia: false
    property string nowPlayingWarning: ""

    property bool overlayMode: false    // player mode: transparent, window controls only
    property bool shown: true           // fade whole bar in / out
    property int downloadBadge: 0
    property bool releaseUnread: false
    signal notificationsViewed()
    signal whatsNewRequested()
    property bool downloadAttention: false
    property bool downloadsOpen: false

    readonly property bool menuOpen: (updateMenu && updateMenu.opened)
                                  || (telepartyMenu && telepartyMenu.opened)
                                  || (fluxMenu && fluxMenu.opened)
                                  || downloadsOpen

    property string section: "home"    // Current navigation destination
    // In a Teleparty session offline playback is unavailable: the Library link is grayed out
    property bool offlineLocked: false

    signal homeClicked()
    signal searchClicked()
    signal bookmarksClicked()
    signal libraryClicked()
    signal nowPlayingClicked()
    signal settingsClicked()
    signal downloadsClicked()
    signal closePopupsRequested()

    component NavLink: Item {
        id: navLink

        property string label: ""
        property bool locked: false          // grayed out and not usable right now
        property string lockedTip: ""
        signal clicked()

        implicitWidth: navText.implicitWidth + 8
        implicitHeight: 32
        opacity: navLink.locked ? 0.4 : 1.0

        Behavior on opacity { NumberAnimation { duration: 160 } }

        Text {
            id: navText
            anchors.centerIn: parent
            text: navLink.label
            color: navMouse.containsMouse || root.backgroundOpacity < 1 ? "#FFFFFF" : Theme.textDim
            font.pixelSize: 13
            font.weight: Font.Bold

        }

        MouseArea {
            id: navMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: navLink.locked ? Qt.ForbiddenCursor : Qt.PointingHandCursor
            onClicked: {
                if (!navLink.locked) {
                    navLink.clicked()
                }
            }
        }

        FluxToolTip {
            visible: navMouse.containsMouse && navLink.locked && navLink.lockedTip.length > 0
            delay: 300
            text: navLink.lockedTip
        }
    }

    height: root.overlayMode ? 40 : 48
    opacity: root.shown ? 1.0 : 0.0
    visible: opacity > 0.0

    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    function closeMenu() {
        if (fluxMenu && fluxMenu.opened) fluxMenu.close()
        if (updateMenu && updateMenu.opened) updateMenu.close()
        if (telepartyMenu && telepartyMenu.opened) telepartyMenu.close()
        root.closePopupsRequested()
    }

    function notifyDownloadsClosed() {
        if (downloadsButton) downloadsButton.lastClosed = Date.now()
    }

    function toggleMaximize() {
        if (!root.window) return
        if (root.window.visibility === Window.Maximized) {
            root.window.showNormal()
        } else {
            root.window.showMaximized()
        }
    }

    Binding {
        target: (typeof fluxSnap !== "undefined" && fluxSnap) ? fluxSnap : null
        property: "leftInteractiveWidth"
        value: root.overlayMode ? 120 : (brandRow.x + (brandRow.width > 0 ? brandRow.width : brandRow.implicitWidth) + 12)
    }

    Binding {
        target: (typeof fluxSnap !== "undefined" && fluxSnap) ? fluxSnap : null
        property: "rightInteractiveWidth"
        value: (rightRow.width > 0 ? rightRow.width : rightRow.implicitWidth) + 8
    }

    Binding {
        target: (typeof fluxSnap !== "undefined" && fluxSnap) ? fluxSnap : null
        property: "menuOpen"
        value: root.menuOpen
    }

    Connections {
        target: (typeof fluxSnap !== "undefined" && fluxSnap) ? fluxSnap : null
        function onRequestCloseMenus() {
            root.closeMenu()
        }
    }
    // ---- Backgrounds ---------------------------------------------------------

    // Keep the player overlay transparent so video remains unobstructed.
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: root.overlayMode ? 0.0 : root.backgroundOpacity

        Behavior on opacity { NumberAnimation { duration: 240 } }

        // Fade below the bar without changing the opacity of the controls.
        Rectangle {
            visible: root.blendIntoBanner
            anchors.top: parent.bottom
            width: parent.width
            height: root.height
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.bg }
                GradientStop { position: 0.25; color: "#D7000000" }
                GradientStop { position: 0.5; color: "#80000000" }
                GradientStop { position: 0.75; color: "#28000000" }
                GradientStop { position: 1; color: "#00000000" }
            }
        }
    }

    // ---- Drag / double-click maximize area -------------------------------------
    MouseArea {
        anchors.fill: parent
        anchors.leftMargin: root.overlayMode ? 120 : 0
        acceptedButtons: Qt.LeftButton
        z: 0

        onPressed: function(mouse) {
            if (root.menuOpen) {
                root.closeMenu()
                return
            }
            if (mouse.button === Qt.LeftButton && root.window) {
                root.window.startSystemMove()
            }
        }

        onDoubleClicked: function(mouse) {
            if (root.menuOpen) {
                root.closeMenu()
                return
            }
            if (mouse.button === Qt.LeftButton && root.window) {
                root.toggleMaximize()
            }
        }
    }

    // ---- Left: brand + nav -------------------------------------------------------
    RowLayout {
        id: brandRow
        width: implicitWidth

        anchors.left: parent.left
        anchors.leftMargin: 32
        anchors.verticalCenter: parent.verticalCenter
        spacing: 28
        z: 3
        opacity: root.overlayMode ? 0.0 : 1.0
        visible: opacity > 0.0

        Behavior on opacity { NumberAnimation { duration: 200 } }

        // FLUX brand menu
        Item {
            id: fluxBtn
            property double lastClosed: 0
            implicitWidth: logoText.implicitWidth
            implicitHeight: 36

            Text {
                id: logoText
                anchors.centerIn: parent
                text: "FLUX"
                color: "white"
                font.pixelSize: Math.round(Math.min(32, Math.max(24, root.width * 0.022)))
                font.weight: Font.Bold
            }

            MouseArea {
                id: fluxMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (Date.now() - fluxBtn.lastClosed < 250) return
                    if (fluxMenu.opened) fluxMenu.close()
                    else fluxMenu.open()
                }
            }

            component BrandAction: ItemDelegate {
                id: actionRow
                width: parent ? parent.width : 238
                height: 46
                leftPadding: 14
                rightPadding: 16
                hoverEnabled: true
                contentItem: Text {
                    text: actionRow.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    color: actionRow.hovered || actionRow.visualFocus ? "#FFFFFF" : "#CCCCCC"
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    color: actionRow.down ? "#252525" : actionRow.hovered || actionRow.visualFocus ? "#1D1D1D" : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
            }

            Popup {
                id: fluxMenu
                parent: fluxBtn
                x: 0
                y: fluxBtn.height + 2
                width: 238
                padding: 0
                focus: true
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                onClosed: fluxBtn.lastClosed = Date.now()
                background: Rectangle { color: "#F5121212" }
                contentItem: Column {
                    BrandAction {
                        visible: !!fluxUpdater
                        text: "Check for updates"
                        onClicked: {
                            fluxMenu.close()
                            if (fluxUpdater) fluxUpdater.checkForUpdates(false)
                            updateMenu.parent = fluxBtn
                            updateMenu.x = 0
                            updateMenu.y = fluxBtn.height + 4
                            updateMenu.open()
                        }
                    }
                    BrandAction {
                        text: "Teleparty"
                        onClicked: {
                            fluxMenu.close()
                            telepartyMenu.open()
                        }
                    }
                    BrandAction {
                        text: "Exit"
                        onClicked: {
                            fluxMenu.close()
                            if (typeof fluxSystem !== "undefined" && fluxSystem) fluxSystem.exitApp()
                            Qt.quit()
                        }
                    }
                }
            }
        }

        // Primary navigation items (existing buttons from FLUX)
        RowLayout {
            id: navRow
            Layout.alignment: Qt.AlignVCenter
            spacing: 16

            NavLink {
                id: homeNavItem
                label: "Home"
                onClicked: root.homeClicked()
            }

            NavLink {
                id: bookmarksNavItem
                label: "Bookmark"
                onClicked: root.bookmarksClicked()
            }

            NavLink {
                id: libraryNavItem
                label: "Library"
                locked: root.offlineLocked
                lockedTip: "Leave Teleparty to access library"
                onClicked: root.libraryClicked()
            }

            NavLink {
                id: settingsNavItem
                label: "Settings"
                onClicked: root.settingsClicked()
            }
        }
    }

    // Outside the layout so the indicator never shifts the links.
    Rectangle {
        readonly property Item tab: root.section === "settings" ? settingsNavItem
                                  : root.section === "home" ? homeNavItem
                                  : root.section === "bookmarks" ? bookmarksNavItem
                                  : root.section === "library" ? libraryNavItem : null
        visible: tab !== null && brandRow.visible
        opacity: brandRow.opacity
        z: 3
        anchors.verticalCenter: brandRow.verticalCenter
        anchors.verticalCenterOffset: 12
        x: brandRow.x + navRow.x + (tab ? tab.x : 0) + 4
        width: tab ? Math.max(0, tab.width - 8) : 0
        height: 2
        color: "#5B4FD6"

        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }

    // ---- Right: now playing, dev tools, window controls ----
    RowLayout {
        id: rightRow
        width: implicitWidth
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        spacing: 0
        z: 2

        // Return to the player while something is streaming
        Rectangle {
            id: nowPlayingPill

            visible: root.showNowPlaying
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 8
            implicitHeight: 24
            implicitWidth: nowPlayingRow.implicitWidth + 18
            color: (window && window.partyServerMismatch)
                   ? Theme.alpha(Theme.warning, nowPlayingMouse.containsMouse ? 0.25 : 0.15)
                   : (root.nowPlayingNeedsMedia
                      ? Theme.alpha(Theme.danger, nowPlayingMouse.containsMouse ? 0.25 : 0.15)
                      : (nowPlayingMouse.containsMouse ? Theme.alpha(Theme.accent, 0.25) : Theme.accentSoft))
            border.width: 1
            border.color: (window && window.partyServerMismatch)
                          ? Theme.warning
                          : (root.nowPlayingNeedsMedia ? Theme.danger : Theme.accentRing)

            Behavior on color { ColorAnimation { duration: 120 } }

            RowLayout {
                id: nowPlayingRow
                anchors.centerIn: parent
                spacing: 6

                FluxIcon {
                    visible: !!(window && window.partyServerMismatch)
                    name: "alert"
                    size: 13
                    color: Theme.warning
                    Layout.alignment: Qt.AlignVCenter
                }

                Equalizer {
                    visible: !(window && window.partyServerMismatch)
                    running: root.showNowPlaying && !root.nowPlayingNeedsMedia && !(window && window.partyServerMismatch) && root.visible
                             && (window && window.inTeleparty && fluxSync ? fluxSync.partyPlaying : (!!fluxPlayer && fluxPlayer.isPlaying))
                    Layout.alignment: Qt.AlignVCenter
                }

                Text {
                    text: {
                        if (window && window.partyServerMismatch) {
                            var sName = (window.partyMismatchServerName || "").toLowerCase()
                            var sTag = "ICC/DHAKA FLIX"
                            if (sName.indexOf("icc") !== -1) sTag = "ICC"
                            else if (sName.indexOf("dhaka") !== -1) sTag = "DHAKA FLIX"
                            return "Now Playing: " + sTag + " Content Unsupported on Your Network"
                        }
                        return root.nowPlayingNeedsMedia ? "Add local file" : "Now Playing"
                    }
                    color: (window && window.partyServerMismatch)
                           ? Theme.warning
                           : (root.nowPlayingNeedsMedia ? Theme.danger : Theme.text)
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            MouseArea {
                id: nowPlayingMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: (window && window.partyServerMismatch) ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: {
                    if (!(window && window.partyServerMismatch)) {
                        root.nowPlayingClicked()
                    }
                }
            }

            FluxToolTip {
                visible: (root.nowPlayingNeedsMedia || (window && window.partyServerMismatch)) && nowPlayingMouse.containsMouse
                delay: 200
                text: root.nowPlayingWarning
            }
        }


        IconButton {
            visible: !root.overlayMode
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 8
            implicitWidth: 32
            implicitHeight: 32
            iconName: "search"
            iconSize: 21
            iconColor: root.section === "search" ? Theme.accent : "#FFFFFF"
            tip: "Search"
            tipAbove: false
            Accessible.name: "Search"
            onClicked: root.searchClicked()
        }

        IconButton {
            id: telepartyButton
            property double lastClosed: 0
            readonly property bool connected: !!fluxTeleparty && fluxTeleparty.state === "joined"

            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 8
            implicitWidth: 32
            implicitHeight: 32
            iconName: connected ? "peopleFilled" : "people"
            iconSize: 20
            iconColor: connected ? Theme.success : "#FFFFFF"
            forceHovered: telepartyMenu.opened
            tip: telepartyMenu.opened ? "" : (fluxTeleparty ? fluxTeleparty.statusText : "Teleparty")
            tipAbove: false
            Accessible.name: "Teleparty"
            onClicked: {
                if (Date.now() - lastClosed < 250) return
                if (telepartyMenu.opened) telepartyMenu.close()
                else telepartyMenu.open()
            }

            TelepartyMenu {
                id: telepartyMenu
                parent: root
                x: rightRow.x + telepartyButton.x + telepartyButton.width - width
                y: root.height
                onClosed: telepartyButton.lastClosed = Date.now()
            }
        }

        // Download icon button
        Rectangle {
            id: downloadsButton

            property double lastClosed: 0
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 1
            implicitWidth: 32
            implicitHeight: 32
            color: (dlMouse.containsPress || root.downloadsOpen) ? "#33FFFFFF"
                   : (dlMouse.containsMouse ? "#1FFFFFFF" : "transparent")

            Behavior on color { ColorAnimation { duration: 120 } }

            FluxIcon {
                anchors.centerIn: parent
                name: "download"
                size: 20
                strokeWidth: 2.0
                color: root.downloadsOpen ? Theme.accent : "#FFFFFF"
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            Rectangle {
                visible: root.downloadBadge > 0
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: -3
                anchors.topMargin: -3
                implicitWidth: Math.max(14, dlBadgeText.implicitWidth + 6)
                implicitHeight: 14
                color: Theme.primary
                border.width: 1
                border.color: Theme.bg

                Text {
                    id: dlBadgeText
                    anchors.centerIn: parent
                    text: root.downloadBadge
                    color: "#FFFFFF"
                    font.pixelSize: 9
                    font.weight: Font.Bold
                }
            }

            Rectangle {
                visible: root.downloadAttention && root.downloadBadge === 0
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: 1
                anchors.topMargin: 1
                width: 7
                height: 7
                color: Theme.danger
                border.width: 1
                border.color: Theme.bg
            }

            MouseArea {
                id: dlMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (Date.now() - downloadsButton.lastClosed < 250) return
                    root.downloadsClicked()
                }
            }

            FluxToolTip {
                visible: dlMouse.containsMouse && !root.downloadsOpen
                delay: 500
                text: "Downloads"
            }
        }

        // More (⋯): version + check for updates
        Rectangle {
            id: moreButton

            property double lastClosed: 0   // guards against the press that closes the menu re-opening it

            Layout.preferredWidth: 46
            Layout.fillHeight: true
            color: (moreMouse.containsPress || updateMenu.opened) ? "#33FFFFFF"
                                                                   : (moreMouse.containsMouse ? "#1FFFFFFF" : "transparent")

            Row {
                anchors.centerIn: parent
                spacing: 3

                Repeater {
                    model: 3

                    Rectangle {
                        width: 3
                        height: 3
                        color: updateMenu.opened ? Theme.accent : "#FFFFFF"
                    }
                }
            }

            // Keep the update indicator even after release news has been seen.
            Rectangle {
                id: newsBadge
                visible: root.releaseUnread || (!!fluxUpdater && fluxUpdater.updateAvailable)
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: 6
                anchors.verticalCenterOffset: -9
                width: 13
                height: width
                radius: width / 2
                color: "#5B4FD6"
                border.width: 1
                border.color: Theme.bg

                transform: Translate { id: badgeMotion }
                SequentialAnimation {
                    running: newsBadge.visible && root.shown && !root.overlayMode
                             && !updateMenu.visible && !!root.window && root.window.active
                    loops: Animation.Infinite
                    onStopped: badgeMotion.y = 0
                    NumberAnimation { target: badgeMotion; property: "y"; from: 0; to: -4; duration: 180; easing.type: Easing.OutQuad }
                    NumberAnimation { target: badgeMotion; property: "y"; from: -4; to: 0; duration: 190; easing.type: Easing.InQuad }
                    NumberAnimation { target: badgeMotion; property: "y"; from: 0; to: -1.5; duration: 110; easing.type: Easing.OutQuad }
                    NumberAnimation { target: badgeMotion; property: "y"; from: -1.5; to: 0; duration: 120; easing.type: Easing.InQuad }
                    PauseAnimation { duration: 1300 }
                }
            }

            MouseArea {
                id: moreMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    if (Date.now() - moreButton.lastClosed < 250) return
                    if (updateMenu.opened) {
                        updateMenu.close()
                    } else {
                        updateMenu.parent = moreButton
                        updateMenu.x = moreButton.width - updateMenu.width
                        updateMenu.y = moreButton.height + 4
                        updateMenu.open()
                    }
                }
            }

            FluxToolTip {
                visible: moreMouse.containsMouse && !updateMenu.opened
                delay: 500
                text: (!!fluxUpdater && fluxUpdater.updateAvailable) ? "Update available"
                      : root.releaseUnread ? "New notification" : "More"
            }

            UpdateMenu {
                id: updateMenu
                onOpened: root.notificationsViewed()
                onWhatsNewRequested: root.whatsNewRequested()

                x: moreButton.width - width
                y: moreButton.height + 4

                onClosed: moreButton.lastClosed = Date.now()
            }
        }

        // Minimize
        Rectangle {
            Layout.preferredWidth: 46
            Layout.fillHeight: true
            color: minMouse.containsPress ? "#33FFFFFF" : (minMouse.containsMouse ? "#1FFFFFFF" : "transparent")

            Rectangle {
                anchors.centerIn: parent
                width: 10
                height: 1
                color: minMouse.containsMouse ? "#FFFFFF" : Theme.textDim
            }

            MouseArea {
                id: minMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    if (root.window) root.window.showMinimized()
                }
            }
        }

        // Maximize / Restore
        Rectangle {
            Layout.preferredWidth: 46
            Layout.fillHeight: true
            color: maxMouse.containsPress ? "#33FFFFFF" : (maxMouse.containsMouse ? "#1FFFFFFF" : "transparent")

            Item {
                anchors.centerIn: parent
                width: 10
                height: 10

                // Normal state: single square outline
                Rectangle {
                    visible: !root.isMaximized
                    anchors.fill: parent
                    color: "transparent"
                    border.width: 1
                    border.color: maxMouse.containsMouse ? "#FFFFFF" : Theme.textDim
                }

                // Maximized state: two overlapping squares (back square drawn as an L)
                Item {
                    visible: root.isMaximized
                    anchors.fill: parent

                    Rectangle {
                        x: 2; y: 0; width: 8; height: 1
                        color: maxMouse.containsMouse ? "#FFFFFF" : Theme.textDim
                    }

                    Rectangle {
                        x: 9; y: 0; width: 1; height: 8
                        color: maxMouse.containsMouse ? "#FFFFFF" : Theme.textDim
                    }

                    Rectangle {
                        x: 0; y: 2; width: 8; height: 8
                        color: "transparent"
                        border.width: 1
                        border.color: maxMouse.containsMouse ? "#FFFFFF" : Theme.textDim
                    }
                }
            }

            MouseArea {
                id: maxMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.toggleMaximize()
            }
        }

        // Close
        Rectangle {
            Layout.preferredWidth: 46
            Layout.fillHeight: true
            color: closeMouse.containsPress ? Theme.dangerPressed : (closeMouse.containsMouse ? Theme.dangerHover : "transparent")

            Item {
                anchors.centerIn: parent
                width: 10
                height: 10

                Rectangle {
                    anchors.centerIn: parent
                    width: 13
                    height: 1.2
                    rotation: 45
                    antialiasing: true
                    color: closeMouse.containsMouse ? "#FFFFFF" : Theme.textDim
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 13
                    height: 1.2
                    rotation: -45
                    antialiasing: true
                    color: closeMouse.containsMouse ? "#FFFFFF" : Theme.textDim
                }
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    if (root.window) root.window.close()
                }
            }
        }
    }
}
