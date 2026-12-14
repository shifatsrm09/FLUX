#pragma once
#include <QProcess>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>
#include <QFile>

namespace Flux {
class IOSSetup final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap checks READ checks NOTIFY changed)
    Q_PROPERTY(QString task READ task NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY changed)
public:
    using QObject::QObject;
    QVariantMap checks() const { return results; }
    QString task() const { return active; }
    QString message() const { return status; }

    Q_INVOKABLE void run(QString action) {
        if (!active.isEmpty() || (action != "check" && action != "dependencies" && action != "ipa")) return;
        QFile file(":/ios/setup.ps1");
        if (!file.open(QIODevice::ReadOnly)) {
            status = tr("Setup resource unavailable.");
            emit changed();
            return;
        }
        active = action;
        status.clear();
        emit changed();
        auto *p = new QProcess(this);
        auto finish = [this,p](bool ok) {
            p->deleteLater();
            if (active == "check") {
                results = QJsonDocument::fromJson(p->readAllStandardOutput()).object().toVariantMap();
                ok = ok && results.contains("phone");
            }
            if (!ok) status = active == "ipa" ? tr("Download or checksum verification failed. Check the connection and GitHub release.")
                : tr("Windows setup could not finish. Retry or follow the setup guide.");
            else if (active == "dependencies") status = tr("Finish any Store installation and run the selected Setup.exe. Start AltServer, then check again.");
            else if (active == "ipa") status = tr("Verified FLUX.ipa and selected it in Explorer. Finish with AltServer below.");
            active.clear();
            emit changed();
        };
        connect(p, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) finish(false);
        });
        connect(p, &QProcess::finished, this, [finish](int code, QProcess::ExitStatus exit) {
            finish(exit == QProcess::NormalExit && code == 0);
        });
        QTimer::singleShot(action == "check" ? 20000 : 420000, p, [p] {
            if (p->state() != QProcess::NotRunning) p->kill();
        });
        p->start(qEnvironmentVariable("SystemRoot") + "/System32/WindowsPowerShell/v1.0/powershell.exe",
            {"-NoProfile", "-NonInteractive", "-Command",
             "$action='" + action + "'; " + QString::fromUtf8(file.readAll())});
    }
signals:
    void changed();
private:
    QVariantMap results;
    QString active, status;
};
}
