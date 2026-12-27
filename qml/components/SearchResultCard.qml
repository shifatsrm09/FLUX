import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "MediaFormatter.js" as Formatter
import "Theme.js" as Theme

// Streaming-service style tile for one file or folder.
// Sized by its parent (GridView / ListView cell); the visible card is inset by 7px so the
// hover-zoom has room to breathe.
Item {
    id: root

    property string title: ""
    property bool titleOnly: false
    property string parentPath: ""
    property bool isFolder: false
    property bool virtualFolder: false
    signal virtualFolderRequested()
    property string formattedSize: ""
    property string extension: ""
    property string playUrl: ""
    property string localPath: ""
    property string libraryName: ""
    property string posterUrl: ""
    property bool isPlaying: false

    // Watch state
    property real progress: 0          // 0..1, shows a progress bar when > 0
    property bool showRemove: false    // Continue Watching menu action
    property string extraInfo: ""      // e.g. "23 min left"

    // Entrance animation stagger (ms)
    property int introDelay: 0

    signal playRequested(string url, string title)
    signal folderRequested(string url, string libraryName)
    signal removeRequested(string url)
    signal downloadRequested(string url, string title, bool isPack)
    property bool isLibraryItem: false

    signal copyRequested(string path)
    signal pasteRequested(string path)
    signal renameRequested(string path, string currentName, bool isFolder)
    signal deleteRequested(string path, string name, bool isFolder)

    // Bookmark state (reading `revision` makes this re-evaluate whenever bookmarks change)
    readonly property bool bookmarked: {
        var rev = fluxBookmarks ? fluxBookmarks.revision : 0
        return fluxBookmarks ? fluxBookmarks.isBookmarked(root.playUrl) : false
    }

    // Local media state (disk videos should never show download actions)
    readonly property bool isLocal: {
        if (root.localPath.length > 0) return true
        if (!root.playUrl || root.playUrl.length === 0) return false
        var u = root.playUrl.toLowerCase()
        if (u.indexOf("file:") === 0) return true
        if (u.indexOf("http://") === 0 || u.indexOf("https://") === 0) return false
        if (root.parentPath.length > 0 && (root.parentPath.indexOf(":\\") >= 0 || root.parentPath.indexOf(":/") >= 0)) return true
        return false
    }

    readonly property string effectiveLocalPath: {
        if (root.localPath.length > 0) return root.localPath
        if (root.playUrl.length > 0 && root.playUrl.toLowerCase().indexOf("file:") === 0) {
            var s = root.playUrl.replace(/^file:\/\/\/?/i, "")
            return decodeURIComponent(s)
        }
        if (root.parentPath.length > 0 && (root.parentPath.indexOf(":\\") >= 0 || root.parentPath.indexOf(":/") >= 0)) {
            return root.parentPath
        }
        return ""
    }

    // Parsed presentation values
    readonly property string displayTitle: Formatter.display(fluxUser, root.title, root.playUrl || root.localPath,
                                                            root.isFolder, root.parentPath.split(/[\\/]/).pop())
    readonly property var meta: Formatter.describe(root.title, root.isFolder, root.formattedSize)
    readonly property bool hovered: rowMouse.containsMouse
    readonly property string posterTop: Theme.posterTop(root.title)
    readonly property string posterBottom: Theme.posterBottom(root.title)

    readonly property string artworkUrl: isLibraryItem && isFolder && localPath ? localPath : playUrl
    readonly property string coverPath: isLibraryItem && localPath ? localPath :
                                        (playUrl.indexOf("file:///") === 0 ? effectiveLocalPath : "")
    property string scannedPath: ""
    property string localCover: ""
    property bool scanningCover: false
    readonly property string artworkSource: coverPath && scannedPath === coverPath && localCover ? localCover : posterUrl
    onCoverPathChanged: {
        scannedPath = ""
        scanningCover = false
        Qt.callLater(root.checkFetchPoster)
    }

    // Let the store skip failed provider images and share one lookup per work.
    readonly property string effectivePosterUrl: {
        var rev = fluxUser ? fluxUser.posterRevision : 0
        var enabled = fluxUser && fluxUser.autoFetchPosters
        return fluxUser ? fluxUser.posterFor(artworkUrl, title, isFolder, artworkSource) : artworkSource
    }

    onPlayUrlChanged: Qt.callLater(root.checkFetchPoster)
    onTitleChanged: Qt.callLater(root.checkFetchPoster)
    onIsFolderChanged: Qt.callLater(root.checkFetchPoster)
    onPosterUrlChanged: Qt.callLater(root.checkFetchPoster)
    onEffectivePosterUrlChanged: if (!effectivePosterUrl) Qt.callLater(root.checkFetchPoster)
    Connections {
        target: fluxUser
        function onAutoFetchPostersChanged() { Qt.callLater(root.checkFetchPoster) }
    }

    function checkFetchPoster() {
        if (!fluxUser || (!playUrl && !title)) return
        const path = coverPath
        if (path && scannedPath !== path) {
            scanningCover = true
            localCover = ""
            scannedPath = path
            fluxUser.findLocalCover(path, isFolder, function(image) {
                if (root && root.coverPath === path) {
                    root.localCover = image
                    root.scanningCover = false
                    root.checkFetchPoster()
                }
            })
            return
        }
        if (!(path && scanningCover) && !effectivePosterUrl) fluxUser.fetchPoster(artworkUrl, title, isFolder, artworkSource)
    }

    // Big outlined mark on the poster: episode number > year > first letter
    readonly property string bigText: {
        if (root.isFolder) return ""
        if (root.meta.episode.length > 0) {
            var m = root.meta.episode.match(/E(\d+)/)
            return m ? ("E" + m[1]) : root.meta.episode
        }
        if (root.meta.year.length > 0) return root.meta.year
        return root.displayTitle.length > 0 ? root.displayTitle.charAt(0).toUpperCase() : ""
    }

    readonly property string infoLine: {
        if (root.isFolder) return (root.formattedSize.length > 0 && root.formattedSize !== "Folder") ? root.formattedSize : "Folder"
        var parts = []
        if (root.extraInfo.length > 0) parts.push(root.extraInfo)
        if (!Formatter.isEpisodeTitle(root.displayTitle)) {
            if (root.meta.episode.length > 0) parts.push(root.meta.episode)
            else if (root.meta.year.length > 0 && !root.displayTitle.includes(root.meta.year)) parts.push(root.meta.year)
        }
        if (root.meta.source.length > 0) parts.push(root.meta.source)
        if (root.meta.codec.length > 0) parts.push(root.meta.codec)
        if (root.formattedSize.length > 0 && root.formattedSize !== "Folder") parts.push(root.formattedSize)
        return parts.join("  \u00B7  ")
    }

    // Raise the hovered tile above its neighbours while it is scaled up
    z: root.hovered ? 20 : 0

    // ---- Entrance animation: fade + rise, staggered per card --------------------------
    property bool shown: root.introDelay < 0

    opacity: root.shown ? 1.0 : 0.0
    transform: Translate {
        y: root.shown ? 0 : 18

        Behavior on y { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }
    }

    Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

    Component.onCompleted: {
        if (root.introDelay >= 0) {
            introTimer.start()
        }
        root.checkFetchPoster()
    }

    Timer {
        id: introTimer
        interval: Math.max(0, root.introDelay)
        repeat: false
        onTriggered: root.shown = true
    }

    // Small label chip
    component Badge: Rectangle {
        property string label: ""
        property color labelColor: "#FFFFFF"

        implicitHeight: 20
        implicitWidth: badgeText.implicitWidth + 14
        color: "#99000000"
        border.width: 1
        border.color: "#2EFFFFFF"

        Text {
            id: badgeText
            anchors.centerIn: parent
            text: parent.label
            color: parent.labelColor
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 0.6
        }
    }

    Rectangle {
        id: card

        anchors.fill: parent
        anchors.margins: 7
        clip: true
        scale: root.hovered ? 1.045 : 1.0

        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

        gradient: Gradient {
            GradientStop { position: 0.0; color: root.isFolder ? Theme.surfaceHi : root.posterTop }
            GradientStop { position: 1.0; color: root.isFolder ? Theme.surface : root.posterBottom }
        }

        // Typographic poster artwork
        PosterArt {
            anchors.fill: parent
            seed: root.title
            bigText: root.bigText
            isFolder: root.isFolder
            isEpisode: episodeText.length > 0
            episodeText: {
                if (root.meta.episode) return root.meta.episode
                const match = root.displayTitle.match(/S(\d{2})E(\d{2,3})$/i)
                return match ? "S" + Number(match[1]) + " · E" + Number(match[2]) : ""
            }
            yearText: root.meta.year
            mediaTitle: root.displayTitle
            visible: posterImage.opacity < 1.0
        }

        // Real image poster (for ICC FTP or any source providing posterUrl, or auto-fetched)
        Image {
            id: posterImage
            anchors.fill: parent
            visible: opacity > 0
            opacity: (root.effectivePosterUrl.length > 0 && status === Image.Ready) ? 1.0 : 0.0
            source: root.effectivePosterUrl
            onStatusChanged: {
                if (status === Image.Ready && fluxUser) {
                    const loaded = root.effectivePosterUrl
                    Qt.callLater(function() {
                        if (fluxUser && loaded === root.effectivePosterUrl && posterImage.status === Image.Ready)
                            fluxUser.shareSeriesPoster(root.artworkUrl, root.title, root.isFolder, loaded)
                    })
                    return
                }
                if (status !== Image.Error || !fluxUser) return
                const failed = root.effectivePosterUrl
                Qt.callLater(function() {
                    if (fluxUser && failed === root.effectivePosterUrl && posterImage.status === Image.Error) {
                        fluxUser.posterFailed(failed)
                        root.checkFetchPoster()
                    }
                })
            }
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        }

        // Soft top gloss
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: parent.height * 0.5
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#16FFFFFF" }
                GradientStop { position: 1.0; color: "#00FFFFFF" }
            }
        }

        // Bottom scrim for legibility
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: parent.height * 0.8
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#00000000" }
                GradientStop { position: 0.55; color: "#99000000" }
                GradientStop { position: 1.0; color: "#EB000000" }
            }
        }

        // Card footer
        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 12
            spacing: 3

            Text {
                Layout.fillWidth: true
                visible: !root.titleOnly && root.libraryName.length > 0
                text: root.libraryName.toUpperCase()
                color: root.isPlaying ? Theme.accentHover : "#B3FFFFFF"
                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 1.1
                elide: Text.ElideRight
            }

            Item {
                id: caption
                Layout.fillWidth: true
                implicitHeight: nameLabel.implicitHeight
                readonly property var episode: root.isFolder ? null :
                    root.displayTitle.match(/(?:^|[\s·._-]+)(?:S(?:eason)?\s*0*(\d{1,2})[\s._-]*E(?:pisode)?\s*0*(\d{1,3})|(\d{1,2})x(\d{1,3}))(?!\d)/i)
                readonly property string episodeTag: {
                    const m = caption.episode
                    if (!m) return ""
                    return "S" + (m[1] || m[3]).padStart(2, "0")
                         + "E" + (m[2] || m[4]).padStart(2, "0")
                }

                FontMetrics {
                    id: captionFm
                    font: nameLabel.font
                }

                function formatTwoLineWithEpisode(showName, epTag, maxW) {
                    if (!epTag || maxW <= 0) return showName
                    if (!showName) return epTag
                    const full = showName + " " + epTag
                    const words = full.split(/\s+/)
                    let line1 = ""
                    let idx = 0
                    while (idx < words.length) {
                        const cand = line1.length > 0 ? (line1 + " " + words[idx]) : words[idx]
                        if (captionFm.advanceWidth(cand) <= maxW || line1.length === 0) {
                            line1 = cand
                            idx++
                        } else {
                            break
                        }
                    }
                    if (idx >= words.length) return full

                    let line2 = ""
                    let j = idx
                    while (j < words.length) {
                        const cand = line2.length > 0 ? (line2 + " " + words[j]) : words[j]
                        if (captionFm.advanceWidth(cand) <= maxW) {
                            line2 = cand
                            j++
                        } else {
                            break
                        }
                    }
                    if (j >= words.length) return full

                    // Exceeds 2 lines: elide the remaining show name on line 2 before " " + epTag
                    const showWords = showName.split(/\s+/)
                    const restShow = showWords.slice(idx).join(" ")
                    const epSuffix = " " + epTag
                    const remW = Math.max(0, maxW - captionFm.advanceWidth(epSuffix))
                    const elidedLine2 = captionFm.elidedText(restShow, Qt.ElideRight, remW)
                    return line1 + "\n" + (elidedLine2.length > 0 ? (elidedLine2 + epSuffix) : epTag)
                }

                Text {
                    id: nameLabel
                    width: caption.width
                    text: caption.episode
                        ? caption.formatTwoLineWithEpisode(
                              root.displayTitle.slice(0, caption.episode.index).trim(),
                              caption.episodeTag,
                              caption.width)
                        : root.displayTitle
                    color: "#FFFFFF"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            Text {
                Layout.fillWidth: true
                visible: !root.titleOnly && root.infoLine.length > 0
                text: root.infoLine
                color: "#B8FFFFFF"
                font.pixelSize: 11
                elide: Text.ElideRight
            }

            Rectangle {
                visible: root.progress > 0
                Layout.fillWidth: true
                Layout.preferredHeight: 4
                Layout.topMargin: 5
                color: "#4DFFFFFF"

                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, root.progress))
                    height: parent.height
                    color: Theme.primary
                }
            }
        }

        // Bookmarked marker (top-left)
        Rectangle {
            visible: !root.titleOnly && root.bookmarked
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 10
            width: 22
            height: 22
            color: Theme.primary

            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                text: "\u2605"
                color: "#FFFFFF"
                font.pixelSize: 12
            }
        }

        // Quality badges (top-left, shifted right of the bookmark marker)
        RowLayout {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 10
            anchors.leftMargin: root.bookmarked ? 38 : 10
            spacing: 6
            visible: !root.titleOnly && !root.isFolder

            Badge {
                visible: root.meta.resolution.length > 0
                label: root.meta.resolution
                labelColor: root.meta.resolution === "4K" ? Theme.warning : "#FFFFFF"
            }

            Badge {
                visible: root.meta.hdr.length > 0
                label: root.meta.hdr
                labelColor: Theme.warning
            }

        }

        // Extension (top-right) / folder tag / live "playing" chip
        Badge {
            visible: !root.titleOnly && !root.isPlaying && !root.isFolder && !root.showRemove && root.extension.length > 0
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            label: root.extension.toUpperCase()
            labelColor: "#CCFFFFFF"
        }

        Badge {
            visible: !root.titleOnly && root.isFolder
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            label: "FOLDER"
            labelColor: "#CCFFFFFF"
        }

        Rectangle {
            visible: !root.titleOnly && root.isPlaying
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            implicitHeight: 22
            implicitWidth: playingRow.implicitWidth + 16
            color: Theme.primary

            RowLayout {
                id: playingRow
                anchors.centerIn: parent
                spacing: 6

                Equalizer {
                    color: "#FFFFFF"
                    running: root.isPlaying
                    Layout.alignment: Qt.AlignVCenter
                }

                Text {
                    text: "PLAYING"
                    color: "#FFFFFF"
                    font.pixelSize: 9
                    font.weight: Font.Bold
                    font.letterSpacing: 0.8
                }
            }
        }

        // Now-playing accent
        Rectangle {
            visible: root.isPlaying && root.progress <= 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 3
            color: Theme.primary
        }

        // Frame
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: root.isPlaying ? 2 : 1
            border.color: root.isPlaying ? Theme.accent : "#1FFFFFFF"
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        anchors.margins: 7
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) {
                root.openContextMenu(mouse.x, mouse.y)
            } else {
                root.activate()
            }
        }
    }

    // ---- Actions shared by a left click and the right-click menu -------------------------
    // Remember this item's banner so Bookmarks / Continue Watching can show it later
    function rememberPoster() {
        var poster = root.effectivePosterUrl.length > 0 ? root.effectivePosterUrl : root.posterUrl
        if (fluxUser && poster.length > 0 && root.playUrl.length > 0) {
            fluxUser.rememberPoster(root.playUrl, poster, root.title)
        }
    }

    function activate() {
        if (virtualFolder) {
            virtualFolderRequested()
            return
        }
        rememberPoster()
        if (root.isFolder) {
            if (root.playUrl.length > 0) root.folderRequested(root.playUrl, root.libraryName)
        } else if (root.playUrl.length > 0) {
            root.playRequested(root.playUrl, root.title)
        }
    }

    function toggleBookmark() {
        if (!fluxBookmarks || root.playUrl.length === 0) return
        rememberPoster()
        var poster = root.effectivePosterUrl.length > 0 ? root.effectivePosterUrl : root.posterUrl
        fluxBookmarks.toggle(root.playUrl, root.title, root.isFolder, root.formattedSize,
                             root.extension, root.libraryName, root.parentPath, poster)
    }

    function requestDownload() {
        if (root.isLocal || root.playUrl.length === 0) return
        root.downloadRequested(root.playUrl, root.title, root.isFolder)
    }

    function openContextMenu(x, y) {
        if (root.playUrl.length === 0 && root.localPath.length === 0 && root.parentPath.length === 0) return
        ctxLoader.active = true
        if (ctxLoader.item) {
            ctxLoader.item.popup(rowMouse, x, y)
        } else {
            Qt.callLater(function() {
                if (ctxLoader.item) ctxLoader.item.popup(rowMouse, x, y)
            })
        }
    }

    // Created on first right-click, so cards that are never right-clicked carry no extra cost
    Loader {
        id: ctxLoader
        active: false

        sourceComponent: CardMenu {
            isFolder: root.isFolder
            bookmarked: root.bookmarked
            canBookmark: true
            canRemoveFromHistory: root.showRemove
            canDownload: !root.isLocal && root.playUrl.length > 0
            canShowInFolder: root.effectiveLocalPath.length > 0
            isLibraryItem: root.isLibraryItem
            itemPath: root.effectiveLocalPath
            fileSize: root.isFolder ? "" : root.formattedSize
            canPaste: fluxDownloads ? fluxDownloads.hasClipboardPath : false

            onOpenRequested: root.activate()
            onRemoveFromHistoryRequested: root.removeRequested(root.playUrl)
            onBookmarkToggled: root.toggleBookmark()
            onDownloadRequested: root.requestDownload()
            onShowInFolderRequested: {
                if (fluxDownloads && root.effectiveLocalPath.length > 0) {
                    fluxDownloads.openPath(root.effectiveLocalPath)
                }
            }
            onCopyRequested: {
                var p = root.effectiveLocalPath.length > 0 ? root.effectiveLocalPath : root.parentPath
                root.copyRequested(p)
            }
            onPasteRequested: {
                var p = root.effectiveLocalPath.length > 0 ? root.effectiveLocalPath : root.parentPath
                root.pasteRequested(p)
            }
            onRenameRequested: {
                var p = root.effectiveLocalPath.length > 0 ? root.effectiveLocalPath : root.parentPath
                root.renameRequested(p, root.title, root.isFolder)
            }
            onDeleteRequested: {
                var p = root.effectiveLocalPath.length > 0 ? root.effectiveLocalPath : root.parentPath
                root.deleteRequested(p, root.title, root.isFolder)
            }
        }
    }

    FluxToolTip {
        visible: !root.titleOnly && rowMouse.containsMouse && root.title.length > 30
        delay: 700
        text: root.title + (root.parentPath.length > 0 ? ("\n" + root.parentPath) : "")
    }
}
