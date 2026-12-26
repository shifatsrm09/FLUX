#include "Updater.h"
#include "Logger.h"
#include "Version.h"

#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <QVersionNumber>

namespace Flux {

namespace {

// Where releases are published. Release assets are expected to be named like
//   FLUX-0.0.4-Setup.exe            (installer)
//   FLUX-0.0.4-win64-portable.zip   (portable)
const char kLatestReleaseApi[] = "https://api.github.com/repos/shifatsrm09/FLUX/releases/latest";
const char kReleasesPage[]     = "https://github.com/shifatsrm09/FLUX/releases";

QVersionNumber parseVersion(const QString &text)
{
    QString t = text.trimmed();
    if (t.startsWith(QLatin1Char('v'), Qt::CaseInsensitive)) {
        t.remove(0, 1);
    }
    return QVersionNumber::fromString(t);   // "0.0.4-beta" -> 0.0.4
}

// PowerShell single-quoted literal for a filesystem path
QString psQuote(const QString &path)
{
    QString v = QDir::toNativeSeparators(path);
    v.replace(QLatin1Char('\''), QStringLiteral("''"));
    return QLatin1Char('\'') + v + QLatin1Char('\'');
}

QString humanSize(qint64 bytes)
{
    const double mb = double(bytes) / (1024.0 * 1024.0);
    return QString::number(mb, 'f', 1) + QStringLiteral(" MB");
}

} // namespace

Updater::Updater(QObject *parent)
    : QObject(parent)
{
    // An "Uninstall.exe" next to FLUX.exe means the NSIS installer put us here.
    // Anything else (a zip extracted somewhere) is a portable copy.
    const QString appDir = QCoreApplication::applicationDirPath();
    m_portable = !QFile::exists(QDir(appDir).filePath(QStringLiteral("Uninstall.exe")));

    m_network.setRedirectPolicy(QNetworkRequest::NoLessSafeRedirectPolicy);

    FLUX_LOG_INFO("Updater", QStringLiteral("FLUX %1 (%2 build)")
                                 .arg(QString::fromLatin1(FLUX_VERSION),
                                      m_portable ? QStringLiteral("portable") : QStringLiteral("installed")));

    // Leftovers from a previous update (installer, zip, extracted files)
    QTimer::singleShot(15000, this, [this]() {
        if (m_state != State::Downloading && m_state != State::Installing) {
            QDir(workDir()).removeRecursively();
        }
    });
}

Updater::~Updater()
{
    if (m_reply) {
        m_reply->disconnect(this);
        m_reply->abort();
    }
}

QString Updater::currentVersion() const
{
    return QString::fromLatin1(FLUX_VERSION);
}

QString Updater::stateName() const
{
    switch (m_state) {
    case State::Idle:        return QStringLiteral("idle");
    case State::Checking:    return QStringLiteral("checking");
    case State::UpToDate:    return QStringLiteral("upToDate");
    case State::Available:   return QStringLiteral("available");
    case State::Downloading: return QStringLiteral("downloading");
    case State::Installing:  return QStringLiteral("installing");
    case State::Error:       return QStringLiteral("error");
    }
    return QStringLiteral("idle");
}

QString Updater::progressText() const
{
    if (m_state != State::Downloading) {
        return QString();
    }
    if (m_total > 0) {
        return QStringLiteral("%1 of %2").arg(humanSize(m_received), humanSize(m_total));
    }
    return humanSize(m_received);
}

QString Updater::workDir() const
{
    return QDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation))
        .filePath(QStringLiteral("FLUX-update"));
}

bool Updater::isTrustedUrl(const QUrl &url)
{
    if (url.scheme() != QLatin1String("https")) {
        return false;
    }
    const QString host = url.host().toLower();
    return host == QLatin1String("github.com")
        || host.endsWith(QLatin1String(".github.com"))
        || host.endsWith(QLatin1String(".githubusercontent.com"));
}

void Updater::setState(State state)
{
    m_state = state;
    if (state != State::Error) {
        m_errorText.clear();
    }
    emit stateChanged();
}

void Updater::fail(const QString &message)
{
    FLUX_LOG_ERROR("Updater", message);
    if (m_file.isOpen()) {
        m_file.close();
    }
    m_errorText = message;
    m_state = State::Error;
    emit stateChanged();
}

void Updater::openReleasePage() const
{
    QDesktopServices::openUrl(QUrl(QString::fromLatin1(kReleasesPage)));
}

// ---- Checking ---------------------------------------------------------------

void Updater::checkForUpdates(bool silent)
{
    if (m_state == State::Checking || m_state == State::Downloading || m_state == State::Installing) {
        return;
    }

    m_hasUpdate = false;
    setState(State::Checking);

    QNetworkRequest request{QUrl(QString::fromLatin1(kLatestReleaseApi))};
    request.setRawHeader("Accept", "application/vnd.github+json");
    request.setRawHeader("X-GitHub-Api-Version", "2022-11-28");
    request.setHeader(QNetworkRequest::UserAgentHeader,
                      QByteArray("FLUX-Updater/") + FLUX_VERSION);
    request.setTransferTimeout(6000);

    QNetworkReply *reply = m_network.get(request);
    m_reply = reply;
    // End the request itself on timeout. Never leave a late result behind the main UI.
    QTimer::singleShot(12000, reply, [reply] {
        if (reply->isRunning()) reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, silent]() {
        onCheckFinished(reply, silent);
    });
}

void Updater::onCheckFinished(QNetworkReply *reply, bool silent)
{
    reply->deleteLater();
    if (m_state != State::Checking) {
        return;
    }

    if (reply->error() != QNetworkReply::NoError) {
        const QString detail = reply->error() == QNetworkReply::ContentNotFoundError
            ? QStringLiteral("no releases found")
            : reply->errorString();
        FLUX_LOG_WARN("Updater", "Update check failed: " + detail);
        // At Windows sign-in the network may not be ready for the first request.
        if (silent && !m_retriedAtLogin && !reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).isValid()
            && (QCoreApplication::arguments().contains(QStringLiteral("--autostart"))
                || QCoreApplication::arguments().contains(QStringLiteral("-autostart")))) {
            m_retriedAtLogin = true;
            QTimer::singleShot(2000, this, [this] {
                m_state = State::Idle; // Keep the splash in Checking across the retry.
                checkForUpdates(true);
            });
            return;
        }
        if (silent) {
            setState(State::Idle);
        } else {
            fail(QStringLiteral("Couldn't check for updates (%1).").arg(detail));
        }
        return;
    }

    const QJsonObject release = QJsonDocument::fromJson(reply->readAll()).object();
    const QString tag = release.value(QStringLiteral("tag_name")).toString();
    const QVersionNumber latest = parseVersion(tag);
    const QVersionNumber current = parseVersion(QString::fromLatin1(FLUX_VERSION));

    if (latest.isNull()) {
        if (silent) {
            setState(State::Idle);
        } else {
            fail(QStringLiteral("Couldn't read the latest version from GitHub."));
        }
        return;
    }

    FLUX_LOG_INFO("Updater", QStringLiteral("Latest release %1, running %2")
                                 .arg(latest.toString(), current.toString()));

    if (QVersionNumber::compare(latest, current) <= 0) {
        m_hasUpdate = false;
        setState(State::UpToDate);
        return;
    }

    // Pick the package that matches how this copy of FLUX is installed
    m_assetUrl.clear();
    m_assetName.clear();
    m_assetSize = 0;
    m_assetDigest.clear();

    const QString installer = QStringLiteral("FLUX-%1-Setup.exe").arg(latest.toString());
    const QJsonArray assets = release.value(QStringLiteral("assets")).toArray();
    for (const QJsonValue &value : assets) {
        const QJsonObject asset = value.toObject();
        const QString name = asset.value(QStringLiteral("name")).toString();
        const QString lower = name.toLower();

        const bool match = m_portable
            ? (lower.endsWith(QLatin1String(".zip")) && lower.contains(QLatin1String("portable")))
            : (name.compare(installer, Qt::CaseInsensitive) == 0);
        if (!match) {
            continue;
        }

        const QUrl url(asset.value(QStringLiteral("browser_download_url")).toString());
        if (!isTrustedUrl(url)) {
            continue;
        }
        m_assetUrl = url;
        m_assetName = name;
        m_assetSize = qint64(asset.value(QStringLiteral("size")).toDouble());
        m_assetDigest = asset.value(QStringLiteral("digest")).toString().toLower();
        break;
    }

    m_latestVersion = latest.toString();
    m_releaseNotes = release.value(QStringLiteral("body")).toString().replace(QStringLiteral("\r"), QString()).trimmed();
    m_releaseUrl = release.value(QStringLiteral("html_url")).toString();
    emit latestChanged();

    if (!m_assetUrl.isValid()) {
        // A newer release exists but it has no package for this build type
        m_hasUpdate = false;
        if (silent) {
            setState(State::Idle);
        } else {
            fail(QStringLiteral("Version %1 is out, but it has no %2 package yet.")
                     .arg(m_latestVersion,
                          m_portable ? QStringLiteral("portable") : QStringLiteral("installer")));
        }
        return;
    }

    m_hasUpdate = true;
    setState(State::Available);
}

// ---- Downloading ------------------------------------------------------------

void Updater::startUpdate()
{
    if (m_state != State::Available || !m_assetUrl.isValid()) {
        return;
    }

    // Fresh scratch folder for the package
    QDir dir(workDir());
    if (dir.exists() && !dir.removeRecursively()) {
        fail(QStringLiteral("Could not clear the previous update. Please retry."));
        return;
    }
    if (!QDir().mkpath(dir.path())) {
        fail(QStringLiteral("Couldn't create a temporary folder for the update."));
        return;
    }

    m_file.setFileName(dir.filePath(QFileInfo(m_assetName).fileName()));
    if (!m_file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        fail(QStringLiteral("Couldn't write the update file: %1").arg(m_file.errorString()));
        return;
    }

    m_hash.reset();
    m_received = 0;
    m_total = m_assetSize;
    m_progress = 0.0;
    setState(State::Downloading);
    emit progressChanged();

    QNetworkRequest request(m_assetUrl);
    request.setHeader(QNetworkRequest::UserAgentHeader, QByteArray("FLUX-Updater/") + FLUX_VERSION);
    request.setTransferTimeout(30000);   // gives up if the connection stalls for 30 s

    FLUX_LOG_INFO("Updater", "Downloading " + m_assetUrl.toString());

    QNetworkReply *reply = m_network.get(request);
    m_reply = reply;

    connect(reply, &QNetworkReply::readyRead, this, [this, reply]() {
        if (m_state != State::Downloading || !m_file.isOpen()) {
            return;
        }
        const QByteArray chunk = reply->readAll();
        if (m_file.write(chunk) != chunk.size()) {
            fail(QStringLiteral("Couldn't save the update (disk full?)."));
            reply->abort();
            return;
        }
        m_hash.addData(chunk);
    });

    connect(reply, &QNetworkReply::downloadProgress, this, [this](qint64 received, qint64 total) {
        m_received = received;
        if (total > 0) {
            m_total = total;
        }
        m_progress = m_total > 0 ? qBound(0.0, double(received) / double(m_total), 1.0) : 0.0;
        emit progressChanged();
    });

    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        onDownloadFinished(reply);
    });
}

void Updater::cancel()
{
    if (m_state != State::Downloading) {
        return;
    }
    m_state = State::Available;   // so the aborted reply is ignored in onDownloadFinished
    if (m_reply) {
        m_reply->abort();
    }
    if (m_file.isOpen()) {
        m_file.close();
    }
    QDir(workDir()).removeRecursively();
    m_received = 0;
    m_progress = 0.0;
    emit progressChanged();
    emit stateChanged();
}

void Updater::onDownloadFinished(QNetworkReply *reply)
{
    reply->deleteLater();
    if (m_state != State::Downloading) {
        return;   // cancelled or already failed
    }

    // Anything still buffered
    const QByteArray rest = reply->readAll();
    if (!rest.isEmpty() && m_file.isOpen()) {
        m_file.write(rest);
        m_hash.addData(rest);
    }
    const QString packagePath = m_file.fileName();
    m_file.close();

    if (reply->error() != QNetworkReply::NoError) {
        fail(QStringLiteral("Download failed: %1").arg(reply->errorString()));
        QFile::remove(packagePath);
        return;
    }

    // Integrity: size and (when GitHub provides one) SHA-256
    if (m_assetSize > 0 && QFileInfo(packagePath).size() != m_assetSize) {
        fail(QStringLiteral("The download was incomplete. Please try again."));
        QFile::remove(packagePath);
        return;
    }
    if (m_assetDigest.startsWith(QLatin1String("sha256:"))) {
        const QString expected = m_assetDigest.mid(7);
        const QString actual = QString::fromLatin1(m_hash.result().toHex());
        if (expected != actual) {
            fail(QStringLiteral("The downloaded file failed its integrity check."));
            QFile::remove(packagePath);
            return;
        }
        FLUX_LOG_INFO("Updater", "SHA-256 verified");
    }

    m_progress = 1.0;
    emit progressChanged();
    setState(State::Installing);

    if (!applyUpdate(packagePath)) {
        return;   // fail() already ran
    }

    // Keep the Qt splash alive until the independent installer window is painted.
    auto *handoff = new QTimer(this);
    const QString marker = QDir(workDir()).filePath(QStringLiteral("splash.ready"));
    connect(handoff, &QTimer::timeout, this, [this, handoff, marker, ticks = 0]() mutable {
        if (QFile::exists(marker)) {
            handoff->stop();
            QCoreApplication::quit();
        } else if (++ticks >= 300) {
            handoff->deleteLater();
            fail(QStringLiteral("The update window did not start. Please retry."));
        }
    });
    handoff->start(100);
}

// ---- Applying ---------------------------------------------------------------
//
// FLUX can't overwrite its own running files, so a small hidden PowerShell script
// does the work after we exit:
//   installed: run FLUX-x.y.z-Setup.exe silently (elevated, into the same folder)
//   portable:  unzip the package and copy it over the current folder
// and then starts FLUX again. Its log is %TEMP%\FLUX-update.log.

bool Updater::applyUpdate(const QString &packagePath)
{
    const QString appExe = QCoreApplication::applicationFilePath();
    const QString appDir = QCoreApplication::applicationDirPath();
    const QString logPath = QDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation))
                                .filePath(QStringLiteral("FLUX-update.log"));
    const QString scriptPath = QDir(workDir()).filePath(QStringLiteral("apply-update.ps1"));

    // The installer replaces the app directory, so run its splash from the staging area.
    if (!QFile::copy(QDir(appDir).filePath(QStringLiteral("FluxSetupSplash.exe")),
                     QDir(workDir()).filePath(QStringLiteral("FluxSetupSplash.exe")))) {
        fail(QStringLiteral("Could not stage the update window."));
        return false;
    }

    QString script = QStringLiteral(R"PS($ErrorActionPreference = 'Continue'
$log    = %1
$appPid = %2
$appExe = %3
$appDir = %4
function Log($m) { try { Add-Content -LiteralPath $log -Value ((Get-Date -Format 's') + '  ' + $m) } catch {} }
Log '--- FLUX update started'
$progressPath = Join-Path $PSScriptRoot 'progress.txt'
function ProgressText($text) { [IO.File]::WriteAllText($progressPath, $text) }
try {
    $ready = [Threading.EventWaitHandle]::new($false, 'ManualReset', "Local\FLUX.Ready.$PID")
    ProgressText '35|INSTALLING UPDATE 1 OF 1'
    $splash = Start-Process -FilePath (Join-Path $PSScriptRoot 'FluxSetupSplash.exe') -ArgumentList ('"' + $progressPath + '"') -PassThru -ErrorAction Stop
    if (!$splash.WaitForInputIdle(15000) -or $splash.HasExited) { throw 'Splash failed to start' }
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'splash.ready'), 'ready')
    $oldApp = Get-Process -Id $appPid -ErrorAction SilentlyContinue
    if ($oldApp -and !$oldApp.WaitForExit(60000)) { throw 'FLUX did not exit' }
} catch {
    Log $_.Exception.Message
    exit 1
}
Get-Process -Name 'FLUX' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $appExe } | Stop-Process -Force -ErrorAction SilentlyContinue
)PS")
        .arg(psQuote(logPath))
        .arg(QCoreApplication::applicationPid())
        .arg(psQuote(appExe))
        .arg(psQuote(appDir));

    if (m_portable) {
        const QString stage = QDir(workDir()).filePath(QStringLiteral("extracted"));
        script += QStringLiteral(R"PS($zip   = %1
$stage = %2
try {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $stage)
    $exe = Get-ChildItem -LiteralPath $stage -Filter 'FLUX.exe' -Recurse -File | Select-Object -First 1
    if (-not $exe) { throw 'FLUX.exe was not found in the package' }
    Log ('copying files from ' + $exe.DirectoryName)
    & robocopy.exe $exe.DirectoryName $appDir /E /IS /IT /R:10 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw ('robocopy failed with code ' + $LASTEXITCODE) }
    Log 'portable update applied'
} catch { Log ('portable update failed: ' + $_.Exception.Message) }
)PS")
                      .arg(psQuote(packagePath), psQuote(stage));
    } else {
        script += QStringLiteral(R"PS($setup = %1
try {
    $needAdmin = $false
    $probe = Join-Path $appDir '.flux_upd_probe'
    try {
        [System.IO.File]::WriteAllText($probe, 'ok')
        Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
    } catch {
        $needAdmin = $true
    }
    Log ('running installer (needAdmin=' + $needAdmin + ')')
    if ($needAdmin) {
        $p = Start-Process -FilePath $setup -ArgumentList ('/S /NOGUI /D=' + $appDir) -Verb RunAs -Wait -PassThru
    } else {
        $p = Start-Process -FilePath $setup -ArgumentList ('/S /NOGUI /D=' + $appDir) -Wait -PassThru
    }
    Log ('installer exit code ' + $p.ExitCode)
} catch { Log ('installer failed: ' + $_.Exception.Message) }
)PS")
                      .arg(psQuote(packagePath));
    }

    script += QStringLiteral(R"PS(Log 'starting FLUX'
try {
    ProgressText '100|STARTING...'
    $next = Start-Process -FilePath $appExe -WorkingDirectory $appDir -ArgumentList "--setup-pid=$PID" -PassThru -ErrorAction Stop
    for ($i = 0; $i -lt 600 -and !$next.HasExited; $i++) {
        if ($ready.WaitOne(100)) { break }
    }
} catch { Log ('could not restart FLUX: ' + $_.Exception.Message) }
finally {
    ProgressText 'DONE|STARTING...'
    $ready.Dispose()
}
)PS");

    QFile out(scriptPath);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        fail(QStringLiteral("Couldn't prepare the update: %1").arg(out.errorString()));
        return false;
    }
    // UTF-8 with BOM so Windows PowerShell 5 reads non-ASCII paths correctly
    out.write("\xEF\xBB\xBF");
    out.write(script.replace(QStringLiteral("\n"), QStringLiteral("\r\n")).toUtf8());
    out.close();

    const QStringList args{
        QStringLiteral("-NoProfile"),
        QStringLiteral("-ExecutionPolicy"), QStringLiteral("Bypass"),
        QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"),
        QStringLiteral("-File"), QDir::toNativeSeparators(scriptPath)
    };
    if (!QProcess::startDetached(QStringLiteral("powershell.exe"), args)) {
        fail(QStringLiteral("Couldn't start the update helper (PowerShell)."));
        return false;
    }

    FLUX_LOG_INFO("Updater", QStringLiteral("Update helper started (%1); exiting to apply version %2")
                                 .arg(m_portable ? QStringLiteral("portable") : QStringLiteral("installer"),
                                      m_latestVersion));
    return true;
}

} // namespace Flux
