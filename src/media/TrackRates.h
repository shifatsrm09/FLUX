#pragma once
#include <QJsonArray>
#include <QJsonObject>
#include <QHash>
#include <QList>
#include <QStringList>

namespace Flux {
struct TrackRate {
    qint64 bps = 0;
    bool estimated = false;
};

struct TrackRates {
    QList<TrackRate> audio, video;

    static QString intervals(qint64 durationMs) {
        if (durationMs < 30000) return QStringLiteral("%+6");
        QStringList windows;
        for (int percent : {20, 50, 80})
            windows << QString::number(durationMs * percent / 100000.0, 'f', 3) + "%+3";
        return windows.join(',');
    }

    // Reserve 0.5% for container overhead and unreported subtitle data.
    // A remainder cannot identify an individual track in multi-video files.
    static TrackRate videoRate(TrackRate fallback, qint64 average, int videoCount,
                               const QList<TrackRate> &audioRates, qint64 subtitleBps) {
        if ((fallback.bps > 0 && !fallback.estimated) || videoCount != 1 || average <= 0)
            return fallback;
        qint64 remaining = average - average / 200 - subtitleBps;
        for (const auto &rate : audioRates) {
            if (rate.bps <= 0) return fallback;
            remaining -= rate.bps;
        }
        return remaining > 0 ? TrackRate{remaining, true} : fallback;
    }

    static TrackRates parse(const QJsonObject &json) {
        struct Sample {
            qint64 bytes = 0;
            double start = 0, end = 0, previousSeconds = 0;
        };
        QHash<int, Sample> samples;
        for (const auto &entry : json.value("packets").toArray()) {
            const auto packet = entry.toObject();
            bool ok = false;
            const double time = packet.value("pts_time").toString().toDouble(&ok);
            const auto bytes = packet.value("size").toString().toLongLong();
            if (!ok || bytes <= 0) continue;
            auto &sample = samples[packet.value("stream_index").toInt()];
            const double end = time + packet.value("duration_time").toString().toDouble();
            // Exclude seeks between sample windows from the elapsed time.
            if (sample.bytes && (time > sample.end + 1.0 || time < sample.start - 1.0)) {
                sample.previousSeconds += sample.end - sample.start;
                sample.start = sample.end = time;
            }
            sample.start = sample.bytes ? qMin(sample.start, time) : time;
            sample.end = sample.bytes ? qMax(sample.end, end) : end;
            sample.bytes += bytes;
        }
        TrackRates result;
        for (const auto &entry : json.value("streams").toArray()) {
            const auto stream = entry.toObject();
            const auto type = stream.value("codec_type").toString();
            if (type != "video" && type != "audio") continue;
            TrackRate rate;
            rate.bps = stream.value("bit_rate").toString().toLongLong();
            if (rate.bps <= 0)
                rate.bps = stream.value("tags").toObject().value("BPS").toString().toLongLong();
            const auto sample = samples.value(stream.value("index").toInt());
            const double seconds = sample.previousSeconds + sample.end - sample.start;
            if (rate.bps <= 0 && seconds >= 1.0) {
                rate.bps = qRound64(sample.bytes * 8.0 / seconds);
                rate.estimated = true;
            }
            (type == "video" ? result.video : result.audio).append(rate);
        }
        return result;
    }
};
}
