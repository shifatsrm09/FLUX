import QtQuick
import QtQuick.Controls
import "Theme.js" as Theme
import "MediaSources.js" as Sources

Column {
    id: section
    required property int columns
    required property real cardWidth
    required property real cardHeight
    signal play(string url, string title, string backup)
    signal download(string url, string title)
    signal navigated(real position)
    property real scrollPosition: 0
    spacing: 14

    property var stack: []
    property var queue: []
    readonly property var covers: [
        { title: "MCU", catalog: "mcu", poster: "qrc:/packages/marvel_vertical.jpg" },
        { title: "DCU", catalog: "dcu", poster: "qrc:/packages/DCEU_vertical.jpg" }
    ]
    readonly property var cards: stack.length ? stack[stack.length - 1].cards : []

    function openGroup(title, children) {
        stack = stack.concat([{ title: title, cards: children, previousY: scrollPosition }])
        navigated(0)
    }
    function back() {
        if (!stack.length) return
        var previousY = stack[stack.length - 1].previousY
        stack = stack.slice(0, -1)
        navigated(previousY)
    }
    function videos(entry) {
        if (entry.comingSoon || !entry.dhkFiles) return []
        var files = [entry.dhkFiles, entry.iccFiles, entry.circleFiles]
        var count = entry.episodes ? entry.episodes.length :
                    Math.max(files[0].length, files[1].length, files[2].length)
        var result = []
        for (var i = 0; i < count; ++i) {
            var ep = entry.episodes ? entry.episodes[i] : null
            var season = ep ? ep.season : (entry.season || 1)
            var number = ep ? ep.number : i + 1
            var title = entry.title
            if (entry.series || count > 1)
                title += " S" + String(season).padStart(2, "0") + "E" + String(number).padStart(2, "0")
            // A shorter file list may be a compilation or an incomplete season.
            result.push({
                title: title, poster: entry.poster, episode: true, season: season,
                url: ep ? ep.dhk || "" : (files[0].length === count ? files[0][i] : ""),
                altUrl: ep ? ep.icc || "" : (files[1].length === count ? files[1][i] : ""),
                circleUrl: ep ? ep.circle || "" : (files[2].length === count ? files[2][i] : "")
            })
        }
        return result
    }
    function browse(item, list) {
        if (item.catalog) {
            var data = fluxSearch.packageCatalog(item.catalog)
            if (!data.phases) return
            if (item.catalog === "mcu") openGroup(item.title, data.phases)
            else openGroup(item.title, [
                {title: "Animation", poster: data.poster, sections: data.phases},
                fluxSearch.packageCatalog("dcu-live")
            ])
        } else if (item.sections || item.entries) {
            openGroup(item.title, item.sections || item.entries)
        } else {
            var numbers = []
            for (var i = 0; i < list.length; ++i)
                if (numbers.indexOf(list[i].season) < 0) numbers.push(list[i].season)
            numbers.sort(function(a,b) { return a-b })
            openGroup(item.title, numbers.length <= 1 ? list : numbers.map(function(n) {
                return {title: "Season " + n, poster: item.poster,
                        entries: list.filter(function(v) { return v.season === n })}
            }))
        }
    }
    function sourceFor(url) {
        if (!url) return null
        for (var i = 0; i < queue.length; ++i) {
            var v = queue[i]
            if (url === v.url || url === v.altUrl || url === v.circleUrl) return v
        }
        return null
    }
    function setEpisodes(url) {
        var current = sourceFor(url)
        if (!current || queue.length < 2) return false
        var rows = []
        for (var i = 0; i < queue.length; ++i) {
            var v = queue[i]
            var link = v === current ? url : Sources.choose(v, fluxUser).url
            if (link) rows.push({name: v.title, url: link, season: "Season " + v.season})
        }
        fluxBrowser.setPackageEpisodes(rows, url, "Season " + current.season)
        return true
    }

    Grid {
        columns: section.columns
        spacing: 0
        Repeater {
            model: section.cards
            delegate: SearchResultCard {
                required property var modelData
                required property int index
                readonly property var list: modelData.episode ? [modelData] : section.videos(modelData)
                readonly property var choice: Sources.choose(list.length === 1 ? list[0] : null, fluxUser)
                readonly property string detail: [modelData.season && !modelData.episode ? "Season " + modelData.season :
                    (modelData.short ? "One-shot" : ""), modelData.date || ""].filter(Boolean).join(" · ")
                width: section.cardWidth
                height: section.cardHeight
                title: modelData.title
                posterUrl: modelData.poster || ""
                virtualFolder: !!(modelData.catalog || modelData.sections || modelData.entries || list.length > 1)
                isFolder: virtualFolder
                formattedSize: virtualFolder ? (detail || "Collection") : ""
                extraInfo: detail
                playUrl: choice.url
                libraryName: virtualFolder ? "" : modelData.comingSoon ? "Coming Soon" :
                             ["Unavailable", "Dhaka Flix", "ICC FTP", "Circle FTP"][choice.id]
                introDelay: Math.min(index, 12) * 30
                onVirtualFolderRequested: section.browse(modelData, list)
                onPlayRequested: function(url, name) {
                    var queue = modelData.episode ? section.cards : list
                    if (modelData.episode && section.stack.length >= 2) {
                        var siblings = section.stack[section.stack.length - 2].cards
                        if (siblings.every(function(card) { return card.entries && card.entries.length && card.entries[0].episode })) {
                            queue = []
                            for (var i = 0; i < siblings.length; ++i)
                                queue = queue.concat(siblings[i].entries)
                        }
                    }
                    section.queue = queue
                    section.play(url, list[0].title, choice.backup)
                }
                onDownloadRequested: function(url, name, pack) { section.download(url, list[0].title) }
                Rectangle {
                    visible: modelData.id !== undefined
                    x: 10; y: 10
                    width: badge.implicitWidth + 14
                    height: 24
                    color: Theme.overlay
                    Text {
                        id: badge
                        anchors.centerIn: parent
                        text: String(modelData.id || "")
                        color: "white"
                        font.bold: true
                    }
                }
            }
        }
    }
}
