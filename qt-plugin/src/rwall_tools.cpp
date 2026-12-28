#include "rwall_tools.h"
#include "rwall_core.h"

#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>

namespace {
QString takeRustString(char *ptr) {
    if (!ptr) {
        return QString();
    }
    QString out = QString::fromUtf8(ptr);
    rwall_free_string(ptr);
    return out;
}
}  // namespace

RWallTools::RWallTools(QObject *parent)
    : QObject(parent) {}

QString RWallTools::getProfilesJson() const {
    return takeRustString(rwall_profiles_get_json());
}

bool RWallTools::saveProfileJson(const QString &name, const QString &profileJson) {
    const QByteArray n = name.trimmed().toUtf8();
    const QByteArray j = profileJson.toUtf8();
    return rwall_profile_save_json(n.constData(), j.constData()) == 0;
}

bool RWallTools::loadProfile(const QString &name, const QString &output) {
    const QByteArray n = name.trimmed().toUtf8();
    const QByteArray o = output.trimmed().toUtf8();
    return rwall_profile_load(n.constData(), o.isEmpty() ? nullptr : o.constData()) == 0;
}

bool RWallTools::deleteProfile(const QString &name) {
    const QByteArray n = name.trimmed().toUtf8();
    return rwall_profile_delete(n.constData()) == 0;
}

bool RWallTools::setDayNightJson(const QString &scheduleJson) {
    const QByteArray j = scheduleJson.toUtf8();
    return rwall_day_night_set_json(j.constData()) == 0;
}

QString RWallTools::exportPack(
    const QString &destPath,
    const QString &name,
    const QString &profileJson,
    const QString &customShader,
    const QString &uiConfigJson
) {
    const QByteArray dest = destPath.trimmed().toUtf8();
    const QByteArray nm = name.trimmed().toUtf8();
    const QByteArray prof = profileJson.toUtf8();
    const QByteArray sh = customShader.trimmed().toUtf8();
    const QByteArray ui = uiConfigJson.toUtf8();
    return takeRustString(rwall_pack_export_json(
        dest.constData(),
        nm.isEmpty() ? nullptr : nm.constData(),
        prof.isEmpty() ? nullptr : prof.constData(),
        sh.isEmpty() ? nullptr : sh.constData(),
        ui.isEmpty() ? nullptr : ui.constData()
    ));
}

QString RWallTools::importPack(const QString &srcPath, bool applyNow) {
    const QByteArray src = srcPath.trimmed().toUtf8();
    return takeRustString(rwall_pack_import_json(src.constData(), applyNow ? 1 : 0));
}

void RWallTools::setHwAccel(bool enabled) {
    rwall_set_hwaccel(enabled ? 1 : 0);
}

QString RWallTools::defaultWallpapersDir() const {
    const QString homeWall = QDir::homePath() + QStringLiteral("/Wallpapers");
    if (QFileInfo::exists(homeWall) && QFileInfo(homeWall).isDir()) {
        return homeWall;
    }
    const QString pics = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    if (!pics.isEmpty() && QFileInfo::exists(pics)) {
        return pics;
    }
    return QDir::homePath();
}
