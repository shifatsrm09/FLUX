#include "DeviceSocket.h"
#include <QMutexLocker>
#ifdef Q_OS_WIN
#include <windows.h>
#include <winhttp.h>
#else
#include <QNetworkRequest>
#include <QRegularExpression>
#endif

namespace Flux {
#ifdef Q_OS_WIN
DeviceSocket::DeviceSocket(QString p, QString h) : path(p), headers(h) {
    connect(this, &QThread::finished, this, &QObject::deleteLater);
}

void DeviceSocket::cancel() {
    QMutexLocker guard(&lock);
    cancelled = true;
    if (socket) {
        WinHttpCloseHandle(socket);
        socket = nullptr;
    }
}

void DeviceSocket::sendPayload(QByteArray data) {
    QMutexLocker guard(&lock);
    if (socket && WinHttpWebSocketSend(socket, WINHTTP_WEB_SOCKET_UTF8_MESSAGE_BUFFER_TYPE, data.data(),
                                       DWORD(data.size())) != NO_ERROR) {
        WinHttpCloseHandle(socket);
        socket = nullptr;
    }
}

void DeviceSocket::run() {
    int status = 0;
    auto session = WinHttpOpen(L"FLUX Sync/1", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, WINHTTP_NO_PROXY_NAME,
                               WINHTTP_NO_PROXY_BYPASS, 0);
    if (session)
        WinHttpSetTimeouts(session, 8000, 8000, 8000, 12000);
    auto server = session ? WinHttpConnect(session, QString::fromLatin1(host).toStdWString().c_str(),
                                           INTERNET_DEFAULT_HTTPS_PORT, 0)
                          : nullptr;
    auto req =
        server ? WinHttpOpenRequest(server, L"GET", path.toStdWString().c_str(), nullptr,
                                    WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE)
               : nullptr;
    DWORD policy = WINHTTP_OPTION_REDIRECT_POLICY_NEVER;
    if (req && WinHttpSetOption(req, WINHTTP_OPTION_REDIRECT_POLICY, &policy, sizeof(policy)) &&
        WinHttpSetOption(req, WINHTTP_OPTION_UPGRADE_TO_WEB_SOCKET, nullptr, 0) &&
        WinHttpSendRequest(req, headers.toStdWString().c_str(), DWORD(-1), nullptr, 0, 0, 0) &&
        WinHttpReceiveResponse(req, nullptr)) {
        DWORD httpStatus = 0, len = sizeof(httpStatus);
        WinHttpQueryHeaders(req, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, nullptr, &httpStatus,
                            &len, nullptr);
        status = int(httpStatus);
        if (status == 101) {
            auto ws = WinHttpWebSocketCompleteUpgrade(req, 0);
            if (!ws) status = -int(GetLastError());
            if (ws) {
                {
                    QMutexLocker guard(&lock);
                    if (cancelled) {
                        WinHttpCloseHandle(ws);
                        ws = nullptr;
                    }
                    socket = ws;
                }
                QByteArray data;
                while (ws) {
                    char buf[2048];
                    DWORD n = 0;
                    WINHTTP_WEB_SOCKET_BUFFER_TYPE type;
                    const auto error = WinHttpWebSocketReceive(ws, buf, sizeof(buf), &n, &type);
                    if (error != NO_ERROR) {
                        status = -int(error);
                        break;
                    }
                    if (type == WINHTTP_WEB_SOCKET_CLOSE_BUFFER_TYPE) {
                        USHORT code = 0;
                        WinHttpWebSocketQueryCloseStatus(ws, &code, buf, sizeof(buf), &n);
                        if (code == 4003)
                            status = 403;
                        break;
                    }
                    data.append(buf, n);
                    if (data.size() > 4096)
                        break;
                    if (type == WINHTTP_WEB_SOCKET_UTF8_MESSAGE_BUFFER_TYPE) {
                        emit message(data);
                        data.clear();
                    }
                }
            }
        }
    }
    if (!status) status = -int(GetLastError());
    cancel();
    if (req)
        WinHttpCloseHandle(req);
    if (server)
        WinHttpCloseHandle(server);
    if (session)
        WinHttpCloseHandle(session);
    emit disconnected(status);
}
#else
DeviceSocket::DeviceSocket(QString p, QString h) : path(p), headers(h) {
    socket.setMaxAllowedIncomingFrameSize(4096);
    socket.setMaxAllowedIncomingMessageSize(4096);
    handshake.setSingleShot(true);
    connect(&handshake, &QTimer::timeout, this, [this] { finish(0); });
    connect(&socket, &QWebSocket::connected, &handshake, &QTimer::stop);
    connect(&socket, &QWebSocket::textMessageReceived, this, [this](const QString &text) {
        emit message(text.toUtf8());
    });
    connect(&socket, &QWebSocket::errorOccurred, this, [this](QAbstractSocket::SocketError) {
        // Qt exposes a failed HTTP upgrade's status only in the handshake diagnostic.
        static const QRegularExpression httpStatus(R"(\b(401|403|409|410|429)\b)");
        const int status = httpStatus.match(socket.errorString()).captured(1).toInt();
        finish(socket.closeCode() == 4003 ? 403 : status);
    });
    connect(&socket, &QWebSocket::disconnected, this, [this] {
        finish(socket.closeCode() == 4003 ? 403 : (handshake.isActive() ? 0 : 101));
    });
}

void DeviceSocket::start() {
    QNetworkRequest request(QUrl(QStringLiteral("wss://") + QString::fromLatin1(host) + path));
    for (const auto &line : headers.toUtf8().split('\n')) {
        const auto colon = line.indexOf(':');
        if (colon > 0)
            request.setRawHeader(line.left(colon), line.mid(colon + 1).trimmed());
    }
    handshake.start(16000);
    socket.open(request);
}

void DeviceSocket::sendPayload(QByteArray data) {
    if (!finished && socket.sendTextMessage(QString::fromUtf8(data)) < 0)
        finish(0);
}

void DeviceSocket::finish(int status) {
    if (finished) return;
    finished = true;
    handshake.stop();
    socket.disconnect(this);
    socket.abort();
    emit disconnected(status);
    deleteLater();
}

void DeviceSocket::cancel() {
    finish(0);
}
#endif
} // namespace Flux
