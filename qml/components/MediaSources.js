.pragma library

// Prefer the selected server, then use the existing Top Picks fallback order.
function choose(item, user) {
    if (!user || !item) return { id: 0, url: "", backup: "" }
    var urls = ["", user.server1Enabled && user.server1Available && item.url,
                    user.server2Enabled && user.server2Available && item.altUrl,
                    user.server3Enabled && user.server3Available && item.circleUrl]
    var id = urls[user.activeServer] ? user.activeServer : 0
    var backup = ""
    for (var i = 1; i <= 3; ++i) {
        if (!urls[i] || i === id) continue
        if (!id) id = i
        else { backup = urls[i]; break }
    }
    return { id: id, url: urls[id], backup: backup }
}
