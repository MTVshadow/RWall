#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QVariantMap>

class MprisWatcher : public QObject {
    Q_OBJECT

public:
    static MprisWatcher *instance();

    bool isPlaying() const { return m_playing; }
    QString title() const { return m_title; }
    QString artist() const { return m_artist; }
    QString artUrl() const { return m_artUrl; }

Q_SIGNALS:
    void trackChanged();

private Q_SLOTS:
    void onNameOwnerChanged(const QString &name, const QString &oldOwner, const QString &newOwner);
    void onPropertiesChanged(
        const QString &interfaceName,
        const QVariantMap &changedProperties,
        const QStringList &invalidatedProperties
    );

private:
    struct PlayerInfo {
        bool playing = false;
        QString title;
        QString artist;
        QString artUrl;
    };

    explicit MprisWatcher(QObject *parent = nullptr);
    void discoverPlayers();
    void queryPlayer(const QString &service);
    void applyMetadata(PlayerInfo &info, const QVariantMap &meta);
    void recomputeActive();

    QHash<QString, PlayerInfo> m_players;
    QString m_activeService;
    bool m_playing = false;
    QString m_title;
    QString m_artist;
    QString m_artUrl;
};
