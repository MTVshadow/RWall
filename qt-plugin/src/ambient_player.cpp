#include "ambient_player.h"
#include "rwall_core.h"

#include <QAudioBuffer>
#include <QAudioBufferOutput>
#include <QAudioFormat>
#include <QAudioOutput>
#include <QFileInfo>
#include <QHash>
#include <QList>
#include <QMediaPlayer>
#include <QUrl>

#include <algorithm>
#include <cmath>
#include <cstdint>

namespace {
// Main-thread deduplication registry so dual-monitor setups never play the same
// ambient audio file twice with echo. Function-local statics avoid static init/teardown order issues.
QHash<QString, RWallAmbientPlayer *> &ambientOwners() {
    static QHash<QString, RWallAmbientPlayer *> map;
    return map;
}

QList<RWallAmbientPlayer *> &ambientInstances() {
    static QList<RWallAmbientPlayer *> list;
    return list;
}

QString normalizeAudioPath(const QString &raw) {
    QString s = raw.trimmed();
    if (s.startsWith(QLatin1String("file://"))) {
        s = QUrl(s).toLocalFile();
    }
    return s;
}

void updateGlobalAmbientFlag() {
    bool anyPlaying = false;
    for (const RWallAmbientPlayer *inst : ambientInstances()) {
        if (inst && inst->playing()) {
            anyPlaying = true;
            break;
        }
    }
    rwall_set_ambient_active(anyPlaying ? 1 : 0);
}
}  // namespace

RWallAmbientPlayer::RWallAmbientPlayer(QObject *parent)
    : QObject(parent) {
    ambientInstances().append(this);
    m_fadeTimer.setInterval(30);
    connect(&m_fadeTimer, &QTimer::timeout, this, &RWallAmbientPlayer::onFadeTick);
}

RWallAmbientPlayer::~RWallAmbientPlayer() {
    ambientInstances().removeAll(this);
    m_fadeTimer.stop();
    teardownPlayer();
    releaseOwnership();
    updateGlobalAmbientFlag();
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
    updateGlobalAmbientFlag();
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
    if (ambientOwners().value(oldKey) == this) {
        ambientOwners().remove(oldKey);
        m_ownedKey.clear();
        // Wake any standby monitor instance configured for the same track.
        for (RWallAmbientPlayer *inst : ambientInstances()) {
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

    // Tap decoded ambient PCM so rwall-core subtracts our own rain/forest sound
    // from the FFT audio visualizer (equalizer & circle only react to external music!).
    QAudioFormat tapFmt;
    tapFmt.setSampleRate(22050);
    tapFmt.setChannelCount(1);
    tapFmt.setSampleFormat(QAudioFormat::Float);
    m_bufferOutput = new QAudioBufferOutput(tapFmt, this);
    connect(m_bufferOutput, &QAudioBufferOutput::audioBufferReceived,
            this, &RWallAmbientPlayer::onAudioBufferReceived);

    m_player = new QMediaPlayer(this);
    m_player->setAudioOutput(m_audioOutput);
    m_player->setAudioBufferOutput(m_bufferOutput);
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
        m_player->disconnect(this);
        m_player->stop();
        m_player->setSource(QUrl());
        m_player->setAudioBufferOutput(nullptr);
        m_player->setAudioOutput(nullptr);
    }
    // Delete QAudioBufferOutput and QAudioOutput BEFORE QMediaPlayer:
    // Qt6's ~QAudioBufferOutput() can dereference its back-pointer to QMediaPlayer.
    if (m_bufferOutput) {
        m_bufferOutput->disconnect(this);
        delete m_bufferOutput;
        m_bufferOutput = nullptr;
    }
    if (m_audioOutput) {
        delete m_audioOutput;
        m_audioOutput = nullptr;
    }
    if (m_player) {
        delete m_player;
        m_player = nullptr;
    }
    setPlaying(false);
}

void RWallAmbientPlayer::onAudioBufferReceived(const QAudioBuffer &buffer) {
    if (!buffer.isValid() || buffer.frameCount() <= 0) {
        return;
    }
    const float vol = std::max(m_currentVolume, m_targetVolume);
    if (vol <= 0.001f) {
        return;
    }

    const QAudioFormat fmt = buffer.format();
    const int frames = buffer.frameCount();
    const int channels = std::max(1, fmt.channelCount());
    const int srcRate = std::max(1, fmt.sampleRate());

    m_monoBuf.resize(static_cast<size_t>(frames));

    switch (fmt.sampleFormat()) {
    case QAudioFormat::Float: {
        const float *src = buffer.constData<float>();
        if (channels == 1) {
            std::copy(src, src + frames, m_monoBuf.begin());
        } else {
            const float invCh = 1.0f / static_cast<float>(channels);
            for (int i = 0; i < frames; ++i) {
                float acc = 0.0f;
                for (int c = 0; c < channels; ++c) {
                    acc += src[i * channels + c];
                }
                m_monoBuf[static_cast<size_t>(i)] = acc * invCh;
            }
        }
        break;
    }
    case QAudioFormat::Int16: {
        const auto *src = buffer.constData<int16_t>();
        const float scale = 1.0f / (32768.0f * static_cast<float>(channels));
        for (int i = 0; i < frames; ++i) {
            float acc = 0.0f;
            for (int c = 0; c < channels; ++c) {
                acc += static_cast<float>(src[i * channels + c]);
            }
            m_monoBuf[static_cast<size_t>(i)] = acc * scale;
        }
        break;
    }
    case QAudioFormat::Int32: {
        const auto *src = buffer.constData<int32_t>();
        const float scale = 1.0f / (2147483648.0f * static_cast<float>(channels));
        for (int i = 0; i < frames; ++i) {
            float acc = 0.0f;
            for (int c = 0; c < channels; ++c) {
                acc += static_cast<float>(src[i * channels + c]);
            }
            m_monoBuf[static_cast<size_t>(i)] = acc * scale;
        }
        break;
    }
    case QAudioFormat::UInt8: {
        const auto *src = buffer.constData<uint8_t>();
        const float scale = 1.0f / (128.0f * static_cast<float>(channels));
        for (int i = 0; i < frames; ++i) {
            float acc = 0.0f;
            for (int c = 0; c < channels; ++c) {
                acc += static_cast<float>(static_cast<int>(src[i * channels + c]) - 128);
            }
            m_monoBuf[static_cast<size_t>(i)] = acc * scale;
        }
        break;
    }
    default:
        return;
    }

    if (srcRate == 22050) {
        rwall_push_ambient_audio(m_monoBuf.data(), static_cast<uint32_t>(m_monoBuf.size()), vol);
        return;
    }

    const double ratio = static_cast<double>(srcRate) / 22050.0;
    const int outCount = std::max(1, static_cast<int>(std::floor(static_cast<double>(frames) / ratio)));
    m_resampleBuf.resize(static_cast<size_t>(outCount));
    for (int i = 0; i < outCount; ++i) {
        const double pos = static_cast<double>(i) * ratio;
        const int i0 = std::min(frames - 1, static_cast<int>(pos));
        const int i1 = std::min(frames - 1, i0 + 1);
        const float frac = static_cast<float>(pos - static_cast<double>(i0));
        m_resampleBuf[static_cast<size_t>(i)] =
            m_monoBuf[static_cast<size_t>(i0)] * (1.0f - frac) + m_monoBuf[static_cast<size_t>(i1)] * frac;
    }
    rwall_push_ambient_audio(m_resampleBuf.data(), static_cast<uint32_t>(m_resampleBuf.size()), vol);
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

    RWallAmbientPlayer *currentOwner = ambientOwners().value(key, nullptr);
    if (currentOwner && currentOwner != this) {
        // Another monitor surface is already playing this exact ambient file.
        teardownPlayer();
        setError(QString());
        return;
    }

    ambientOwners().insert(key, this);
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
