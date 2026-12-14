#include "../src/media/TrackRates.h"
#include <QJsonDocument>
#include <QFile>
#include <QDebug>
#include <cstdio>

int main(int argc, char **argv) {
    const auto data = QJsonDocument::fromJson(R"({
        "streams":[{"index":0,"codec_type":"video","tags":{"BPS":"4200000"}},
                   {"index":1,"codec_type":"audio","bit_rate":"128000"},
                   {"index":2,"codec_type":"audio"}],
        "packets":[{"stream_index":2,"size":"12000","pts_time":"0","duration_time":"1"},
                   {"stream_index":2,"size":"12000","pts_time":"30","duration_time":"1"},
                   {"stream_index":2,"size":"12000","pts_time":"60","duration_time":"1"}]
    })");
    const auto rates = Flux::TrackRates::parse(data.object());
    if (rates.video.value(0).bps != 4200000 || rates.video.value(0).estimated ||
        rates.audio.value(0).bps != 128000 || rates.audio.value(0).estimated ||
        rates.audio.value(1).bps != 96000 || !rates.audio.value(1).estimated) return 1;
    using Flux::TrackRates;
    const QList<Flux::TrackRate> dual{{128000, true}, {128000, true}};
    const Flux::TrackRate opening{77000, true};
    const auto movie = TrackRates::videoRate(opening, 2050000, 1, dual, 0);
    if (!movie.estimated || movie.bps != 1783750) return 4;
    if (TrackRates::videoRate({1800000, false}, 2050000, 1, dual, 0).bps != 1800000 ||
        TrackRates::videoRate(opening, 2050000, 2, dual, 0).bps != 77000 ||
        TrackRates::videoRate(opening, 2050000, 1, {{128000}, {}}, 0).bps != 77000 ||
        TrackRates::videoRate(opening, 2050000, 1, dual, 4000).bps != 1779750) return 5;
    if (TrackRates::intervals(8700000) != "1740.000%+3,4350.000%+3,6960.000%+3") return 6;
    for (int i = 1; i < argc; ++i) {
        QFile file(argv[i]);
        if (!file.open(QIODevice::ReadOnly)) return 2;
        const auto result = Flux::TrackRates::parse(QJsonDocument::fromJson(file.readAll()).object());
        const auto video = result.video.value(0), audio = result.audio.value(0);
        std::printf("%s: video %lld audio %lld\n", argv[i], video.bps, audio.bps);
        if (video.bps <= 0 || audio.bps <= 0) return 3;
    }
}
