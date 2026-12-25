#include "DeviceSocket.h"
#include <QMutexLocker>
#include <windows.h>
#include <winhttp.h>

namespace Flux {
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
} // namespace Flux
