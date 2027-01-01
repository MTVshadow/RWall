#include "wm_watcher.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>

namespace {

QString hyprlandSocketPath(const QString &sig, const QString &fileName) {
    const QString xdg = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (!xdg.isEmpty()) {
        const QString p = xdg + QStringLiteral("/hypr/") + sig + QStringLiteral("/") + fileName;
        if (QFileInfo::exists(p)) {
            return p;
        }
    }
    const QString tmp = QStringLiteral("/tmp/hypr/") + sig + QStringLiteral("/") + fileName;
    if (QFileInfo::exists(tmp)) {
        return tmp;
    }
    return xdg.isEmpty() ? tmp : (xdg + QStringLiteral("/hypr/") + sig + QStringLiteral("/") + fileName);
}

void collectSwayFullscreen(const QJsonObject &node, const QString &currentOutput, QSet<QString> &out) {
    QString output = currentOutput;
    const QString type = node.value(QStringLiteral("type")).toString();
    if (type == QLatin1String("output")) {
        output = node.value(QStringLiteral("name")).toString();
    }
    // In i3, output/workspace/scratchpad containers carry fullscreen_mode == 1 internally!
    // Only treat real client windows (con / floating_con with X11 window ID, PID, or Wayland app_id)
    // as fullscreen apps, and never match the virtual `__i3` scratchpad output.
    const bool isClientWindow = (type == QLatin1String("con") || type == QLatin1String("floating_con"))
        && (node.value(QStringLiteral("window")).toInt(0) > 0
            || node.value(QStringLiteral("pid")).toInt(0) > 0
            || !node.value(QStringLiteral("app_id")).toString().isEmpty());
    if (isClientWindow
        && node.value(QStringLiteral("fullscreen_mode")).toInt(0) > 0
        && !output.isEmpty()
        && output != QLatin1String("__i3")) {
        out.insert(output);
    }
    const QJsonArray nodes = node.value(QStringLiteral("nodes")).toArray();
    for (const QJsonValue &child : nodes) {
        if (child.isObject()) {
            collectSwayFullscreen(child.toObject(), output, out);
        }
    }
    const QJsonArray floating = node.value(QStringLiteral("floating_nodes")).toArray();
    for (const QJsonValue &child : floating) {
        if (child.isObject()) {
            collectSwayFullscreen(child.toObject(), output, out);
        }
    }
}

}  // namespace

WmWatcher::WmWatcher(QObject *parent)
    : QObject(parent) {
    m_hyprReconnectTimer.setSingleShot(true);
    m_hyprReconnectTimer.setInterval(2000);
    connect(&m_hyprReconnectTimer, &QTimer::timeout, this, &WmWatcher::startHyprland);

    m_hyprPollDebounce.setSingleShot(true);
    m_hyprPollDebounce.setInterval(80);
    connect(&m_hyprPollDebounce, &QTimer::timeout, this, &WmWatcher::pollHyprlandMonitors);

    m_procPollDebounce.setSingleShot(true);
    m_procPollDebounce.setInterval(80);
    connect(&m_procPollDebounce, &QTimer::timeout, this, [this]() {
        if (!m_pauseOnFullscreen) return;
        if (m_compositor == QLatin1String("sway") || m_compositor == QLatin1String("i3")) {
            pollSwayOrI3Fullscreen();
        } else if (m_compositor == QLatin1String("bspwm")) {
            pollBspwmFullscreen();
        }
    });

    detectAndStart();
}

WmWatcher::~WmWatcher() {
    clearAllFullscreenPauses();
    if (m_eventProc) {
        m_eventProc->kill();
        m_eventProc->waitForFinished(300);
    }
}

void WmWatcher::setPauseOnFullscreen(bool enabled) {
    if (m_pauseOnFullscreen == enabled) {
        return;
    }
    m_pauseOnFullscreen = enabled;
    Q_EMIT pauseOnFullscreenChanged();
    if (!m_pauseOnFullscreen && !m_pauseOnMaximized) {
        clearAllFullscreenPauses();
    } else if (m_compositor == QLatin1String("hyprland")) {
        m_hyprPollDebounce.start();
    } else if (m_compositor == QLatin1String("sway") || m_compositor == QLatin1String("i3")) {
        m_procPollDebounce.start();
    } else if (m_compositor == QLatin1String("bspwm")) {
        m_procPollDebounce.start();
    }
}

void WmWatcher::setPauseOnMaximized(bool enabled) {
    if (m_pauseOnMaximized == enabled) {
        return;
    }
    m_pauseOnMaximized = enabled;
    Q_EMIT pauseOnMaximizedChanged();
    if (!m_pauseOnFullscreen && !m_pauseOnMaximized) {
        clearAllFullscreenPauses();
    } else if (m_compositor == QLatin1String("hyprland")) {
        m_hyprPollDebounce.start();
    }
}

void WmWatcher::detectAndStart() {
    const QString desktop = qEnvironmentVariable("XDG_CURRENT_DESKTOP").toLower();
    if (!qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE").isEmpty()) {
        m_compositor = QStringLiteral("hyprland");
        startHyprland();
    } else if (!qEnvironmentVariable("SWAYSOCK").isEmpty()) {
        m_compositor = QStringLiteral("sway");
        startSwayOrI3(QStringLiteral("swaymsg"));
    } else if (!qEnvironmentVariable("NIRI_SOCKET").isEmpty()) {
        m_compositor = QStringLiteral("niri");
        startNiri();
    } else if (!qEnvironmentVariable("I3SOCK").isEmpty() || desktop.contains(QStringLiteral("i3"))) {
        m_compositor = QStringLiteral("i3");
        startSwayOrI3(QStringLiteral("i3-msg"));
    } else if (!qEnvironmentVariable("BSPWM_SOCKET").isEmpty() || desktop.contains(QStringLiteral("bspwm"))) {
        m_compositor = QStringLiteral("bspwm");
        startBspwm();
    } else if (desktop.contains(QStringLiteral("gnome"))) {
        m_compositor = QStringLiteral("gnome");
    } else {
        m_compositor = QStringLiteral("generic");
    }
}

void WmWatcher::startHyprland() {
    const QString sig = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    if (sig.isEmpty()) {
        return;
    }
    if (!m_hyprSocket) {
        m_hyprSocket = new QLocalSocket(this);
        connect(m_hyprSocket, &QLocalSocket::readyRead, this, [this]() {
            m_hyprBuffer.append(m_hyprSocket->readAll());
            int idx = -1;
            bool triggerPoll = false;
            while ((idx = m_hyprBuffer.indexOf('\n')) != -1) {
                const QByteArray line = m_hyprBuffer.left(idx).trimmed();
                m_hyprBuffer.remove(0, idx + 1);
                if (line.startsWith("fullscreen>>")
                    || line.startsWith("workspace>>")
                    || line.startsWith("workspacev2>>")
                    || line.startsWith("focusedmon>>")
                    || line.startsWith("closewindow>>")
                    || line.startsWith("openwindow>>")
                    || line.startsWith("movewindow>>")) {
                    triggerPoll = true;
                }
            }
            if (triggerPoll && (m_pauseOnFullscreen || m_pauseOnMaximized)) {
                m_hyprPollDebounce.start();
            }
        });
        connect(m_hyprSocket, &QLocalSocket::disconnected, this, [this]() {
            m_hyprReconnectTimer.start();
        });
        connect(m_hyprSocket, &QLocalSocket::errorOccurred, this, [this](QLocalSocket::LocalSocketError) {
            m_hyprReconnectTimer.start();
        });
    }
    const QString sock = hyprlandSocketPath(sig, QStringLiteral(".socket2.sock"));
    m_hyprSocket->abort();
    m_hyprSocket->connectToServer(sock);
    if (m_pauseOnFullscreen || m_pauseOnMaximized) {
        m_hyprPollDebounce.start();
    }
}

void WmWatcher::pollHyprlandMonitors() {
    if ((!m_pauseOnFullscreen && !m_pauseOnMaximized) || m_compositor != QLatin1String("hyprland")) {
        return;
    }
    const QString sig = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    if (sig.isEmpty()) {
        return;
    }
    // Query Hyprland directly over `.socket.sock` (`j/monitors` + `j/clients` — zero subprocesses!)
    auto queryJson = [&](const QByteArray &cmd) -> QJsonDocument {
        QLocalSocket s;
        s.connectToServer(hyprlandSocketPath(sig, QStringLiteral(".socket.sock")));
        if (!s.waitForConnected(150)) {
            return {};
        }
        s.write(cmd);
        s.flush();
        QByteArray data;
        while (s.waitForReadyRead(150)) {
            data.append(s.readAll());
        }
        return QJsonDocument::fromJson(data);
    };

    const QJsonDocument monDoc = queryJson("j/monitors");
    const QJsonDocument cliDoc = queryJson("j/clients");
    if (!monDoc.isArray() || !cliDoc.isArray()) {
        return;
    }

    // Map active workspace ID -> monitor name
    QHash<int, QString> activeWsToMonitor;
    for (const QJsonValue &mv : monDoc.array()) {
        const QJsonObject m = mv.toObject();
        const QString name = m.value(QStringLiteral("name")).toString();
        const int wsId = m.value(QStringLiteral("activeWorkspace")).toObject().value(QStringLiteral("id")).toInt(-9999);
        if (!name.isEmpty() && wsId != -9999) {
            activeWsToMonitor.insert(wsId, name);
        }
    }

    QSet<QString> fsOutputs;
    for (const QJsonValue &cv : cliDoc.array()) {
        const QJsonObject c = cv.toObject();
        if (c.value(QStringLiteral("hidden")).toBool(false) || !c.value(QStringLiteral("mapped")).toBool(true)) {
            continue;
        }
        // Hyprland `fullscreen` can be bool (older) or int bitmask (>0 means fullscreen/maximized)
        const QJsonValue fsVal = c.value(QStringLiteral("fullscreen"));
        const bool isFs = fsVal.isBool() ? fsVal.toBool() : (fsVal.toInt(0) > 0);
        const bool isTiledCovering = !c.value(QStringLiteral("floating")).toBool(false);
        const bool shouldPause = (m_pauseOnFullscreen && isFs) || (m_pauseOnMaximized && isTiledCovering);
        if (!shouldPause) {
            continue;
        }
        const int wsId = c.value(QStringLiteral("workspace")).toObject().value(QStringLiteral("id")).toInt(-9999);
        auto it = activeWsToMonitor.constFind(wsId);
        if (it != activeWsToMonitor.constEnd()) {
            fsOutputs.insert(it.value());
        }
    }
    applyFullscreenOutputs(fsOutputs);
}

void WmWatcher::startSwayOrI3(const QString &msgBinary) {
    const QString bin = QStandardPaths::findExecutable(msgBinary);
    if (bin.isEmpty()) {
        return;
    }
    m_ipcMsgBin = bin;
    m_eventProc = new QProcess(this);
    connect(m_eventProc, &QProcess::readyReadStandardOutput, this, [this]() {
        m_eventProc->readAllStandardOutput();
        if (m_pauseOnFullscreen) {
            m_procPollDebounce.start();
        }
    });
    m_eventProc->start(bin, {QStringLiteral("-m"), QStringLiteral("-t"), QStringLiteral("subscribe"), QStringLiteral("[\"window\",\"workspace\"]")});
    if (m_pauseOnFullscreen) {
        m_procPollDebounce.start();
    }
}

void WmWatcher::pollSwayOrI3Fullscreen() {
    if (m_ipcMsgBin.isEmpty()) {
        return;
    }
    if (m_procPollInFlight) {
        m_procPollPending = true;
        return;
    }
    m_procPollInFlight = true;
    m_procPollPending = false;
    auto *proc = new QProcess(this);
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
        [this, proc](int exitCode, QProcess::ExitStatus status) {
            m_procPollInFlight = false;
            if (m_pauseOnFullscreen && status == QProcess::NormalExit && exitCode == 0) {
                const QJsonDocument doc = QJsonDocument::fromJson(proc->readAllStandardOutput());
                if (doc.isObject()) {
                    QSet<QString> fs;
                    collectSwayFullscreen(doc.object(), QString(), fs);
                    applyFullscreenOutputs(fs);
                }
            }
            proc->deleteLater();
            if (m_procPollPending && m_pauseOnFullscreen) {
                m_procPollPending = false;
                m_procPollDebounce.start();
            }
        });
    proc->start(m_ipcMsgBin, {QStringLiteral("-t"), QStringLiteral("get_tree")});
}

void WmWatcher::startBspwm() {
    const QString bspc = QStandardPaths::findExecutable(QStringLiteral("bspc"));
    if (bspc.isEmpty()) {
        return;
    }
    m_ipcMsgBin = bspc;
    m_eventProc = new QProcess(this);
    connect(m_eventProc, &QProcess::readyReadStandardOutput, this, [this]() {
        m_eventProc->readAllStandardOutput();
        if (m_pauseOnFullscreen) {
            m_procPollDebounce.start();
        }
    });
    m_eventProc->start(bspc, {QStringLiteral("subscribe"), QStringLiteral("node_state"), QStringLiteral("desktop_focus"), QStringLiteral("node_remove")});
    if (m_pauseOnFullscreen) {
        m_procPollDebounce.start();
    }
}

void WmWatcher::pollBspwmFullscreen() {
    if (m_ipcMsgBin.isEmpty()) {
        return;
    }
    if (m_procPollInFlight) {
        m_procPollPending = true;
        return;
    }
    m_procPollInFlight = true;
    m_procPollPending = false;
    auto *proc = new QProcess(this);
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
        [this, proc](int exitCode, QProcess::ExitStatus status) {
            m_procPollInFlight = false;
            if (m_pauseOnFullscreen && status == QProcess::NormalExit) {
                const bool hasFs = (exitCode == 0) && !proc->readAllStandardOutput().trimmed().isEmpty();
                Q_EMIT fullscreenPauseChanged(QStringLiteral("fullscreen"), hasFs);
            }
            proc->deleteLater();
            if (m_procPollPending && m_pauseOnFullscreen) {
                m_procPollPending = false;
                m_procPollDebounce.start();
            }
        });
    proc->start(m_ipcMsgBin, {QStringLiteral("query"), QStringLiteral("-N"), QStringLiteral("-n"), QStringLiteral(".fullscreen.local")});
}

void WmWatcher::startNiri() {
    const QString niri = QStandardPaths::findExecutable(QStringLiteral("niri"));
    if (niri.isEmpty()) {
        return;
    }
    m_eventProc = new QProcess(this);
    connect(m_eventProc, &QProcess::readyReadStandardOutput, this, [this]() {
        m_procBuffer.append(m_eventProc->readAllStandardOutput());
        int idx = -1;
        while ((idx = m_procBuffer.indexOf('\n')) != -1) {
            const QByteArray line = m_procBuffer.left(idx).trimmed();
            m_procBuffer.remove(0, idx + 1);
            if (!m_pauseOnFullscreen || line.isEmpty()) {
                continue;
            }
            // Lightweight check on Niri JSON event stream
            if (line.contains("WindowFocusChanged") || line.contains("WindowsChanged") || line.contains("WindowOpenedOrChanged")) {
                const QJsonDocument doc = QJsonDocument::fromJson(line);
                if (doc.isObject()) {
                    const QJsonObject obj = doc.object();
                    if (obj.contains(QStringLiteral("WindowsChanged"))) {
                        QSet<QString> fs;
                        const QJsonArray wins = obj.value(QStringLiteral("WindowsChanged")).toObject().value(QStringLiteral("windows")).toArray();
                        for (const QJsonValue &wv : wins) {
                            const QJsonObject w = wv.toObject();
                            if (w.value(QStringLiteral("is_focused")).toBool() && w.value(QStringLiteral("is_floating")).toBool() == false) {
                                // Niri exposes fullscreen via layout size/flags in newer versions
                                if (w.value(QStringLiteral("is_fullscreen")).toBool(false)) {
                                    fs.insert(QStringLiteral("all"));
                                }
                            }
                        }
                        if (!fs.isEmpty()) {
                            Q_EMIT fullscreenPauseChanged(QStringLiteral("fullscreen"), true);
                        } else {
                            Q_EMIT fullscreenPauseChanged(QStringLiteral("fullscreen"), false);
                        }
                    }
                }
            }
        }
    });
    m_eventProc->start(niri, {QStringLiteral("msg"), QStringLiteral("-j"), QStringLiteral("event-stream")});
}

void WmWatcher::applyFullscreenOutputs(const QSet<QString> &newFullscreen) {
    for (const QString &oldOut : m_fullscreenOutputs) {
        if (!newFullscreen.contains(oldOut)) {
            Q_EMIT fullscreenPauseChanged(QStringLiteral("fullscreen:") + oldOut, false);
        }
    }
    for (const QString &out : newFullscreen) {
        if (!m_fullscreenOutputs.contains(out)) {
            Q_EMIT fullscreenPauseChanged(QStringLiteral("fullscreen:") + out, true);
        }
    }
    m_fullscreenOutputs = newFullscreen;
}

void WmWatcher::clearAllFullscreenPauses() {
    for (const QString &out : m_fullscreenOutputs) {
        Q_EMIT fullscreenPauseChanged(QStringLiteral("fullscreen:") + out, false);
    }
    m_fullscreenOutputs.clear();
    Q_EMIT fullscreenPauseChanged(QStringLiteral("fullscreen"), false);
}

void WmWatcher::syncCompositorAccent(const QColor &primary, const QColor &secondary) {
    if (m_compositor != QLatin1String("hyprland") || !primary.isValid()) {
        return;
    }
    const QColor sec = secondary.isValid() ? secondary : primary.lighter(120);
    if (primary == m_lastAccent1 && sec == m_lastAccent2) {
        return;
    }
    m_lastAccent1 = primary;
    m_lastAccent2 = sec;

    const QString sig = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    if (sig.isEmpty()) {
        return;
    }
    auto hex = [](const QColor &c) -> QString {
        return QStringLiteral("%1%2%3ee")
            .arg(c.red(), 2, 16, QLatin1Char('0'))
            .arg(c.green(), 2, 16, QLatin1Char('0'))
            .arg(c.blue(), 2, 16, QLatin1Char('0'));
    };
    const QByteArray cmd = QStringLiteral("keyword general:col.active_border rgba(%1) rgba(%2) 45deg")
        .arg(hex(primary), hex(sec))
        .toUtf8();

    // Send straight to Hyprland IPC `.socket.sock` (no subprocess overhead!)
    auto *s = new QLocalSocket(this);
    connect(s, &QLocalSocket::connected, s, [s, cmd]() {
        s->write(cmd);
        s->flush();
        s->disconnectFromServer();
    });
    connect(s, &QLocalSocket::disconnected, s, &QObject::deleteLater);
    connect(s, &QLocalSocket::errorOccurred, s, &QObject::deleteLater);
    s->connectToServer(hyprlandSocketPath(sig, QStringLiteral(".socket.sock")));
}
