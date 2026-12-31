#pragma once

#include <QObject>
#include <QString>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

#include <vector>

class QAudioBuffer;
class QAudioBufferOutput;
class QAudioOutput;
class QMediaPlayer;

class RWallAmbientPlayer : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool loop READ loop WRITE setLoop NOTIFY loopChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(bool ducked READ ducked WRITE setDucked NOTIFY duckedChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)
    Q_PROPERTY(QString errorString READ errorString NOTIFY errorStringChanged)

public:
    explicit RWallAmbientPlayer(QObject *parent = nullptr);
    ~RWallAmbientPlayer() override;

    bool active() const { return m_active; }
    void setActive(bool active);

    QString source() const { return m_source; }
    void setSource(const QString &source);

    double volume() const { return m_volume; }
    void setVolume(double volume);

    bool loop() const { return m_loop; }
    void setLoop(bool loop);

    bool paused() const { return m_paused; }
    void setPaused(bool paused);

    bool ducked() const { return m_ducked; }
    void setDucked(bool ducked);

    bool playing() const { return m_playing; }
    QString errorString() const { return m_errorString; }

Q_SIGNALS:
    void activeChanged();
    void sourceChanged();
    void volumeChanged();
    void loopChanged();
    void pausedChanged();
    void duckedChanged();
    void playingChanged();
    void errorStringChanged();

private:
    void syncPlayback();
    void ensurePlayer();
    void teardownPlayer();
    void releaseOwnership();
    void onFadeTick();
    void onAudioBufferReceived(const QAudioBuffer &buffer);
    void setPlaying(bool p);
    void setError(const QString &err);

    bool m_active = false;
    QString m_source;
    double m_volume = 0.35;
    bool m_loop = true;
    bool m_paused = false;
    bool m_ducked = false;
    bool m_playing = false;
    QString m_errorString;

    QString m_ownedKey;
    QString m_loadedSource;
    QMediaPlayer *m_player = nullptr;
    QAudioOutput *m_audioOutput = nullptr;
    QAudioBufferOutput *m_bufferOutput = nullptr;
    QTimer m_fadeTimer;
    float m_currentVolume = 0.0f;
    float m_targetVolume = 0.0f;
    std::vector<float> m_monoBuf;
    std::vector<float> m_resampleBuf;
};
