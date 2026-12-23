/****************************************************************************
 * AQGC Simple UI — wind for the S39 check before sending (Figma S39, bug #41557).
 *
 * Source: MET Norway Locationforecast 2.0 (user 2026-12-23: free, commercial use allowed, no key; data CC BY 4.0,
 * so the row names "MET Norway"). The forecast for the next 2 hours at the start of the route: the strongest wind and
 * gust. Gusts are not given everywhere (not in Korea): then only the wind speed is known.
 * The position is sent rounded to 0.01° (about 1 km); answers are kept 30 min per rounded place (the terms ask
 * clients not to ask again before the data changes). The request carries no personal data.
 ****************************************************************************/
#pragma once

#include <QHash>
#include <QObject>
#include <QPointer>
#include <QString>

class QNetworkAccessManager;
class QNetworkReply;

class SimpleWeather : public QObject
{
    Q_OBJECT
public:
    explicit SimpleWeather(QObject* parent = nullptr);

    /// "" not asked yet · loading · ok · refused (the service refused this app) · limit (too many requests) · error
    Q_PROPERTY(QString status     READ status     NOTIFY changed)
    /// strongest forecast wind at 10 m above the ground in the next 2 hours, m/s (NaN when not known); gust may be NaN
    /// while the speed is known
    Q_PROPERTY(double  windSpeed  READ windSpeed  NOTIFY changed)
    Q_PROPERTY(double  windGust   READ windGust   NOTIFY changed)
    /// direction the wind comes from, degrees (NaN when not known)
    Q_PROPERTY(double  windDir    READ windDir    NOTIFY changed)
    /// when the shown values were fetched (ms since epoch, 0 = none)
    Q_PROPERTY(qint64  fetchedAt  READ fetchedAt  NOTIFY changed)

    QString status     () const { return _status; }
    double  windSpeed  () const { return _speed; }
    double  windGust   () const { return _gust; }
    double  windDir    () const { return _dir; }
    qint64  fetchedAt  () const { return _fetchedAt; }

    /// wind at this place: from the 30-minute cache, else one request (an older request still running is dropped)
    Q_INVOKABLE void request    (double lat, double lon);

signals:
    void changed    ();

private:
    struct Entry { double speed; double gust; double dir; qint64 at; };

    void    _set        (const QString& status, double speed, double gust, double dir, qint64 at);
    void    _finished   (QNetworkReply* reply, const QString& place);

    QNetworkAccessManager*  _nam = nullptr;
    QPointer<QNetworkReply> _reply;
    QHash<QString, Entry>   _cache;
    QString                 _status;
    double                  _speed;
    double                  _gust;
    double                  _dir;
    qint64                  _fetchedAt = 0;
};
