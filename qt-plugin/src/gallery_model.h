#pragma once

#include <QAbstractListModel>
#include <QSet>
#include <QString>
#include <QThreadPool>
#include <QVector>
#include <QtQml/qqmlregistration.h>
#include <atomic>
#include <memory>

class RWallGalleryModel : public QAbstractListModel {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString folder READ folder WRITE setFolder NOTIFY folderChanged)
    Q_PROPERTY(QString searchQuery READ searchQuery WRITE setSearchQuery NOTIFY searchQueryChanged)
    Q_PROPERTY(bool favoritesOnly READ favoritesOnly WRITE setFavoritesOnly NOTIFY favoritesOnlyChanged)
    Q_PROPERTY(bool includeWorkshop READ includeWorkshop WRITE setIncludeWorkshop NOTIFY includeWorkshopChanged)
    Q_PROPERTY(int totalCount READ totalCount NOTIFY countChanged)
    Q_PROPERTY(int workshopCount READ workshopCount NOTIFY workshopCountChanged)
    Q_PROPERTY(QString workshopStatus READ workshopStatus NOTIFY workshopStatusChanged)

public:
    enum Roles {
        PathRole = Qt::UserRole + 1,
        TitleRole,
        ThumbUrlRole,
        MediaTypeRole,
        FavoriteRole,
        WorkshopRole,
    };

    explicit RWallGalleryModel(QObject *parent = nullptr);
    ~RWallGalleryModel() override;

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString folder() const { return m_folder; }
    void setFolder(const QString &dir);

    QString searchQuery() const { return m_searchQuery; }
    void setSearchQuery(const QString &q);

    bool favoritesOnly() const { return m_favoritesOnly; }
    void setFavoritesOnly(bool only);

    bool includeWorkshop() const { return m_includeWorkshop; }
    void setIncludeWorkshop(bool inc);

    int totalCount() const { return m_filtered.size(); }
    int workshopCount() const { return m_workshopCount; }
    QString workshopStatus() const { return m_workshopStatus; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE int scanWallpaperEngine();
    Q_INVOKABLE void toggleFavorite(const QString &path);
    Q_INVOKABLE bool isFavorite(const QString &path) const;

Q_SIGNALS:
    void folderChanged();
    void searchQueryChanged();
    void favoritesOnlyChanged();
    void includeWorkshopChanged();
    void countChanged();
    void workshopCountChanged();
    void workshopStatusChanged();

private:
    struct Entry {
        QString path;
        QString title;
        QString thumbPath;
        QString mediaType;  // "image" | "gif" | "video"
        bool isWorkshop = false;
        bool thumbReady = false;
    };

    void loadFavorites();
    void saveFavorites() const;
    void rebuildFiltered();
    void ensureThumbnail(const Entry &entry);
    QString cachePathFor(const QString &srcPath) const;
    static QString classifyExtension(const QString &ext);

    std::shared_ptr<std::atomic<bool>> m_alive;
    QThreadPool m_thumbPool;
    QString m_folder;
    QString m_searchQuery;
    bool m_favoritesOnly = false;
    bool m_includeWorkshop = false;
    int m_workshopCount = 0;
    QString m_workshopStatus;

    QSet<QString> m_favorites;
    QSet<QString> m_pendingThumbs;
    QVector<Entry> m_all;
    QVector<int> m_filtered;
};
