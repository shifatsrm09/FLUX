#pragma once

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QRegularExpression>
#include <functional>

namespace Flux {

// One active lookup per player. A new source invalidates any previous reply.
class StreamSize {
    QNetworkAccessManager network;
    QNetworkReply *current = nullptr;

    void request(const QUrl &url, bool range, std::function<void(qint64)> resolved) {
        QNetworkRequest req(url);
        req.setTransferTimeout(6000);
        req.setRawHeader("Accept-Encoding", "identity");
        if (range) req.setRawHeader("Range", "bytes=0-0");
        auto *reply = range ? network.get(req) : network.head(req);
        current = reply;
        // Some mirrors ignore Range and start sending the entire movie.
        if (range) {
            reply->setReadBufferSize(1024);
            QObject::connect(reply, &QNetworkReply::metaDataChanged, reply, [reply] {
                const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
                if (status == 200 || status == 206) reply->abort();
            });
        }
        QObject::connect(reply, &QNetworkReply::finished, &network, [this, reply, url, range, resolved] {
            reply->deleteLater();
            if (current != reply) return;
            current = nullptr;
            const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            const auto type = reply->rawHeader("Content-Type").toLower();
            qint64 bytes = 0;
            if (!type.startsWith("text/") && !type.startsWith("application/json")) {
                if (status == 200) {
                    bytes = reply->rawHeader("Content-Length").toLongLong();
                } else if (status == 206) {
                    // Content-Length here describes only the requested fragment.
                    static const QRegularExpression total(QStringLiteral("^bytes +[0-9]+-[0-9]+/([0-9]+)$"),
                                                          QRegularExpression::CaseInsensitiveOption);
                    bytes = total.match(QString::fromLatin1(reply->rawHeader("Content-Range").trimmed()))
                                .captured(1).toLongLong();
                }
            }
            if (bytes > 0) resolved(bytes);
            else if (!range) request(url, true, resolved);
        });
    }

public:
    void cancel() {
        auto *reply = current;
        current = nullptr;
        if (reply) reply->abort();
    }

    void lookup(const QUrl &url, std::function<void(qint64)> resolved) {
        cancel();
        if (url.scheme() == "http" || url.scheme() == "https")
            request(url, false, resolved);
    }
};
}
