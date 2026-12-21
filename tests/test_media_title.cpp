#include "../src/core/MediaTitle.h"
#include <QDebug>

int main() {
    struct Case {
        QString title, expected;
        bool folder = false, enabled = true;
        QString source, detail;
    };
    const Case cases[] = {
        {"Film.Name.(2020).Dual.Audio.1080p.WEB-DL.mkv", "Film Name (2020)"},
        {"Film%20Name%202021%20REMASTERED%20720p.mp4", "Film Name 2021"},
        {"[Group] Film_Name NF WEB-DL.mkv", "Film Name"},
        {"Show (TV Series 2016-2020)", "Show (2016)", true},
        {"Season_02", "Season 2", true},
        {"S02.mkv", "S02"},
        {"My.Show.S1E2.1080p.mkv", "My Show \u00b7 S01E02"},
        {"Show (2019) 3x123.avi", "Show \u00b7 S03E123"},
        {"E04.mkv", "My Show \u00b7 S02E04", false, true, "file:///My.Show/Season%2002/E04.mkv"},
        {"Show.Episode.3.mp4", "Show \u00b7 S01E03", false, true, {}, "S1"},
        {"E04.mkv", "E04", false, true, "file:///Downloads/S02/E04.mkv"},
        {"Show.E01.mkv", "Show.E01"},
        {"Show.S01E02-E03.mkv", "Show.S01E02-E03"},
        {"Show.S01E02-03.mkv", "Show.S01E02-03"},
        {"Show.S01E02a.mkv", "Show.S01E02a"},
        {"A.B.C.mkv", "A.B.C"},
        {"A.B.C", "A B C", true},
        {"Movie.1080p.MKV", "Movie.1080p", false, false},
        {"Show.S02E04.mp4", "Show.S02E04", false, false},
        {"Season_02", "Season_02", true, false},
    };
    int failures = 0;
    for (const auto &c : cases) {
        const auto actual = Flux::MediaTitle::display(c.title, c.source, c.folder, c.enabled, c.detail);
        if (actual != c.expected) {
            qWarning() << c.title << "expected" << c.expected << "got" << actual;
            ++failures;
        }
    }
    return failures;
}
