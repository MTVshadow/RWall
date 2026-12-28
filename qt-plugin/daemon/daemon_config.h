#pragma once

#include <QFileSystemWatcher>
#include <QJsonObject>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>

/// Persistent per-monitor JSON configuration (`~/.config/rwall/daemon.json`) shared
/// between `rwall-daemon` (background wallpaper renderer) and `rwall-daemon --settings` (`rwall gui`).
/// Automatically reloads via QFileSystemWatcher so edits in the GUI apply live with zero restart.
class DaemonConfig : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString configPath READ configPath CONSTANT)
    Q_PROPERTY(int revision READ revision NOTIFY configChanged)

public:
    explicit DaemonConfig(QObject *parent = nullptr);

    QString configPath() const { return m_path; }
    int revision() const { return m_revision; }

    static QVariantMap defaultMonitorConfig();

    /// Returns merged config for `outputName` (defaults + global fallback + per-monitor overrides).
    Q_INVOKABLE QVariantMap configForOutput(const QString &outputName) const;

    /// Updates a single key for `outputName` (or `"__all__"` to apply across all monitors & defaults).
    Q_INVOKABLE void setValue(const QString &outputName, const QString &key, const QVariant &value);

    /// Replaces the entire config map for `outputName` and saves to disk.
    Q_INVOKABLE void setOutputConfig(const QString &outputName, const QVariantMap &map);

    /// Forces an immediate reload from disk.
    Q_INVOKABLE void reload();

    /// Flushes any pending writes immediately.
    Q_INVOKABLE void saveNow();

Q_SIGNALS:
    void configChanged();
    void outputConfigChanged(const QString &outputName);

private:
    void ensureWatch();
    void loadFromDisk();
    void scheduleSave();

    QString m_path;
    QJsonObject m_root;
    QFileSystemWatcher m_watcher;
    QTimer m_saveTimer;
    QTimer m_reloadTimer;
    bool m_ignoreNextWatch = false;
    int m_revision = 0;
};
