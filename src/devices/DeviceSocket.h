#pragma once
#include <QByteArray>
#include <QString>
#ifdef Q_OS_WIN
#include <QThread>
#include <QMutex>
#else
#include <QWebSocket>
#include <QTimer>
#endif

namespace Flux {
#ifdef Q_OS_WIN
// WinHTTP uses blocking receives on a worker thread.
class DeviceSocket final : public QThread {
#else
// QWebSocket uses the Qt event loop for non-blocking TLS and WebSocket I/O.
class DeviceSocket final : public QObject {
#endif
    Q_OBJECT
public:
    static constexpr auto host = "flux-sync.flux-desktop.workers.dev";
    DeviceSocket(QString path, QString headers);
#ifndef Q_OS_WIN
    void start();
#endif
    void cancel();
    void sendPayload(QByteArray payload);
signals:
    void message(QByteArray data);
    void disconnected(int status);

private:
    QString path, headers;
#ifdef Q_OS_WIN
    void run() override;
    QMutex lock;
    void *socket = nullptr;
    bool cancelled = false;
#else
    void finish(int status);
    QWebSocket socket;
    QTimer handshake;
    bool finished = false;
#endif
};
} // namespace Flux
