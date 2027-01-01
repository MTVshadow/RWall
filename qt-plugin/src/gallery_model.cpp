#include "gallery_model.h"
#include "rwall_core.h"

#include <QCryptographicHash>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QPointer>
#include <QRunnable>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>

namespace {
QString favoritesFilePath() {
    QString cfg = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    if (cfg.isEmpty()) {
        cfg = QDir::homePath() + QStringLiteral("/.config");
    }
    return cfg + QStringLiteral("/rwall/favorites.json");
}

QString thumbsCacheDir() {
    QString cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation);
    if (cache.isEmpty()) {
        cache = QDir::homePath() + QStringLiteral("/.cache");
    }
    return cache + QStringLiteral("/rwall/thumbs");
}

QStringList workshopSearchDirs() {
    const QString home = QDir::homePath();
    return {
        home + QStringLiteral("/.local/share/Steam/steamapps/workshop/content/431960"),
        home + QStringLiteral("/.steam/steam/steamapps/workshop/content/431960"),
        home + QStringLiteral("/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/workshop/content/431960"),
    };
}
}  // namespace

RWallGalleryModel::RWallGalleryModel(QObject *parent)
    : QAbstractListModel(parent)
    , m_alive(std::make_shared<std::atomic<bool>>(true)) {
    m_thumbPool.setMaxThreadCount(2);
    loadFavorites();
}

RWallGalleryModel::~RWallGalleryModel() {
    m_alive->store(false, std::memory_order_release);
    m_thumbPool.clear();
}

int RWallGalleryModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) {
        return 0;
    }
    return m_filtered.size();
}

QVariant RWallGalleryModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_filtered.size()) {
        return {};
    }
    const Entry &e = m_all.at(m_filtered.at(index.row()));
    switch (role) {
        case PathRole:
            return e.path;
        case TitleRole:
            return e.title;
        case ThumbUrlRole:
            if (e.thumbReady && !e.thumbPath.isEmpty()) {
                return QUrl::fromLocalFile(e.thumbPath).toString();
            }
            const_cast<RWallGalleryModel *>(this)->ensureThumbnail(e);
            return QString();
        case MediaTypeRole:
            return e.mediaType;
        case FavoriteRole:
            return m_favorites.contains(e.path);
        case WorkshopRole:
            return e.isWorkshop;
        default:
            return {};
    }
}

QHash<int, QByteArray> RWallGalleryModel::roleNames() const {
    return {
        {PathRole, "path"},
        {TitleRole, "title"},
        {ThumbUrlRole, "thumbUrl"},
        {MediaTypeRole, "mediaType"},
        {FavoriteRole, "favorite"},
        {WorkshopRole, "isWorkshop"},
    };
}

QString RWallGalleryModel::classifyExtension(const QString &ext) {
    const QString e = ext.toLower();
    if (e == QLatin1String("mp4") || e == QLatin1String("webm") || e == QLatin1String("mkv") ||
        e == QLatin1String("mov") || e == QLatin1String("m4v") || e == QLatin1String("avi")) {
        return QStringLiteral("video");
    }
    if (e == QLatin1String("gif")) {
        return QStringLiteral("gif");
    }
    if (e == QLatin1String("png") || e == QLatin1String("jpg") || e == QLatin1String("jpeg") ||
        e == QLatin1String("webp") || e == QLatin1String("bmp") || e == QLatin1String("qoi")) {
        return QStringLiteral("image");
    }
    return QString();
}

void RWallGalleryModel::setFolder(const QString &dir) {
    QString clean = dir.trimmed();
    if (clean.startsWith(QStringLiteral("file://"))) {
        clean = QUrl(clean).toLocalFile();
    }
    if (m_folder == clean) {
        return;
    }
    m_folder = clean;
    Q_EMIT folderChanged();
    refresh();
}

void RWallGalleryModel::setSearchQuery(const QString &q) {
    if (m_searchQuery == q) {
        return;
    }
    m_searchQuery = q;
    Q_EMIT searchQueryChanged();
    rebuildFiltered();
}

void RWallGalleryModel::setFavoritesOnly(bool only) {
    if (m_favoritesOnly == only) {
        return;
    }
    m_favoritesOnly = only;
    Q_EMIT favoritesOnlyChanged();
    rebuildFiltered();
}

void RWallGalleryModel::setIncludeWorkshop(bool inc) {
    if (m_includeWorkshop == inc) {
        return;
    }
    m_includeWorkshop = inc;
    Q_EMIT includeWorkshopChanged();
    refresh();
}

QString RWallGalleryModel::cachePathFor(const QString &srcPath) const {
    const QFileInfo fi(srcPath);
    const QByteArray key = (srcPath + QLatin1Char('|') +
                            QString::number(fi.lastModified().toSecsSinceEpoch()) +
                            QLatin1Char('|') + QString::number(fi.size()))
                               .toUtf8();
    const QByteArray hash = QCryptographicHash::hash(key, QCryptographicHash::Sha1).toHex().left(20);
    return thumbsCacheDir() + QLatin1Char('/') + QString::fromLatin1(hash) + QStringLiteral(".jpg");
}

void RWallGalleryModel::refresh() {
    m_all.clear();
    m_pendingThumbs.clear();
    m_workshopCount = 0;

    QSet<QString> seen;

    if (!m_folder.isEmpty() && QFileInfo::exists(m_folder)) {
        QDir dir(m_folder);
        const QFileInfoList files = dir.entryInfoList(QDir::Files | QDir::Readable, QDir::Name | QDir::IgnoreCase);
        for (const QFileInfo &fi : files) {
            const QString kind = classifyExtension(fi.suffix());
            if (kind.isEmpty()) {
                continue;
            }
            const QString abs = fi.absoluteFilePath();
            if (seen.contains(abs)) {
                continue;
            }
            seen.insert(abs);
            Entry e;
            e.path = abs;
            e.title = fi.completeBaseName();
            e.mediaType = kind;
            e.thumbPath = cachePathFor(abs);
            e.thumbReady = QFileInfo::exists(e.thumbPath);
            m_all.push_back(std::move(e));
        }
    }

    if (m_includeWorkshop) {
        int found = 0;
        QSet<QString> scannedDirs;
        for (const QString &wsRoot : workshopSearchDirs()) {
            const QFileInfo rootFi(wsRoot);
            if (!rootFi.exists() || !rootFi.isDir()) {
                continue;
            }
            const QString canonicalRoot = rootFi.canonicalFilePath();
            if (scannedDirs.contains(canonicalRoot)) {
                continue;
            }
            scannedDirs.insert(canonicalRoot);

            QDir rootDir(canonicalRoot);
            const QFileInfoList subdirs = rootDir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);
            for (const QFileInfo &sub : subdirs) {
                const QString projPath = sub.absoluteFilePath() + QStringLiteral("/project.json");
                QFile pf(projPath);
                if (!pf.open(QIODevice::ReadOnly)) {
                    continue;
                }
                const QJsonDocument doc = QJsonDocument::fromJson(pf.readAll());
                if (!doc.isObject()) {
                    continue;
                }
                const QJsonObject obj = doc.object();
                const QString subCanonical = sub.canonicalFilePath();
                if (subCanonical.isEmpty()) {
                    continue;
                }
                const QString relFile = obj.value(QStringLiteral("file")).toString();
                if (relFile.isEmpty()) {
                    continue;
                }
                const QFileInfo mediaFi(subCanonical + QLatin1Char('/') + relFile);
                const QString mediaCanonical = mediaFi.canonicalFilePath();
                if (!mediaFi.exists() || !mediaFi.isFile() ||
                    !mediaCanonical.startsWith(subCanonical + QLatin1Char('/'))) {
                    continue;
                }
                const QString kind = classifyExtension(mediaFi.suffix());
                if (kind.isEmpty()) {
                    continue;  // Skip proprietary WE .pkg scenes / web pages
                }
                const QString abs = mediaCanonical;
                if (seen.contains(abs)) {
                    continue;
                }
                seen.insert(abs);

                Entry e;
                e.path = abs;
                const QString title = obj.value(QStringLiteral("title")).toString().trimmed();
                e.title = title.isEmpty() ? mediaFi.completeBaseName() : title;
                e.mediaType = kind;
                e.isWorkshop = true;

                // Prefer Wallpaper Engine's own bundled preview image for instant zero-CPU thumbnails!
                const QString prevRel = obj.value(QStringLiteral("preview")).toString();
                const QFileInfo prevFi(subCanonical + QLatin1Char('/') + prevRel);
                const QString prevCanonical = prevFi.canonicalFilePath();
                if (!prevRel.isEmpty() && prevFi.exists() && prevFi.isFile() &&
                    prevCanonical.startsWith(subCanonical + QLatin1Char('/'))) {
                    e.thumbPath = prevCanonical;
                    e.thumbReady = true;
                } else {
                    e.thumbPath = cachePathFor(abs);
                    e.thumbReady = QFileInfo::exists(e.thumbPath);
                }
                m_all.push_back(std::move(e));
                ++found;
            }
        }
        m_workshopCount = found;
        if (found > 0) {
            m_workshopStatus = QStringLiteral("Знайдено %1 шпалер із Wallpaper Engine").arg(found);
        } else {
            m_workshopStatus = QStringLiteral("Steam Workshop (431960) відео/фото шпалер не знайдено");
        }
        Q_EMIT workshopCountChanged();
        Q_EMIT workshopStatusChanged();
    }

    rebuildFiltered();
}

int RWallGalleryModel::scanWallpaperEngine() {
    if (!m_includeWorkshop) {
        m_includeWorkshop = true;
        Q_EMIT includeWorkshopChanged();
    }
    refresh();
    return m_workshopCount;
}

void RWallGalleryModel::rebuildFiltered() {
    beginResetModel();
    m_filtered.clear();
    const QString q = m_searchQuery.trimmed().toLower();
    for (int i = 0; i < m_all.size(); ++i) {
        const Entry &e = m_all.at(i);
        if (m_favoritesOnly && !m_favorites.contains(e.path)) {
            continue;
        }
        if (!q.isEmpty() && !e.title.toLower().contains(q) && !e.mediaType.contains(q)) {
            continue;
        }
        m_filtered.push_back(i);
    }
    // Sort favorites first, then alphabetically by title
    std::stable_sort(m_filtered.begin(), m_filtered.end(), [this](int a, int b) {
        const bool fa = m_favorites.contains(m_all.at(a).path);
        const bool fb = m_favorites.contains(m_all.at(b).path);
        if (fa != fb) {
            return fa;
        }
        return m_all.at(a).title.compare(m_all.at(b).title, Qt::CaseInsensitive) < 0;
    });
    endResetModel();
    Q_EMIT countChanged();
}

void RWallGalleryModel::ensureThumbnail(const Entry &entry) {
    if (entry.thumbReady || entry.thumbPath.isEmpty() || m_pendingThumbs.contains(entry.path)) {
        return;
    }
    m_pendingThumbs.insert(entry.path);

    const QString src = entry.path;
    const QString dst = entry.thumbPath;
    auto alive = m_alive;
    QPointer<RWallGalleryModel> self(this);

    m_thumbPool.start([src, dst, alive, self]() {
        if (!alive->load(std::memory_order_acquire)) {
            return;
        }
        const QByteArray srcUtf8 = src.toUtf8();
        const QByteArray dstUtf8 = dst.toUtf8();
        const int rc = rwall_generate_thumbnail(srcUtf8.constData(), dstUtf8.constData(), 280);
        if (rc != 0 || !alive->load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(
            self,
            [self, src, dst]() {
                if (!self) {
                    return;
                }
                self->m_pendingThumbs.remove(src);
                for (int i = 0; i < self->m_all.size(); ++i) {
                    if (self->m_all[i].path == src) {
                        self->m_all[i].thumbPath = dst;
                        self->m_all[i].thumbReady = true;
                        const int row = self->m_filtered.indexOf(i);
                        if (row >= 0) {
                            const QModelIndex idx = self->index(row, 0);
                            Q_EMIT self->dataChanged(idx, idx, {ThumbUrlRole});
                        }
                        break;
                    }
                }
            },
            Qt::QueuedConnection
        );
    });
}

void RWallGalleryModel::toggleFavorite(const QString &path) {
    if (path.isEmpty()) {
        return;
    }
    if (m_favorites.contains(path)) {
        m_favorites.remove(path);
    } else {
        m_favorites.insert(path);
    }
    saveFavorites();
    rebuildFiltered();
}

bool RWallGalleryModel::isFavorite(const QString &path) const {
    return m_favorites.contains(path);
}

void RWallGalleryModel::loadFavorites() {
    m_favorites.clear();
    QFile f(favoritesFilePath());
    if (!f.open(QIODevice::ReadOnly)) {
        return;
    }
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isArray()) {
        return;
    }
    for (const QJsonValue &v : doc.array()) {
        const QString s = v.toString();
        if (!s.isEmpty()) {
            m_favorites.insert(s);
        }
    }
}

void RWallGalleryModel::saveFavorites() const {
    const QString path = favoritesFilePath();
    QDir().mkpath(QFileInfo(path).absolutePath());
    QJsonArray arr;
    for (const QString &s : m_favorites) {
        arr.append(s);
    }
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly)) {
        f.write(QJsonDocument(arr).toJson(QJsonDocument::Indented));
        f.commit();
    }
}
