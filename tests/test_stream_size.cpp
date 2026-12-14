#include "../src/media/StreamSize.h"
#include <QCoreApplication>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTimer>

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    QTcpServer server;
    if (!server.listen(QHostAddress::LocalHost)) return 1;
    const QString base = QStringLiteral("http://127.0.0.1:%1/").arg(server.serverPort());
    int requests = 0;
    QObject::connect(&server, &QTcpServer::newConnection, [&] {
        auto *socket = server.nextPendingConnection();
        QObject::connect(socket, &QTcpSocket::readyRead, socket, [&, socket] {
            if (!socket->peek(8192).contains("\r\n\r\n")) return;
            const auto req = socket->readAll();
            ++requests;
            QByteArray response;
            if (req.startsWith("HEAD /full "))
                response = "200 OK\r\nContent-Length: 6500000000";
            else if (req.startsWith("HEAD "))
                response = "405 Method Not Allowed\r\nContent-Length: 0";
            else if (!req.toLower().contains("range: bytes=0-0"))
                return app.exit(2);
            else if (req.startsWith("GET /unknown "))
                response = "206 Partial Content\r\nContent-Length: 1\r\nContent-Range: bytes 0-0/*";
            else if (req.startsWith("GET /partial "))
                response = "206 Partial Content\r\nContent-Length: 1\r\nContent-Range: bytes 0-0/7800000000";
            else
                response = "200 OK\r\nContent-Length: 123456789";
            socket->write("HTTP/1.1 " + response + "\r\nConnection: close\r\n\r\n");
            socket->disconnectFromHost();
            if (req.startsWith("GET /unknown "))
                QTimer::singleShot(150, [&] { app.exit(requests == 7 ? 0 : 7); });
        });
    });
    Flux::StreamSize probe;
    probe.lookup(QUrl(base + "full"), [&](qint64 size) {
        if (size != 6500000000LL) return app.exit(3);
        probe.lookup(QUrl(base + "partial"), [&](qint64 size) {
            if (size != 7800000000LL) return app.exit(4);
            probe.lookup(QUrl(base + "ignored"), [&](qint64 size) {
                if (size != 123456789 || requests != 5) return app.exit(5);
                probe.lookup(QUrl(base + "unknown"), [&](qint64) { app.exit(8); });
            });
        });
    });
    QTimer::singleShot(5000, [] { QCoreApplication::exit(6); });
    return app.exec();
}
