#pragma once

#include <QRegularExpression>
#include <QUrl>
#include <QDir>

namespace Flux::MediaTitle {

// Display only. Keep the original filename for playback, storage and file operations.
inline QString display(const QString &title, const QString &source, bool folder,
                       bool enabled, const QString &detail = {}) {
    using Regex = QRegularExpression;
    constexpr auto unicode = Regex::UseUnicodePropertiesOption;
    static const Regex extension(R"(\.(?:mp4|mkv|avi|mov|webm|wmv|m4v|ts|mpg|mpeg|flv|m2ts|iso)$)", Regex::CaseInsensitiveOption);
    const auto fallback = [&] { return QString(title).remove(extension); };
    if (!enabled || title.isEmpty()) return fallback();

    QString raw = title;
    static const Regex malformed(R"(%(?![\da-fA-F]{2}))");
    if (title.contains('%') && !title.contains(malformed)) {
        const QString decoded = QUrl::fromPercentEncoding(title.toUtf8());
        if (!decoded.contains(QChar::ReplacementCharacter)) raw = decoded;
    }
    raw.remove(extension);
    static const Regex separators(R"([._\s]+)", unicode);
    const QString text = QString(raw).replace(separators, " ").trimmed();

    // Keep these patterns aligned with FLUX-iOS MediaTitle and EpisodePlaylist.
    static const Regex release(R"re((?i)(?:^|[\s\[\(\-])(?:(?:NF|AMZN|DSNP|HMAX|ATVP|HULU)\s+)?(?:\d{3,4}x\d{3,4}|(?:480|576|720|1080|1440|2160|4320)[pi]|[48]k\s+uhd|web[ -]?(?:dl|rip)|blu[ -]?ray|bd(?:rip|remux)|dvd(?:rip|scr)|hdtv|[xh][ .-]?26[45]|hevc|av1|hdr10\+?|(?:aac|ddp|dts|ac3)\s*\d\s*[01])(?=$|[\s\]\)\-]))re", unicode);
    static const Regex season(R"re((?i)^(?:season|s)[ ._:-]*(\d{1,2})(?![\p{L}\d]))re", unicode);
    static const Regex episode(R"re((?i)(?<![\p{L}\d])(?:(?:s(?:eason)?[ ._:-]*(\d{1,2})[ ._:-]*)?e(?:p(?:isode)?)?[ ._:-]*(\d{1,3})|(\d{1,2})x(\d{1,3}))(?!\d))re", unicode);
    static const Regex leading(R"(^\s*\[[^\]]+\]\s*)", unicode);
    static const Regex trailing(R"([\[(]\s*$)", unicode);
    static const Regex edges(R"(^[-\s\x{2013}\x{2014}|:]+|[-\s\x{2013}\x{2014}|:]+$)", unicode);
    static const Regex edition(R"re((?i)(\((?:19|20)\d{2}\)|\b(?:19|20)\d{2}(?=\s+\(?(?:REMASTERED|Dual Audio|EXTENDED)\b))\s+.+$)re", unicode);
    static const Regex meaningful(R"([\p{L}\p{N}])", unicode);
    const auto clean = [](QString s) { return s.remove(leading).remove(trailing).remove(edges); };
    const auto cleanRelease = [&](const QString &s) {
        const auto marker = release.match(s);
        if (!marker.hasMatch()) return s;
        return clean(s.left(marker.capturedStart())).replace(edition, "\\1");
    };
    const auto match = episode.match(text);
    if (match.hasMatch()) {
        static const Regex ambiguous(R"re((?i)^(?:\p{L}|\s*(?:-\s*\d+|[-+&]?\s*(?:s\d+)?e(?:p(?:isode)?)?[ :_-]*\d+)))re", unicode);
        if (text.mid(match.capturedEnd()).contains(ambiguous)) return fallback();
        const QStringList path = QUrl(QDir::fromNativeSeparators(source)).path().split('/', Qt::SkipEmptyParts);
        const QString parentSeason = season.match(path.value(path.size() - 2)).captured(1);
        QString number = match.captured(1);
        if (number.isEmpty()) number = match.captured(3);
        if (number.isEmpty()) number = season.match(detail).captured(1);
        if (number.isEmpty()) number = parentSeason;
        if (number.isEmpty()) return fallback();
        QString name = clean(cleanRelease(text.left(match.capturedStart())));
        if (name.isEmpty() && !parentSeason.isEmpty()) {
            static const Regex dots(R"([._]+)");
            name = clean(cleanRelease(path.value(path.size() - 3).replace(dots, " ")));
            static const Regex generic(R"((?i)^(documents|flux downloads|downloads)$)");
            if (name.contains(generic)) return fallback();
        }
        static const Regex year(R"re((?i)\s+\((?:TV Series\s*)?(?:19|20)\d{2}[^)]*\)$)re", unicode);
        name.remove(year);
        if (!name.contains(meaningful)) return fallback();
        const QString ep = match.captured(2).isEmpty() ? match.captured(4) : match.captured(2);
        return name + QStringLiteral(" \u00b7 S%1E%2").arg(number.toInt(), 2, 10, QChar('0')).arg(ep.toInt(), 2, 10, QChar('0'));
    }
    QString base = cleanRelease(text);
    static const Regex seasonOnly(R"((?i)^(?:season|s)\s*(\d{1,2})$)", unicode);
    const auto label = seasonOnly.match(base);
    if (folder && label.hasMatch()) return QStringLiteral("Season %1").arg(label.captured(1).toInt());
    static const Regex series(R"re((?i)\s+\((?:TV |Web )?(?:Mini[ -]?)?Series\s+((?:19|20)\d{2})[^)]*\)$)re", unicode);
    base.replace(series, " (\\1)");
    if ((base == text && (!folder || text == raw)) || !base.contains(meaningful)) return fallback();
    return base;
}

} // namespace Flux::MediaTitle
