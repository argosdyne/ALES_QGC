/****************************************************************************
 * AQGC Simple UI — wind for the S39 check before sending (Figma S39, bug #41557).
 *
 * Source: Weatherbit current weather (/v2.0/current), the same API argosALES uses (user decision 2026-12-23).
 * AQGC's own Weatherbit key, built in like argosALES (user 2026-12-23: no key screen). It is not in the public
 * repository: custom/tools/wbkey/gen_wb_key.ps1 writes aqgc_wb_key.h into the build directory before qmake.
 * A build without it (e.g. GitHub CI) makes no request and S39 says the wind is not checked.
 * The position is sent rounded to 0.01° (about 1 km); answers are kept 30 min per rounded place (the Weatherbit
 * free plan allows 50 calls a day). The key and the request URL are never logged.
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

    /// this build has a key: requests are made
    Q_PROPERTY(bool    hasKey     READ hasKey     CONSTANT)
    /// "" not asked yet · loading · ok · nokey · refused (key not accepted) · limit (daily calls used up) · error
    Q_PROPERTY(QString status     READ status     NOTIFY changed)
    /// wind at 10 m above the ground, m/s (NaN when not known); gust may be NaN while the speed is known
    Q_PROPERTY(double  windSpeed  READ windSpeed  NOTIFY changed)
    Q_PROPERTY(double  windGust   READ windGust   NOTIFY changed)
    /// direction the wind comes from, degrees (NaN when not known)
    Q_PROPERTY(double  windDir    READ windDir    NOTIFY changed)
    /// when the shown values were fetched (ms since epoch, 0 = none)
    Q_PROPERTY(qint64  fetchedAt  READ fetchedAt  NOTIFY changed)

    bool    hasKey     () const { return !_key().isEmpty(); }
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

    QString _key        () const;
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
