import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Flux.Media 1.0
import "components"
import "components/Theme.js" as Theme
import "components/MediaFormatter.js" as Formatter

Rectangle {
    id: root

    property var player: null
    property string mediaTitle: ""
    property bool isFullscreen: false
    signal toggleFullscreenRequested()
    signal backRequested()
    signal playNextRequested(string url, string name)

    // ---- Next episode / autoplay ---------------------------------------------------
    property string nextUrl: ""
    property string nextName: ""
    property bool autoplayNext: true

    readonly property bool hasNext: root.nextUrl.length > 0
    readonly property bool ended: (!!root.player && root.player.state === "Ended")
    readonly property real remainingMs: (!!root.player && root.player.durationMs > 0)
                                        ? (root.player.durationMs - root.player.timeMs) : -1
    readonly property bool nearEnd: (root.hasNext && !!root.player && root.player.durationMs > 120000
                                     && root.remainingMs >= 0 && root.remainingMs < 30000)
    property bool nextDismissed: false
    readonly property bool showNextCard: (root.hasNext && !root.nextDismissed && (root.ended || root.nearEnd))
    readonly property var nextInfo: root.nextName.length > 0
                                    ? Formatter.describe(root.nextName, false, "")
                                    : ({ title: "", episode: "", year: "" })
    property int countdown: -1          // seconds until autoplay, -1 = not counting
    readonly property int countdownTotal: 6

    // ---- Resume toast -----------------------------------------------------------------
    property real resumeMs: 0
    property bool resumeToastVisible: false

    function offerResume(ms) {
        root.resumeMs = ms
        root.resumeToastVisible = ms > 0
        if (ms > 0) resumeTimer.restart()
    }

    function playNext() {
        if (!root.hasNext) return
        var u = root.nextUrl
        var n = root.nextName
        countdownTimer.stop()
        root.countdown = -1
        root.playNextRequested(u, n)
    }

    function dismissNext() {
        root.nextDismissed = true
        countdownTimer.stop()
        root.countdown = -1
    }

    onNextUrlChanged: {
        root.nextDismissed = false
        countdownTimer.stop()
        root.countdown = -1
    }

    // When the episode finishes, count down and continue automatically
    onEndedChanged: {
        if (root.ended && root.hasNext && !root.nextDismissed && root.autoplayNext) {
            root.countdown = root.countdownTotal
            countdownTimer.restart()
        } else {
            countdownTimer.stop()
            root.countdown = -1
        }
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown = root.countdown - 1
            if (root.countdown <= 0) {
                countdownTimer.stop()
                root.playNext()
            }
        }
    }

    Timer {
        id: resumeTimer
        interval: 7000
        repeat: false
        onTriggered: root.resumeToastVisible = false
    }

    color: "#000000"
    clip: true

    property bool showControls: true

    readonly property bool menuOpen: controlsBar.menuOpen || root.episodesPanelOpen
    readonly property bool hasError: (!!root.player && root.player.state === "Error")
    readonly property bool isPlaying: (!!root.player && root.player.isPlaying)
    readonly property bool hasActiveMedia: !!root.player && root.player.url.length > 0
                                               && root.player.state !== "Idle"
                                               && root.player.state !== "Stopped"
                                               && root.player.state !== "Ended"
    function formatMediaBytes(n) {
        if (!n || n <= 0) return "Unavailable"
        var units = ["B", "KB", "MB", "GB", "TB"]
        var i = 0, value = n
        while (value >= 1024 && i < units.length - 1) { value /= 1024; ++i }
        return value.toFixed(i === 0 ? 0 : 2) + " " + units[i]
    }
    function formatMediaBitrate(n) {
        if (!n || n <= 0) return "Unavailable"
        return n >= 1000000 ? (n / 1000000).toFixed(2) + " Mbps"
                            : (n / 1000).toFixed(0) + " Kbps"
    }
    readonly property var mediaDetailRows: {
        var d = root.player ? root.player.mediaDetails : ({})
        var width = d.videoWidth || 0, height = d.videoHeight || 0
        var rows = [
            { label: "File size", value: root.formatMediaBytes(d.fileSizeBytes) },
            { label: "Container", value: d.container || "Unavailable" },
            { label: "Resolution", value: width > 0 && height > 0 ? width + " × " + height : "Unavailable" },
            { label: "Video codec", value: d.videoCodec || "Unavailable" },
            { label: "Average bitrate", value: root.formatMediaBitrate(d.averageBitrate) },
            { label: "Video bitrate", value: (d.videoEstimated ? "≈ " : "") + root.formatMediaBitrate(d.videoBitrate) },
            { label: "Frame rate", value: d.frameRate > 0 ? Number(d.frameRate).toFixed(3) + " fps" : "Unavailable" },
            { label: "Video tracks", value: d.videoTrackCount !== undefined ? String(d.videoTrackCount) : "Unavailable" },
            { label: "Duration", value: root.player ? root.player.formattedDuration : "Unavailable" }
        ]
        if (d.inputBitrate > 0)
            rows.splice(5, 0, { label: "Recent stream rate", value: root.formatMediaBitrate(d.inputBitrate) })
        return rows
    }
    readonly property var audioDetailRows: {
        var d = root.player ? root.player.mediaDetails : ({})
        return [
            { label: "Audio codec", value: d.audioCodec || "Unavailable" },
            { label: "Audio bitrate", value: (d.audioEstimated ? "≈ " : "") + root.formatMediaBitrate(d.audioBitrate) },
            { label: "Audio format", value: d.audioSampleRate > 0 ? d.audioSampleRate + " Hz · " + (d.audioChannels || "?") + " channels" : "Unavailable" },
            { label: "Audio tracks", value: d.audioTrackCount !== undefined ? String(d.audioTrackCount) : "Unavailable" },
            { label: "Subtitle tracks", value: d.subtitleCount !== undefined ? String(d.subtitleCount) : "Unavailable" }
        ]
    }

    function armTimeoutWatchdog() {
        if (window && window.currentAltUrl && window.currentAltUrl.length > 0) {
            streamTimeoutTimer.restart()
        } else {
            streamTimeoutTimer.stop()
        }
    }

    property real pendingSwitchMs: -1

    onIsPlayingChanged: {
        if (root.isPlaying) {
            streamTimeoutTimer.stop()
            if (root.pendingSwitchMs > 1000) {
                var target = root.pendingSwitchMs
                root.pendingSwitchMs = -1
                ensureSeekTimer.targetMs = target
                ensureSeekTimer.restart()
            }
        }
    }

    Timer {
        id: ensureSeekTimer
        interval: 350
        repeat: false
        property real targetMs: 0
        onTriggered: {
            if (root.player && targetMs > 1000) {
                if (root.player.timeMs < targetMs - 3000) {
                    if (root.player.durationMs > 0) {
                        root.player.seek(Math.min(1.0, Math.max(0.0, targetMs / root.player.durationMs)))
                    } else if (root.player.remoteSeekTo) {
                        root.player.remoteSeekTo(targetMs)
                    }
                }
            }
        }
    }

    onHasErrorChanged: {
        if (root.hasError && window && window.currentAltUrl && window.currentAltUrl.length > 0) {
            var alt = window.currentAltUrl
            if (fluxUser && fluxUser.serverCheckComplete && !fluxUser.bothServersDown && !fluxUser.isServerAvailableForUrl(alt)) {
                return
            }
            window.currentAltUrl = ""
            streamTimeoutTimer.stop()
            var curTimeMs = (root.player && root.player.timeMs > 0) ? root.player.timeMs : (root.pendingSwitchMs > 0 ? root.pendingSwitchMs : 0)
            var curDurMs = (root.player && root.player.durationMs > 0) ? root.player.durationMs : 0
            var curFrac = curDurMs > 0 ? (curTimeMs / curDurMs) : -1
            autoFallbackTimer.targetUrl = alt
            autoFallbackTimer.targetTitle = window.currentPlayingTitle
            autoFallbackTimer.targetTimeMs = curTimeMs
            autoFallbackTimer.targetFraction = curFrac
            autoFallbackTimer.restart()
        }
    }

    Timer {
        id: autoFallbackTimer
        interval: 100
        repeat: false
        property string targetUrl: ""
        property string targetTitle: ""
        property real targetTimeMs: 0
        property real targetFraction: -1
        onTriggered: {
            if (targetUrl.length > 0) {
                root.showOsd("Playback failed. Auto-switching to alternative server...", -1)
                window.playMedia(targetUrl, targetTitle, "", targetTimeMs, targetFraction)
            }
        }
    }

    Timer {
        id: streamTimeoutTimer
        interval: 6500
        repeat: false
        onTriggered: {
            if (window && window.currentAltUrl && window.currentAltUrl.length > 0) {
                if (root.player && !root.player.isPlaying && root.player.timeMs === 0) {
                    var alt = window.currentAltUrl
                    if (fluxUser && fluxUser.serverCheckComplete && !fluxUser.bothServersDown && !fluxUser.isServerAvailableForUrl(alt)) {
                        return
                    }
                    window.currentAltUrl = ""
                    var curTimeMs = root.pendingSwitchMs > 0 ? root.pendingSwitchMs : 0
                    root.showOsd("Connection timed out. Auto-switching to alternative server...", -1)
                    window.playMedia(alt, window.currentPlayingTitle, "", curTimeMs, -1)
                }
            }
        }
    }

    readonly property bool buffering: (!!root.player && root.player.isBuffering)
    readonly property bool showCenterPlay: (!!root.player && !root.buffering && !root.hasError
                                                                                        && (root.player.state === "Paused"
                                                || root.player.state === "Stopped"
                                                || root.player.state === "Ended"))

    // Spinner only appears if a buffer lasts longer than a blink, so quick
    // seeks never flash a loading indicator.
    property bool showSpinner: false

    // On-screen indicator (volume / seek feedback)
    property bool osdVisible: false
    property string osdText: ""
    property real osdLevel: -1
    property real wheelAcc: 0

    property bool episodesPanelOpen: false

    function closeMenus() {
        controlsBar.closeMenus()
        root.episodesPanelOpen = false
    }

    readonly property bool canAutoHide: !!root.player
                                                                                && (root.player.isPlaying || root.player.isPaused || root.player.state === "Paused")
                                        && !root.hasError
                                        && !controlsBar.isUserInteracting
                                        && !topHover.hovered
                                        && !backGraceArea.containsMouse
                                        && !root.episodesPanelOpen

    onCanAutoHideChanged: {
        if (root.canAutoHide && root.showControls) {
            hideControlsTimer.restart()
        } else {
            hideControlsTimer.stop()
        }
    }

    function wakeControls() {
        root.showControls = true
        if (root.canAutoHide) {
            hideControlsTimer.restart()
        } else {
            hideControlsTimer.stop()
        }
    }

    function showOsd(text, level) {
        root.wakeControls()
        root.osdText = text
        root.osdLevel = (level === undefined) ? -1 : level
        root.osdVisible = true
        osdTimer.restart()
    }

    function showVolumeOsd(value) {
        // Volume has its own compact slider OSD and should not reveal the full
        // transport chrome when changed from the keyboard or mouse wheel.
        root.osdText = "Volume " + value + "%"
        root.osdLevel = value
        root.osdVisible = true
        osdTimer.restart()
    }

    // Volume goes 0..200% (libVLC software amplification)
    function adjustVolume(delta) {
        if (!root.player) return
        var v = Math.max(0, Math.min(200, root.player.volume + delta))
        if (root.player.muted && v > 0) root.player.muted = false
        root.player.volume = v
        root.showVolumeOsd(v)
    }

    function toggleMute() {
        if (!root.player) return
        root.player.muted = !root.player.muted
        if (root.player.muted) {
            root.showOsd("Muted", 0)
        } else {
            root.showOsd("Volume " + root.player.volume + "%", root.player.volume)
        }
    }

    function cycleSubtitles() {
        if (!root.player) return
        var name = root.player.cycleSubtitleTrack()
        if (name === "None available") {
            root.showOsd("Subtitles: None available", -1)
        } else if (name === "Disabled") {
            root.showOsd("Subtitles: Disabled", -1)
        } else {
            root.showOsd("Subtitles: " + name, -1)
        }
    }

    function seekBy(ms) {
        if (!root.player) return
        root.player.seekRelative(ms)
        var s = Math.round(Math.abs(ms) / 1000)
        root.showOsd((ms < 0 ? "\u2212" : "+") + s + "s", -1)
    }

    onVisibleChanged: {
        if (root.visible) root.wakeControls()
    }

    onBufferingChanged: {
        if (root.buffering) {
            spinnerDelay.restart()
        } else {
            spinnerDelay.stop()
            root.showSpinner = false
        }
    }

    Timer {
        id: hideControlsTimer
        interval: 2000
        repeat: false
        onTriggered: {
            root.showControls = false
            playerMouseArea.anchorX = playerMouseArea.mouseX
            playerMouseArea.anchorY = playerMouseArea.mouseY
        }
    }

    Timer {
        id: spinnerDelay
        interval: 450
        repeat: false
        onTriggered: root.showSpinner = root.buffering
    }

    Timer {
        id: osdTimer
        interval: 1200
        repeat: false
        onTriggered: root.osdVisible = false
    }

    // Surface any state change (pause, buffering, error) by showing the chrome
    Connections {
        target: root.player

        function onStateChanged() {
            root.wakeControls()
        }
    }

    // Embedded VLC Video Surface
    VLCVideoItem {
        id: videoSurface
        anchors.fill: parent
        player: root.player
    }

    // Mouse: click = play/pause, double click = fullscreen, wheel = volume
    MouseArea {
        id: playerMouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.showControls ? Qt.ArrowCursor : Qt.BlankCursor
        // Popup.CloseOnPressOutside closes the menu on press, before onClicked runs.
        // Remember its state so that same outside click doesn't also toggle playback.
        property bool menuWasOpenAtPress: false
        property bool wasActiveAtPress: true
        property bool wasActivationClick: false
        property real anchorX: -1
        property real anchorY: -1

        onPressed: {
            menuWasOpenAtPress = root.menuOpen || (Date.now() - controlsBar.popupClosedAt < 350)
            wasActiveAtPress = (window ? window.active : true)
            var justActivated = (window && (Date.now() - window.lastActivatedAt < 350))
            wasActivationClick = (!wasActiveAtPress || justActivated)
        }

        onPositionChanged: function(mouse) {
            if (!root.showControls) {
                // Soft deadzone: ignore micro-movements/vibrations (< 14px) when controls are hidden
                if (anchorX >= 0 && anchorY >= 0) {
                    var dx = mouse.x - anchorX
                    var dy = mouse.y - anchorY
                    if ((dx * dx + dy * dy) < 196) {
                        return
                    }
                }
            }
            anchorX = mouse.x
            anchorY = mouse.y
            root.wakeControls()
        }

        // Pause/resume on the very first click, with no waiting to see whether a second
        // click follows. A double click then undoes that toggle and goes fullscreen.
        onClicked: function(mouse) {
            anchorX = mouse.x
            anchorY = mouse.y
            root.wakeControls()
            if (menuWasOpenAtPress || !root.player) return

            // If this click was to focus/activate FLUX from another monitor/window,
            // only wake controls and gain focus — do NOT toggle playback!
            if (wasActivationClick) {
                return
            }

            // 15% top and 15% bottom deadspace where clicking does not toggle playback
            var topDeadzone = root.height * 0.15
            var bottomDeadzone = root.height * 0.85
            if (mouse.y < topDeadzone || mouse.y > bottomDeadzone) {
                return
            }

            root.player.togglePlay()
        }

        onDoubleClicked: function(mouse) {
            if (!menuWasOpenAtPress) {
                var topDeadzone = root.height * 0.15
                var bottomDeadzone = root.height * 0.85
                var wasInPlayArea = (mouse.y >= topDeadzone && mouse.y <= bottomDeadzone)
                if (wasInPlayArea && root.player && !wasActivationClick) {
                    root.player.togglePlay()
                }
                root.toggleFullscreenRequested()
            }
        }

        onWheel: function(wheel) {
            // Never adjust volume if episode panel or menu is open
            if (root.menuOpen || root.episodesPanelOpen || epPanel.visible) {
                wheel.accepted = true
                return
            }
            // 120 units (one mouse notch) = 5%; smooth touchpads accumulate
            root.wheelAcc += wheel.angleDelta.y
            var steps = Math.trunc(root.wheelAcc / 24)
            if (steps !== 0) {
                root.wheelAcc -= steps * 24
                root.adjustVolume(steps)
                root.showControls = false
                hideControlsTimer.stop()
            }
            wheel.accepted = true
        }
    }

    // Paused dimmer
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: (root.showCenterPlay && root.showControls) ? 0.35 : 0.0
        visible: opacity > 0.0

        Behavior on opacity { NumberAnimation { duration: 90 } }
    }

    // =========================================================================
    // Top bar: back, title, quality
    // =========================================================================
    Rectangle {
        id: topBar

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 130
        opacity: root.showControls ? 1.0 : 0.0
        visible: opacity > 0.0

        Behavior on opacity { NumberAnimation { duration: 200 } }

        gradient: Gradient {
            GradientStop { position: 0.0; color: "#D9000000" }
            GradientStop { position: 1.0; color: "#00000000" }
        }

        HoverHandler { id: topHover }

        // Dedicated grace area covering the entire top-left region so the Back button is effortless to click
        MouseArea {
            id: backGraceArea
            anchors.top: parent.top
            anchors.left: parent.left
            width: 72
            height: 72
            // explicit 72x72 top-left hit zone
            // effortless to click without anchor warnings
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            z: 10

            onEntered: root.wakeControls()
            onClicked: {
                if (root.player && (!window || !window.inTeleparty)) {
                    root.player.pause()
                }
                root.backRequested()
            }
        }

        RowLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 24
            anchors.rightMargin: 32
            anchors.topMargin: 28
            spacing: 16

            IconButton {
                id: backBtn
                iconName: "back"
                iconSize: 26
                filled: true
                tip: "Back (Esc)"
                tipAbove: false
                forceHovered: backGraceArea.containsMouse
                forcePressed: backGraceArea.pressed
                Layout.alignment: Qt.AlignTop

                onClicked: {
                    if (root.player && (!window || !window.inTeleparty)) {
                        root.player.pause()
                    }
                    root.backRequested()
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    text: "NOW PLAYING"
                    color: Theme.accentHover
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 2
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: titleText.implicitHeight
                    implicitHeight: titleText.implicitHeight

                    Text {
                        id: titleText
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width * 0.80)
                        text: root.mediaTitle
                        color: "#FFFFFF"
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        elide: Formatter.isEpisodeTitle(root.mediaTitle) ? Text.ElideMiddle : Text.ElideRight
                    }

                    // Stream quality chip (optically aligned with title glyphs, stuck to right wall)
                    Rectangle {
                        id: qualityChip
                        readonly property string label: root.player ? Theme.qualityLabel(root.player.videoWidth, root.player.videoHeight) : ""

                        visible: label.length > 0
                        anchors.right: infoButton.left
                        anchors.rightMargin: 16
                        anchors.verticalCenter: titleText.verticalCenter
                        anchors.verticalCenterOffset: 4
                        implicitHeight: 24
                        implicitWidth: qualityText.implicitWidth + 18
                        radius: 6
                        color: "#33000000"
                        border.width: 1
                        border.color: "#59FFFFFF"

                        Text {
                            id: qualityText
                            anchors.centerIn: parent
                            text: parent.label
                            color: parent.label === "4K" ? Theme.warning : "#FFFFFF"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.letterSpacing: 0.6
                        }
                    }

                    Rectangle {
                        id: infoButton
                        visible: root.hasActiveMedia && root.showControls
                        anchors.right: parent.right
                        anchors.verticalCenter: titleText.verticalCenter
                        anchors.verticalCenterOffset: 4
                        width: 25
                        height: 25
                        radius: 13
                        color: infoMouse.containsMouse ? "#E6FFFFFF" : "#55000000"
                        border.width: 1
                        border.color: "#80FFFFFF"
                        z: 3

                        Text {
                            anchors.centerIn: parent
                            text: "i"
                            color: infoMouse.containsMouse ? "#17181B" : "#FFFFFF"
                            font.pixelSize: 14
                            font.family: "Segoe UI"
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            id: infoMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mediaDetailsPopup.open()
                        }

                        ToolTip.visible: infoMouse.containsMouse
                        ToolTip.text: "Media details"
                        ToolTip.delay: 600
                    }
                }
            }
        }
    }

    Popup {
        id: mediaDetailsPopup
        onOpened: if (root.player) root.player.probeTrackRates()
        x: Math.max(12, root.width - width - 24)
        y: 82
        width: 420
        height: Math.min(detailsColumn.implicitHeight + 36, root.height - 100)
        padding: 18
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle {
            radius: 0
            color: "#F01B1D22"
            border.color: "#66FFFFFF"
            border.width: 1
        }

        contentItem: Flickable {
            clip: true
            contentWidth: detailsColumn.width
            contentHeight: detailsColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: detailsColumn
                width: 384
                spacing: 10

                Text {
                    Layout.fillWidth: true
                    text: "MEDIA DETAILS"
                    color: "#FFFFFF"
                    font.pixelSize: 17
                    font.weight: Font.Bold
                    font.letterSpacing: 0.7
                    elide: Text.ElideRight
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#66FFFFFF" }

                Repeater {
                    model: root.mediaDetailRows

                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            Layout.preferredWidth: 148
                            text: modelData.label
                            color: "#AFFFFFFF"
                            font.pixelSize: 14
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.value
                            color: "#FFFFFF"
                            font.pixelSize: 14
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#66FFFFFF" }

                Text {
                    Layout.fillWidth: true
                    text: "AUDIO"
                    color: "#FFFFFF"
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    font.letterSpacing: 0.5
                }

                Repeater {
                    model: root.audioDetailRows

                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            Layout.preferredWidth: 148
                            text: modelData.label
                            color: "#AFFFFFFF"
                            font.pixelSize: 14
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.value
                            color: "#FFFFFF"
                            font.pixelSize: 14
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Centre overlays
    // =========================================================================

    // Big play button while paused / stopped
    Item {
        id: centerPlay

        anchors.centerIn: parent
        width: 96
        height: 96
        opacity: (root.showCenterPlay && root.showControls) ? 1.0 : 0.0
        visible: opacity > 0.0
        scale: (root.showCenterPlay && root.showControls) ? 1.0 : 0.8

        Behavior on opacity { NumberAnimation { duration: 90 } }
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: centerMouse.containsMouse ? "#66FFFFFF" : "#40FFFFFF"
            border.width: 2
            border.color: "#99FFFFFF"

            Behavior on color { ColorAnimation { duration: 120 } }
        }

        FluxIcon {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 3
            name: "play"
            size: 44
            color: "#FFFFFF"
        }

        MouseArea {
            id: centerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            property bool wasActivationClick: false
            onPressed: {
                var wasActive = (window ? window.active : true)
                var justActivated = (window && (Date.now() - window.lastActivatedAt < 350))
                wasActivationClick = (!wasActive || justActivated)
            }
            onClicked: {
                if (wasActivationClick) return
                if (root.player) root.player.togglePlay()
            }
        }
    }

    // Buffering ring (only for buffers that last longer than a blink)
    ColumnLayout {
        anchors.centerIn: parent
        spacing: 12
        visible: root.showSpinner && root.buffering 
        FluxSpinner {
            size: 64
            thickness: 4
            running: root.showSpinner && root.buffering
            Layout.alignment: Qt.AlignHCenter
        }

        Text {
            readonly property int pct: root.player ? Math.round(root.player.bufferingPercent) : 0

            Layout.alignment: Qt.AlignHCenter
            text: (pct > 0 && pct < 100) ? ("Buffering " + pct + "%") : "Buffering"
            color: "#E6FFFFFF"
            font.pixelSize: 13
            font.weight: Font.Medium
        }
    }

    // On-screen indicator: volume level / seek amount
    Rectangle {
        id: osd

        anchors.horizontalCenter: parent.horizontalCenter
        y: 118
        implicitHeight: 44
        width: osdRow.implicitWidth + 40
        radius: 22
        color: "#E6101015"
        border.width: 1
        border.color: "#26FFFFFF"
        opacity: root.osdVisible ? 1.0 : 0.0
        visible: opacity > 0.0

        Behavior on opacity { NumberAnimation { duration: 150 } }

        RowLayout {
            id: osdRow
            anchors.centerIn: parent
            spacing: 14

            Text {
                text: root.osdText
                color: (root.osdLevel > 100) ? Theme.warning : "#FFFFFF"
                font.pixelSize: 14
                font.weight: Font.Bold
            }

            Rectangle {
                visible: root.osdLevel >= 0
                implicitWidth: 120
                implicitHeight: 4
                radius: 2
                color: "#40FFFFFF"
                Layout.alignment: Qt.AlignVCenter

                Rectangle {
                    width: parent.width * Math.min(1.0, Math.max(0.0, root.osdLevel / 200.0))
                    height: parent.height
                    radius: 2
                    color: (root.osdLevel > 100) ? Theme.warning : "#FFFFFF"
                }

                // 100% marker
                Rectangle {
                    x: parent.width / 2 - 1
                    y: -2
                    width: 2
                    height: parent.height + 4
                    color: "#80FFFFFF"
                }
            }
        }
    }

    // Playback error
    Rectangle {
        anchors.centerIn: parent
        visible: root.hasError
        width: Math.min(root.width - 64, 460)
        implicitHeight: errorColumn.implicitHeight + 56
        height: implicitHeight
        radius: 18
        color: "#F2101015"
        border.width: 1
        border.color: "#33FF5D5D"

        ColumnLayout {
            id: errorColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 28
            anchors.rightMargin: 28
            spacing: 10

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 56
                implicitHeight: 56
                radius: 28
                color: "#26FF5D5D"

                FluxIcon {
                    anchors.centerIn: parent
                    name: "alert"
                    size: 26
                    color: Theme.danger
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                text: "Playback error"
                color: Theme.text
                font.pixelSize: 18
                font.weight: Font.Bold
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: (root.player && root.player.errorMessage.length > 0)
                      ? root.player.errorMessage
                      : "This stream could not be played."
                color: Theme.textDim
                font.pixelSize: 13
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                spacing: 10

                FluxButton {
                    visible: !!(window && window.currentAltUrl && window.currentAltUrl.length > 0)
                    text: "Try Alternative Server"
                    iconName: "play"
                    iconSize: 18

                    onClicked: {
                        var alt = window.currentAltUrl
                        window.currentAltUrl = ""
                        window.playMedia(alt, window.currentPlayingTitle)
                    }
                }

                FluxButton {
                    text: "Try again"
                    iconName: "refresh"
                    iconSize: 18

                    onClicked: {
                        if (root.player) root.player.play()
                    }
                }

                FluxButton {
                    text: "Go back"
                    variant: "secondary"

                    onClicked: root.backRequested()
                }
            }
        }
    }


    // =========================================================================
    // Bottom: gradient + transport controls
    // =========================================================================
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 230
        opacity: root.showControls ? 1.0 : 0.0
        visible: opacity > 0.0

        Behavior on opacity { NumberAnimation { duration: 200 } }

        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00000000" }
            GradientStop { position: 1.0; color: "#E6000000" }
        }
    }

    PlaybackControls {
        id: controlsBar

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 32
        anchors.rightMargin: 32
        anchors.bottomMargin: 18
        player: root.player
        isFullscreen: root.isFullscreen
        hasNext: root.hasNext
        hasEpisodes: (!!fluxBrowser && (fluxBrowser.hasEpisodes || (fluxBrowser.currentEpisodes && fluxBrowser.currentEpisodes.length > 1)))
        episodesOpen: root.episodesPanelOpen
        opacity: root.showControls ? 1.0 : 0.0
        visible: opacity > 0.0

        Behavior on opacity { NumberAnimation { duration: 200 } }

        onToggleFullscreenRequested: root.toggleFullscreenRequested()
        onNextRequested: root.playNext()
        onToggleEpisodesRequested: root.episodesPanelOpen = !root.episodesPanelOpen
    }

    EpisodesPanel {
        id: epPanel
        z: 60
        opened: root.episodesPanelOpen
        onCloseRequested: root.episodesPanelOpen = false
        onEpisodeSelected: function(url, name) {
            root.playNextRequested(url, name)
        }
    }

    // =========================================================================
    // Floating cards: resume toast (left) and "Up next" (right). They glide up and
    // down with the controls bar.
    // =========================================================================
    ResumeToast {
        id: resumeToast

        anchors.left: parent.left
        anchors.leftMargin: 32
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.showControls ? 150 : 40
        text: "Resumed from " + Theme.formatTime(root.resumeMs)
        opacity: root.resumeToastVisible ? 1.0 : 0.0
        visible: opacity > 0.0
        scale: root.resumeToastVisible ? 1.0 : 0.94

        Behavior on anchors.bottomMargin { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

    }

    NextEpisodeCard {
        id: nextCard

        anchors.right: parent.right
        anchors.rightMargin: 32
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.showControls ? 150 : 40
        title: Formatter.display(fluxUser, root.nextName, root.nextUrl, false,
                                 fluxBrowser ? fluxBrowser.currentSeasonName : "")
        subtitle: Formatter.isEpisodeTitle(title) ? "" : root.nextInfo.episode.length > 0 ? root.nextInfo.episode : root.nextInfo.year
        countdownSeconds: root.countdown
        countdownFraction: root.countdown >= 0 ? (root.countdown / root.countdownTotal) : 0
        opacity: root.showNextCard ? 1.0 : 0.0
        visible: opacity > 0.0
        scale: root.showNextCard ? 1.0 : 0.94

        Behavior on anchors.bottomMargin { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }

        onPlayNow: root.playNext()
        onDismissed: root.dismissNext()
    }
}
