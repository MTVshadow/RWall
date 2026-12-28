#include "weather_watcher.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QUrl>
#include <QUrlQuery>

RWallWeather::RWallWeather(QObject *parent)
    : QObject(parent) {
    // Poll Open-Meteo every 30 minutes when active (polite, near-zero network/CPU).
    m_pollTimer.setInterval(30 * 60 * 1000);
    connect(&m_pollTimer, &QTimer::timeout, this, &RWallWeather::refresh);

    m_debounceTimer.setSingleShot(true);
    m_debounceTimer.setInterval(600);
    connect(&m_debounceTimer, &QTimer::timeout, this, &RWallWeather::refresh);
}

void RWallWeather::setActive(bool a) {
    if (m_active == a) {
        return;
    }
    m_active = a;
    Q_EMIT activeChanged();
    if (m_active) {
        m_pollTimer.start();
        refresh();
    } else {
        m_pollTimer.stop();
        m_debounceTimer.stop();
    }
}

void RWallWeather::setCity(const QString &c) {
    const QString clean = c.trimmed();
    if (m_city == clean) {
        return;
    }
    m_city = clean;
    m_hasCoords = false;
    m_geocodedQuery.clear();
    Q_EMIT cityChanged();
    if (m_active) {
        m_debounceTimer.start();
    }
}

void RWallWeather::refresh() {
    if (!m_active) {
        return;
    }
    const QString q = m_city.trimmed();
    if (q.isEmpty()) {
        return;
    }

    // Support direct "lat, lon" input (e.g., "50.45, 30.52") without geocoding roundtrip
    const QStringList parts = q.split(QLatin1Char(','));
    if (parts.size() == 2) {
        bool ok1 = false;
        bool ok2 = false;
        const double la = parts[0].trimmed().toDouble(&ok1);
        const double lo = parts[1].trimmed().toDouble(&ok2);
        if (ok1 && ok2 && la >= -90.0 && la <= 90.0 && lo >= -180.0 && lo <= 180.0) {
            m_lat = la;
            m_lon = lo;
            m_hasCoords = true;
            m_resolvedCity = q;
            fetchForecast();
            return;
        }
    }

    if (m_hasCoords && m_geocodedQuery.compare(q, Qt::CaseInsensitive) == 0) {
        fetchForecast();
    } else {
        startGeocode();
    }
}

void RWallWeather::startGeocode() {
    m_loading = true;
    m_errorText.clear();
    Q_EMIT weatherChanged();

    QUrl url(QStringLiteral("https://geocoding-api.open-meteo.com/v1/search"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("name"), m_city.trimmed());
    query.addQueryItem(QStringLiteral("count"), QStringLiteral("1"));
    query.addQueryItem(QStringLiteral("language"), QStringLiteral("uk"));
    query.addQueryItem(QStringLiteral("format"), QStringLiteral("json"));
    url.setQuery(query);

    QNetworkRequest req(url);
    req.setTransferTimeout(8000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("RWall/0.4 (KDE Plasma Wallpaper)"));

    QNetworkReply *reply = m_nam.get(req);
    const QString requestedCity = m_city.trimmed();
    connect(reply, &QNetworkReply::finished, this, [this, reply, requestedCity]() {
        reply->deleteLater();
        if (!m_active || requestedCity != m_city.trimmed()) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            m_loading = false;
            m_errorText = QStringLiteral("Немає зв'язку з Open-Meteo");
            Q_EMIT weatherChanged();
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QJsonArray results = doc.object().value(QStringLiteral("results")).toArray();
        if (results.isEmpty()) {
            m_loading = false;
            m_errorText = QStringLiteral("Місто не знайдено");
            Q_EMIT weatherChanged();
            return;
        }
        const QJsonObject first = results.first().toObject();
        m_lat = first.value(QStringLiteral("latitude")).toDouble();
        m_lon = first.value(QStringLiteral("longitude")).toDouble();
        m_resolvedCity = first.value(QStringLiteral("name")).toString(requestedCity);
        m_geocodedQuery = requestedCity;
        m_hasCoords = true;
        fetchForecast();
    });
}

void RWallWeather::fetchForecast() {
    m_loading = true;
    m_errorText.clear();
    Q_EMIT weatherChanged();

    QUrl url(QStringLiteral("https://api.open-meteo.com/v1/forecast"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("latitude"), QString::number(m_lat, 'f', 4));
    query.addQueryItem(QStringLiteral("longitude"), QString::number(m_lon, 'f', 4));
    query.addQueryItem(
        QStringLiteral("current"),
        QStringLiteral("temperature_2m,apparent_temperature,relative_humidity_2m,is_day,weather_code,wind_speed_10m")
    );
    query.addQueryItem(QStringLiteral("timezone"), QStringLiteral("auto"));
    url.setQuery(query);

    QNetworkRequest req(url);
    req.setTransferTimeout(8000);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("RWall/0.4 (KDE Plasma Wallpaper)"));

    QNetworkReply *reply = m_nam.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        m_loading = false;
        if (!m_active) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            m_errorText = QStringLiteral("Помилка оновлення погоди");
            Q_EMIT weatherChanged();
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QJsonObject cur = doc.object().value(QStringLiteral("current")).toObject();
        if (cur.isEmpty()) {
            m_errorText = QStringLiteral("Порожня відповідь Open-Meteo");
            Q_EMIT weatherChanged();
            return;
        }
        m_temperatureC = cur.value(QStringLiteral("temperature_2m")).toDouble();
        m_apparentC = cur.value(QStringLiteral("apparent_temperature")).toDouble(m_temperatureC);
        m_windKmh = cur.value(QStringLiteral("wind_speed_10m")).toDouble();
        m_humidityPct = cur.value(QStringLiteral("relative_humidity_2m")).toInt();
        m_weatherCode = cur.value(QStringLiteral("weather_code")).toInt();
        m_isDay = cur.value(QStringLiteral("is_day")).toInt(1) != 0;
        m_valid = true;
        m_errorText.clear();
        updateConditionStrings();
        Q_EMIT weatherChanged();
    });
}

void RWallWeather::updateConditionStrings() {
    m_isRaining = false;
    m_isSnowing = false;
    m_autoWeatherEffect = QStringLiteral("none");
    const int c = m_weatherCode;
    if (c == 0) {
        m_conditionText = m_isDay ? QStringLiteral("Ясно") : QStringLiteral("Ясна ніч");
        m_conditionIcon = m_isDay ? QStringLiteral("☀") : QStringLiteral("🌙");
        m_autoWeatherEffect = QStringLiteral("sun");
    } else if (c == 1 || c == 2) {
        m_conditionText = QStringLiteral("Мінлива хмарність");
        m_conditionIcon = m_isDay ? QStringLiteral("⛅") : QStringLiteral("☁");
        if (c == 1) {
            m_autoWeatherEffect = QStringLiteral("sun");
        }
    } else if (c == 3) {
        m_conditionText = QStringLiteral("Похмуро");
        m_conditionIcon = QStringLiteral("☁");
    } else if (c == 45 || c == 48) {
        m_conditionText = QStringLiteral("Туман");
        m_conditionIcon = QStringLiteral("🌫");
        m_autoWeatherEffect = QStringLiteral("fog");
    } else if (c >= 51 && c <= 57) {
        m_conditionText = QStringLiteral("Мряка");
        m_conditionIcon = QStringLiteral("🌦");
        m_isRaining = true;
        m_autoWeatherEffect = QStringLiteral("rain");
    } else if ((c >= 61 && c <= 67) || (c >= 80 && c <= 82)) {
        m_conditionText = (c >= 65 || c == 82) ? QStringLiteral("Сильний дощ") : QStringLiteral("Дощ");
        m_conditionIcon = QStringLiteral("🌧");
        m_isRaining = true;
        m_autoWeatherEffect = QStringLiteral("rain");
    } else if ((c >= 71 && c <= 77) || c == 85 || c == 86) {
        m_conditionText = QStringLiteral("Сніг");
        m_conditionIcon = QStringLiteral("❄");
        m_isSnowing = true;
        m_autoWeatherEffect = QStringLiteral("snow");
    } else if (c >= 95) {
        m_conditionText = QStringLiteral("Гроза");
        m_conditionIcon = QStringLiteral("⛈");
        m_isRaining = true;
        m_autoWeatherEffect = QStringLiteral("storm");
    } else {
        m_conditionText = QStringLiteral("Хмарно");
        m_conditionIcon = QStringLiteral("☁");
    }
}
