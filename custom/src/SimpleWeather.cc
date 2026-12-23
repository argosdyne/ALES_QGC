/****************************************************************************
 * AQGC Simple UI — wind for the S39 check before sending (see SimpleWeather.h)
 ****************************************************************************/
#include "SimpleWeather.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QUrl>
#include <QUrlQuery>
#include <algorithm>
#include <cmath>
#include <limits>

namespace {
const qint64 kCacheMs    = 30 * 60 * 1000;
const int    kTimeoutMs  = 10000;
const double kNaN        = std::numeric_limits<double>::quiet_NaN();
}

SimpleWeather::SimpleWeather(QObject* parent)
    : QObject(parent)
    , _nam(new QNetworkAccessManager(this))
    , _speed(kNaN)
    , _gust(kNaN)
    , _dir(kNaN)
{
}

void SimpleWeather::_set(const QString& status, double speed, double gust, double dir, qint64 at)
{
    _status = status; _speed = speed; _gust = gust; _dir = dir; _fetchedAt = at;
    emit changed();
}

void SimpleWeather::request(double lat, double lon)
{
    // a reply still running is for an older place: drop it first, also when this call ends early (cache hit, no
    // place), or it would overwrite this place's values when it arrives (code review of PR #395)
    if (_reply) {
        QNetworkReply* old = _reply;
        _reply = nullptr;       // its finished signal is ignored
        old->abort();
    }
    if (!std::isfinite(lat) || !std::isfinite(lon) || std::fabs(lat) > 90.0 || std::fabs(lon) > 180.0
            || (lat == 0.0 && lon == 0.0)) {
        _set(QStringLiteral("error"), kNaN, kNaN, kNaN, 0);
        return;
    }
    // about 1 km: the place is not sent more exactly than the wind needs
    const QString la = QString::number(std::round(lat * 100.0) / 100.0, 'f', 2);
    const QString lo = QString::number(std::round(lon * 100.0) / 100.0, 'f', 2);
    const QString place = la + QLatin1Char(',') + lo;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const auto it = _cache.constFind(place);
    if (it != _cache.constEnd() && now - it->at < kCacheMs) {
        _set(QStringLiteral("ok"), it->speed, it->gust, it->dir, it->at);
        return;
    }
    // "complete" carries wind_speed_of_gust where the model has it (not everywhere, e.g. not in Korea)
    QUrl url(QStringLiteral("https://api.met.no/weatherapi/locationforecast/2.0/complete"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("lat"), la);
    q.addQueryItem(QStringLiteral("lon"), lo);
    url.setQuery(q);
    QNetworkRequest req(url);
    // MET Norway terms: identify the application with a contact; a generic agent is blocked. No personal data: the
    // public repository address is the contact (user 2026-12-23).
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("AlesQGC/2.0 github.com/argosdyne/ALES_QGC"));
    req.setTransferTimeout(kTimeoutMs);
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    _set(QStringLiteral("loading"), kNaN, kNaN, kNaN, 0);
    QNetworkReply* reply = _nam->get(req);
    _reply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, place]() { _finished(reply, place); });
}

void SimpleWeather::_finished(QNetworkReply* reply, const QString& place)
{
    reply->deleteLater();
    if (reply != _reply) {
        return;         // dropped for a newer request
    }
    _reply = nullptr;
    const int http = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (http == 401 || http == 403) {
        _set(QStringLiteral("refused"), kNaN, kNaN, kNaN, 0);
        return;
    }
    if (http == 429) {
        _set(QStringLiteral("limit"), kNaN, kNaN, kNaN, 0);
        return;
    }
    // 203 = this API version is deprecated, the data is still good
    if (reply->error() != QNetworkReply::NoError || (http != 200 && http != 203)) {
        _set(QStringLiteral("error"), kNaN, kNaN, kNaN, 0);
        return;
    }
    // Forecast for the next 2 hours: the strongest wind and gust of the hourly steps from the hour now on; the
    // direction of the first step
    const QJsonArray ts = QJsonDocument::fromJson(reply->readAll()).object().value(QStringLiteral("properties"))
                              .toObject().value(QStringLiteral("timeseries")).toArray();
    const QDateTime nowUtc = QDateTime::currentDateTimeUtc();
    double speed = kNaN, gust = kNaN, dir = kNaN;
    for (const QJsonValue& v : ts) {
        const QJsonObject step = v.toObject();
        const QDateTime t = QDateTime::fromString(step.value(QStringLiteral("time")).toString(), Qt::ISODate);
        if (!t.isValid() || t.secsTo(nowUtc) >= 3600) {
            continue;       // more than an hour old
        }
        if (nowUtc.secsTo(t) > 2 * 3600) {
            break;
        }
        const QJsonObject d = step.value(QStringLiteral("data")).toObject().value(QStringLiteral("instant"))
                                  .toObject().value(QStringLiteral("details")).toObject();
        const QJsonValue s = d.value(QStringLiteral("wind_speed"));
        const QJsonValue g = d.value(QStringLiteral("wind_speed_of_gust"));
        const QJsonValue w = d.value(QStringLiteral("wind_from_direction"));
        if (s.isDouble() && s.toDouble() >= 0.0) {
            speed = std::isfinite(speed) ? std::max(speed, s.toDouble()) : s.toDouble();
        }
        if (g.isDouble() && g.toDouble() >= 0.0) {
            gust = std::isfinite(gust) ? std::max(gust, g.toDouble()) : g.toDouble();
        }
        if (!std::isfinite(dir) && w.isDouble()) {
            dir = w.toDouble();
        }
    }
    if (!std::isfinite(speed)) {
        _set(QStringLiteral("error"), kNaN, kNaN, kNaN, 0);
        return;
    }
    Entry e { speed, gust, dir, QDateTime::currentMSecsSinceEpoch() };
    _cache.insert(place, e);
    _set(QStringLiteral("ok"), e.speed, e.gust, e.dir, e.at);
}
