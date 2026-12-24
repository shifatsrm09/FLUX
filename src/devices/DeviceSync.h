#pragma once
#include <QObject>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QTimer>
#include <QPointer>
#include <functional>
#include "DeviceSocket.h"

namespace Flux {
class UserStore;
class BookmarkManager;
class VLCPlayer;

class DeviceSync final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QString code READ code NOTIFY changed)
    Q_PROPERTY(QString check READ check NOTIFY changed)
    Q_PROPERTY(QString qr READ qr NOTIFY changed)
    Q_PROPERTY(bool canConfirm READ canConfirm NOTIFY changed)
    Q_PROPERTY(bool hosting READ hosting NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool linked READ linked NOTIFY changed)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
    Q_PROPERTY(QString deviceId READ deviceId NOTIFY changed)
public:
    DeviceSync(UserStore *, BookmarkManager *, VLCPlayer *, QObject *);
    ~DeviceSync() override;
    QString status() const { return info; }
    QString code() const { return pin; }
    QString check() const { return fingerprint; }
    QString qr() const { return image; }
    bool canConfirm() const { return !fingerprint.isEmpty() && !approving && (!owner || guestConfirmed); }
    bool hosting() const { return owner; }
    bool busy() const { return pairing || creating; }
    bool linked() const { return !room.isEmpty() && !provisional; }
    QVariantList devices() const { return members; }
    QString deviceId() const;
    Q_INVOKABLE void link(QString code);
    Q_INVOKABLE void copyCode();
    Q_INVOKABLE void pasteQr();
    Q_INVOKABLE QString matchingHistoryUrl(const QString &url, const QString &title) const;
    Q_INVOKABLE void cancelPair();
    Q_INVOKABLE void approve();
    Q_INVOKABLE void unlinkDevice(QString id);
    Q_INVOKABLE void syncNow();
    Q_INVOKABLE void setForeground(bool visible);
signals:
    void changed();

private:
    using Callback = std::function<void(int, QJsonObject)>;
    void post(QString route, QJsonObject body, Callback done);
    void show(QString message);
    void reset();
    void connectEvents();
    void openPair();
    void pairMessage(QByteArray);
    void finishPair(QString);
    void stopSocket(QPointer<DeviceSocket> &);
    bool persist();
    void collect();
    bool apply(const QJsonObject &, bool &marks);
    void schedule();
    void shutdown();
    UserStore *store;
    BookmarkManager *bookmarks;
    VLCPlayer *player;
    QString file, room, token, info, pin, fingerprint, image, peer;
    QByteArray key, secret, shared;
    QJsonObject seen, pending;
    QVariantList members;
    qint64 cursor = 0;
    int generation = 0, retrySeconds = 2;
    bool foreground = false, owner = false, creating = false, applying = false, sending = false,
         again = false, approving = false;
    bool provisional = false, guestConfirmed = false;
    QPointer<DeviceSocket> events, pairing;
    QNetworkAccessManager net;
    QTimer debounce, retry, reconnect, expiry;
};
} // namespace Flux
