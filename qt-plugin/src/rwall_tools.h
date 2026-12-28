#pragma once

#include <QObject>
#include <QString>
#include <QtQml/qqmlregistration.h>

class RWallTools : public QObject {
    Q_OBJECT
    QML_ELEMENT

public:
    explicit RWallTools(QObject *parent = nullptr);

    Q_INVOKABLE QString getProfilesJson() const;
    Q_INVOKABLE bool saveProfileJson(const QString &name, const QString &profileJson);
    Q_INVOKABLE bool loadProfile(const QString &name, const QString &output = QString());
    Q_INVOKABLE bool deleteProfile(const QString &name);
    Q_INVOKABLE bool setDayNightJson(const QString &scheduleJson);

    Q_INVOKABLE QString exportPack(
        const QString &destPath,
        const QString &name,
        const QString &profileJson,
        const QString &customShader,
        const QString &uiConfigJson
    );
    Q_INVOKABLE QString importPack(const QString &srcPath, bool applyNow = false);

    Q_INVOKABLE void setHwAccel(bool enabled);
    Q_INVOKABLE QString defaultWallpapersDir() const;
};
