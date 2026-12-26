import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "components"
import "components/Theme.js" as Theme
import "components/MediaFormatter.js" as Formatter
import "components/TopPicksData.js" as TopPicksData

ApplicationWindow {
    id: window

    visible: false
    // Restore the last window size (clamped to the minimum); position is left to the OS
    width: fluxUser ? Math.max(960, fluxUser.intValue("window/width", 1280)) : 1280
    height: fluxUser ? Math.max(600, fluxUser.intValue("window/height", 800)) : 800
    minimumWidth: 960
    minimumHeight: 600
    title: "FLUX"
    color: Theme.bg
    palette.window: Theme.bg
    palette.windowText: Theme.text
    palette.base: Theme.surface
    palette.alternateBase: Theme.surfaceHi
    palette.text: Theme.text
    palette.placeholderText: Theme.textMute
    palette.button: Theme.secondary
    palette.buttonText: Theme.text
    palette.highlight: Theme.primary
    palette.highlightedText: "#FFFFFF"
    palette.link: Theme.accent
    palette.toolTipBase: Theme.bgRaised
    palette.toolTipText: Theme.text
    font.family: Theme.fontFamily
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowMinMaxButtonsHint

    property bool startupComplete: false
    property bool isFullscreen: false
    property bool wasMaximizedBeforeFullscreen: false

    property string currentPage: "search" // "search" | "library" | "settings" | "player"
    property string pageBeforeSettings: "search"
    property string pageBeforePlayer: "search" // where Back from the player returns to
    property string currentPlayingTitle: ""
    property string currentSourceUrl: ""
    property string cacheSourceUrl: ""
    property string cacheSourceTitle: ""
    property var localMatchCandidates: []
    property int localMatchCandidateIndex: 0
    property int localMatchDurationMs: 0
    property string localMatchTitle: ""
    property bool localAutoMatchActive: false
    readonly property bool inTeleparty: !!fluxTeleparty && fluxTeleparty.active
    property bool partyServerMismatch: false
    property string partyMismatchServerName: ""
    property string partyMismatchTitle: ""
    property string partyMismatchUrl: ""



    function toggleMaximize() {
        if (window.visibility === Window.Maximized) {
            window.showNormal()
        } else {
            window.showMaximized()
        }
    }

    function toggleFullscreen() {
        if (!isFullscreen) {
            wasMaximizedBeforeFullscreen = (window.visibility === Window.Maximized)
            isFullscreen = true
            window.showFullScreen()
        } else {
            isFullscreen = false
            if (wasMaximizedBeforeFullscreen) {
                window.showMaximized()
            } else {
                window.showNormal()
            }
        }
    }

    readonly property bool syncForeground: visible && visibility !== Window.Minimized
    onSyncForegroundChanged: if (fluxDevices) fluxDevices.setForeground(syncForeground)
    property bool closedToTray: false
    onVisibilityChanged: {
        if (window.visibility !== Window.Hidden) window.closedToTray = false
        if (window.visibility === Window.FullScreen) {
            isFullscreen = true
        } else if (isFullscreen) {
            isFullscreen = false
        }
    }

    function sameMediaUrl(a, b) {
        if (!a || !b) return false
        if (a === b) return true
        try {
            if (decodeURIComponent(a) === decodeURIComponent(b)) return true
        } catch (e) {}

        if (a.indexOf("/api/posts/") !== -1 && b.indexOf("/api/posts/") !== -1) {
            var mpa = a.match(/\/api\/posts\/(\d+)/)
            var mpb = b.match(/\/api\/posts\/(\d+)/)
            if (mpa && mpb && mpa[1] === mpb[1]) return true
        }

        if (a.indexOf("player.php") !== -1 && b.indexOf("player.php") !== -1) {
            var ma = a.match(/[?&]play=(\d+)/)
            var mb = b.match(/[?&]play=(\d+)/)
            if (ma && mb && ma[1] === mb[1]) {
                return true
            }
        }

        if (a.replace("index.circleftp.net", "15.1.4.2") === b.replace("index.circleftp.net", "15.1.4.2")) return true

        if (fluxDownloads) {
            try {
                var dlA = fluxDownloads.downloadedFileForUrl(a)
                if (dlA && (dlA === b || decodeURIComponent(dlA) === decodeURIComponent(b))) return true
                var dlB = fluxDownloads.downloadedFileForUrl(b)
                if (dlB && (dlB === a || decodeURIComponent(dlB) === decodeURIComponent(a))) return true
            } catch (e) {}
        }

        if (fluxCache) {
            try {
                var caA = fluxCache.cachedFileForUrl(a)
                if (caA && (caA === b || decodeURIComponent(caA) === decodeURIComponent(b))) return true
                var caB = fluxCache.cachedFileForUrl(b)
                if (caB && (caB === a || decodeURIComponent(caB) === decodeURIComponent(a))) return true
            } catch (e) {}
        }

        function extractCleanFileName(u) {
            if (!u) return ""
            var s = ""
            try {
                s = decodeURIComponent(u)
            } catch (e) {
                s = u
            }
            s = s.split("?")[0].split("#")[0]
            var slash = Math.max(s.lastIndexOf("/"), s.lastIndexOf("\\"))
            return (slash >= 0 ? s.substring(slash + 1) : s).toLowerCase().trim()
        }

        var fnA = extractCleanFileName(a)
        var fnB = extractCleanFileName(b)
        if (fnA.length > 0 && fnA === fnB) {
            var videoExts = [".mkv", ".mp4", ".avi", ".mov", ".wmv", ".m4v", ".ts", ".m2ts", ".webm", ".flv", ".mpg", ".mpeg"]
            for (var i = 0; i < videoExts.length; ++i) {
                if (fnA.endsWith(videoExts[i])) return true
            }
        }

        return false
    }

    property string currentAltUrl: ""
    property bool currentIsTopPick: false
    property var currentTopPickItem: null
    property string currentServerName: {
        if (!currentIsTopPick) return ""
        if (fluxUser) {
            var s = fluxUser.serverNameForUrl(currentSourceUrl)
            if (s === "ICC FTP" || s === "Dhaka Flix" || s === "Circle FTP") return s
        }
        var src = currentSourceUrl || ""
        if (src.indexOf("circleftp") !== -1 || src.indexOf("15.1.4.") !== -1) {
            return "Circle FTP"
        }
        if (src.indexOf("10.16.") !== -1 || src.indexOf("player.php") !== -1 || src.indexOf("icc") !== -1) {
            return "ICC FTP"
        }
        return "Dhaka Flix"
    }
    property string targetServerName: {
        if (!currentIsTopPick) return ""
        return currentServerName === "Dhaka Flix" ? "ICC FTP" : "Dhaka Flix"
    }

    function switchTopPickToServer(targetServerNum) {
        if (!currentIsTopPick || !currentTopPickItem) return
        var targetUrl = ""
        var targetServerName = ""
        if (targetServerNum === 1) {
            targetUrl = currentTopPickItem.url || ""
            targetServerName = "Dhaka Flix"
        } else if (targetServerNum === 2) {
            targetUrl = currentTopPickItem.altUrl || ""
            targetServerName = "ICC FTP"
        } else if (targetServerNum === 3) {
            targetUrl = currentTopPickItem.circleUrl || ""
            targetServerName = "Circle FTP"
        }

        if (!targetUrl || targetUrl.length === 0 || targetUrl === currentSourceUrl) return

        var currentTimeMs = (fluxPlayer && fluxPlayer.timeMs > 0) ? fluxPlayer.timeMs : 0
        var currentDurationMs = (fluxPlayer && fluxPlayer.durationMs > 0) ? fluxPlayer.durationMs : 0
        var currentFraction = currentDurationMs > 0 ? (currentTimeMs / currentDurationMs) : -1

        if (playerView) {
            playerView.pendingSwitchMs = currentTimeMs
            if (playerView.showOsd) {
                playerView.showOsd("Switching to " + targetServerName + "...", -1)
            }
            if (playerView.armTimeoutWatchdog) {
                playerView.armTimeoutWatchdog()
            }
        }

        playMedia(targetUrl, currentPlayingTitle, currentSourceUrl, currentTimeMs, currentFraction)
    }

    function switchTopPickServer() {
        if (!currentIsTopPick || !currentTopPickItem) return
        var s1Ok = !fluxUser || (fluxUser.server1Enabled && fluxUser.server1Available)
        var s2Ok = !fluxUser || (fluxUser.server2Enabled && fluxUser.server2Available)
        var s3Ok = !fluxUser || (fluxUser.server3Enabled && fluxUser.server3Available)
        var cur = currentServerName
        if (cur === "Dhaka Flix") {
            if (currentTopPickItem.altUrl && s2Ok) switchTopPickToServer(2)
            else if (currentTopPickItem.circleUrl && s3Ok) switchTopPickToServer(3)
        } else if (cur === "ICC FTP") {
            if (currentTopPickItem.url && s1Ok) switchTopPickToServer(1)
            else if (currentTopPickItem.circleUrl && s3Ok) switchTopPickToServer(3)
        } else {
            if (currentTopPickItem.altUrl && s2Ok) switchTopPickToServer(2)
            else if (currentTopPickItem.url && s1Ok) switchTopPickToServer(1)
        }
    }

    function playMedia(url, title, altUrl, targetStartTimeMs, targetStartFraction) {
        currentAltUrl = (altUrl && altUrl.length > 0) ? altUrl : ""

        var topPick = searchPage.packages.sourceFor(url) || TopPicksData.findTopPick(url, title)
        if (topPick) {
            currentIsTopPick = true
            currentTopPickItem = topPick

            if (fluxUser && fluxUser.serverCheckComplete && !fluxUser.bothServersDown) {
                var isReqDhaka = (url === topPick.url)
                var isReqIcc = (url === topPick.altUrl)
                var isReqCircle = (url === topPick.circleUrl)
                var s1Ok = fluxUser.server1Available && fluxUser.server1Enabled
                var s2Ok = fluxUser.server2Available && fluxUser.server2Enabled
                var s3Ok = fluxUser.server3Available && fluxUser.server3Enabled

                if (isReqDhaka && !s1Ok) {
                    if (s2Ok && topPick.altUrl) url = topPick.altUrl
                    else if (s3Ok && topPick.circleUrl) url = topPick.circleUrl
                } else if (isReqIcc && !s2Ok) {
                    if (s1Ok && topPick.url) url = topPick.url
                    else if (s3Ok && topPick.circleUrl) url = topPick.circleUrl
                } else if (isReqCircle && !s3Ok) {
                    if (s2Ok && topPick.altUrl) url = topPick.altUrl
                    else if (s1Ok && topPick.url) url = topPick.url
                }
            }

            if (currentAltUrl.length === 0) {
                var s1Ok = !fluxUser || (fluxUser.server1Available && fluxUser.server1Enabled)
                var s2Ok = !fluxUser || (fluxUser.server2Available && fluxUser.server2Enabled)
                var s3Ok = !fluxUser || (fluxUser.server3Available && fluxUser.server3Enabled)

                if (url === topPick.url) {
                    currentAltUrl = (s2Ok && topPick.altUrl) ? topPick.altUrl : ((s3Ok && topPick.circleUrl) ? topPick.circleUrl : "")
                } else if (url === topPick.altUrl) {
                    currentAltUrl = (s1Ok && topPick.url) ? topPick.url : ((s3Ok && topPick.circleUrl) ? topPick.circleUrl : "")
                } else {
                    currentAltUrl = (s1Ok && topPick.url) ? topPick.url : ((s2Ok && topPick.altUrl) ? topPick.altUrl : "")
                }
            }
        } else {
            currentIsTopPick = false
            currentTopPickItem = null
        }

        if (url && (url.indexOf("player.php") !== -1 || url.indexOf("/api/posts/") !== -1) && fluxSearch) {
            fluxSearch.resolvePlayUrl(url, function(directUrl) {
                if (directUrl && directUrl.length > 0) {
                    playResolvedMedia(url, directUrl, title, targetStartTimeMs, targetStartFraction)
                } else if (currentAltUrl.length > 0) {
                    var alt = currentAltUrl
                    currentAltUrl = ""
                    console.log("[Main] Failed to resolve play URL, auto-falling back to altUrl:", alt)
                    if (playerView && playerView.showOsd) {
                        playerView.showOsd("Primary server unavailable. Auto-switching...", -1)
                    }
                    playMedia(alt, title, "", targetStartTimeMs, targetStartFraction)
                } else {
                    playResolvedMedia(url, url, title, targetStartTimeMs, targetStartFraction)
                }
            })
            return
        }
        playResolvedMedia(url, url, title, targetStartTimeMs, targetStartFraction)
    }

    function playResolvedMedia(sourceUrl, directUrl, title, targetStartTimeMs, targetStartFraction) {
        var playbackUrl = directUrl
        // Teleparty: if attempting to play local media while in a room, route to local teleparty playback
        if (window.inTeleparty && fluxSync && !fluxSync.isStreamUrl(sourceUrl) && !fluxSync.isStreamUrl(directUrl)) {
            window.playLibraryInTeleparty(playbackUrl || sourceUrl, title)
            return
        }

        window.partyServerMismatch = false
        window.currentSourceUrl = sourceUrl

        var downloadedUrl = fluxDownloads ? fluxDownloads.downloadedFileForUrl(sourceUrl, title) : ""
        if (!downloadedUrl && directUrl && directUrl !== sourceUrl && fluxDownloads) {
            downloadedUrl = fluxDownloads.downloadedFileForUrl(directUrl, title)
        }
        var cachedUrl = (!downloadedUrl && fluxCache) ? fluxCache.cachedFileForUrl(sourceUrl) : ""
        if (!downloadedUrl && !cachedUrl && directUrl && directUrl !== sourceUrl && fluxCache) {
            cachedUrl = fluxCache.cachedFileForUrl(directUrl)
        }

        if (downloadedUrl) {
            playbackUrl = downloadedUrl
        } else if (cachedUrl) {
            playbackUrl = cachedUrl
        } else if (!window.inTeleparty && fluxSync && fluxSync.isStreamUrl(sourceUrl)) {
            cacheSourceUrl = sourceUrl
            cacheSourceTitle = title
            cacheAfterPlaybackTimer.restart()
        }

        // Clicking the video the party is already watching (e.g. from Continue Watching
        // after joining late) joins at the party's live timestamp instead of restarting from 0
        if (window.inTeleparty && fluxSync && fluxSync.hasPartyMedia
                && (window.sameMediaUrl(fluxSync.currentUrl, sourceUrl) || (directUrl && window.sameMediaUrl(fluxSync.currentUrl, directUrl)))) {
            fluxSync.joinPartyPlayback()
            return
        }

        currentPlayingTitle = title
        if (currentPage !== "player") pageBeforePlayer = currentPage
        currentPage = "player"

        var isSwitching = (targetStartTimeMs !== undefined && targetStartTimeMs !== null && targetStartTimeMs > 0)
        var resumeMs = isSwitching
            ? targetStartTimeMs
            : (fluxUser ? fluxUser.resumePositionFor(sourceUrl) : 0)

        if (!isSwitching) {
            if (resumeMs <= 0 && directUrl && directUrl !== sourceUrl && fluxUser) {
                resumeMs = fluxUser.resumePositionFor(directUrl)
            }
            if (resumeMs <= 0 && currentAltUrl && currentAltUrl.length > 0 && fluxUser) {
                resumeMs = fluxUser.resumePositionFor(currentAltUrl)
            }
            var mirrorUrl = ""
            if (resumeMs <= 0 && fluxUser && fluxDevices && fluxDevices.linked) {
                mirrorUrl = fluxDevices.matchingHistoryUrl(sourceUrl, title)
                if (mirrorUrl) resumeMs = fluxUser.resumePositionFor(mirrorUrl)
            }
            var resumeProgress = (resumeMs > 0 && fluxUser) ? fluxUser.progressFor(mirrorUrl || sourceUrl) : ({})
            if ((!resumeProgress || !resumeProgress.fraction) && resumeMs > 0 && directUrl && directUrl !== sourceUrl && fluxUser) {
                resumeProgress = fluxUser.progressFor(directUrl)
            }
            if ((!resumeProgress || !resumeProgress.fraction) && resumeMs > 0 && currentAltUrl && currentAltUrl.length > 0 && fluxUser) {
                resumeProgress = fluxUser.progressFor(currentAltUrl)
            }
            var resumeFraction = (resumeProgress && resumeProgress.fraction > 0) ? resumeProgress.fraction : -1
        } else {
            var resumeFraction = (targetStartFraction !== undefined && targetStartFraction >= 0) ? targetStartFraction : -1
        }

        if (fluxUser) fluxUser.noteStart(sourceUrl, title, playbackUrl)

        // Look up the next episode in the background (for the "Up next" card)
        if (fluxBrowser && !searchPage.packages.setEpisodes(sourceUrl)) fluxBrowser.findNext(sourceUrl)

        if (!isSwitching) {
            playerView.offerResume(resumeMs)
        }

        if (playerView && playerView.armTimeoutWatchdog) {
            playerView.armTimeoutWatchdog()
        }

        if (fluxPlayer) {
            if (resumeMs > 0) {
                fluxPlayer.playFrom(playbackUrl, resumeMs, resumeFraction)
            } else {
                fluxPlayer.play(playbackUrl)
            }
        }

        if (window.inTeleparty && fluxSync) {
            var partyUrl = (playbackUrl && fluxSync.isStreamUrl(playbackUrl))
                ? playbackUrl
                : ((directUrl && fluxSync.isStreamUrl(directUrl)) ? directUrl : sourceUrl)
            fluxSync.broadcastOpen(partyUrl, title, resumeMs)
        }
    }

    function playLibraryInTeleparty(url, title) {
        if (!inTeleparty || !fluxSync || !url || url.length === 0) return
        if (window.partyServerMismatch) {
            window.partyServerMismatch = false
            if (fluxSync) {
                fluxSync.setLocalPlaybackOverride(url)
            }
            window.playMedia(url, title || window.partyMismatchTitle)
            return
        }
        if (fluxSync.localMode && fluxSync.hasPartyMedia) {
            if (fluxSync.localVerificationState === "WaitingForLocalSelection"
                    || fluxSync.localVerificationState === "IncompatibleMedia"
                    || fluxSync.localVerificationState === "UnresolvedMetadata"
                    || fluxSync.localVerificationState === "PlaybackError") {
                if (fluxSync.selectGuestLocalMedia(url, title, 0, false)) {
                    return
                }
            } else if (window.sameMediaUrl(fluxSync.currentUrl, url)) {
                if (currentPage !== "player") pageBeforePlayer = currentPage
                currentPage = "player"
                return
            }
        }
        // Any participant can choose the next shared local video. Matching copies
        // are resolved by the other room members after the new declaration arrives.
        fluxSync.broadcastLocalOpen(url, title)
    }

    function findLocalTelepartyCopy(title, durationMs) {
        if (!inTeleparty || !fluxSync || !fluxDownloads) return

        localAutoMatchActive = true
        localMatchTitle = title || fluxSync.currentTitle
        localMatchDurationMs = durationMs || 0
        localMatchCandidateIndex = 0
        localMatchCandidates = []

        var tag = (fluxSync.localEpisodeTag || "").toLowerCase()
        var results = fluxDownloads.offlineSearch(localMatchTitle)
        var expectedEpisode = tag.match(/^s(\d{1,2})e(\d{1,3})$/)
        var tagged = []
        var videos = []
        for (var i = 0; i < results.length; ++i) {
            var item = results[i]
            if (!item || item.kind !== "video" || !item.url) continue
            videos.push(item)
            if (expectedEpisode) {
                var fileIdentity = (item.name || "") + " " + (item.path || "")
                var fileEpisode = fileIdentity.match(/s(\d{1,2})[ ._-]*e(\d{1,3})/i)
                if (!fileEpisode) fileEpisode = fileIdentity.match(/(\d{1,2})x(\d{1,3})/i)
                if (fileEpisode && parseInt(fileEpisode[1], 10) === parseInt(expectedEpisode[1], 10)
                        && parseInt(fileEpisode[2], 10) === parseInt(expectedEpisode[2], 10)) {
                    tagged.push(item)
                }
            }
        }

        // A renamed copy may not include the show's title in its path. Try its episode
        // tag as a second discovery key, then let the content verifier decide the match.
        if (videos.length === 0 && tag.length > 0) {
            results = fluxDownloads.offlineSearch(tag)
            for (var j = 0; j < results.length; ++j) {
                var fallback = results[j]
                if (fallback && fallback.kind === "video" && fallback.url) videos.push(fallback)
            }
        }

        // Episode tags keep a broad series title from causing dozens of unnecessary
        // fingerprint checks. Fall back to title matches for unusual episode naming.
        localMatchCandidates = (tagged.length > 0 ? tagged : videos).slice(0, 40)
        tryNextLocalTelepartyCopy()
    }

    function tryNextLocalTelepartyCopy() {
        if (!localAutoMatchActive || !fluxSync) return
        while (localMatchCandidateIndex < localMatchCandidates.length) {
            var candidate = localMatchCandidates[localMatchCandidateIndex++]
            if (window.partyServerMismatch) {
                window.partyServerMismatch = false
                if (fluxSync) fluxSync.setLocalPlaybackOverride(candidate.url)
                window.playMedia(candidate.url, localMatchTitle)
                localAutoMatchActive = false
                return
            }
            if (fluxSync.selectGuestLocalMedia(candidate.url, localMatchTitle, localMatchDurationMs, true)) {
                return // Inspection runs asynchronously; failures trigger onLocalCandidateCheckFailed quietly.
            }
        }
        localAutoMatchActive = false // No match: leave the guest on the red missing-file pill.
        if (window.partyServerMismatch) {
            window.showLibrary()
        }
    }

    Timer {
        id: cacheAfterPlaybackTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (!window.inTeleparty && fluxPlayer && fluxPlayer.isPlaying
                    && window.sameMediaUrl(fluxPlayer.url, window.cacheSourceUrl)
                    && fluxDownloads && !fluxDownloads.downloadedFileForUrl(window.cacheSourceUrl, window.cacheSourceTitle)
                    && fluxCache) {
                fluxCache.cacheMedia(window.cacheSourceUrl, window.cacheSourceTitle)
            }
        }
    }

    // Open a stream requested by another Teleparty member (never broadcast back)
    function openFromParty(url, title, startMs) {
        customTitleBar.closeMenu()
        if (downloadsPanel.opened) downloadsPanel.close()

        window.currentSourceUrl = url
        currentPlayingTitle = title

        // Check server reachability and local/cached copies
        var s = fluxUser ? fluxUser.serverForUrl(url) : 0
        var isServerSupported = (s === 0) || (fluxUser && fluxUser.isServerAvailableForUrl(url))
        var downloadedUrl = fluxDownloads ? fluxDownloads.downloadedFileForUrl(url, title) : ""
        var cachedUrl = (!downloadedUrl && fluxCache) ? fluxCache.cachedFileForUrl(url) : ""

        if (!isServerSupported && !downloadedUrl && !cachedUrl) {
            if (fluxPlayer) fluxPlayer.stop()
            window.partyServerMismatch = true
            window.partyMismatchServerName = fluxUser ? fluxUser.serverNameForUrl(url) : "Unknown Server"
            window.partyMismatchTitle = title || "Party Stream"
            window.partyMismatchUrl = url

            // DO NOT open the player on server mismatch!
            if (currentPage === "player") {
                currentPage = (pageBeforePlayer && pageBeforePlayer !== "player") ? pageBeforePlayer : "search"
            }

            if (fluxSync) {
                fluxSync.reportServerMismatch(window.partyMismatchServerName, window.partyMismatchTitle)
            }
            return
        }

        window.partyServerMismatch = false
        if (currentPage !== "player") {
            pageBeforePlayer = currentPage
        }
        currentPage = "player"

        if (fluxBrowser) fluxBrowser.findNext(url)

        playerView.offerResume(0)

        function startPlayback(targetUrl) {
            var finalUrl = targetUrl
            var downloadedUrl = fluxDownloads ? fluxDownloads.downloadedFileForUrl(targetUrl, title) : ""
            if (!downloadedUrl && url !== targetUrl && fluxDownloads) {
                downloadedUrl = fluxDownloads.downloadedFileForUrl(url, title)
            }
            var cachedUrl = (!downloadedUrl && fluxCache) ? fluxCache.cachedFileForUrl(targetUrl) : ""
            if (!downloadedUrl && !cachedUrl && url !== targetUrl && fluxCache) {
                cachedUrl = fluxCache.cachedFileForUrl(url)
            }
            if (downloadedUrl) {
                finalUrl = downloadedUrl
            } else if (cachedUrl) {
                finalUrl = cachedUrl
            }

            if (fluxUser) fluxUser.noteStart(url, title, finalUrl)

            if (fluxPlayer) {
                if (window.sameMediaUrl(fluxPlayer.url, finalUrl)
                        && (fluxPlayer.state === "Paused" || fluxPlayer.state === "Playing")) {
                    if (startMs > 0) fluxPlayer.remoteSeekTo(startMs)
                    if (window.inTeleparty && fluxSync) {
                        if (fluxSync.partyPlaying && fluxPlayer.isPaused) {
                            fluxPlayer.remoteResume()
                        } else if (!fluxSync.partyPlaying && fluxPlayer.isPlaying) {
                            fluxPlayer.remotePause()
                        }
                    } else {
                        if (fluxPlayer.isPaused) fluxPlayer.remoteResume()
                    }
                } else if (startMs > 0) {
                    fluxPlayer.playFrom(finalUrl, startMs)
                } else {
                    fluxPlayer.play(finalUrl)
                }
            }
        }

        if (url && (url.indexOf("player.php") !== -1 || url.indexOf("/api/posts/") !== -1) && fluxSearch) {
            fluxSearch.resolvePlayUrl(url, function(directUrl) {
                startPlayback((directUrl && directUrl.length > 0) ? directUrl : url)
            })
            return
        }

        startPlayback(url)
    }

    function returnToHome() {
        searchPage.scrollHomeToTop()
        searchPage.packages.stack = []
        window.partyServerMismatch = false
        if (fluxPlayer && !window.inTeleparty) {
            fluxPlayer.pause()
        }
        if (isFullscreen) {
            toggleFullscreen()
        }
        currentPage = "search"
        if (fluxBrowser) {
            fluxBrowser.close()
        }
        if (fluxSearch) {
            fluxSearch.clear()
        }
        searchPage.bookmarksOpen = false
        searchPage.searchOpen = false
    }

    function showSearch() {
        window.partyServerMismatch = false
        if (isFullscreen) {
            toggleFullscreen()
        }
        currentPage = "search"
        if (fluxBrowser) {
            fluxBrowser.close()
        }
        searchPage.bookmarksOpen = false
        searchPage.searchOpen = true
    }

    // Bookmarks: the saved files / folders, shown with the same cards as search results
    function showBookmarks() {
        window.partyServerMismatch = false
        if (isFullscreen) {
            toggleFullscreen()
        }
        currentPage = "search"
        if (fluxBrowser) {
            fluxBrowser.close()     // show the bookmarks list itself, not a folder opened earlier
        }
        searchPage.searchOpen = false
        searchPage.bookmarksOpen = true
    }

    // Back from the player: to the page it was started from (browse or Library)
    function returnToSearch() {
        if (fluxPlayer && !window.inTeleparty) {
            fluxPlayer.pause()
        }
        if (isFullscreen) {
            toggleFullscreen()
        }
        currentPage = pageBeforePlayer === "player" ? "search" : pageBeforePlayer
    }

    function showSettings() {
        customTitleBar.closeMenu()
        if (currentPage === "settings") return
        pageBeforeSettings = currentPage
        currentPage = "settings"
    }

    function showLibrary(rel) {
        window.partyServerMismatch = false
        if (fluxPlayer && !window.inTeleparty) {
            fluxPlayer.pause()
        }
        if (isFullscreen) {
            toggleFullscreen()
        }
        currentPage = "library"
        if (rel !== undefined && rel !== null && rel.length > 0) {
            libraryPage.clearSearch()
            libraryPage.rel = rel
            libraryPage.refreshTick++
        }
    }

    // ---- Shortcuts ---------------------------------------------------------------

    Shortcut {
        sequence: "Escape"
        onActivated: {
            // Dialogs first: Escape closes the topmost one
            if (whatsNew.visible) {
                whatsNew.close()
                return
            }
            if (customTitleBar.menuOpen) {
                customTitleBar.closeMenu()
                return
            }
            if (networkNoticeDialog.opened) {
                networkNoticeDialog.close()
                return
            }
            if (downloadsPanel.opened) {
                downloadsPanel.close()
                return
            }

            if (currentPage === "player" && playerView.menuOpen) {
                playerView.closeMenus()
                return
            }

            if (isFullscreen) {
                toggleFullscreen()
            } else if (currentPage === "player") {
                window.returnToSearch()
            } else if (currentPage === "settings") {
                settingsPage.goBack()
            } else if (currentPage === "library") {
                // Inside a Library folder: step out one level
                libraryPage.goUp()
            } else if (currentPage === "search" && fluxBrowser && fluxBrowser.active) {
                // Inside a folder: step out one level (closes the browser at the top)
                fluxBrowser.goUp()
            } else if (currentPage === "search" && searchPage.showPackages) {
                searchPage.packages.back()
            } else if (currentPage === "search" && searchPage.bookmarksOpen) {
                // On the Bookmarks page: back to where we were
                searchPage.bookmarksOpen = false
            }
        }
    }

    Shortcut {
        sequence: "F11"
        onActivated: toggleFullscreen()
    }

    Shortcut {
        sequence: "Ctrl+Shift+N"
        onActivated: {
            if (fluxSystem) fluxSystem.launchSecondInstance()
        }
    }

    // ---- Startup transition & keyboard focus management ----------------------------
    property bool networkNoticeShown: false

    readonly property string releaseKey: "notifications/" + Qt.application.version + "/"
    property bool releaseShown: fluxUser ? fluxUser.boolValue(releaseKey + "shown", false) : true
    property bool releaseUnread: fluxUser ? !fluxUser.boolValue(releaseKey + "seen", false) : false

    function showReleaseOnce() {
        if (startupComplete && !releaseShown && !networkNoticeDialog.visible && !whatsNew.visible)
            whatsNew.open()
    }

    function checkNetworkNotice() {
        if (networkNoticeShown || !startupComplete || whatsNew.visible) return
        if (fluxUser && fluxUser.bothServersDown) {
            networkNoticeShown = true
            networkNoticeDialog.open()
        }
    }

    function completeStartup() {
        if (window.startupComplete) return
        window.startupComplete = true
        if (fluxUser && fluxUser.boolValue("window/maximized", false)) {
            window.showMaximized()
        } else {
            window.showNormal()
        }
        window.raise()
        window.requestActivate()
        if (typeof fluxStartupPopup !== "undefined" && fluxStartupPopup) fluxStartupPopup.visible = false
        window.checkNetworkNotice()
        Qt.callLater(window.showReleaseOnce)
    }

    function saveWindowState() {
        if (!fluxUser || !window.startupComplete) return
        fluxUser.setValue("window/maximized", window.visibility === Window.Maximized)
        if (window.visibility === Window.Windowed) {
            fluxUser.setValue("window/width", window.width)
            fluxUser.setValue("window/height", window.height)
        }
    }

    // A stream still opening when Close was pressed can start after the first pause.
    Connections {
        target: fluxPlayer
        function onStateChanged() {
            if (window.closedToTray && fluxPlayer.state === "Playing")
                fluxPlayer.pause()
        }
    }

    onClosing: function(close) {
        saveWindowState()
        if (fluxSystem && fluxSystem.isExiting) {
            return
        }
        if (fluxSystem && fluxSystem.closeToTray) {
            close.accepted = false
            window.closedToTray = true
            if (fluxPlayer) {
                fluxPlayer.pause()
            }
            window.hide()
            return
        }
    }

    Connections {
        target: fluxSystem
        function onRequestedShowWindow() {
            if (typeof fluxStartupPopup !== "undefined" && fluxStartupPopup && fluxStartupPopup.visible) {
                fluxStartupPopup.visible = false
            }
            if (fluxUser && fluxUser.boolValue("window/maximized", false)) {
                window.showMaximized()
            } else {
                window.showNormal()
            }
            window.raise()
            window.requestActivate()
        }
    }
    onCurrentPageChanged: {
        if (fluxDevices && currentPage === "search" && fluxPlayer && fluxPlayer.url.length)
            fluxDevices.syncNow()
        if (fluxSync) fluxSync.watching = (currentPage === "player")
        if (currentPage === "player") stage.forceActiveFocus()
    }

    property double lastActivatedAt: 0
    onActiveChanged: {
        if (active) {
            lastActivatedAt = Date.now()
            if (currentPage === "player") stage.forceActiveFocus()
        }
    }

    Connections {
        target: playerView

        function onMenuOpenChanged() {
            // Popup closed: hand keyboard focus back so keys keep working
            if (!playerView.menuOpen) stage.forceActiveFocus()
        }
    }

    Connections {
        target: customTitleBar

        function onMenuOpenChanged() {
            if (!customTitleBar.menuOpen && currentPage === "player") stage.forceActiveFocus()
        }
    }

    Connections {
        target: fluxUser

        function onServerAvailabilityChanged() {
            window.checkNetworkNotice()
            if (window.partyServerMismatch && window.partyMismatchUrl) {
                if (fluxUser && fluxUser.isServerAvailableForUrl(window.partyMismatchUrl)) {
                    var recoveredUrl = window.partyMismatchUrl
                    var recoveredTitle = window.partyMismatchTitle
                    window.partyServerMismatch = false
                    window.openFromParty(recoveredUrl, recoveredTitle, 0)
                }
            }
        }
    }

    Connections {
        target: fluxTeleparty

        function onStateChanged() {
            if (!fluxTeleparty.active) {
                window.localAutoMatchActive = false
                window.partyServerMismatch = false
                if (fluxUser) fluxUser.clearPartyMedia()
            }
        }

        function onJoinedSession() {
            if (fluxPlayer && fluxPlayer.url.length > 0) {
                var streamUrl = (fluxSync && fluxSync.isStreamUrl(fluxPlayer.url))
                    ? fluxPlayer.url
                    : ((window.currentSourceUrl && fluxSync && fluxSync.isStreamUrl(window.currentSourceUrl)) ? window.currentSourceUrl : "")

                if (streamUrl.length > 0) {
                    // Host already watching (or paused on) a direct stream: make it the party's current video
                    if (fluxTeleparty.isHost && fluxPlayer.state !== "Idle" && fluxPlayer.state !== "Stopped") {
                        fluxSync.adoptCurrent(streamUrl, window.currentPlayingTitle)
                    }
                } else {
                    fluxPlayer.stop()
                    if (window.currentPage === "player") window.currentPage = "search"
                }
            }
        }
    }

    Connections {
        target: fluxSync

        function onCurrentMediaChanged() {
            if (fluxSync && fluxSync.hasPartyMedia) {
                var url = fluxSync.currentUrl
                var s = fluxUser ? fluxUser.serverForUrl(url) : 0
                var supported = (s === 0) || (fluxUser && fluxUser.isServerAvailableForUrl(url))
                if (!supported) {
                    var downloadedUrl = fluxDownloads ? fluxDownloads.downloadedFileForUrl(url, fluxSync.currentTitle) : ""
                    var cachedUrl = (!downloadedUrl && fluxCache) ? fluxCache.cachedFileForUrl(url) : ""
                    if (!downloadedUrl && !cachedUrl) {
                        window.partyServerMismatch = true
                        window.partyMismatchServerName = fluxUser ? fluxUser.serverNameForUrl(url) : "Unknown Server"
                        window.partyMismatchTitle = fluxSync.currentTitle
                        window.partyMismatchUrl = url
                        if (fluxPlayer) fluxPlayer.stop()
                        if (currentPage === "player") {
                            currentPage = (pageBeforePlayer && pageBeforePlayer !== "player") ? pageBeforePlayer : "search"
                        }
                        return
                    }
                }
                window.partyServerMismatch = false
            }
        }

        function onRemoteOpenRequested(url, title, startMs) {
            window.openFromParty(url, title, startMs)
        }

        function onPartyMediaAvailable(url, title, positionMs, durationMs) {
            if (fluxUser && !url.startsWith("local://")) {
                fluxUser.notePartyMedia(url, title, positionMs, durationMs)
            }
        }

        function onLocalMediaPromptRequested(expectedTitle, expectedDurationMs, expectedContainer) {
            window.findLocalTelepartyCopy(expectedTitle, expectedDurationMs)
        }

        function onLocalCandidateCheckFailed(reason) {
            if (window.localAutoMatchActive) {
                Qt.callLater(window.tryNextLocalTelepartyCopy)
            }
        }

        function onLocalVerificationChanged() {
            if (!fluxSync) return
            var state = fluxSync.localVerificationState
            if (state === "VerifiedCompatible" || state === "OpeningMedia"
                    || state === "BufferingMedia" || state === "ReadyToSync") {
                window.localAutoMatchActive = false
            }
        }

        function onActivity(text) {
            if (window.currentPage === "player") {
                playerView.showOsd(text, -1)
            }
        }
    }


    // ---- Stage: pages crossfade; nav bar floats on top ----------------------------------
    Item {
        id: stage
        anchors.fill: parent
        focus: true

        // Player keyboard controls
        Keys.onPressed: function(event) {
            if (currentPage !== "player") return

            var shift = (event.modifiers & Qt.ShiftModifier) !== 0

            switch (event.key) {
            case Qt.Key_Space:
                if (!event.isAutoRepeat && fluxPlayer) fluxPlayer.togglePlay()
                event.accepted = true
                break
            case Qt.Key_Left:
                playerView.seekBy(shift ? -60000 : -10000)
                event.accepted = true
                break
            case Qt.Key_Right:
                playerView.seekBy(shift ? 60000 : 10000)
                event.accepted = true
                break
            case Qt.Key_Up:
                playerView.adjustVolume(5)
                event.accepted = true
                break
            case Qt.Key_Down:
                playerView.adjustVolume(-5)
                event.accepted = true
                break
            case Qt.Key_V:
                if (!event.isAutoRepeat) playerView.cycleSubtitles()
                event.accepted = true
                break
            case Qt.Key_M:
                if (!event.isAutoRepeat) playerView.toggleMute()
                event.accepted = true
                break
            case Qt.Key_F:
                if (!event.isAutoRepeat) window.toggleFullscreen()
                event.accepted = true
                break
            case Qt.Key_Escape:
                if (playerView.episodesPanelOpen) {
                    playerView.episodesPanelOpen = false
                    event.accepted = true
                } else if (window.isFullscreen) {
                    window.toggleFullscreen()
                    event.accepted = true
                }
                break
            }
        }

        // Any click while playing re-claims keyboard focus (without blocking the click)
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: {
                if (currentPage === "player") stage.forceActiveFocus()
            }
        }

        // Search / browse experience
        SearchPage {
            id: searchPage

            anchors.fill: parent
            topInset: customTitleBar.height
            opacity: currentPage === "search" ? 1.0 : 0.0
            visible: opacity > 0.0

            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            onPlayMediaRequested: function(url, title, altUrl) {
                window.playMedia(url, title, altUrl)
            }
        }

        // Library: downloaded media, playable offline
        LibraryPage {
            id: libraryPage

            anchors.fill: parent
            topInset: customTitleBar.height
            active: currentPage === "library"
            telepartyActive: window.inTeleparty
            opacity: currentPage === "library" ? 1.0 : 0.0
            visible: opacity > 0.0

            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            onPlayRequested: function(url, title) {
                if (window.inTeleparty) {
                    window.playLibraryInTeleparty(url, title)
                } else {
                    window.playMedia(url, title)
                }
            }
        }

        SettingsPage {
            id: settingsPage
            onPreviewNotes: {
                if (!fluxUser || !fluxUser.devModeUnlocked) return
                window.releaseUnread = true
                fluxUser.setValue(window.releaseKey + "seen", false)
                whatsNew.openCurrentNotes()
            }
            anchors.fill: parent
            anchors.topMargin: customTitleBar.height
            active: window.currentPage === "settings"
            onBackRequested: window.currentPage = window.pageBeforeSettings
        }

        // Cinematic full-viewport player
        PlayerView {
            id: playerView

            anchors.fill: parent
            opacity: currentPage === "player" ? 1.0 : 0.0
            visible: opacity > 0.0
            player: fluxPlayer
            mediaTitle: Formatter.display(fluxUser, window.currentPlayingTitle, window.currentSourceUrl,
                                          false, fluxBrowser ? fluxBrowser.currentSeasonName : "")
            isFullscreen: window.isFullscreen
            nextUrl: fluxBrowser ? fluxBrowser.nextUrl : ""
            nextName: fluxBrowser ? fluxBrowser.nextName : ""
            autoplayNext: fluxUser ? fluxUser.autoplayNext : true

            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            onToggleFullscreenRequested: window.toggleFullscreen()
            onBackRequested: window.returnToSearch()
            onPlayNextRequested: function(url, name) {
                if (window.inTeleparty && fluxSync && fluxSync.localMode
                        && !fluxSync.isStreamUrl(url)) {
                    fluxSync.broadcastLocalOpen(url, name)
                    return
                }
                window.playMedia(url, name)
            }
        }

        // Nav / title bar (frameless window chrome)
        ClassicTitleBar {
            id: customTitleBar
            releaseUnread: window.releaseUnread
            onNotificationsViewed: {
                if (!window.releaseUnread) return
                window.releaseUnread = false
                fluxUser.setValue(window.releaseKey + "seen", true)
            }
            onWhatsNewRequested: whatsNew.openCurrentNotes()

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            z: 100
            window: window
            backgroundOpacity: currentPage === "search" ? searchPage.headerOpacity : 1
            blendIntoBanner: currentPage === "search" && searchPage.showHome
            section: {
                if (currentPage === "settings" || currentPage === "library") return currentPage
                if (currentPage !== "search") return ""
                if (searchPage.bookmarksOpen) return "bookmarks"
                return searchPage.showSearch ? "search" : "home"
            }
            overlayMode: currentPage === "player"
            shown: !window.isFullscreen && (currentPage !== "player" || playerView.showControls || menuOpen)
            offlineLocked: false
            nowPlayingNeedsMedia: (window.inTeleparty && !!fluxSync && fluxSync.localMode
                                  && !window.localAutoMatchActive
                                  && (fluxSync.localVerificationState === "WaitingForLocalSelection"
                                      || fluxSync.localVerificationState === "IncompatibleMedia"
                                      || fluxSync.localVerificationState === "UnresolvedMetadata"
                                      || fluxSync.localVerificationState === "PlaybackError"))
                                  || window.partyServerMismatch
            nowPlayingWarning: {
                if (window.partyServerMismatch) {
                    var sName = (window.partyMismatchServerName || "").toLowerCase()
                    var sTag = "ICC/DHAKA FLIX"
                    if (sName.indexOf("icc") !== -1) sTag = "ICC"
                    else if (sName.indexOf("dhaka") !== -1) sTag = "DHAKA FLIX"
                    return "Now Playing: " + sTag + " Content Unsupported on Your Network"
                }
                return fluxSync
                    ? ("A participant is playing \"" + fluxSync.currentTitle + "\". Add this file to your Library and open it to join.")
                    : "Add the playing file to your Library to join playback."
            }
            showNowPlaying: ((fluxPlayer
                             && (fluxPlayer.isPlaying
                                 || (window.inTeleparty
                                     && ((fluxPlayer.url.length > 0
                                          && fluxPlayer.state !== "Idle" && fluxPlayer.state !== "Stopped")
                                         || (fluxSync && fluxSync.hasPartyMedia)))))
                             || window.partyServerMismatch)
                            && currentPage !== "player"

            onNowPlayingClicked: {
                if (window.partyServerMismatch) {
                    return
                }
                if (window.inTeleparty && fluxSync && fluxSync.localMode
                        && (fluxSync.localVerificationState === "WaitingForLocalSelection"
                            || fluxSync.localVerificationState === "IncompatibleMedia")) {
                    window.showLibrary()
                    return
                }
                if (window.inTeleparty && fluxSync && fluxSync.hasPartyMedia
                        && (!fluxPlayer || !window.sameMediaUrl(fluxPlayer.url, fluxSync.currentUrl)
                            || fluxPlayer.state === "Idle" || fluxPlayer.state === "Stopped")) {
                    fluxSync.joinPartyPlayback()
                    return
                }
                currentPage = "player"
            }
            downloadBadge: fluxDownloads ? fluxDownloads.activeCount : 0
            downloadAttention: !!fluxDownloads && fluxDownloads.history.some(function(entry) {
                return entry.status === "interrupted" || entry.status === "failed"
            })
            downloadsOpen: downloadsPanel.opened
            onHomeClicked: window.returnToHome()
            onSearchClicked: window.showSearch()
            onBookmarksClicked: window.showBookmarks()
            onLibraryClicked: window.showLibrary()
            onDownloadsClicked: downloadsPanel.opened ? downloadsPanel.close() : downloadsPanel.open()
            onSettingsClicked: window.showSettings()
            onClosePopupsRequested: {
                if (downloadsPanel.opened) downloadsPanel.close()
            }
        }
    }

    DownloadsPanel {
        id: downloadsPanel

        onClosed: {
            customTitleBar.notifyDownloadsClosed()
        }

        onLibraryRequested: function(rel) {
            if (!window.inTeleparty) {
                downloadsPanel.close()
                window.showLibrary(rel)
            }
        }

        onPlayRequested: function(url, title) {
            downloadsPanel.close()
            window.playMedia(url, title, "")
        }
    }

    NetworkNoticeDialog {
        id: networkNoticeDialog
        onClosed: Qt.callLater(window.showReleaseOnce)
    }

    WhatsNewPopup {
        id: whatsNew
        function openCurrentNotes() {
            previewText = fluxUser && fluxUser.devModeUnlocked ? settingsPage.currentNotes().trim() : ""
            open()
        }
        onOpened: {
            if (whatsNew.previewing || window.releaseShown) return
            window.releaseShown = true
            fluxUser.setValue(window.releaseKey + "shown", true)
        }
        onClosed: {
            previewText = ""
            window.checkNetworkNotice()
        }
    }


    // Frameless Window Edge Resize Handles
    WindowResizeBorders {
        window: window
    }

    // Instant Discord-style startup updater listener
    Connections {
        target: (typeof fluxStartupPopup !== "undefined") ? fluxStartupPopup : null
        ignoreUnknownSignals: true
        function onFinished() {
            window.completeStartup()
        }
    }

    Component.onCompleted: {
        if (fluxDevices) fluxDevices.setForeground(syncForeground)
        if (typeof fluxStartupPopup === "undefined" || !fluxStartupPopup || fluxStartupPopup.doneEmitted) {
            window.completeStartup()
        }
    }
}
