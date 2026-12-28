#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

class RWallWeather : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(QString city READ city WRITE setCity NOTIFY cityChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY weatherChanged)
    Q_PROPERTY(bool valid READ valid NOTIFY weatherChanged)
    Q_PROPERTY(QString errorText READ errorText NOTIFY weatherChanged)
    Q_PROPERTY(QString resolvedCity READ resolvedCity NOTIFY weatherChanged)
    Q_PROPERTY(double temperatureC READ temperatureC NOTIFY weatherChanged)
    Q_PROPERTY(double apparentC READ apparentC NOTIFY weatherChanged)
    Q_PROPERTY(double windKmh READ windKmh NOTIFY weatherChanged)
    Q_PROPERTY(int humidityPct READ humidityPct NOTIFY weatherChanged)
    Q_PROPERTY(int weatherCode READ weatherCode NOTIFY weatherChanged)
    Q_PROPERTY(bool isDay READ isDay NOTIFY weatherChanged)
    Q_PROPERTY(QString conditionText READ conditionText NOTIFY weatherChanged)
    Q_PROPERTY(QString conditionIcon READ conditionIcon NOTIFY weatherChanged)
    Q_PROPERTY(bool isRaining READ isRaining NOTIFY weatherChanged)
    Q_PROPERTY(bool isSnowing READ isSnowing NOTIFY weatherChanged)
    Q_PROPERTY(QString autoWeatherEffect READ autoWeatherEffect NOTIFY weatherChanged)

public:
    explicit RWallWeather(QObject *parent = nullptr);

    bool active() const { return m_active; }
    void setActive(bool a);

    QString city() const { return m_city; }
    void setCity(const QString &c);

    bool loading() const { return m_loading; }
    bool valid() const { return m_valid; }
    QString errorText() const { return m_errorText; }
    QString resolvedCity() const { return m_resolvedCity; }
    double temperatureC() const { return m_temperatureC; }
    double apparentC() const { return m_apparentC; }
    double windKmh() const { return m_windKmh; }
    int humidityPct() const { return m_humidityPct; }
    int weatherCode() const { return m_weatherCode; }
    bool isDay() const { return m_isDay; }
    QString conditionText() const { return m_conditionText; }
    QString conditionIcon() const { return m_conditionIcon; }
    bool isRaining() const { return m_isRaining; }
    bool isSnowing() const { return m_isSnowing; }
    QString autoWeatherEffect() const { return m_autoWeatherEffect; }

    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void activeChanged();
    void cityChanged();
    void weatherChanged();

private:
    void startGeocode();
    void fetchForecast();
    void updateConditionStrings();

    QNetworkAccessManager m_nam;
    QTimer m_pollTimer;
    QTimer m_debounceTimer;

    bool m_active = false;
    QString m_city = QStringLiteral("Kyiv");
    QString m_geocodedQuery;
    double m_lat = 50.4501;
    double m_lon = 30.5234;
    bool m_hasCoords = false;

    bool m_loading = false;
    bool m_valid = false;
    QString m_errorText;
    QString m_resolvedCity;
    double m_temperatureC = 0.0;
    double m_apparentC = 0.0;
    double m_windKmh = 0.0;
    int m_humidityPct = 0;
    int m_weatherCode = 0;
    bool m_isDay = true;
    QString m_conditionText;
    QString m_conditionIcon;
    bool m_isRaining = false;
    bool m_isSnowing = false;
    QString m_autoWeatherEffect = QStringLiteral("none");
};
