#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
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

    // User Scripting System (~/.config/rwall/shaders & ~/.config/rwall/widgets)
    Q_INVOKABLE QString userShadersDir() const;
    Q_INVOKABLE QString userWidgetsDir() const;
    Q_INVOKABLE QVariantMap parseShaderMetadata(const QString &path) const;
    Q_INVOKABLE QVariantList listUserShaders() const;
    Q_INVOKABLE QVariantList listUserWidgets() const;
    Q_INVOKABLE bool installExampleScripts() const;
    Q_INVOKABLE void openFolderInFileManager(const QString &dirPath) const;
    Q_INVOKABLE bool isAllowedUserWidgetPath(const QString &path) const;

    // Ambient / Atmosphere Audio Folder (~/.config/rwall/ambient)
    Q_INVOKABLE QString userAmbientDir() const;
    Q_INVOKABLE QVariantList listUserAmbientTracks() const;

    // Custom Shape Presets (~/.config/rwall/shape_presets.json) for Circle & Equalizer
    Q_INVOKABLE QVariantList listShapePresets(const QString &kind) const;
    Q_INVOKABLE bool saveShapePreset(const QString &kind, const QString &name, const QVariantMap &data) const;
    Q_INVOKABLE bool deleteShapePreset(const QString &kind, const QString &name) const;
};
