#pragma once
#include <QThread>
#include <QMutex>
#include <QByteArray>

namespace Flux {
// A blocking WinHTTP receive lives on its own thread, never on the render/UI thread.
class DeviceSocket final : public QThread {
    Q_OBJECT
public:
    static constexpr auto host = "flux-sync.flux-desktop.workers.dev";
    DeviceSocket(QString path, QString headers);
    void cancel();
    void sendPayload(QByteArray payload);
signals:
    void message(QByteArray data);
    void disconnected(int status);

private:
    void run() override;
    QString path, headers;
    QMutex lock;
    void *socket = nullptr;
    bool cancelled = false;
};
} // namespace Flux
