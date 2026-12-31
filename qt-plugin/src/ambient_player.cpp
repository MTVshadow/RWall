#include "ambient_player.h"

#include <QAudioOutput>
#include <QFileInfo>
#include <QHash>
#include <QList>
#include <QMediaPlayer>
#include <QUrl>

#include <algorithm>
#include <cmath>

namespace {
// Main-thread deduplication registry so dual-monitor setups never play the same
// ambient audio file twice with echo.
QHash<QString, RWallAmbientPlayer *> g_ambientOwners;
QList<RWallAmbientPlayer *> g_ambientInstances;

QString normalizeAudioPath(const QString &raw) {
    QString s = raw.trimmed();
    if (s.startsWith(QLatin1String("file://"))) {
        s = QUrl(s).toLocalFile();
    }
    return s;
}
}  // namespace

RWallAmbientPlayer::RWallAmbientPlayer(QObject *parent)
    : QObject(parent) {
    g_ambientInstances.append(this);
    m_fadeTimer.setInterval(30);
    connect(&m_fadeTimer, &QTimer::timeout, this, &RWallAmbientPlayer::onFadeTick);
}

RWallAmbientPlayer::~RWallAmbientPlayer() {
    g_ambientInstances.removeAll(this);
    m_fadeTimer.stop();
    teardownPlayer();
    releaseOwnership();
}

void RWallAmbientPlayer::setActive(bool active) {
    if (m_active == active) {
        return;
    }
    m_active = active;
    Q_EMIT activeChanged();
    syncPlayback();
}

void RWallAmbientPlayer::setSource(const QString &source) {
    const QString local = normalizeAudioPath(source);
    if (m_source == local) {
        return;
    }
    m_source = local;
    Q_EMIT sourceChanged();
    syncPlayback();
}

void RWallAmbientPlayer::setVolume(double volume) {
    const double clamped = std::clamp(volume, 0.0, 1.0);
    if (qFuzzyCompare(m_volume + 1.0, clamped + 1.0)) {
        return;
    }
    m_volume = clamped;
    Q_EMIT volumeChanged();
    syncPlayback();
}

void RWallAmbientPlayer::setLoop(bool loop) {
    if (m_loop == loop) {
        return;
    }
    m_loop = loop;
    Q_EMIT loopChanged();
    if (m_player) {
        m_player->setLoops(m_loop ? QMediaPlayer::Infinite : 1);
    }
}

void RWallAmbientPlayer::setPaused(bool paused) {
    if (m_paused == paused) {
        return;
    }
    m_paused = paused;
    Q_EMIT pausedChanged();
    syncPlayback();
}

void RWallAmbientPlayer::setDucked(bool ducked) {
    if (m_ducked == ducked) {
        return;
    }
    m_ducked = ducked;
    Q_EMIT duckedChanged();
    syncPlayback();
}

void RWallAmbientPlayer::setPlaying(bool p) {
    if (m_playing == p) {
        return;
    }
    m_playing = p;
    Q_EMIT playingChanged();
}

void RWallAmbientPlayer::setError(const QString &err) {
    if (m_errorString == err) {
        return;
    }
    m_errorString = err;
    Q_EMIT errorStringChanged();
}

void RWallAmbientPlayer::releaseOwnership() {
    if (m_ownedKey.isEmpty()) {
        return;
    }
    const QString oldKey = m_ownedKey;
    if (g_ambientOwners.value(oldKey) == this) {
        g_ambientOwners.remove(oldKey);
        m_ownedKey.clear();
        // Wake any standby monitor instance configured for the same track.
        for (RWallAmbientPlayer *inst : g_ambientInstances) {
            if (inst && inst != this && inst->m_active && !inst->m_source.isEmpty()) {
                inst->syncPlayback();
            }
        }
    } else {
        m_ownedKey.clear();
    }
}

void RWallAmbientPlayer::ensurePlayer() {
    if (m_player) {
        return;
    }
    m_audioOutput = new QAudioOutput(this);
    m_audioOutput->setVolume(0.0f);

    m_player = new QMediaPlayer(this);
    m_player->setAudioOutput(m_audioOutput);
    m_player->setLoops(m_loop ? QMediaPlayer::Infinite : 1);

    connect(m_player, &QMediaPlayer::playbackStateChanged, this, [this](QMediaPlayer::PlaybackState st) {
        setPlaying(st == QMediaPlayer::PlayingState);
    });
    connect(m_player, &QMediaPlayer::errorOccurred, this, [this](QMediaPlayer::Error, const QString &errStr) {
        setError(errStr);
    });
}

void RWallAmbientPlayer::teardownPlayer() {
    m_fadeTimer.stop();
    m_loadedSource.clear();
    m_currentVolume = 0.0f;
    m_targetVolume = 0.0f;
    if (m_player) {
        m_player->stop();
        m_player->setSource(QUrl());
        delete m_player;
        m_player = nullptr;
    }
    if (m_audioOutput) {
        delete m_audioOutput;
        m_audioOutput = nullptr;
    }
    setPlaying(false);
}

void RWallAmbientPlayer::syncPlayback() {
    if (!m_active || m_source.isEmpty()) {
        setError(QString());
        teardownPlayer();
        releaseOwnership();
        return;
    }

    const QFileInfo fi(m_source);
    if (!fi.exists() || !fi.isFile()) {
        setError(QStringLiteral("Аудіофайл не знайдено: ") + m_source);
        teardownPlayer();
        releaseOwnership();
        return;
    }

    QString key = fi.canonicalFilePath();
    if (key.isEmpty()) {
        key = fi.absoluteFilePath();
    }

    if (!m_ownedKey.isEmpty() && m_ownedKey != key) {
        teardownPlayer();
        releaseOwnership();
    }

    RWallAmbientPlayer *currentOwner = g_ambientOwners.value(key, nullptr);
    if (currentOwner && currentOwner != this) {
        // Another monitor surface is already playing this exact ambient file.
        teardownPlayer();
        setError(QString());
        return;
    }

    g_ambientOwners.insert(key, this);
    m_ownedKey = key;

    ensurePlayer();
    setError(QString());

    const QString absPath = fi.absoluteFilePath();
    if (m_loadedSource != absPath) {
        m_loadedSource = absPath;
        m_currentVolume = 0.0f;
        m_audioOutput->setVolume(0.0f);
        m_player->setLoops(m_loop ? QMediaPlayer::Infinite : 1);
        m_player->setSource(QUrl::fromLocalFile(absPath));
    }

    const double duckMult = m_ducked ? 0.25 : 1.0;
    m_targetVolume = m_paused ? 0.0f : static_cast<float>(std::clamp(m_volume * duckMult, 0.0, 1.0));

    if (!m_paused) {
        if (m_player->playbackState() != QMediaPlayer::PlayingState) {
            m_player->play();
        }
    }

    if (std::fabs(m_currentVolume - m_targetVolume) > 0.005f) {
        if (!m_fadeTimer.isActive()) {
            m_fadeTimer.start();
        }
    } else {
        m_currentVolume = m_targetVolume;
        m_audioOutput->setVolume(m_currentVolume);
        if (m_paused && m_player->playbackState() == QMediaPlayer::PlayingState) {
            m_player->pause();
        }
    }
}

void RWallAmbientPlayer::onFadeTick() {
    if (!m_player || !m_audioOutput) {
        m_fadeTimer.stop();
        return;
    }
    const float step = 0.055f;
    if (m_currentVolume < m_targetVolume) {
        m_currentVolume = std::min(m_targetVolume, m_currentVolume + step);
    } else if (m_currentVolume > m_targetVolume) {
        m_currentVolume = std::max(m_targetVolume, m_currentVolume - step);
    }
    m_audioOutput->setVolume(m_currentVolume);

    if (std::fabs(m_currentVolume - m_targetVolume) <= 0.004f) {
        m_currentVolume = m_targetVolume;
        m_audioOutput->setVolume(m_currentVolume);
        m_fadeTimer.stop();
        if (m_paused && m_player->playbackState() == QMediaPlayer::PlayingState) {
            m_player->pause();
        }
    }
}
