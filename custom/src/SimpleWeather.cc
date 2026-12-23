/****************************************************************************
 * AQGC Simple UI — wind for the S39 check before sending (see SimpleWeather.h)
 ****************************************************************************/
#include "SimpleWeather.h"
#include "SecureStore.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QUrl>
#include <QUrlQuery>
#include <cmath>
#include <limits>

#ifdef AQGC_HAS_WB_KEY
#include "aqgc_wb_key.h"     // generated in the build directory, see custom/custom.pri
#endif

namespace {
const char*  kStoreName  = "weatherbit/key";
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

bool SimpleWeather::ownKey() const
{
    return SecureStore::contains(QString::fromLatin1(kStoreName));
}

bool SimpleWeather::builtInKey() const
{
#ifdef AQGC_HAS_WB_KEY
    return true;
#else
    return false;
#endif
}

QString SimpleWeather::_key() const
{
    const QString own = QString::fromUtf8(SecureStore::get(QString::fromLatin1(kStoreName))).trimmed();
    if (!own.isEmpty()) {
        return own;
    }
#ifdef AQGC_HAS_WB_KEY
    QByteArray key(static_cast<int>(sizeof(kAqgcWBKeyData)), char(0));
    for (int i = 0; i < key.size(); i++) {
        key[i] = static_cast<char>(kAqgcWBKeyData[i] ^ kAqgcWBKeyMask[i]);
    }
    return QString::fromUtf8(key);
#else
    return QString();
#endif
}

void SimpleWeather::setOwnKey(const QString& key)
{
    const QString k = key.trimmed();
    if (k.isEmpty()) {
        SecureStore::remove(QString::fromLatin1(kStoreName));
    } else {
        SecureStore::put(QString::fromLatin1(kStoreName), k.toUtf8());
    }
    _cache.clear();
    if (_reply) {
        QNetworkReply* old = _reply;
        _reply = nullptr;       // its finished signal is ignored
        old->abort();
    }
    _set(QString(), kNaN, kNaN, kNaN, 0);
    emit keyChanged();
}

void SimpleWeather::_set(const QString& status, double speed, double gust, double dir, qint64 at)
{
    _status = status; _speed = speed; _gust = gust; _dir = dir; _fetchedAt = at;
    emit changed();
}

void SimpleWeather::request(double lat, double lon)
{
    if (!std::isfinite(lat) || !std::isfinite(lon) || std::fabs(lat) > 90.0 || std::fabs(lon) > 180.0
            || (lat == 0.0 && lon == 0.0)) {
        _set(QStringLiteral("error"), kNaN, kNaN, kNaN, 0);
        return;
    }
    const QString key = _key();
    if (key.isEmpty()) {
        _set(QStringLiteral("nokey"), kNaN, kNaN, kNaN, 0);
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
    if (_reply) {
        QNetworkReply* old = _reply;
        _reply = nullptr;       // its finished signal is ignored
        old->abort();
    }
    QUrl url(QStringLiteral("https://api.weatherbit.io/v2.0/current"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("lat"), la);
    q.addQueryItem(QStringLiteral("lon"), lo);
    q.addQueryItem(QStringLiteral("units"), QStringLiteral("M"));      // metric: wind in m/s
    q.addQueryItem(QStringLiteral("key"), key);
    url.setQuery(q);
    QNetworkRequest req(url);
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
        return;         // dropped for a newer request or a key change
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
    if (reply->error() != QNetworkReply::NoError || http != 200) {
        _set(QStringLiteral("error"), kNaN, kNaN, kNaN, 0);
        return;
    }
    const QJsonArray data = QJsonDocument::fromJson(reply->readAll()).object().value(QStringLiteral("data")).toArray();
    const QJsonObject o = data.isEmpty() ? QJsonObject() : data.first().toObject();
    const QJsonValue spd = o.value(QStringLiteral("wind_spd"));
    if (!spd.isDouble() || spd.toDouble() < 0.0) {
        _set(QStringLiteral("error"), kNaN, kNaN, kNaN, 0);
        return;
    }
    const QJsonValue gst = o.value(QStringLiteral("gust"));        // may be null
    const QJsonValue dir = o.value(QStringLiteral("wind_dir"));
    Entry e { spd.toDouble(), gst.isDouble() ? gst.toDouble() : kNaN, dir.isDouble() ? dir.toDouble() : kNaN,
              QDateTime::currentMSecsSinceEpoch() };
    _cache.insert(place, e);
    _set(QStringLiteral("ok"), e.speed, e.gust, e.dir, e.at);
}
