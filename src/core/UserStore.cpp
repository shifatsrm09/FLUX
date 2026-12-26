#include "UserStore.h"
#include "MediaTitle.h"
#include "Version.h"
#include "Logger.h"
#include "../media/VLCPlayer.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QRegularExpression>
#include <QStringList>
#include <QUrl>
#include <QUrlQuery>
#include <QNetworkAccessManager>
#include <QNetworkRequest>
#include <QNetworkReply>
#include <algorithm>
#include <vector>

namespace Flux {

// ============================================================================
// Developer Mode PIN Configuration
// Change this PIN at any time to update the Developer Options unlock code.
// ============================================================================
static constexpr const char *kDeveloperPin = "6767";

namespace {
constexpr qint64 kMinResumeMs = 1000;
constexpr int kMaxHistoryEntries = 300;
constexpr int kMaxContinueEntries = 24;

QString normalizedTitle(QString text) {
    static const QRegularExpression punctuation(R"([^\p{L}\p{N}]+)");
    return text.toCaseFolded().remove(punctuation);
}

QString imdbId(const QString &text) {
    static const QRegularExpression pattern(R"((?i)(?<![a-z0-9])tt\d{7,10}(?![a-z0-9]))");
    return pattern.match(text).captured().toLower();
}

bool metaHubPoster(const QString &address) {
    return address.startsWith("https://images.metahub.space/poster/", Qt::CaseInsensitive) ||
           address.startsWith("http://images.metahub.space/poster/", Qt::CaseInsensitive);
}

struct ArtworkInfo {
    QString title, year, type, id, family;
    bool conflict = false;

    QString key() const {
        if (conflict) return {};
        if (!id.isEmpty()) return "imdb:" + id;
        const QString name = normalizedTitle(title);
        if (name.isEmpty()) return {};
        return "art:" + type + ":" + name + ":" + year;
    }
};

ArtworkInfo parseLabel(QString text) {
    ArtworkInfo result;
    text = QUrl::fromPercentEncoding(text.toUtf8());
    result.id = imdbId(text);
    static const QRegularExpression extension(R"((?i)\.(mkv|mp4|avi|mov|flv|ts|m4v|webm|iso|vob|wmv|mpg|mpeg)$)");
    static const QRegularExpression idTag(R"((?i)[\[\(\{]?\s*(?:imdb[ :-]*)?tt\d{7,10}[\]\)\}]?)");
    static const QRegularExpression brackets(R"(\[(?![12]\d{3}\]|(?i:.*?series\b))[^\]]*\])");
    static const QRegularExpression trim(R"(^[\s()\[\]{}.,:·-]+|[\s()\[\]{}.,:·-]+$)");
    static const QRegularExpression series(R"((?i)\b(?:(?:tv |web )?(?:mini[ -]*)?series|season\s*\d+|s\d{1,3}(?:\s*[-:]?\s*(?:episode|ep|e)\s*[-:]?\s*\d{1,4})?|(?:episode|ep|e)\s*\d{1,4}|\d{1,2}x\d{1,3})\b)");
    static const QRegularExpression release(R"((?i)\b(?:(?:480|720|1080|2160)p|4k|uhd|blu[ -]?ray|b[rd]rip|web[ -]?(?:rip|dl)|hdtv|dvdrip|[xh] ?26[45]|hevc|dual audio|multi audio|remastered|extended|complete)\b.*$)");
    static const QRegularExpression premiere(R"((?i)(?:\bseries[ ,:(]+|\b(?=(?:19|20)\d{2}\s*[-–—]\s*(?:19|20)\d{2}))((?:19|20)\d{2})\b)");
    static const QRegularExpression date(R"(\b(?:19|20)\d{2}\b)");
    text.remove(extension).replace('.', ' ').replace('_', ' ').remove(idTag).remove(brackets);
    text = text.simplified();
    const auto marker = series.match(text);
    result.year = premiere.match(text).captured(1);
    if (marker.hasMatch() || !result.year.isEmpty()) result.type = "series";
    if (marker.hasMatch()) text.truncate(marker.capturedStart());
    text.remove(release);
    auto dates = date.globalMatch(text);
    qsizetype cut = -1;
    while (dates.hasNext()) {
        const auto m = dates.next();
        if (text.left(m.capturedStart()).remove(trim).isEmpty()) continue; // 1917, 2012
        cut = m.capturedStart();
        if (!result.year.isEmpty() && m.captured() == result.year) break;
    }
    if (cut >= 0) {
        if (result.year.isEmpty()) result.year = text.mid(cut, 4);
        text.truncate(cut);
    }
    result.title = text.remove(trim).simplified();
    return result;
}

ArtworkInfo artworkInfo(const QString &url, const QString &title, bool folder) {
    QString path = QUrl(url).path(QUrl::FullyDecoded);
    if (path.isEmpty()) path = url;
    path.replace('\\', '/');
    while (path.endsWith('/')) path.chop(1);
    auto parts = path.split('/', Qt::SkipEmptyParts);
    const QString leaf = parts.isEmpty() ? QString() : parts.takeLast();
    ArtworkInfo info = parseLabel(title.isEmpty() ? leaf : title);
    static const QRegularExpression tv(R"((?i)\b(?:series|tv shows?|season[ ._-]*\d+|s\d{1,2})\b)");
    static const QRegularExpression movie(R"((?i)\bmovies?\b)");
    static const QRegularExpression generic(R"((?i)^(?:movies?|tv shows?|series|downloads|documents|flux|videos?|specials|extras|\d+)$)");
    const QString parents = parts.join('/');
    if (tv.match(QString(parents).replace('_', ' ')).hasMatch()) info.type = "series";
    if (info.type.isEmpty()) info.type = folder && !movie.match(parents).hasMatch() ? "unknown" : "movie";
    auto merge = [&info](const ArtworkInfo &other) {
        if (other.title.isEmpty() || generic.match(other.title).hasMatch()) return;
        if (info.type == "series" && (info.title.isEmpty() || (info.title.size() <= 3 && info.title.toInt() > 0)))
            info.title = other.title;
        if (normalizedTitle(info.title) != normalizedTitle(other.title)) return;
        if (other.type == "series") info.type = other.type;
        if (!info.year.isEmpty() && !other.year.isEmpty() && info.year != other.year) info.conflict = true;
        if (!info.id.isEmpty() && !other.id.isEmpty() && info.id != other.id) info.conflict = true;
        if (info.year.isEmpty()) info.year = other.year;
        if (info.id.isEmpty()) info.id = other.id;
    };
    if (!leaf.isEmpty() && leaf != title) {
        const auto file = parseLabel(leaf);
        if (info.id.isEmpty()) info.id = file.id;
        if (file.type == "series") info.type = "series";
        merge(file);
    }
    // A series directory is authoritative for numbered episodes, even when
    // the release name adds a studio prefix or the filename is only an episode code.
    static const QRegularExpression season(R"((?i)^(?:season|s)[ ._-]*\d{1,3}\b|^specials?$)");
    static const QRegularExpression episode(R"((?i)\b(?:s\d{1,3}[ ._-]*e\d{1,4}|\d{1,2}x\d{1,3}|(?:episode|ep|e)\s*\d{1,4})\b)");
    const bool seasonItem = folder && season.match(leaf).hasMatch();
    const bool numbered = episode.match(QString(leaf + " " + title).replace('_', ' ')).hasMatch();
    const bool inSeason = !parts.isEmpty() && season.match(parts.last()).hasMatch();
    if (inSeason || seasonItem || numbered) info.type = "series";
    QString familyPath;
    if (folder && !seasonItem && info.type != "movie") familyPath = path;
    for (int depth = 0; depth < 3 && !parts.isEmpty(); ++depth) {
        const auto part = parts.takeLast();
        path.truncate(path.lastIndexOf('/'));
        if (season.match(part).hasMatch()) continue;
        const auto parent = parseLabel(part);
        if (parent.title.isEmpty()) continue;
        if (generic.match(parent.title).hasMatch()) break;
        if (info.type == "series" && (seasonItem || !folder)) {
            const auto shortName = normalizedTitle(parent.title);
            const auto childName = normalizedTitle(info.title);
            const bool prefixVariant = shortName.size() >= 4 && childName.endsWith(shortName)
                && info.title.endsWith(" " + parent.title, Qt::CaseInsensitive);
            const bool seriesDirectory = parent.type == "series" || inSeason || seasonItem;
            if (shortName == childName || seasonItem || (inSeason && childName.isEmpty()) ||
                (numbered && seriesDirectory && prefixVariant)) {
                info.title = parent.title;
                familyPath = path;
            }
        }
        merge(parent);
        break;
    }
    if (!info.conflict && !familyPath.isEmpty() && !info.title.isEmpty()) {
        QUrl family(url);
        if (family.scheme() == "http" || family.scheme() == "https" || family.isLocalFile()) {
            family.setPath(familyPath, QUrl::DecodedMode);
            family.setFragment(QString());
            if (familyPath != QUrl(url).path(QUrl::FullyDecoded) && !folder) family.setQuery(QString());
            info.family = family.toString(QUrl::FullyEncoded);
        } else if (QDir::isAbsolutePath(familyPath)) {
            info.family = QUrl::fromLocalFile(familyPath).toString(QUrl::FullyEncoded);
        }
    }
    return info;
}

}

UserStore::UserStore(QObject *parent)
    : QObject(parent)
    , m_settings(QSettings::IniFormat, QSettings::UserScope, QStringLiteral("FLUX"), QStringLiteral("FLUX")) {

    m_coverPool.setMaxThreadCount(2);
    m_posterNam = new QNetworkAccessManager(this);
    m_autoFetchPosters = m_settings.value(QStringLiteral("posters/autoFetch"), true).toBool();
    m_tmdbApiKey = m_settings.value(QStringLiteral("posters/tmdbApiKey"), QString()).toString();
    m_devUnlocked = m_settings.value(QStringLiteral("developer/unlocked"), false).toBool();
    m_server1Available = m_settings.value(QStringLiteral("server/server1Available"), true).toBool();
    m_server2Available = m_settings.value(QStringLiteral("server/server2Available"), true).toBool();
    m_server3Available = m_settings.value(QStringLiteral("server/server3Available"), true).toBool();
    m_server1Enabled = m_settings.value(QStringLiteral("server/server1Enabled"), true).toBool();
    m_server2Enabled = m_settings.value(QStringLiteral("server/server2Enabled"), true).toBool();
    m_server3Enabled = m_settings.value(QStringLiteral("server/server3Enabled"), true).toBool();

    const QFileInfo settingsInfo(m_settings.fileName());
    QDir().mkpath(settingsInfo.absolutePath());
    m_historyPath = settingsInfo.absolutePath() + QStringLiteral("/history.json");
    m_posterPath = settingsInfo.absolutePath() + QStringLiteral("/posters.json");

    loadHistory();
    loadPosters();

    m_posterSaveTimer.setSingleShot(true);
    m_posterSaveTimer.setInterval(2000);
    connect(&m_posterSaveTimer, &QTimer::timeout, this, [this]() { savePosters(); });

    m_tickTimer.setInterval(5000);
    connect(&m_tickTimer, &QTimer::timeout, this, [this]() { checkpoint(true); });

    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(4000);
    connect(&m_saveTimer, &QTimer::timeout, this, [this]() { writeHistory(); });

    m_settingsTimer.setSingleShot(true);
    m_settingsTimer.setInterval(1000);
    connect(&m_settingsTimer, &QTimer::timeout, this, [this]() { m_settings.sync(); });

    // Auto-detect server connectivity on startup (non-blocking)
    QTimer::singleShot(400, this, [this]() {
        autoDetectServer();
    });

    FLUX_LOG_INFO("UserStore", QString("Settings: %1 | History: %2 (%3 entries)")
                  .arg(m_settings.fileName(), m_historyPath).arg(m_history.size()));
}

UserStore::~UserStore() {
    shutdown();
}

// ----------------------------------------------------------------------------
// Helpers
// ----------------------------------------------------------------------------

QString UserStore::keyFor(const QString &url) {
    return QUrl::fromPercentEncoding(url.toUtf8());
}

QString UserStore::nameFromUrl(const QString &url) {
    QString decoded = keyFor(url);
    if (decoded.endsWith('/')) decoded.chop(1);
    const int slash = decoded.lastIndexOf('/');
    return slash >= 0 ? decoded.mid(slash + 1) : decoded;
}

// Identity of an item for poster lookups. ICC FTP addresses carry a session token that changes,
// so they are matched by their play id only; everything else by its decoded address.
QString UserStore::posterKey(const QString &url) {
    if (url.contains(QLatin1String("player.php"))) {
        static const QRegularExpression playRe(QStringLiteral("[?&]play=(\\d+)"));
        const QRegularExpressionMatch m = playRe.match(url);
        if (m.hasMatch()) return QStringLiteral("icc:") + m.captured(1);
    }
    QString key = QUrl::fromPercentEncoding(url.trimmed().toUtf8());
    while (key.endsWith(QLatin1Char('/'))) key.chop(1);
    return key.toCaseFolded();
}

QString UserStore::folderKey(const QString &url) {
    if (url.trimmed().isEmpty()) return QString();
    QString key = QUrl::fromPercentEncoding(url.trimmed().toUtf8());
    while (key.endsWith(QLatin1Char('/'))) key.chop(1);
    return key.toCaseFolded();
}

// ----------------------------------------------------------------------------
// Player tracking
// ----------------------------------------------------------------------------

void UserStore::attachPlayer(VLCPlayer *player) {
    m_player = player;
    if (!m_player) return;
    connect(m_player, &VLCPlayer::stateChanged, this, &UserStore::onPlayerStateChanged);
    connect(m_player, &VLCPlayer::userSeeked, this, [this](qint64) {
        checkpoint(true, true);
        writeHistory();
    });
    connect(m_player, &VLCPlayer::aboutToStop, this, [this]() {
        checkpoint(true);
        writeHistory();
    });
}

void UserStore::onPlayerStateChanged() {
    if (!m_player || m_currentKey.isEmpty()) return;
    const QString st = m_player->state();

    if (st == QLatin1String("Playing")) {
        m_syncedWhilePaused = false;
        if (!m_tickTimer.isActive()) m_tickTimer.start();
        return;
    }

    if (st == QLatin1String("Ended")) {
        m_tickTimer.stop();
        auto it = m_history.find(m_currentKey);
        if (it != m_history.end() && keyFor(m_player->url()) == m_currentPlaybackKey) {
            it->positionMs = 0;
            it->lastPlayed = QDateTime::currentMSecsSinceEpoch();
            ++m_revision;
            emit historyChanged();
            m_dirty = true;
            scheduleSave();
            writeHistory();
        }
        return;
    }

    if (st == QLatin1String("Paused") || st == QLatin1String("Stopped") || st == QLatin1String("Error")) {
        m_tickTimer.stop();
        checkpoint(true);
        writeHistory();
    }
}

void UserStore::checkpoint(bool notify, bool allowZeroPosition) {
    if (!m_player || m_currentKey.isEmpty()) return;
    if (m_player->state() == QLatin1String("Ended")) return;
    // An idle player's old clock must not overwrite newer progress from another PC.
    if (allowZeroPosition) m_syncedWhilePaused = false;
    if (m_syncedWhilePaused) return;
    // Only record progress for the file this entry actually belongs to
    if (keyFor(m_player->url()) != m_currentPlaybackKey) return;

    const qint64 pos = m_player->timeMs();
    const qint64 dur = m_player->durationMs();
    // A seek to zero is intentional. Ordinary zero-clock samples (startup/stop) are ignored.
    if ((pos <= 0 && !allowZeroPosition) || pos < 0) return;

    auto it = m_history.find(m_currentKey);
    if (it == m_history.end()) return;

    HistoryEntry &e = it.value();
    if (dur > 0) e.durationMs = dur;
    e.lastPlayed = QDateTime::currentMSecsSinceEpoch();

    e.positionMs = e.durationMs > 0 && pos >= e.durationMs ? 0 : pos;

    m_dirty = true;
    scheduleSave();

    if (notify) {
        ++m_revision;
        emit historyChanged();
    }
}

void UserStore::noteStart(const QString &url, const QString &title, const QString &playbackUrl) {
    const QString key = keyFor(url);
    if (key.isEmpty()) return;

    // Capture the previous file's final position before switching to the new one
    checkpoint(false);
    if (!m_currentKey.isEmpty() && key != m_currentKey) emit syncRequested();

    HistoryEntry &e = m_history[key];
    e.url = url;
    e.title = nameFromUrl(url);
    // Addresses like ".../player.php?play=123" have no readable file name: use the title we were given
    if (e.title.isEmpty() || ((url.contains(QLatin1String("player.php")) || e.title.contains('?')) && !title.isEmpty())) {
        e.title = title;
    }
    if (e.title.isEmpty()) e.title = title;
    e.lastPlayed = QDateTime::currentMSecsSinceEpoch();
    if (e.positionMs < 0) e.positionMs = 0;

    m_currentKey = key;
    m_syncedWhilePaused = false;
    m_currentPlaybackKey = keyFor(playbackUrl.isEmpty() ? url : playbackUrl);
    if (!playbackUrl.isEmpty() && playbackUrl != url) {
        const QString p = posterFor(url, title);
        if (!p.isEmpty()) {
            rememberPoster(playbackUrl, p, title);
        }
    }
    m_dirty = true;
    scheduleSave();

    ++m_revision;
    emit historyChanged();
}

void UserStore::notePartyMedia(const QString &url, const QString &title, qint64 positionMs, qint64 durationMs) {
    const QString key = keyFor(url);
    if (key.isEmpty()) return;

    m_partyKey = key;
    m_hasPartyMedia = true;

    m_partyEntry.url = url;
    m_partyEntry.title = nameFromUrl(url);
    if (m_partyEntry.title.isEmpty() || ((url.contains(QLatin1String("player.php")) || m_partyEntry.title.contains('?')) && !title.isEmpty())) {
        m_partyEntry.title = title;
    }
    if (m_partyEntry.title.isEmpty()) m_partyEntry.title = title;
    m_partyEntry.positionMs = std::max<qint64>(0, positionMs);
    m_partyEntry.durationMs = durationMs > 0 ? durationMs : 3600000;
    m_partyEntry.lastPlayed = QDateTime::currentMSecsSinceEpoch();

    // Do NOT overwrite m_history or reset the user's personal positionMs.
    // Joining a Teleparty must never reset or corrupt the user's existing watch history.

    ++m_revision;
    emit historyChanged();
}

void UserStore::clearPartyMedia() {
    if (m_partyKey.isEmpty() && !m_hasPartyMedia) return;
    m_partyKey.clear();
    m_hasPartyMedia = false;
    m_partyEntry = HistoryEntry();
    ++m_revision;
    emit historyChanged();
}

// ----------------------------------------------------------------------------
// Queries
// ----------------------------------------------------------------------------

QVariantMap UserStore::progressFor(const QString &url) const {
    QVariantMap map;
    const auto it = m_history.constFind(keyFor(url));
    if (it != m_history.constEnd()) {
        const HistoryEntry &e = it.value();
        const double fraction = (e.durationMs > 0 && e.positionMs > 0)
                                ? std::clamp(static_cast<double>(e.positionMs) / static_cast<double>(e.durationMs), 0.0, 1.0)
                                : 0.0;
        map["positionMs"] = e.positionMs;
        map["durationMs"] = e.durationMs;
        map["fraction"] = fraction;
        map["lastPlayed"] = e.lastPlayed;
        return map;
    }

    if (m_hasPartyMedia && !m_partyKey.isEmpty() && keyFor(url) == m_partyKey) {
        const double fraction = (m_partyEntry.durationMs > 0 && m_partyEntry.positionMs > 0)
                                ? std::clamp(static_cast<double>(m_partyEntry.positionMs) / static_cast<double>(m_partyEntry.durationMs), 0.0, 1.0)
                                : 0.0;
        map["positionMs"] = m_partyEntry.positionMs;
        map["durationMs"] = m_partyEntry.durationMs;
        map["fraction"] = fraction;
        map["lastPlayed"] = m_partyEntry.lastPlayed;
        return map;
    }

    return map;
}

qint64 UserStore::resumePositionFor(const QString &url) const {
    const auto it = m_history.constFind(keyFor(url));
    if (it == m_history.constEnd()) {
        if (m_hasPartyMedia && !m_partyKey.isEmpty() && keyFor(url) == m_partyKey) {
            if (m_partyEntry.positionMs < kMinResumeMs) return 0;
            if (m_partyEntry.durationMs > 0 && m_partyEntry.positionMs >= m_partyEntry.durationMs) return 0;
            return m_partyEntry.positionMs;
        }
        return 0;
    }

    const HistoryEntry &e = it.value();
    if (e.positionMs < kMinResumeMs) return 0;
    if (e.durationMs > 0 && e.positionMs >= e.durationMs) return 0;
    return e.positionMs;
}

QVariantList UserStore::continueWatching() const {
    std::vector<const HistoryEntry *> allEntries;
    allEntries.reserve(static_cast<size_t>(m_history.size()) + 1);

    bool partyInHistory = false;
    for (auto it = m_history.constBegin(); it != m_history.constEnd(); ++it) {
        const HistoryEntry &e = it.value();
        if (e.url.isEmpty()) continue;
        if (e.durationMs > 0 && (e.positionMs <= 0 || e.positionMs >= e.durationMs)) continue;
        if (!m_partyKey.isEmpty() && keyFor(e.url) == m_partyKey) {
            partyInHistory = true;
        }
        allEntries.push_back(&e);
    }

    if (!m_partyKey.isEmpty() && m_hasPartyMedia && !partyInHistory && !m_partyEntry.url.isEmpty()) {
        allEntries.push_back(&m_partyEntry);
    }

    const auto recentFirst = [this](const HistoryEntry *a, const HistoryEntry *b) {
        if (!m_partyKey.isEmpty()) {
            const bool aParty = (keyFor(a->url) == m_partyKey);
            const bool bParty = (keyFor(b->url) == m_partyKey);
            if (aParty != bParty) return aParty;
        }
        return a->lastPlayed > b->lastPlayed;
    };
    std::sort(allEntries.begin(), allEntries.end(), recentFirst);

    QVariantList list;
    for (const HistoryEntry *e : allEntries) {
        if (list.size() >= kMaxContinueEntries) break;
        QVariantMap m;
        m["url"] = e->url;
        m["title"] = e->title;
        m["posterUrl"] = posterFor(e->url, e->title);
        m["positionMs"] = e->positionMs;
        m["durationMs"] = e->durationMs;
        m["fraction"] = (e->durationMs > 0 && e->positionMs > 0)
                        ? std::clamp(static_cast<double>(e->positionMs) / static_cast<double>(e->durationMs), 0.0, 1.0)
                        : 0.0;
        m["lastPlayed"] = e->lastPlayed;
        m["isFolder"] = false;
        list.append(m);
    }
    return list;
}

// ----------------------------------------------------------------------------
// Mutations
// ----------------------------------------------------------------------------

void UserStore::removeFromHistory(const QString &url) {
    const QString key = keyFor(url);
    if (!m_partyKey.isEmpty() && m_partyKey == key) {
        clearPartyMedia();
    }
    if (m_history.remove(key)) {
        emit syncRequested();
        m_dirty = true;
        scheduleSave();
        ++m_revision;
        emit historyChanged();
    }
}

void UserStore::clearHistory() {
    m_history.clear();
    emit syncRequested();
    m_dirty = true;
    scheduleSave();
    ++m_revision;
    emit historyChanged();
}

// ----------------------------------------------------------------------------
// Settings
// ----------------------------------------------------------------------------

QVariant UserStore::value(const QString &key, const QVariant &defaultValue) const {
    return m_settings.value(key, defaultValue);
}

int UserStore::intValue(const QString &key, int defaultValue) const {
    bool ok = false;
    const int v = m_settings.value(key, defaultValue).toInt(&ok);
    return ok ? v : defaultValue;
}

bool UserStore::boolValue(const QString &key, bool defaultValue) const {
    return m_settings.value(key, defaultValue).toBool();
}

void UserStore::setValue(const QString &key, const QVariant &value) {
    m_settings.setValue(key, value);
    m_settingsTimer.start();
}

bool UserStore::autoplayNext() const {
    return m_settings.value(QStringLiteral("player/autoplayNext"), true).toBool();
}

void UserStore::setAutoplayNext(bool enabled) {
    if (autoplayNext() == enabled) return;
    setValue(QStringLiteral("player/autoplayNext"), enabled);
    emit autoplayNextChanged();
}

bool UserStore::mediaTitleNormalization() const {
    return m_settings.value(QStringLiteral("ui/mediaTitleNormalization"), true).toBool();
}

void UserStore::setMediaTitleNormalization(bool enabled) {
    if (mediaTitleNormalization() == enabled) return;
    setValue(QStringLiteral("ui/mediaTitleNormalization"), enabled);
    emit mediaTitleNormalizationChanged();
}

QString UserStore::displayMediaTitle(const QString &title, const QString &url, bool folder,
                                     bool enabled, const QString &detail) const {
    return MediaTitle::display(title, url, folder, enabled, detail);
}

bool UserStore::topPicksFirst() const {
    return m_settings.value(QStringLiteral("ui/topPicksFirst"), true).toBool();
}

void UserStore::setTopPicksFirst(bool first) {
    if (topPicksFirst() == first) return;
    setValue(QStringLiteral("ui/topPicksFirst"), first);
    emit topPicksFirstChanged();
}

int UserStore::activeServer() const {
    int s = m_settings.value(QStringLiteral("server/activeServer"), 1).toInt();
    if (!isServerEnabled(s) && enabledServerCount() > 0) {
        return firstEnabledServer();
    }
    return s;
}

void UserStore::setActiveServer(int server) {
    if (server < 1 || server > 3) server = 1;
    if (!isServerEnabled(server) && enabledServerCount() > 0) {
        server = firstEnabledServer();
    }
    if (m_settings.value(QStringLiteral("server/activeServer"), 1).toInt() != server) {
        m_settings.setValue(QStringLiteral("server/activeServer"), server);
        m_settingsTimer.start();
        emit serverChanged();
    }
}

bool UserStore::isServerEnabled(int server) const {
    if (server == 1) return m_server1Enabled;
    if (server == 2) return m_server2Enabled;
    if (server == 3) return m_server3Enabled;
    return false;
}

void UserStore::setServer1Enabled(bool enabled) {
    setServerEnabled(1, enabled);
}

void UserStore::setServer2Enabled(bool enabled) {
    setServerEnabled(2, enabled);
}

void UserStore::setServer3Enabled(bool enabled) {
    setServerEnabled(3, enabled);
}

void UserStore::setServerEnabled(int server, bool enabled) {
    bool changed = false;
    if (server == 1 && m_server1Enabled != enabled) {
        m_server1Enabled = enabled;
        setValue(QStringLiteral("server/server1Enabled"), enabled);
        changed = true;
    } else if (server == 2 && m_server2Enabled != enabled) {
        m_server2Enabled = enabled;
        setValue(QStringLiteral("server/server2Enabled"), enabled);
        changed = true;
    } else if (server == 3 && m_server3Enabled != enabled) {
        m_server3Enabled = enabled;
        setValue(QStringLiteral("server/server3Enabled"), enabled);
        changed = true;
    }

    if (changed) {
        emit serverEnabledChanged();
        emit serverAvailabilityChanged();

        if (!isServerEnabled(activeServer())) {
            int next = firstEnabledServer();
            if (next > 0) {
                setActiveServer(next);
            }
        }
    }
}

int UserStore::enabledServerCount() const {
    int count = 0;
    if (m_server1Enabled) ++count;
    if (m_server2Enabled) ++count;
    if (m_server3Enabled) ++count;
    return count;
}

int UserStore::firstEnabledServer() const {
    // Priority: Dhaka Flix (1) max priority -> ICC FTP (2) -> Circle FTP (3)
    if (m_server1Enabled && m_server1Available) return 1;
    if (m_server2Enabled && m_server2Available) return 2;
    if (m_server1Enabled) return 1;
    if (m_server2Enabled) return 2;
    if (m_server3Enabled && m_server3Available) return 3;
    if (m_server3Enabled) return 3;
    return 0;
}

QString UserStore::circleFtpUrl() const {
    return m_settings.value(QStringLiteral("server/circleFtpUrl"),
        QStringLiteral("http://new.circleftp.net:5000/api")).toString();
}

void UserStore::setCircleFtpUrl(const QString &url) {
    QString trimmed = url.trimmed();
    if (trimmed.isEmpty()) return;
    m_settings.setValue(QStringLiteral("server/circleFtpUrl"), trimmed);
    m_settingsTimer.start();
    emit serverChanged();
}

QString UserStore::iccftpUrl() const {
    return m_settings.value(QStringLiteral("server/iccftpUrl"),
        QStringLiteral("http://10.16.100.244/dashboard.php?session=b1bdfdae1f7e206b628274ef7eafadcd6094e07c46cd85b157c595174a369f96")).toString();
}

void UserStore::setIccftpUrl(const QString &url) {
    QString trimmed = url.trimmed();
    if (trimmed.isEmpty()) return;
    m_settings.setValue(QStringLiteral("server/iccftpUrl"), trimmed);

    const QUrl u(trimmed);
    const QUrlQuery q(u);
    const QString session = q.queryItemValue(QStringLiteral("session"));
    if (!session.isEmpty()) {
        m_settings.setValue(QStringLiteral("server/iccftpSession"), session);
    }
    m_settingsTimer.start();
    emit serverChanged();
}

QString UserStore::iccftpSession() const {
    return m_settings.value(QStringLiteral("server/iccftpSession"),
        QStringLiteral("b1bdfdae1f7e206b628274ef7eafadcd6094e07c46cd85b157c595174a369f96")).toString();
}

void UserStore::setIccftpSession(const QString &session) {
    QString trimmed = session.trimmed();
    if (trimmed.isEmpty()) return;
    m_settings.setValue(QStringLiteral("server/iccftpSession"), trimmed);
    m_settingsTimer.start();
    emit serverChanged();
}

int UserStore::serverForUrl(const QString &url) const {
    if (url.isEmpty()) return 0;
    const QString lower = url.toLower();

    // Circle FTP detection:
    // - Teleparty catalog ID prefix "circle:"
    // - circleftp.net, new.circleftp.net, index.circleftp.net, ftp*.circleftp.net
    if (lower.startsWith(QLatin1String("circle:")) ||
        lower.contains(QLatin1String("15.1.4.")) ||
        lower.contains(QLatin1String("circleftp.net")) ||
        (lower.contains(QLatin1String("circleftp")) && !lower.contains(QLatin1String("10.16.")))) {
        return 3;
    }

    // ICC FTP detection:
    // - Teleparty catalog ID prefix "icc:"
    // - Subnet 10.16.x.x (Circle / ICC network nodes: 10.16.100.244, 10.16.100.201, etc.)
    // - player.php
    // - iccftp, icc-ftp, /icc/, .icc.
    // - configured iccftpUrl
    const QString iccUrl = iccftpUrl().toLower();
    if (lower.startsWith(QLatin1String("icc:")) ||
        lower.contains(QLatin1String("10.16.")) ||
        lower.contains(QLatin1String("player.php")) ||
        lower.contains(QLatin1String("iccftp")) ||
        lower.contains(QLatin1String("icc-ftp")) ||
        lower.contains(QLatin1String("/icc/")) ||
        lower.contains(QLatin1String(".icc.")) ||
        (!iccUrl.isEmpty() && lower.contains(iccUrl))) {
        return 2;
    }

    // Dhaka Flix detection:
    // - Teleparty catalog ID prefix "df:"
    // - Subnet 172.16.x.x (Dhaka Flix streaming nodes)
    // - dhaka-flix, dhakaflix
    if (lower.startsWith(QLatin1String("df:")) ||
        lower.contains(QLatin1String("172.16.")) ||
        lower.contains(QLatin1String("dhaka-flix")) ||
        lower.contains(QLatin1String("dhakaflix"))) {
        return 1;
    }

    return 0; // Other / local file / generic stream
}

QString UserStore::serverNameForUrl(const QString &url) const {
    const int s = serverForUrl(url);
    if (s == 3) return QStringLiteral("Circle FTP");
    if (s == 2) return QStringLiteral("ICC FTP");
    if (s == 1) return QStringLiteral("Dhaka Flix");
    return QStringLiteral("Unknown Server");
}

bool UserStore::isServerAvailableForUrl(const QString &url) const {
    const int s = serverForUrl(url);
    if (s == 3) return m_server3Enabled && m_server3Available;
    if (s == 2) return m_server2Enabled && m_server2Available;
    if (s == 1) return m_server1Enabled && m_server1Available;
    return true; // Non-BDIX / generic URLs
}

bool UserStore::autoFetchPosters() const {
    return m_autoFetchPosters;
}

void UserStore::setAutoFetchPosters(bool enabled) {
    if (m_autoFetchPosters == enabled) return;
    m_autoFetchPosters = enabled;
    ++m_artGeneration;
    m_posterQueue.clear();
    m_pendingPosterFetches.clear();
    m_failedPosterFetches.clear();
    setValue(QStringLiteral("posters/autoFetch"), enabled);
    emit autoFetchPostersChanged();
}

QString UserStore::tmdbApiKey() const {
    return m_tmdbApiKey;
}

void UserStore::setTmdbApiKey(const QString &key) {
    const QString trimmed = key.trimmed();
    if (m_tmdbApiKey == trimmed) return;
    m_tmdbApiKey = trimmed;
    m_failedPosterFetches.clear();
    setValue(QStringLiteral("posters/tmdbApiKey"), trimmed);
    emit tmdbApiKeyChanged();
}

void UserStore::autoDetectServer() {
    m_serverCheckComplete = false;
    auto *nam = new QNetworkAccessManager(this);
    auto *pendingCount = new int(3);
    auto *s1Ok = new bool(false);
    auto *s2Ok = new bool(false);
    auto *s3Ok = new bool(false);

    auto checkDone = [this, nam, pendingCount, s1Ok, s2Ok, s3Ok]() {
        (*pendingCount)--;
        if (*pendingCount == 0) {
            nam->deleteLater();
            const bool s1 = *s1Ok;
            const bool s2 = *s2Ok;
            const bool s3 = *s3Ok;
            delete pendingCount;
            delete s1Ok;
            delete s2Ok;
            delete s3Ok;

            m_server1Available = s1;
            m_server2Available = s2;
            m_server3Available = s3;
            setValue(QStringLiteral("server/server1Available"), s1);
            setValue(QStringLiteral("server/server2Available"), s2);
            setValue(QStringLiteral("server/server3Available"), s3);

            // On startup: check if this network supports each server
            // If all work -> all turned ON
            // If only 1 works -> that 1 turned ON only
            m_server1Enabled = s1;
            m_server2Enabled = s2;
            m_server3Enabled = s3;
            setValue(QStringLiteral("server/server1Enabled"), s1);
            setValue(QStringLiteral("server/server2Enabled"), s2);
            setValue(QStringLiteral("server/server3Enabled"), s3);

            m_serverCheckComplete = true;
            emit serverAvailabilityChanged();
            emit serverEnabledChanged();

            FLUX_LOG_INFO("UserStore", QStringLiteral("Server auto-detection complete: Dhaka Flix = %1, ICC FTP = %2, Circle FTP = %3")
                          .arg(s1 ? QStringLiteral("OK (ON)") : QStringLiteral("DOWN (OFF)"))
                          .arg(s2 ? QStringLiteral("OK (ON)") : QStringLiteral("DOWN (OFF)"))
                          .arg(s3 ? QStringLiteral("OK (ON)") : QStringLiteral("DOWN (OFF)")));

            const int current = m_settings.value(QStringLiteral("server/activeServer"), 1).toInt();
            // If current active server is not enabled or not available, switch to first available server
            if (!isServerEnabled(current) || (current == 1 && !s1) || (current == 2 && !s2) || (current == 3 && !s3)) {
                const int next = firstEnabledServer();
                if (next > 0) {
                    setActiveServer(next);
                }
            }
        }
    };

    // Probe Server 1 (Dhaka Flix)
    QUrl s1Url(QStringLiteral("http://172.16.50.14/"));
    QNetworkRequest s1Req(s1Url);
    s1Req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    s1Req.setTransferTimeout(3500);
    QNetworkReply *s1Reply = nam->get(s1Req);
    connect(s1Reply, &QNetworkReply::finished, this, [s1Reply, s1Ok, checkDone]() {
        s1Reply->deleteLater();
        if (s1Reply->error() == QNetworkReply::NoError) {
            const int code = s1Reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (code >= 200 && code < 400) {
                *s1Ok = true;
            }
        }
        checkDone();
    });

    // Probe Server 2 (ICC FTP) - login.php responds in 35ms instead of hanging
    QUrl s2Url(QStringLiteral("http://10.16.100.244/login.php"));
    QNetworkRequest s2Req(s2Url);
    s2Req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    s2Req.setTransferTimeout(3500);
    QNetworkReply *s2Reply = nam->get(s2Req);
    connect(s2Reply, &QNetworkReply::finished, this, [s2Reply, s2Ok, checkDone]() {
        s2Reply->deleteLater();
        if (s2Reply->error() == QNetworkReply::NoError) {
            const int code = s2Reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (code >= 200 && code < 400) {
                *s2Ok = true;
            }
        }
        checkDone();
    });

    // Probe Server 3 (Circle FTP)
    QUrl s3Url(QStringLiteral("http://new.circleftp.net:5000/api/categories"));
    QNetworkRequest s3Req(s3Url);
    s3Req.setHeader(QNetworkRequest::UserAgentHeader, "Mozilla/5.0");
    s3Req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    s3Req.setTransferTimeout(3500);
    QNetworkReply *s3Reply = nam->get(s3Req);
    connect(s3Reply, &QNetworkReply::finished, this, [s3Reply, s3Ok, checkDone]() {
        s3Reply->deleteLater();
        if (s3Reply->error() == QNetworkReply::NoError) {
            const int code = s3Reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (code >= 200 && code < 400) {
                *s3Ok = true;
            }
        }
        checkDone();
    });
}

void UserStore::testServerConnection(int server, const QString &customUrl, const QJSValue &callback) {
    auto *nam = new QNetworkAccessManager(this);
    QUrl targetUrl;
    if (server == 1) {
        targetUrl = QUrl(customUrl.isEmpty() ? QStringLiteral("http://172.16.50.7/DHAKA-FLIX-7/") : customUrl);
    } else if (server == 2) {
        targetUrl = QUrl(customUrl.isEmpty() ? iccftpUrl() : customUrl);
    } else {
        targetUrl = QUrl(customUrl.isEmpty() ? QStringLiteral("http://new.circleftp.net:5000/api/categories") : customUrl);
    }

    QNetworkRequest request(targetUrl);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setTransferTimeout(5000);
    QNetworkReply *reply = nam->get(request);

    connect(reply, &QNetworkReply::finished, this, [nam, reply, callback]() mutable {
        reply->deleteLater();
        nam->deleteLater();

        bool ok = false;
        QString message;

        if (reply->error() == QNetworkReply::NoError) {
            int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (code >= 200 && code < 400) {
                ok = true;
                message = QStringLiteral("Connection successful! Server responded with HTTP %1.").arg(code);
            } else {
                message = QStringLiteral("Server returned HTTP status code %1.").arg(code);
            }
        } else {
            message = reply->errorString();
        }

        if (callback.isCallable()) {
            QJSValueList args;
            args << ok << message;
            callback.call(args);
        }
    });
}

// ----------------------------------------------------------------------------
// Posters
// ----------------------------------------------------------------------------

void UserStore::rememberPoster(const QString &url, const QString &posterUrl, const QString &title) {
    const QString poster = posterUrl.trimmed();
    if (poster.isEmpty() || QUrl(poster).isLocalFile()) return;

    bool updated = false;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();

    if (!url.trimmed().isEmpty()) {
        const QString key = posterKey(url);
        auto it = m_posters.find(key);
        if (it == m_posters.end() || it->url != poster) {
            PosterEntry entry;
            entry.url = poster;
            entry.usedAt = now;
            m_posters.insert(key, entry);
            updated = true;
        } else {
            it->usedAt = now;
        }

        const QString fKey = folderKey(url);
        if (!fKey.isEmpty() && fKey != key) {
            m_posters[fKey] = {poster, now};
            updated = true;
        }
    }

    // Only share provider art with siblings when the identity is specific.
    const auto info = title.isEmpty() ? ArtworkInfo{} : artworkInfo(url, title, url.endsWith('/'));
    const QString tKey = title.isEmpty() || (info.id.isEmpty() && info.year.isEmpty() && !url.isEmpty())
        ? QString() : info.key();
    if (!tKey.isEmpty()) {
        auto it = m_posters.find(tKey);
        if (it == m_posters.end() || it->url != poster) {
            PosterEntry entry;
            entry.url = poster;
            entry.usedAt = now;
            m_posters.insert(tKey, entry);
            updated = true;
        } else {
            it->usedAt = now;
        }
    }

    if (!updated) return;

    // Keep the hash bounded: forget the oldest posters first
    constexpr int kMaxPosters = 1500;
    if (m_posters.size() > kMaxPosters) {
        std::vector<std::pair<qint64, QString>> order;
        order.reserve(static_cast<size_t>(m_posters.size()));
        for (auto p = m_posters.constBegin(); p != m_posters.constEnd(); ++p) {
            order.emplace_back(p.value().usedAt, p.key());
        }
        std::sort(order.begin(), order.end());
        for (size_t i = 0; i < 300 && i < order.size(); ++i) m_posters.remove(order[i].second);
    }

    m_postersDirty = true;
    if (!m_posterSaveTimer.isActive()) m_posterSaveTimer.start();

    ++m_posterRevision;
    emit postersChanged();
}

UserStore::ArtworkLookup UserStore::artworkLookup(const QString &url, const QString &title, bool folder) const {
    const auto label = (folder ? "f:" : "v:") + url + QChar(0) + title;
    auto it = m_artKeys.constFind(label);
    if (it != m_artKeys.constEnd()) return it.value();
    if (m_artKeys.size() >= 3000) m_artKeys.clear();
    const auto info = artworkInfo(url, title, folder);
    ArtworkLookup lookup{info.key(), folderKey(info.family), info.year, info.id};
    m_artKeys.insert(label, lookup);
    return lookup;
}

void UserStore::shareSeriesPoster(const QString &url, const QString &title, bool folder, const QString &image) {
    if (image.isEmpty() || m_rejectedImages.contains(image)) return;
    const auto work = artworkLookup(url, title, folder);
    if (work.family.isEmpty() || work.key.isEmpty()) return;
    const auto previous = m_familyCovers.value(work.family);
    if (previous.image == image || (!previous.image.isEmpty() && !m_rejectedImages.contains(previous.image))) return;
    if (m_familyCovers.size() >= 1000) m_familyCovers.clear();
    m_familyCovers.insert(work.family, {image, work.year, work.id});
    ++m_posterRevision;
    emit postersChanged();
}

QString UserStore::posterFor(const QString &url, const QString &title, bool folder, const QString &supplied) const {
    auto usable = [&](const QString &image) {
        return !image.isEmpty() && !m_rejectedImages.contains(image) &&
               (!m_autoFetchPosters || !metaHubPoster(image));
    };
    if (usable(supplied)) return supplied;
    const QString direct = m_posters.value(posterKey(url)).url;
    if (usable(direct) && !metaHubPoster(supplied)) return direct;
    const auto source = supplied.isEmpty() ? direct : supplied;
    if (metaHubPoster(source)) {
        const auto image = m_posters.value("imdb:" + imdbId(source)).url;
        if (usable(image)) return image;
    }
    const auto mapped = seriesFolderFor(url);
    if (!mapped.isEmpty()) {
        const auto image = m_posters.value(posterKey(mapped)).url;
        if (usable(image)) return image;
    }

    const auto work = artworkLookup(url, title, folder);
    const auto image = m_posters.value(work.key).url;
    if (usable(image)) return image;
    if (!work.family.isEmpty() && !work.key.isEmpty()) {
        const auto cover = m_familyCovers.value(work.family);
        if (usable(cover.image) &&
            (work.year.isEmpty() || cover.year.isEmpty() || work.year == cover.year) &&
            (work.id.isEmpty() || cover.id.isEmpty() || work.id == cover.id))
            return cover.image;
        const auto parent = m_posters.value(work.family).url;
        if (usable(parent)) return parent;
        const auto web = m_posters.value(posterKey(m_seriesFolders.value(work.family))).url;
        if (usable(web)) return web;
    }
    return {};
}

void UserStore::mapSeriesFolder(const QString &mediaFolderUrl, const QString &webFolderUrl) {
    if (mediaFolderUrl.trimmed().isEmpty() || webFolderUrl.trimmed().isEmpty()) return;
    const QString k = folderKey(mediaFolderUrl);
    if (k.isEmpty()) return;
    if (m_seriesFolders.value(k) == webFolderUrl) return;

    m_seriesFolders.insert(k, webFolderUrl);
    m_postersDirty = true;
    if (!m_posterSaveTimer.isActive()) m_posterSaveTimer.start();
}

QString UserStore::seriesFolderFor(const QString &mediaFolderUrl) const {
    if (mediaFolderUrl.trimmed().isEmpty()) return QString();
    return m_seriesFolders.value(folderKey(mediaFolderUrl));
}

void UserStore::loadPosters() {
    QFile file(m_posterPath);
    if (!file.exists() || !file.open(QIODevice::ReadOnly)) return;

    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
    if (doc.isArray()) {
        for (const QJsonValue &v : doc.array()) {
            const QJsonObject o = v.toObject();
            const QString key = o.value("k").toString();
            const QString url = o.value("u").toString();
            if (key.isEmpty() || url.isEmpty()) continue;
            if (url.contains(QLatin1String("BOTVjYjY4"))) {
                m_postersDirty = true;
                continue;
            }
            PosterEntry e;
            e.url = url;
            e.usedAt = static_cast<qint64>(o.value("t").toDouble());
            m_posters.insert(key, e);
        }
    } else if (doc.isObject()) {
        const QJsonObject rootObj = doc.object();
        for (const QJsonValue &v : rootObj.value("posters").toArray()) {
            const QJsonObject o = v.toObject();
            const QString key = o.value("k").toString();
            const QString url = o.value("u").toString();
            if (key.isEmpty() || url.isEmpty()) continue;
            if (url.contains(QLatin1String("BOTVjYjY4"))) {
                m_postersDirty = true;
                continue;
            }
            PosterEntry e;
            e.url = url;
            e.usedAt = static_cast<qint64>(o.value("t").toDouble());
            m_posters.insert(key, e);
        }
        for (const QJsonValue &v : rootObj.value("seriesFolders").toArray()) {
            const QJsonObject o = v.toObject();
            const QString m = o.value("m").toString();
            const QString w = o.value("w").toString();
            if (!m.isEmpty() && !w.isEmpty()) {
                m_seriesFolders.insert(m, w);
            }
        }
    }

    if (m_postersDirty && !m_posterSaveTimer.isActive()) {
        m_posterSaveTimer.start();
    }
}

void UserStore::savePosters() {
    if (!m_postersDirty) return;

    QJsonObject rootObj;

    QJsonArray posterArr;
    for (auto it = m_posters.constBegin(); it != m_posters.constEnd(); ++it) {
        QJsonObject o;
        o["k"] = it.key();
        o["u"] = it.value().url;
        o["t"] = static_cast<double>(it.value().usedAt);
        posterArr.append(o);
    }
    rootObj["posters"] = posterArr;

    QJsonArray folderArr;
    for (auto it = m_seriesFolders.constBegin(); it != m_seriesFolders.constEnd(); ++it) {
        QJsonObject o;
        o["m"] = it.key();
        o["w"] = it.value();
        folderArr.append(o);
    }
    rootObj["seriesFolders"] = folderArr;

    QSaveFile file(m_posterPath);
    if (!file.open(QIODevice::WriteOnly)) {
        FLUX_LOG_WARN("UserStore", "Could not write posters file: " + m_posterPath);
        return;
    }
    file.write(QJsonDocument(rootObj).toJson(QJsonDocument::Compact));
    if (file.commit()) m_postersDirty = false;
}

void UserStore::clearPosters() {
    ++m_artGeneration;
    m_rejectedImages.clear();
    m_familyCovers.clear();
    m_posters.clear();
    m_seriesFolders.clear();
    m_pendingPosterFetches.clear();
    m_failedPosterFetches.clear();
    m_posterQueue.clear();
    m_postersDirty = true;
    savePosters();
    ++m_posterRevision;
    emit postersChanged();
}

void UserStore::fetchPoster(const QString &url, const QString &title, bool folder, const QString &supplied) {
    if (!m_autoFetchPosters || !posterFor(url, title, folder, supplied).isEmpty()) return;
    auto info = artworkInfo(url, title, folder);
    const QString source = supplied.isEmpty() ? m_posters.value(posterKey(url)).url : supplied;
    if (metaHubPoster(source)) {
        const auto suppliedId = imdbId(source);
        if (!suppliedId.isEmpty() && info.id.isEmpty()) info.id = suppliedId;
    }
    const QString key = info.key();
    if (key.isEmpty() || m_pendingPosterFetches.contains(key) ||
        m_failedPosterFetches.value(key) > QDateTime::currentMSecsSinceEpoch()) return;

    PosterFetchTask task;
    task.key = key;
    task.title = info.title;
    task.year = info.year;
    task.type = info.type;
    task.id = info.id;
    task.generation = m_artGeneration;
    task.step = !info.id.isEmpty() ? PosterFetchTask::ById :
                tmdbApiKey().isEmpty() ? PosterFetchTask::Catalog : PosterFetchTask::Tmdb;
    m_pendingPosterFetches.insert(key);
    m_posterQueue.append(task);
    processPosterQueue();
}

void UserStore::findLocalCover(const QString &path, bool folder, const QJSValue &callback) {
    // Keep the JS callback on the GUI thread while filesystem work runs off it.
    const auto request = ++m_nextCover;
    m_coverCallbacks.insert(request, callback);
    m_coverPool.start([this, path, folder, request] {
        const QFileInfo file(QDir::fromNativeSeparators(path));
        QStringList stems;
        if (!folder) stems << file.dir().filePath(file.completeBaseName());
        QDir dir(folder ? file.absoluteFilePath() : file.absolutePath());
        const auto info = artworkInfo(QUrl::fromLocalFile(file.absoluteFilePath()).toString(), file.fileName(), folder);
        static const QRegularExpression season(R"((?i)^(season|s)[ ._-]*d+)");
        for (int depth = 0; depth < 3; ++depth) {
            const auto parent = parseLabel(dir.dirName());
            const bool same = !info.conflict && !parent.title.isEmpty() &&
                normalizedTitle(parent.title) == normalizedTitle(info.title) &&
                (info.year.isEmpty() || parent.year.isEmpty() || info.year == parent.year) &&
                (info.id.isEmpty() || parent.id.isEmpty() || info.id == parent.id);
            if (!(folder && depth == 0) && !same && !season.match(dir.dirName()).hasMatch()) break;
            for (const auto stem : {"poster", "cover", "folder"}) stems << dir.filePath(stem);
            if (!dir.cdUp()) break;
        }
        QString image;
        for (const auto &stem : stems) {
            for (const auto ext : {".jpg", ".jpeg", ".png", ".webp"}) {
                const QFileInfo cover(stem + ext);
                if (!cover.isFile() || cover.isSymLink()) continue;
                image = QUrl::fromLocalFile(cover.absoluteFilePath()).toString(QUrl::FullyEncoded);
                break;
            }
            if (!image.isEmpty()) break;
        }
        QMetaObject::invokeMethod(this, [this, request, image] {
            auto callback = m_coverCallbacks.take(request);
            if (callback.isCallable()) callback.call({QJSValue(image)});
        }, Qt::QueuedConnection);
    });
}

void UserStore::posterFailed(const QString &address) {
    if (address.isEmpty() || m_rejectedImages.contains(address)) return;
    m_rejectedImages.insert(address);
    ++m_posterRevision;
    emit postersChanged();
    QTimer::singleShot(60000, this, [this, address] { m_rejectedImages.remove(address); });
}

void UserStore::processPosterQueue() {
    if (!m_posterNam || !m_autoFetchPosters) return;
    while (m_activePosterRequests < 4 && !m_posterQueue.isEmpty()) {
        const auto task = m_posterQueue.takeFirst();
        ++m_activePosterRequests;
        executePosterFetch(task);
    }
}

void UserStore::executePosterFetch(const PosterFetchTask &task) {
    using Task = PosterFetchTask;
    const QString query = QString::fromLatin1(QUrl::toPercentEncoding(task.title));
    QUrl endpoint;
    switch (task.step) {
    case Task::Tmdb: {
        endpoint = QUrl("https://api.themoviedb.org/3/search/multi");
        QUrlQuery params;
        params.addQueryItem("api_key", tmdbApiKey());
        params.addQueryItem("query", task.title);
        params.addQueryItem("include_adult", "false");
        endpoint.setQuery(params);
        break;
    }
    case Task::Catalog:
    case Task::OtherCatalog: {
        const QString type = task.type == "unknown" ? (task.step == Task::Catalog ? "series" : "movie") : task.type;
        endpoint = QUrl(QStringLiteral("https://v3-cinemeta.strem.io/catalog/%1/top/search=%2.json").arg(type, query));
        break;
    }
    case Task::ById:
        endpoint = QUrl("https://v3.sg.media-imdb.com/suggestion/t/" + task.id + ".json");
        break;
    case Task::Suggestion:
        endpoint = QUrl("https://v3.sg.media-imdb.com/suggestion/" + query.left(1).toLower() + "/" + query + ".json");
        break;
    }
    QNetworkRequest req(endpoint);
    req.setTransferTimeout(10000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("FLUX/" FLUX_VERSION " (Windows)"));
    auto *reply = m_posterNam->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, task, reply] {
        reply->deleteLater();
        --m_activePosterRequests;
        if (task.generation == m_artGeneration && m_autoFetchPosters)
            resolvePoster(task, reply->error() == QNetworkReply::NoError ? reply->readAll() : QByteArray());
        processPosterQueue();
    });
}

void UserStore::resolvePoster(PosterFetchTask task, const QByteArray &data) {
    using Task = PosterFetchTask;
    auto next = [&](Task::Step step) {
        task.step = step;
        m_posterQueue.prepend(task);
    };
    auto finish = [&](const QString &image) {
        m_pendingPosterFetches.remove(task.key);
        if (!image.isEmpty() && !m_rejectedImages.contains(image)) {
            m_failedPosterFetches.remove(task.key);
            rememberPoster(task.key, image);
        } else {
            // An offline request must not block the title for the rest of the session.
            m_failedPosterFetches.insert(task.key, QDateTime::currentMSecsSinceEpoch() + 60000);
        }
    };
    const auto json = QJsonDocument::fromJson(data).object();
    const auto name = normalizedTitle(task.title);
    if (task.step == Task::Tmdb) {
        QSet<QString> matches;
        QString image;
        for (const auto &value : json["results"].toArray()) {
            const auto obj = value.toObject();
            const auto kind = obj["media_type"].toString();
            const bool tv = kind == "tv";
            if (!tv && kind != "movie") continue;
            if (task.type != "unknown" && (task.type == "series") != tv) continue;
            if (normalizedTitle(obj[tv ? "name" : "title"].toString()) != name) continue;
            if (!task.year.isEmpty() && obj[tv ? "first_air_date" : "release_date"].toString().left(4) != task.year) continue;
            matches.insert(kind + ":" + obj["id"].toVariant().toString());
            const auto path = obj["poster_path"].toString();
            if (path.startsWith('/')) image = "https://image.tmdb.org/t/p/w500" + path;
        }
        if (matches.size() == 1 && !image.isEmpty() && !m_rejectedImages.contains(image)) return finish(image);
        return next(Task::Catalog);
    }

    const bool catalog = task.step == Task::Catalog || task.step == Task::OtherCatalog;
    const QString kind = task.type == "unknown" ? (task.step == Task::Catalog ? "series" : "movie") : task.type;
    const auto rows = json[catalog ? "metas" : "d"];
    if (catalog && task.type == "unknown" && !rows.isArray()) task.incomplete = true;
    for (const auto &value : rows.toArray()) {
        const auto obj = value.toObject();
        QString id = obj["id"].toString();
        QString image;
        if (catalog) {
            if (normalizedTitle(obj["name"].toString()) != name || obj["type"].toString(kind) != kind) continue;
            QString year = obj["releaseInfo"].toString().left(4);
            if (year.isEmpty()) year = obj["year"].toVariant().toString().left(4);
            if (!task.year.isEmpty() && task.year != year) continue;
            image = obj["poster"].toString();
            const auto catalogId = obj["imdb_id"].toString();
            if (!catalogId.isEmpty()) id = catalogId;
            if (id.isEmpty()) id = imdbId(image);
            if (id.isEmpty()) id = image;
            if (metaHubPoster(image)) image.clear(); // Resolve the exact ID, never a size-specific MetaHub poster.
        } else {
            if (task.step == Task::ById) {
                if (id != task.id) continue;
            } else {
                if (normalizedTitle(obj["l"].toString()) != name) continue;
                const auto qid = obj["qid"].toString();
                const bool tv = qid == "tvSeries" || qid == "tvMiniSeries";
                if (!tv && qid != "movie" && qid != "tvMovie" && qid != "short") continue;
                if (task.type != "unknown" && (task.type == "series") != tv) continue;
                if (!task.year.isEmpty() && obj["y"].toVariant().toString() != task.year) continue;
            }
            image = obj["i"].toObject()["imageUrl"].toString();
            if (QUrl(image).host() != "m.media-amazon.com") image.clear();
        }
        if (id.isEmpty() || (!task.id.isEmpty() && task.id != id)) return finish({});
        task.id = id;
        if (QUrl(image).host() == "m.media-amazon.com") {
            QString sized = image;
            sized.replace("._V1_.jpg", "._V1_QL85_UX500_.jpg");
            if (!m_rejectedImages.contains(sized)) image = sized;
        }
        const QUrl address(image);
        if (address.scheme() == "https" && !address.host().isEmpty() && !m_rejectedImages.contains(image))
            task.image = image;
    }
    // An untyped directory must be unique across both catalogs.
    if (task.type == "unknown" && task.step == Task::Catalog) return next(Task::OtherCatalog);
    if (task.incomplete) return finish({});
    if (!task.image.isEmpty()) return finish(task.image);
    if (catalog && !task.id.isEmpty() && imdbId(task.id) == task.id) return next(Task::ById);
    if (catalog && !task.title.isEmpty() && task.title.front().unicode() < 128 && task.title.front().isLetterOrNumber())
        return next(Task::Suggestion);
    finish({});
}

// ----------------------------------------------------------------------------
// Persistence
// ----------------------------------------------------------------------------

void UserStore::scheduleSave() {
    if (!m_saveTimer.isActive()) m_saveTimer.start();
}

void UserStore::loadHistory() {
    QFile file(m_historyPath);
    if (!file.exists() || !file.open(QIODevice::ReadOnly)) return;

    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isArray()) {
        FLUX_LOG_WARN("UserStore", "history.json is unreadable; starting with empty history");
        return;
    }

    for (const QJsonValue &v : doc.array()) {
        if (!v.isObject()) continue;
        const QJsonObject o = v.toObject();
        HistoryEntry e;
        e.url = o.value("url").toString();
        if (e.url.isEmpty()) continue;
        e.title = o.value("title").toString();
        e.positionMs = static_cast<qint64>(o.value("positionMs").toDouble());
        e.durationMs = static_cast<qint64>(o.value("durationMs").toDouble());
        e.lastPlayed = static_cast<qint64>(o.value("lastPlayed").toDouble());
        m_history.insert(keyFor(e.url), e);
    }
}

void UserStore::writeHistory() {
    if (!m_dirty) return;

    // Keep the file bounded: drop the oldest entries first
    if (m_history.size() > kMaxHistoryEntries) {
        std::vector<std::pair<qint64, QString>> order;
        order.reserve(static_cast<size_t>(m_history.size()));
        for (auto it = m_history.constBegin(); it != m_history.constEnd(); ++it) {
            order.emplace_back(it.value().lastPlayed, it.key());
        }
        std::sort(order.begin(), order.end());
        const int excess = static_cast<int>(m_history.size()) - kMaxHistoryEntries;
        int removed = 0;
        for (const auto &entry : order) {
            if (removed >= excess) break;
            if (entry.second == m_currentKey) continue;
            m_history.remove(entry.second);
            ++removed;
        }
    }

    QJsonArray arr;
    for (auto it = m_history.constBegin(); it != m_history.constEnd(); ++it) {
        const HistoryEntry &e = it.value();
        QJsonObject o;
        o["url"] = e.url;
        o["title"] = e.title;
        o["positionMs"] = static_cast<double>(e.positionMs);
        o["durationMs"] = static_cast<double>(e.durationMs);
        o["lastPlayed"] = static_cast<double>(e.lastPlayed);
        arr.append(o);
    }

    QSaveFile file(m_historyPath);
    if (!file.open(QIODevice::WriteOnly)) {
        FLUX_LOG_WARN("UserStore", "Could not write history file: " + m_historyPath);
        scheduleSave();
        return;
    }
    file.write(QJsonDocument(arr).toJson(QJsonDocument::Compact));
    if (file.commit()) {
        m_dirty = false;
    } else {
        FLUX_LOG_WARN("UserStore", "Could not commit history file: " + m_historyPath);
        scheduleSave();
    }
}

void UserStore::shutdown() {
    m_tickTimer.stop();
    checkpoint(false);
    writeHistory();
    m_posterSaveTimer.stop();
    savePosters();
    m_posterQueue.clear();
    m_pendingPosterFetches.clear();
    m_settings.sync();
}

QString UserStore::releaseNotes() const {
    QFile file(QStringLiteral(":/whats-new.txt"));
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) return {};
    return QString::fromUtf8(file.readAll()).trimmed();
}

bool UserStore::canEditReleaseNotes() const {
#ifdef FLUX_NOTES_SOURCE
    return devModeUnlocked();
#else
    return false;
#endif
}

QString UserStore::saveReleaseNotes(const QString &notes) {
#ifdef FLUX_NOTES_SOURCE
    if (canEditReleaseNotes() && !notes.trimmed().isEmpty()) {
        QSaveFile file(QString::fromUtf8(FLUX_NOTES_SOURCE));
        const auto data = notes.trimmed().toUtf8() + '\n';
        if (!file.open(QIODevice::WriteOnly) || file.write(data) != data.size() || !file.commit())
            return file.errorString();
        return {};
    }
#else
    Q_UNUSED(notes);
#endif
    return QStringLiteral("Enable Developer Mode in a local run.bat build to save release notes.");
}

bool UserStore::devModeUnlocked() const {
    return m_devUnlocked;
}

void UserStore::setDevModeUnlocked(bool unlocked) {
    if (m_devUnlocked == unlocked) return;
    m_devUnlocked = unlocked;
    setValue(QStringLiteral("developer/unlocked"), unlocked);
    if (!unlocked) {
        setUseCustomTelepartyCode(false);
        setCustomTelepartyCode(QString());
    }
    emit devModeUnlockedChanged();
}

QString UserStore::devPin() const {
    return QString::fromLatin1(kDeveloperPin);
}

void UserStore::setDevPin(const QString &pin) {
    Q_UNUSED(pin);
}

bool UserStore::verifyDevPin(const QString &pin) {
    const QString trimmed = pin.trimmed();
    if (trimmed == QLatin1String(kDeveloperPin)) {
        setDevModeUnlocked(true);
        return true;
    }
    return false;
}

bool UserStore::useCustomTelepartyCode() const {
    return m_settings.value(QStringLiteral("teleparty/useCustomCode"), false).toBool();
}

void UserStore::setUseCustomTelepartyCode(bool use) {
    if (useCustomTelepartyCode() == use) return;
    setValue(QStringLiteral("teleparty/useCustomCode"), use);
    emit customTelepartyCodeChanged();
}

QString UserStore::customTelepartyCode() const {
    return m_settings.value(QStringLiteral("teleparty/customCode"), QString()).toString();
}

void UserStore::setCustomTelepartyCode(const QString &code) {
    const QString trimmed = code.trimmed().toUpper();
    if (customTelepartyCode() == trimmed) return;
    setValue(QStringLiteral("teleparty/customCode"), trimmed);
    emit customTelepartyCodeChanged();
}

} // namespace Flux
