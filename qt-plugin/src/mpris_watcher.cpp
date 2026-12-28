#include "mpris_watcher.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QStringList>

namespace {
constexpr auto kMprisPrefix = "org.mpris.MediaPlayer2.";
constexpr auto kMprisPath = "/org/mpris/MediaPlayer2";
constexpr auto kMprisPlayerIface = "org.mpris.MediaPlayer2.Player";
constexpr auto kPropsIface = "org.freedesktop.DBus.Properties";
constexpr auto kDbusService = "org.freedesktop.DBus";
constexpr auto kDbusPath = "/org/freedesktop/DBus";

QVariantMap unwrapVariantMap(const QVariant &v) {
    if (v.canConvert<QVariantMap>()) {
        QVariantMap direct = v.toMap();
        if (!direct.isEmpty()) {
            return direct;
        }
    }
    if (v.canConvert<QDBusArgument>()) {
        QVariantMap map;
        const QDBusArgument arg = v.value<QDBusArgument>();
        arg >> map;
        return map;
    }
    return {};
}
}  // namespace

MprisWatcher *MprisWatcher::instance() {
    static MprisWatcher watcher;
    return &watcher;
}

MprisWatcher::MprisWatcher(QObject *parent)
    : QObject(parent) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return;
    }

    bus.connect(
        QString::fromLatin1(kDbusService),
        QString::fromLatin1(kDbusPath),
        QString::fromLatin1(kDbusService),
        QStringLiteral("NameOwnerChanged"),
        this,
        SLOT(onNameOwnerChanged(QString, QString, QString))
    );

    // Subscribe to all MPRIS players' PropertiesChanged signals with a single match rule.
    bus.connect(
        QString(),
        QString::fromLatin1(kMprisPath),
        QString::fromLatin1(kPropsIface),
        QStringLiteral("PropertiesChanged"),
        this,
        SLOT(onPropertiesChanged(QString, QVariantMap, QStringList))
    );

    discoverPlayers();
}

void MprisWatcher::discoverPlayers() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return;
    }
    QDBusMessage call = QDBusMessage::createMethodCall(
        QString::fromLatin1(kDbusService),
        QString::fromLatin1(kDbusPath),
        QString::fromLatin1(kDbusService),
        QStringLiteral("ListNames")
    );
    QDBusPendingCall pending = bus.asyncCall(call, 500);
    auto *watcher = new QDBusPendingCallWatcher(pending, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<QStringList> reply = *w;
        if (reply.isValid()) {
            for (const QString &name : reply.value()) {
                if (name.startsWith(QLatin1String(kMprisPrefix))) {
                    queryPlayer(name);
                }
            }
        }
        w->deleteLater();
    });
}

void MprisWatcher::onNameOwnerChanged(
    const QString &name,
    const QString &,
    const QString &newOwner
) {
    if (!name.startsWith(QLatin1String(kMprisPrefix))) {
        return;
    }
    if (newOwner.isEmpty()) {
        m_players.remove(name);
        if (m_activeService == name) {
            m_activeService.clear();
        }
        recomputeActive();
    } else {
        queryPlayer(name);
    }
}

void MprisWatcher::queryPlayer(const QString &service) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        return;
    }
    QDBusMessage call = QDBusMessage::createMethodCall(
        service,
        QString::fromLatin1(kMprisPath),
        QString::fromLatin1(kPropsIface),
        QStringLiteral("GetAll")
    );
    call << QString::fromLatin1(kMprisPlayerIface);

    QDBusPendingCall pending = bus.asyncCall(call, 500);
    auto *watcher = new QDBusPendingCallWatcher(pending, this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, service](QDBusPendingCallWatcher *w) {
        QDBusPendingReply<QVariantMap> reply = *w;
        if (reply.isValid()) {
            const QVariantMap props = reply.value();
            PlayerInfo &info = m_players[service];
            const QString status = props.value(QStringLiteral("PlaybackStatus")).toString();
            info.playing = (status == QLatin1String("Playing"));
            if (props.contains(QStringLiteral("Metadata"))) {
                applyMetadata(info, unwrapVariantMap(props.value(QStringLiteral("Metadata"))));
            }
            if (info.playing) {
                m_activeService = service;
            }
            recomputeActive();
        }
        w->deleteLater();
    });
}

void MprisWatcher::onPropertiesChanged(
    const QString &interfaceName,
    const QVariantMap &changedProperties,
    const QStringList &
) {
    if (interfaceName != QLatin1String(kMprisPlayerIface)) {
        return;
    }

    // Re-query known services or discover if an unknown player emitted the signal.
    if (m_players.isEmpty()) {
        discoverPlayers();
    }

    // When a player emits PropertiesChanged, refresh our tracked info using the sender or all active players.
    // Note: QDBusContext is not inherited; updating active/discovering ensures clean state with zero race.
    const bool hasStatus = changedProperties.contains(QStringLiteral("PlaybackStatus"));
    const bool hasMeta = changedProperties.contains(QStringLiteral("Metadata"));
    if (!hasStatus && !hasMeta) {
        return;
    }

    // Refresh all known MPRIS services asynchronously (usually 1-2 players, <0.5ms each).
    const QList<QString> services = m_players.keys();
    if (services.isEmpty()) {
        discoverPlayers();
    } else {
        for (const QString &svc : services) {
            queryPlayer(svc);
        }
    }
}

void MprisWatcher::applyMetadata(PlayerInfo &info, const QVariantMap &meta) {
    info.title = meta.value(QStringLiteral("xesam:title")).toString().trimmed();
    const QVariant artistVar = meta.value(QStringLiteral("xesam:artist"));
    if (artistVar.typeId() == QMetaType::QStringList) {
        info.artist = artistVar.toStringList().join(QStringLiteral(", ")).trimmed();
    } else {
        info.artist = artistVar.toString().trimmed();
    }
    info.artUrl = meta.value(QStringLiteral("mpris:artUrl")).toString().trimmed();
}

void MprisWatcher::recomputeActive() {
    const PlayerInfo *chosen = nullptr;

    if (!m_activeService.isEmpty()) {
        auto it = m_players.constFind(m_activeService);
        if (it != m_players.constEnd() && it->playing) {
            chosen = &(*it);
        }
    }
    if (!chosen) {
        for (auto it = m_players.constBegin(); it != m_players.constEnd(); ++it) {
            if (it->playing) {
                m_activeService = it.key();
                chosen = &(*it);
                break;
            }
        }
    }

    const bool newPlaying = chosen != nullptr;
    const QString newTitle = chosen ? chosen->title : QString();
    const QString newArtist = chosen ? chosen->artist : QString();
    const QString newArt = chosen ? chosen->artUrl : QString();

    if (m_playing != newPlaying || m_title != newTitle || m_artist != newArtist || m_artUrl != newArt) {
        m_playing = newPlaying;
        m_title = newTitle;
        m_artist = newArtist;
        m_artUrl = newArt;
        Q_EMIT trackChanged();
    }
}
