#include "DeviceSync.h"
#include "../core/UserStore.h"
#include "../core/BookmarkManager.h"
#include "../core/MediaTitle.h"
#include "../media/VLCPlayer.h"
#include "../../third_party/monocypher/monocypher.h"
#include "../../third_party/qrcodegen/qrcodegen.hpp"
#include "../../third_party/quirc/quirc.h"
#include <QClipboard>
#include <QGuiApplication>
#include <QFileInfo>
#include <memory>
#include <QBuffer>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QEventLoop>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMessageAuthenticationCode>
#include <QNetworkReply>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <algorithm>
#include <cstring>
#ifdef Q_OS_WIN
#include <windows.h>
#include <dpapi.h>
#else
#include <QStandardPaths>
#include <unistd.h>
#endif

namespace Flux {
namespace {
using Json = QJsonObject;
qint64 now() { return QDateTime::currentMSecsSinceEpoch(); }
QByteArray bytes(Json obj) { return QJsonDocument(obj).toJson(QJsonDocument::Compact); }
QByteArray hash(QByteArray b) { return QCryptographicHash::hash(b, QCryptographicHash::Sha256); }
QString hex(QByteArray b) { return QString::fromLatin1(b.toHex()); }
QByteArray randomBytes(int size) {
    QByteArray b(size, Qt::Uninitialized);
    for (int i = 0; i < size; i += 4) {
        quint32 n = QRandomGenerator::system()->generate();
        memcpy(b.data() + i, &n, std::min(4, size - i));
    }
    return b;
}
uint8_t *ptr(QByteArray &b) { return reinterpret_cast<uint8_t *>(b.data()); }
#ifndef Q_OS_WIN
// Store a random per-user key separately from the config journal. Never derive it
// from machine identifiers or create a replacement just to read an existing link.
QByteArray localSyncKey(bool create) {
    const auto root = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    if (root.isEmpty() || (create && !QDir().mkpath(root))) return {};
    QFile keyFile(QDir(root).filePath(QStringLiteral("devices.key")));
    constexpr auto ownerOnly = QFileDevice::ReadOwner | QFileDevice::WriteOwner;
    if (create && !keyFile.exists()) {
        if (!keyFile.open(QIODevice::WriteOnly | QIODevice::NewOnly, ownerOnly)) return {};
        auto key = randomBytes(32);
        if (keyFile.write(key) != key.size() || !keyFile.flush()) {
            keyFile.remove();
            return {};
        }
        return key;
    }
    const QFileInfo meta(keyFile);
    if (!meta.isFile() || meta.isSymLink() || meta.ownerId() != geteuid()
        || (meta.permissions() & (QFileDevice::ReadGroup | QFileDevice::WriteGroup |
                                  QFileDevice::ReadOther | QFileDevice::WriteOther))
        || !keyFile.open(QIODevice::ReadOnly)) return {};
    auto key = keyFile.read(33);
    return key.size() == 32 ? key : QByteArray{};
}
#endif
QByteArray protect(QByteArray b, bool save) {
#ifdef Q_OS_WIN
    DATA_BLOB in{DWORD(b.size()), ptr(b)}, out{};
    if (!(save ? CryptProtectData(&in, L"FLUX Sync", nullptr, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN,
                                  &out)
               : CryptUnprotectData(&in, nullptr, nullptr, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN,
                                    &out)))
        return {};
    QByteArray result(reinterpret_cast<char *>(out.pbData), out.cbData);
    SecureZeroMemory(out.pbData, out.cbData);
    LocalFree(out.pbData);
    return result;
#else
    auto key = localSyncKey(save);
    if (key.isEmpty()) return {};
    static const QByteArray ad("FLUX-Sync-Local");
    if (save) {
        QByteArray nonce = randomBytes(24);
        QByteArray out = nonce + QByteArray(16 + b.size(), 0);
        crypto_aead_lock(ptr(out) + 40, ptr(out) + 24, ptr(key), ptr(nonce),
                         reinterpret_cast<const uint8_t *>(ad.constData()), ad.size(),
                         ptr(b), b.size());
        return out;
    }
    if (b.size() < 40)
        return {};
    QByteArray plain(b.size() - 40, Qt::Uninitialized);
    if (crypto_aead_unlock(ptr(plain), ptr(b) + 24, ptr(key), ptr(b),
                           reinterpret_cast<const uint8_t *>(ad.constData()), ad.size(),
                           ptr(b) + 40, plain.size()) != 0)
        return {};
    return plain;
#endif
}
QByteArray seal(QByteArray key, QByteArray ad, Json obj) {
    auto b = bytes(obj), nonce = randomBytes(24);
    QByteArray out = nonce + QByteArray(16 + b.size(), 0);
    crypto_aead_lock(ptr(out) + 40, ptr(out) + 24, ptr(key), ptr(nonce), ptr(ad), ad.size(), ptr(b),
                     b.size());
    return out.toBase64();
}
Json unseal(QByteArray key, QByteArray ad, QByteArray encoded) {
    auto b = QByteArray::fromBase64(encoded);
    if (key.size() != 32 || b.size() < 40)
        return {};
    QByteArray plain(b.size() - 40, Qt::Uninitialized);
    if (crypto_aead_unlock(ptr(plain), ptr(b) + 24, ptr(key), ptr(b), ptr(ad), ad.size(), ptr(b) + 40,
                           plain.size()))
        return {};
    return QJsonDocument::fromJson(plain).object();
}
QString qrImage(QString pin) {
    const auto link = ("flux://sync/pair?code=" + pin).toLatin1();
    auto qr = qrcodegen::QrCode::encodeText(link.constData(), qrcodegen::QrCode::Ecc::MEDIUM);
    int side = qr.getSize() + 8;
    QImage img(side, side, QImage::Format_RGB32);
    img.fill(Qt::white);
    for (int i = 4; i < side - 4; ++i)
        for (int j = 4; j < side - 4; ++j)
            if (qr.getModule(i - 4, j - 4))
                img.setPixel(i, j, qRgb(0, 0, 0));
    QBuffer buf;
    buf.open(QIODevice::WriteOnly);
    img.save(&buf, "PNG");
    return "data:image/png;base64," + QString::fromLatin1(buf.data().toBase64());
}
QString failure(QString step, int status, const Json &obj = {}) {
    QString why;
    switch (status) {
    case 0: why = obj["detail"].toString("Could not reach the sync service. Check your connection."); break;
    case -12002: why = "Connection timed out. Check your network and try again."; break;
    case -12007: why = "Could not resolve the sync server address."; break;
    case -12029: case -12030: why = "Connection to the sync server was lost."; break;
    case -12175: why = "Secure connection failed. Check the system clock and certificates."; break;
    case 101: why = "The pairing connection closed. Check the other device or start again."; break;
    case 401: case 403: why = "Access denied by the sync service."; break;
    case 409: why = step == "Add device" ? "The group already has 10 devices. Unlink one first."
                                        : "Code expired, already used or unavailable. Start again."; break;
    case 410: why = "The pairing code expired. Start again."; break;
    case 429: why = "Too many requests. Wait one minute and try again."; break;
    default:
        if (status < 0) return QString("%1 failed (Windows network error %2).").arg(step).arg(-status);
        why = "The sync service rejected the request. Try again.";
    }
    QString code;
    if (status > 101) code = QString(" (HTTP %1)").arg(status);
    if (status < 0) code = QString(" (Windows %1)").arg(-status);
    return step + " failed" + code + ": " + why;
}

bool validId(QString s) {
    static const QRegularExpression id("^[a-f0-9]{64}$");
    return id.match(s).hasMatch();
}
} // namespace

DeviceSync::DeviceSync(UserStore *u, BookmarkManager *b, VLCPlayer *v, QObject *parent)
    : QObject(parent), store(u), bookmarks(b), player(v) {
    file = QFileInfo(store->m_historyPath).absolutePath() + "/devices.dat";
    for (auto timer : {&debounce, &retry, &reconnect, &expiry})
        timer->setSingleShot(true);
    connect(&expiry, &QTimer::timeout, this, [this] { finishPair("Code expired. Create a new one."); });
    connect(&debounce, &QTimer::timeout, this, &DeviceSync::syncNow);
    connect(&retry, &QTimer::timeout, this, &DeviceSync::syncNow);
    connect(&reconnect, &QTimer::timeout, this, &DeviceSync::connectEvents);
    connect(store, &UserStore::syncRequested, this, &DeviceSync::schedule);
    connect(bookmarks, &BookmarkManager::revisionChanged, this, [this] {
        if (!applying)
            schedule();
    });
    connect(player, &VLCPlayer::aboutToStop, this, &DeviceSync::schedule);
    connect(player, &VLCPlayer::stateChanged, this, [this] {
        const auto state = player->state();
        if (state == "Paused" || state == "Stopped" || state == "Ended" || state == "Error")
            schedule();
    });
    connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, this, &DeviceSync::shutdown);
    QFile f(file);
    if (!f.exists()) {
        info = "Sync is off";
        return;
    }
    if (!f.open(QIODevice::ReadOnly)) {
        info = "Unable to open sync data.";
        return;
    }
    auto obj = QJsonDocument::fromJson(protect(f.readAll(), false)).object();
    key = QByteArray::fromHex(obj["key"].toString().toLatin1());
    token = obj["token"].toString();
    if (key.size() != 32 || !validId(token) || !validId(obj["room"].toString())) {
        info = "FLUX could not unlock the saved link. Pair again.";
        return;
    }
    room = obj["room"].toString();
    cursor = obj["cursor"].toInteger();
    pending = obj["pending"].toObject();
    seen = obj["seen"].toObject();
    members = obj["members"].toArray().toVariantList();
    info = "Connecting…";
}

DeviceSync::~DeviceSync() {
    stopSocket(events);
    stopSocket(pairing);
}
QString DeviceSync::deviceId() const { return hex(hash(token.toLatin1())); }
void DeviceSync::show(QString message) {
    info = message;
    emit changed();
}
bool DeviceSync::persist() {
    if (!linked())
        return false;
    auto data = protect(bytes({{"key", hex(key)},
                               {"room", room},
                               {"token", token},
                               {"cursor", cursor},
                               {"pending", pending},
                               {"seen", seen},
                               {"members", QJsonArray::fromVariantList(members)}}),
                        true);
    QSaveFile f(file);
    if (!data.isEmpty() && f.open(QIODevice::WriteOnly)
#ifndef Q_OS_WIN
        && f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner)
#endif
        && f.write(data) == data.size() && f.commit())
        return true;
    show("Unable to save sync data on this PC.");
    return false;
}
void DeviceSync::post(QString route, Json body, Callback done) {
    QNetworkRequest req(QUrl(QString("https://%1/v1/%2").arg(DeviceSocket::host, route)));
    // Qt 6.8 can fail on the second request to this endpoint with an
    // HTTP/2 compression-context error. Keep TLS and use HTTP/1.1 for Sync.
    req.setAttribute(QNetworkRequest::Http2AllowedAttribute, false);
    req.setHeader(QNetworkRequest::UserAgentHeader, "FLUX Sync/1");
    req.setTransferTimeout(18000);
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    req.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
    req.setRawHeader("X-Room", room.toLatin1());
    req.setRawHeader("Authorization", "Bearer " + token.toLatin1());
    auto reply = net.post(req, bytes(body));
    connect(reply, &QNetworkReply::finished, this, [this, reply, done, g = generation] {
        reply->deleteLater();
        if (g != generation)
            return;
        int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const auto response = reply->readAll();
        auto obj = QJsonDocument::fromJson(response).object();
        if (!status) obj["detail"] = reply->errorString();
        else if (status == 200 && obj.isEmpty()) {
            status = 0;
            obj["detail"] = "Invalid response from the sync service.";
        }
        if (status == 403 && obj.value("revoked").toBool()) {
            reset();
            show("Device unlinked. Local data kept.");
            return;
        }
        done(status, obj);
    });
}
void DeviceSync::stopSocket(QPointer<DeviceSocket> &s) {
    if (s) {
        s->disconnect(this);
        s->cancel();
        s = nullptr;
    }
}
void DeviceSync::reset() {
    ++generation;
    stopSocket(events);
    debounce.stop();
    retry.stop();
    reconnect.stop();
    room.clear();
    key.clear();
    token.clear();
    members.clear();
    pending = {};
    seen = {};
    cursor = 0;
    creating = sending = again = provisional = false;
    QFile::remove(file);
    finishPair("Sync is off. Local data kept.");
}
void DeviceSync::unlinkDevice(QString id) {
    if (!linked() || busy() || !validId(id))
        return;
    post("remove", {{"id", id}}, [this, id](int status, Json obj) {
        if (status != 200) {
            show(failure("Remove device", status, obj));
            return;
        }
        if (id == deviceId()) {
            reset();
            return;
        }
        members = obj["members"].toArray().toVariantList();
        if (persist())
            show("Device unlinked.");
    });
}
void DeviceSync::copyCode() {
    if (owner && busy() && !image.isEmpty() && fingerprint.isEmpty() && pin.size() == 10)
        QGuiApplication::clipboard()->setText(pin);
}

void DeviceSync::pasteQr() {
    if (busy() || linked())
        return;
    auto img = QGuiApplication::clipboard()->image();
    if (img.isNull()) {
        show("Copy a picture of the pairing QR code first.");
        return;
    }
    if (img.width() > 1600 || img.height() > 1600)
        img = img.scaled(1600, 1600, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    img = img.convertToFormat(QImage::Format_Grayscale8);
    std::unique_ptr<quirc, decltype(&quirc_destroy)> reader(quirc_new(), quirc_destroy);
    if (!reader || quirc_resize(reader.get(), img.width(), img.height())) {
        show("Cannot read this image.");
        return;
    }
    auto pixels = quirc_begin(reader.get(), nullptr, nullptr);
    for (int y = 0; y < img.height(); ++y)
        memcpy(pixels + y * img.width(), img.constScanLine(y), img.width());
    quirc_end(reader.get());
    if (quirc_count(reader.get()) == 1) {
        quirc_code qr{};
        quirc_data data{};
        quirc_extract(reader.get(), 0, &qr);
        if (quirc_decode(&qr, &data) == QUIRC_SUCCESS) {
            const auto payload = QString::fromLatin1(reinterpret_cast<char *>(data.payload), data.payload_len);
            static const QRegularExpression pattern(R"(\A(?:flux://sync/pair\?code=)?([0-9]{10})\z)");
            const auto match = pattern.match(payload);
            if (match.hasMatch()) {
                link(match.captured(1));
                return;
            }
        }
    }
    show("Copy a clear image of one FLUX pairing code.");
}
void DeviceSync::link(QString input) {
    if (busy() || (!input.isEmpty() && linked()))
        return;
    owner = input.isEmpty();
    if (!owner && !QRegularExpression("^[0-9]{10}$").match(input).hasMatch()) {
        show("Enter all 10 digits.");
        return;
    }
#ifndef Q_OS_WIN
    if (localSyncKey(true).isEmpty()) {
        show("Unable to access the private sync key. Check your app data folder permissions.");
        return;
    }
#endif
    pin = input;
    if (owner)
        for (int i = 0; i < 10; i++)
            pin += QString::number(QRandomGenerator::system()->bounded(10));
    secret = randomBytes(32);
    if (!linked())
        token = hex(randomBytes(32));
    if (!owner || linked()) {
        openPair();
        return;
    }
    creating = provisional = true;
    room = hex(hash("flux:" + token.toLatin1()));
    key = randomBytes(32);
    show("Creating a private group…");
    post("create", {}, [this](int status, Json obj) {
        creating = false;
        if (status != 200) {
            reset();
            show(failure("Create group", status, obj));
            return;
        }
        openPair();
    });
}
void DeviceSync::openPair() {
    QByteArray pub(32, 0);
    crypto_x25519_public_key(ptr(pub), ptr(secret));
    auto s = new DeviceSocket(owner ? "/v1/pair/host" : "/v1/pair/join",
                              "X-Room: " + pin + "\r\nX-Public: " + hex(pub) +
                                  "\r\nX-Device: " + deviceId() + "\r\n");
    pairing = s;
    connect(s, &DeviceSocket::message, this, [this, s](QByteArray b) {
        if (pairing == s)
            pairMessage(b);
    });
    connect(s, &DeviceSocket::disconnected, this, [this, s](int status) {
        if (pairing == s)
            finishPair(failure("Pairing connection", status));
    });
    expiry.start(300000);
    show("Connecting devices…");
    s->start();
}
void DeviceSync::finishPair(QString message) {
    stopSocket(pairing);
    expiry.stop();
    if (provisional) {
        provisional = false;
        room.clear();
        key.clear();
        token.clear();
    }
    pin.clear();
    image.clear();
    fingerprint.clear();
    secret.clear();
    shared.clear();
    peer.clear();
    approving = false;
    owner = false;
    show(message);
}
void DeviceSync::cancelPair() {
    if (creating) {
        ++generation;
        creating = false;
    }
    if (!owner || !approving)
        finishPair("Pairing cancelled.");
}
void DeviceSync::pairMessage(QByteArray data) {
    if (data == "ready" && owner) {
        image = qrImage(pin);
        show("Code valid for five minutes.");
        return;
    }
    if (data == "sent" && owner && approving) {
        finishPair("Device linked.");
        if (events)
            syncNow();
        else
            connectEvents();
        return;
    }
    if (!shared.isEmpty()) {
        if (owner) {
            if (!approving && data == "confirmed")
                sendInvitation();
            return;
        }
        if (!approving) {
            finishPair("Unexpected invitation.");
            return;
        }
        auto obj = unseal(shared, pin.toLatin1(), data);
        auto k = QByteArray::fromHex(obj["key"].toString().toLatin1());
        if (k.size() != 32 || !validId(obj["room"].toString())) {
            finishPair("Could not verify the encrypted invitation. Start with a new code.");
            return;
        }
        room = obj["room"].toString();
        key = k;
        finishPair("Device linked.");
        if (persist())
            connectEvents();
        return;
    }
    auto obj = QJsonDocument::fromJson(data).object();
    peer = obj["id"].toString();
    auto pub = QByteArray::fromHex(obj["pub"].toString().toLatin1());
    if (pub.size() != 32 || !validId(peer)) {
        finishPair("Invalid peer.");
        return;
    }
    QByteArray raw(32, 0), own(32, 0);
    crypto_x25519_public_key(ptr(own), ptr(secret));
    crypto_x25519(ptr(raw), ptr(secret), ptr(pub));
    if (raw == QByteArray(32, 0)) {
        finishPair("Invalid peer.");
        return;
    }
    auto context = pin.toLatin1() + (owner ? own + pub : pub + own) +
                   (owner ? deviceId() + peer : peer + deviceId()).toLatin1();
    shared = hash("FLUX/link/v1" + raw + context);
    fingerprint = hex(hash("compare" + shared)).left(12).toUpper();
    fingerprint.insert(8, " ").insert(4, " ");
    show(owner ? "Confirm once on the joining device. Cancel if the codes differ."
               : "Confirm only if both screens match.");
}
void DeviceSync::approve() {
    if (!canConfirm() || !pairing)
        return;
    approving = true;
    pairing->sendPayload("confirmed");
    show("Waiting for the invitation…");
}
void DeviceSync::sendInvitation() {
    approving = true;
    show("Linking device…");
    post("add", {{"id", peer}}, [this, s = pairing](int status, Json obj) {
        if (!s || pairing != s)
            return;
        if (status != 200) {
            finishPair(failure("Add device", status, obj));
            return;
        }
        members = obj["members"].toArray().toVariantList();
        provisional = false;
        if (!persist()) {
            finishPair("Unable to save the link on this PC.");
            return;
        }
        s->sendPayload(seal(shared, pin.toLatin1(), {{"room", room}, {"key", hex(key)}}));
    });
}

namespace {
bool remoteUrl(QString url) {
    QUrl u(url);
    return u.isValid() && !u.host().isEmpty() && u.userInfo().isEmpty() &&
           (u.scheme() == "https" || u.scheme() == "http");
}
QString recordKey(const QByteArray &key, QString kind, QString url) {
    auto normalized = QUrl::fromPercentEncoding(url.toUtf8());
    while (normalized.endsWith('/'))
        normalized.chop(1);
    return hex(QMessageAuthenticationCode::hash((kind + ":" + normalized).toUtf8(), key,
                                                QCryptographicHash::Sha256));
}
QByteArray associated(QString k, qint64 t) { return k.toLatin1() + ":" + QByteArray::number(t); }
} // namespace

// Only reuse progress across mirrors for a specific episode or a movie with a year.
// File paths, folder names and ambiguous standalone titles never qualify.
QString DeviceSync::matchingHistoryUrl(const QString &url, const QString &title) const {
    if (!linked() || !remoteUrl(url) || store->m_history.contains(UserStore::keyFor(url)))
        return {};
    const auto identity = [](const QString &url, const QString &title) {
        static const QRegularExpression episode(R"(\bS\d{2,3}E\d{2,3}$)",
                                                QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression year(R"(\b(?:19|20)\d{2}\b)");
        static const QRegularExpression separators(R"([^\p{L}\p{N}]+)");
        QString name = MediaTitle::display(title, url, false, true).toCaseFolded();
        if (!episode.match(name).hasMatch() && !year.match(name).hasMatch())
            return QString();
        return name.replace(separators, " ").simplified();
    };
    auto target = identity(url, title);
    if (target.isEmpty())
        target = identity(url, QUrl(url).fileName());
    if (target.isEmpty())
        return {};
    QString match;
    qint64 latest = 0;
    for (const auto &e : std::as_const(store->m_history)) {
        if (e.lastPlayed > latest && remoteUrl(e.url) && identity(e.url, e.title) == target) {
            latest = e.lastPlayed;
            match = e.url;
        }
    }
    return match;
}

void DeviceSync::collect() {
    // The local stores are the durable source. Compare snapshots only on sync events.
    QSet<QString> present;
    auto stage = [&](Json obj, qint64 when, bool removed = false) {
        auto url = obj["url"].toString(), kind = obj["type"].toString();
        if (!remoteUrl(url))
            return;
        QString k = recordKey(key, kind, url);
        present.insert(k);
        const auto old = seen.value(k).toObject();
        auto digest = hex(hash(bytes(obj)));
        if (old["digest"].toString() == digest)
            return;
        const auto previous = old["t"].toInteger();
        qint64 t = old.isEmpty() ? qMax<qint64>(1, when) : qMax(when, previous + 1);
        if (!old.isEmpty() && when <= previous)
            t = qMax(t, now());
        if (removed)
            obj["deleted"] = true;
        auto ciphertext = seal(key, associated(k, t), obj);
        if (ciphertext.size() > 18000) {
            show("One record exceeds the sync size limit.");
            return;
        }
        seen[k] = Json{{"type", kind}, {"url", url}, {"digest", digest}, {"t", t}, {"deleted", removed}};
        pending[k] = Json{{"k", k}, {"t", t}, {"data", QString::fromLatin1(ciphertext)}};
    };
    for (const auto &e : std::as_const(store->m_history)) {
        stage({{"type", "history"},
               {"url", e.url},
               {"title", e.title},
               {"position", e.positionMs},
               {"duration", e.durationMs},
               {"played", e.lastPlayed}},
              e.lastPlayed);
    }
    for (const auto &e : bookmarks->m_entries) {
        stage({{"type", "bookmark"},
               {"url", e.url},
               {"title", e.title},
               {"folder", e.isFolder},
               {"size", e.formattedSize},
               {"extension", e.extension},
               {"library", e.libraryName},
               {"path", e.parentPath},
               {"group", e.group},
               {"added", e.addedAt}},
              e.addedAt);
    }
    for (const auto &k : seen.keys()) {
        auto old = seen.value(k).toObject();
        if (!present.contains(k) && !old["deleted"].toBool())
            stage({{"type", old["type"]}, {"url", old["url"]}}, now(), true);
    }
}

bool DeviceSync::apply(const Json &row, bool &marks) {
    auto k = row["k"].toString();
    auto t = row["t"].toInteger();
    Json old = seen.value(k).toObject();
    if (t <= old["t"].toInteger())
        return true;
    const Json obj = unseal(key, associated(k, t), row["data"].toString().toLatin1());
    auto url = obj["url"].toString(), kind = obj["type"].toString();
    if (!remoteUrl(url) || recordKey(key, kind, url) != k)
        return false;
    const bool deleted = obj["deleted"].toBool();
    if (kind == "history") {
        auto local = UserStore::keyFor(url);
        if (deleted)
            store->m_history.remove(local);
        else {
            UserStore::HistoryEntry e;
            e.url = url;
            e.title = obj["title"].toString();
            e.positionMs = obj["position"].toInteger();
            e.durationMs = obj["duration"].toInteger();
            e.lastPlayed = obj["played"].toInteger();
            store->m_history.insert(local, e);
            if (local == store->m_currentKey && !player->isPlaying())
                store->m_syncedWhilePaused = true;
        }
        store->m_dirty = true;
    } else if (kind == "bookmark") {
        if (!marks) {
            bookmarks->beginResetModel();
            marks = true;
        }
        auto local = BookmarkManager::keyFor(url);
        auto &list = bookmarks->m_entries;
        std::erase_if(list, [&](const auto &e) { return BookmarkManager::keyFor(e.url) == local; });
        bookmarks->m_keys.remove(local);
        if (!deleted) {
            BookmarkManager::Entry e;
            e.url = url;
            e.title = obj["title"].toString();
            e.isFolder = obj["folder"].toBool();
            e.formattedSize = obj["size"].toString();
            e.extension = obj["extension"].toString();
            e.libraryName = obj["library"].toString();
            e.parentPath = obj["path"].toString();
            e.group = obj["group"].toString();
            e.addedAt = obj["added"].toInteger();
            e.rawHref = QUrl(url).path(QUrl::FullyEncoded);
            e.posterUrl = store->posterFor(e.url, e.title, e.isFolder);
            list.push_back(e);
            bookmarks->m_keys.insert(local);
        }
    } else
        return false;
    pending.remove(k);
    seen[k] = Json{
        {"type", kind}, {"url", url}, {"digest", hex(hash(bytes(obj)))}, {"t", t}, {"deleted", deleted}};
    return true;
}

void DeviceSync::schedule() {
    if (linked() && !creating && !applying)
        debounce.start(650);
}
void DeviceSync::syncNow() {
    if (!linked() || creating || applying)
        return;
    debounce.stop();
    if (sending) {
        again = true;
        return;
    }
    retry.stop();
    collect();
    if (!persist())
        return;
    QJsonArray batch;
    for (auto it = pending.constBegin(); it != pending.constEnd() && batch.size() < 25; ++it)
        batch.append(it.value());
    sending = true;
    if (!busy())
        show("Syncing…");
    post("sync", {{"since", cursor}, {"rows", batch}}, [this, batch](int status, Json obj) {
        sending = false;
        if (status != 200 || !obj["rows"].isArray()) {
            if (status == 200) {
                status = 0;
                obj["detail"] = "Missing records in the sync response.";
            }
            if (!busy())
                show(failure("Sync", status, obj) + " Changes saved on this PC.");
            if (foreground) {
                retry.start(status == 429 ? 60000 : retrySeconds * 1000);
                retrySeconds = qMin(300, retrySeconds * 2);
            }
            return;
        }
        retrySeconds = 2;
        members = obj["members"].toArray().toVariantList();
        // An edit during the request supersedes its in-flight copy.
        collect();
        for (auto val : batch) {
            auto k = val.toObject()["k"].toString();
            if (pending.value(k) == val)
                pending.remove(k);
        }
        applying = true;
        bool history = false, marks = false, valid = true;
        for (auto val : obj["rows"].toArray()) {
            auto row = val.toObject();
            auto k = row["k"].toString();
            if (row["t"].toInteger() > seen.value(k).toObject()["t"].toInteger()) {
                if (!apply(row, marks)) {
                    valid = false;
                    break;
                }
                if (seen.value(k).toObject()["type"].toString() == "history")
                    history = true;
            }
            cursor = row["rev"].toInteger();
        }
        if (marks) {
            auto &list = bookmarks->m_entries;
            std::stable_sort(list.begin(), list.end(),
                             [](const auto &a, const auto &b) { return a.addedAt > b.addedAt; });
            bookmarks->endResetModel();
            bookmarks->changed();
            bookmarks->flush();
        }
        if (history) {
            store->writeHistory();
            ++store->m_revision;
            emit store->historyChanged();
        }
        applying = false;
        if (!persist())
            return;
        if (!valid) {
            show("Could not verify a synced record.");
            return;
        }
        if (again || !pending.isEmpty() || obj["more"].toBool()) {
            again = false;
            QTimer::singleShot(0, this, &DeviceSync::syncNow);
        } else if (!busy())
            show("Last synced at " + QTime::currentTime().toString("HH:mm"));
        else
            emit changed();
    });
}
void DeviceSync::connectEvents() {
    if (!foreground || !linked() || creating || events)
        return;
    reconnect.stop();
    auto s =
        new DeviceSocket("/v1/events", "X-Room: " + room + "\r\nAuthorization: Bearer " + token + "\r\n");
    events = s;
    connect(s, &DeviceSocket::message, this, [this, s](QByteArray message) {
        if (events == s && (message == "ready" || message == "changed"))
            syncNow();
    });
    connect(s, &DeviceSocket::disconnected, this, [this, s](int status) {
        if (events != s)
            return;
        events = nullptr;
        if (status == 403) {
            syncNow();
            reconnect.start(60000);
            return;
        }
        if (foreground && linked()) {
            if (!busy())
                show("Reconnecting…");
            reconnect.start(status == 429 ? 60000 : 15000);
            if (!retry.isActive() && retrySeconds == 2)
                syncNow();
        }
    });
    s->start();
}
void DeviceSync::setForeground(bool visible) {
    if (visible == foreground)
        return;
    foreground = visible;
    if (visible)
        connectEvents();
    else {
        stopSocket(events);
        reconnect.stop();
        retry.stop();
        if (busy())
            cancelPair();
        if (linked() && !creating) {
            if (player->isPlaying())
                store->checkpoint(false);
            syncNow();
        }
    }
}
void DeviceSync::shutdown() {
    if (!linked() || creating)
        return;
    foreground = false;
    stopSocket(events);
    stopSocket(pairing);
    retry.stop();
    reconnect.stop();
    collect();
    persist();
    if (!sending && pending.isEmpty())
        return;
    syncNow();
    // Limit shutdown latency. Unacknowledged changes survive in the encrypted journal.
    QEventLoop loop;
    QTimer::singleShot(1200, &loop, &QEventLoop::quit);
    connect(this, &DeviceSync::changed, &loop, [this, &loop] {
        if (!sending && !again && pending.isEmpty())
            loop.quit();
    });
    loop.exec(QEventLoop::ExcludeUserInputEvents);
}
} // namespace Flux
