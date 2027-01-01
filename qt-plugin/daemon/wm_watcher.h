#pragma once

#include <QColor>
#include <QLocalSocket>
#include <QObject>
#include <QProcess>
#include <QSet>
#include <QString>
#include <QTimer>

/// Multi-compositor Wayland WM integration (Hyprland, Sway, Niri):
/// - Listens to compositor IPC event streams for fullscreen windows and pauses RWall per monitor.
/// - Optionally syncs Hyprland active window border color (`general:col.active_border`)
///   from RWall's live wallpaper / MPRIS album art palette!
class WmWatcher : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString compositor READ compositor CONSTANT)
    Q_PROPERTY(bool pauseOnFullscreen READ pauseOnFullscreen WRITE setPauseOnFullscreen NOTIFY pauseOnFullscreenChanged)
    Q_PROPERTY(bool pauseOnMaximized READ pauseOnMaximized WRITE setPauseOnMaximized NOTIFY pauseOnMaximizedChanged)

public:
    explicit WmWatcher(QObject *parent = nullptr);
    ~WmWatcher() override;

    QString compositor() const { return m_compositor; }

    bool pauseOnFullscreen() const { return m_pauseOnFullscreen; }
    void setPauseOnFullscreen(bool enabled);

    bool pauseOnMaximized() const { return m_pauseOnMaximized; }
    void setPauseOnMaximized(bool enabled);

    /// Returns currently occluded/fullscreen output names (for late-attaching QML surfaces).
    Q_INVOKABLE QStringList occludedOutputs() const;

    /// Syncs the compositor's active border accent color (currently Hyprland).
    Q_INVOKABLE void syncCompositorAccent(const QColor &primary, const QColor &secondary);

Q_SIGNALS:
    void pauseOnFullscreenChanged();
    void pauseOnMaximizedChanged();
    void fullscreenPauseChanged(const QString &reason, bool paused);

private:
    void detectAndStart();
    void startHyprland();
    void pollHyprlandMonitors();
    void startSwayOrI3(const QString &msgBinary);
    void pollSwayOrI3Fullscreen();
    void startBspwm();
    void pollBspwmFullscreen();
    void startNiri();
    void restartEventProcess();
    void applyFullscreenOutputs(const QSet<QString> &newFullscreen);
    void clearAllFullscreenPauses();

    QString m_compositor = QStringLiteral("generic");
    QString m_ipcMsgBin;
    bool m_pauseOnFullscreen = true;
    bool m_pauseOnMaximized = false;
    bool m_shuttingDown = false;
    QSet<QString> m_fullscreenOutputs;

    // Hyprland socket2 IPC
    QLocalSocket *m_hyprSocket = nullptr;
    QByteArray m_hyprBuffer;
    QTimer m_hyprReconnectTimer;
    QTimer m_hyprPollDebounce;

    // Sway / i3 / bspwm / Niri event stream subprocess + debounced polling + auto-reconnect
    QProcess *m_eventProc = nullptr;
    QByteArray m_procBuffer;
    QTimer m_procPollDebounce;
    QTimer m_eventRestartTimer;
    bool m_procPollInFlight = false;
    bool m_procPollPending = false;

    QColor m_lastAccent1;
    QColor m_lastAccent2;
};
