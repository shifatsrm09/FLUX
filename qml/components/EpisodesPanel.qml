import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Theme.js" as Theme
import "MediaFormatter.js" as Formatter

Item {
    id: root

    property bool opened: false
    property var seasons: []
    property int selectedSeason: -1
    property bool choosing: false
    property string seriesFolder: ""
    property string folderPrefix: ""
    property string pendingFolder: ""
    property bool failed: false
    readonly property var selection: seasons[selectedSeason] || null
    readonly property var episodes: selection ? selection.rows || [] : []
    readonly property string seasonName: selection ? selection.name : ""
    readonly property int currentIndex: episodes.findIndex(function(row) { return row.isCurrent === true })

    function seasonInfo(name) {
        var match = /(?:^|[^a-z0-9])(?:season|s)[ ._-]*(\d{1,3})(?=$|[^a-z0-9]|e\d)/i.exec(name || "")
        if (!match) return null
        return { number: Number(match[1]), prefix: name.slice(0, match.index).toLowerCase().replace(/[ ._-]+/g, "") }
    }

    function refresh() {
        choosing = false
        failed = false
        seriesFolder = ""
        pendingFolder = ""
        seasons = []
        selectedSeason = -1
        if (!opened || !fluxBrowser) return
        var rows = fluxBrowser.currentEpisodes
        if (!rows.length) return
        var current = rows[fluxBrowser.currentEpisodeIndex] || rows[0]
        var path = current.url.split(/[?#]/)[0]
        var folder = path.slice(0, path.lastIndexOf("/"))
        var folderName = folder.slice(folder.lastIndexOf("/") + 1)
        try { folderName = decodeURIComponent(folderName) } catch (e) {}
        var info = seasonInfo(folderName)
        var groups = []
        var active = -1
        for (var i = 0; i < rows.length; ++i) {
            var row = rows[i]
            var tag = seasonInfo(row.season) || seasonInfo(row.name) || info
            var n = tag ? tag.number : -1
            var group = groups.find(function(g) { return g.number === n })
            if (!group) {
                group = {number: n, name: n >= 0 ? "Season " + n : fluxBrowser.currentSeasonName, rows: []}
                groups.push(group)
            }
            group.rows.push(row)
            if (row.isCurrent) active = n
        }
        groups.sort(function(a,b) { return a.number - b.number })
        seasons = groups
        selectedSeason = Math.max(0, groups.findIndex(function(g) { return g.number === active }))
        if (info && groups.length === 1 && info.number === groups[0].number) {
            folderPrefix = info.prefix
            seriesFolder = folder.slice(0, folder.lastIndexOf("/") + 1)
            fluxBrowser.listEpisodeFolder(seriesFolder, true)
        }
    }

    function selectSeason(index) {
        choosing = false
        failed = false
        selectedSeason = index
        var entry = seasons[index]
        pendingFolder = entry.rows ? "" : entry.url
        if (pendingFolder) fluxBrowser.listEpisodeFolder(pendingFolder, false)
    }

    onOpenedChanged: if (opened) refresh()
    Connections {
        target: fluxBrowser
        function onCurrentEpisodesChanged() { if (root.opened) root.refresh() }
        function onEpisodeFolderListed(url, foldersOnly, ok, rows) {
            if (!root.opened) return
            var list = root.seasons.slice()
            if (foldersOnly) {
                if (!ok || url !== root.seriesFolder || !root.selection) return
                var active = root.selection.number
                for (var i = 0; i < rows.length; ++i) {
                    var info = root.seasonInfo(rows[i].name)
                    if (!info || info.prefix !== root.folderPrefix) continue
                    if (list.some(function(g) { return g.number === info.number })) continue
                    list.push({number: info.number, name: "Season " + info.number, url: rows[i].url})
                }
                list.sort(function(a,b) { return a.number - b.number })
                root.seasons = list
                root.selectedSeason = list.findIndex(function(g) { return g.number === active })
            } else if (url === root.pendingFolder) {
                root.pendingFolder = ""
                root.failed = !ok
                if (!ok) return
                var entry = list[root.selectedSeason]
                list[root.selectedSeason] = {number: entry.number, name: entry.name, url: url,
                                             rows: Array.from(rows)}
                root.seasons = list
            }
        }
    }

    signal episodeSelected(string url, string name)
    signal closeRequested()

    anchors.fill: parent
    visible: opacity > 0.0
    opacity: root.opened ? 1.0 : 0.0

    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    // Click outside drawer to close
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onClicked: root.closeRequested()
        onWheel: function(wheel) { wheel.accepted = true }
    }

    // Semi-transparent backdrop scrim on the left
    Rectangle {
        anchors.fill: parent
        color: "#66000000"
        opacity: root.opened ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 220 } }
    }

    // Sliding Drawer
    Rectangle {
        id: drawer

        width: Math.min(420, Math.max(320, root.width * 0.38))
        height: root.height
        y: 0
        x: root.opened ? (root.width - width) : root.width

        Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        color: "#F5121212"

        // Prevent clicks and wheel scrolls in the drawer from bubbling to the player underneath
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onWheel: function(wheel) { wheel.accepted = true }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.bottomMargin: 20
            anchors.topMargin: (window && !window.isFullscreen) ? 50 : 20
            spacing: 16

            // Header Row: close button on the left to avoid colliding with window titlebar controls
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                IconButton {
                    iconName: "close"
                    iconSize: 20
                    tip: "Close (Esc)"
                    hoverColor: "#33FFFFFF"
                    onClicked: root.closeRequested()
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 28

                        Text {
                            anchors.left: parent.left
                            id: seasonLabel
                            width: Math.min(implicitWidth, parent.width - 26)
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.seasonName ? (root.selection.number >= 0 ? root.seasonName :
                                  Formatter.display(fluxUser, root.seasonName, "", true)) : "Episodes"
                            color: picker.containsMouse || root.choosing ? "#FFFFFF" : Theme.text
                            font.pixelSize: 17
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }
                        FluxIcon {
                            id: arrow
                            anchors.left: seasonLabel.right
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            visible: picker.enabled
                            name: root.choosing ? "chevronUp" : "chevronDown"
                            size: 18
                            color: Theme.textDim
                        }
                        MouseArea {
                            id: picker
                            anchors.fill: parent
                            enabled: root.seasons.length > 1
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.choosing = !root.choosing
                        }
                    }

                    Text {
                        text: root.choosing ? root.seasons.length + " seasons"
                              : root.pendingFolder ? "Loading episodes…"
                              : root.failed ? "Unable to load episodes"
                              : root.episodes.length + (root.episodes.length === 1 ? " episode" : " episodes")
                        color: Theme.textDim
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.choosing
                clip: true
                Layout.leftMargin: -20
                Layout.rightMargin: -20
                spacing: 0
                model: root.seasons
                ScrollBar.vertical: FluxScrollBar {}
                delegate: Rectangle {
                    id: seasonRow
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === root.selectedSeason
                    width: ListView.view.width
                    height: 56
                    color: selected ? "#252525" : (seasonMouse.containsMouse ? "#1D1D1D" : "transparent")
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.fill: parent
                        leftPadding: 14
                        rightPadding: 16
                        verticalAlignment: Text.AlignVCenter
                        text: seasonRow.modelData.name
                        font.pixelSize: 16
                        font.weight: seasonRow.selected ? Font.DemiBold : Font.Normal
                        color: seasonRow.selected || seasonMouse.containsMouse ? "#FFFFFF" : "#CCCCCC"
                        elide: Text.ElideMiddle
                    }

                    MouseArea {
                        id: seasonMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectSeason(seasonRow.index)
                    }
                }
            }

            // Episode List
            ListView {
                id: epList
                visible: !root.choosing && root.episodes.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                Layout.leftMargin: -20
                Layout.rightMargin: -20
                spacing: 0
                model: root.episodes
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: FluxScrollBar { }

                onModelChanged: {
                    epList.positionViewAtBeginning()
                    if (root.opened && root.currentIndex >= 0) {
                        epList.positionViewAtIndex(root.currentIndex, ListView.Center)
                    }
                }

                Connections {
                    target: root
                    function onOpenedChanged() {
                        if (root.opened && root.currentIndex >= 0) {
                            epList.positionViewAtIndex(root.currentIndex, ListView.Center)
                        }
                    }
                    function onCurrentIndexChanged() {
                        if (root.opened && root.currentIndex >= 0) {
                            epList.positionViewAtIndex(root.currentIndex, ListView.Center)
                        }
                    }
                }

                delegate: Rectangle {
                    id: epItem

                    required property var modelData

                    readonly property bool isCurrent: modelData.isCurrent === true
                    readonly property string displayTitle: Formatter.display(fluxUser, modelData.name, modelData.url, false, root.seasonName)
                    readonly property var prog: (fluxUser && modelData.url) ? fluxUser.progressFor(modelData.url) : ({})

                    width: epList.width
                    height: 56
                    color: isCurrent ? "#252525" : (epMouse.containsMouse ? "#1D1D1D" : "transparent")
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.fill: parent
                        leftPadding: 14
                        rightPadding: epItem.isCurrent ? 48 : 16
                        verticalAlignment: Text.AlignVCenter
                        text: epItem.displayTitle
                        font.pixelSize: 16
                        font.weight: epItem.isCurrent ? Font.DemiBold : Font.Normal
                        color: epItem.isCurrent || epMouse.containsMouse ? "#FFFFFF"
                               : (epItem.prog.watched ? "#909090" : "#CCCCCC")
                        elide: Text.ElideMiddle
                    }

                    FluxIcon {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        visible: epItem.isCurrent
                        name: "volume"
                        size: 18
                        color: "#CCCCCC"
                    }

                    MouseArea {
                        id: epMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.episodeSelected(epItem.modelData.url, epItem.modelData.name)
                        }
                    }
                }
            }

            // Empty state if no episodes found
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.choosing && !root.episodes.length

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10

                    FluxIcon {
                        Layout.alignment: Qt.AlignHCenter
                        name: "folder"
                        size: 40
                        color: "#40FFFFFF"
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        MouseArea { anchors.fill: parent; enabled: root.failed; onClicked: root.selectSeason(root.selectedSeason) }
                        text: root.pendingFolder ? "Loading…" : root.failed ? "Try again" : "No episodes found"
                        color: Theme.textDim
                        font.pixelSize: 13
                    }
                }
            }
        }
    }
}
