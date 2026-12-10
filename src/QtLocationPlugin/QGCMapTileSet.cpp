/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


/**
 * @file
 *   @brief Map Tile Set
 *
 *   @author Gus Grubba <gus@auterion.com>
 *
 */

#include "QGCMapEngine.h"
#include "QGCMapTileSet.h"
#include "QGCMapEngineManager.h"
#include "QGCFileDownload.h"
#include "TerrainTile.h"

#include <QSettings>
#include <QNetworkReply>
#include <math.h>

static bool downloadedTileIsImage(const QByteArray& image)
{
    static const unsigned char pngSig[]  = {0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A};
    static const unsigned char jpegSig[] = {0xFF, 0xD8, 0xFF};
    static const unsigned char gifSig[]  = {0x47, 0x49, 0x46, 0x38};
    return image.startsWith(QByteArray(reinterpret_cast<const char*>(pngSig), int(sizeof(pngSig))))
        || image.startsWith(QByteArray(reinterpret_cast<const char*>(jpegSig), int(sizeof(jpegSig))))
        || image.startsWith(QByteArray(reinterpret_cast<const char*>(gifSig), int(sizeof(gifSig))));
}

QGC_LOGGING_CATEGORY(QGCCachedTileSetLog, "QGCCachedTileSetLog")

#define TILE_BATCH_SIZE      256

//-----------------------------------------------------------------------------
QGCCachedTileSet::QGCCachedTileSet(const QString& name)
    : _name(name)
    , _topleftLat(0.0)
    , _topleftLon(0.0)
    , _bottomRightLat(0.0)
    , _bottomRightLon(0.0)
    , _totalTileCount(0)
    , _totalTileSize(0)
    , _uniqueTileCount(0)
    , _uniqueTileSize(0)
    , _savedTileCount(0)
    , _savedTileSize(0)
    , _minZoom(3)
    , _maxZoom(3)
    , _defaultSet(false)
    , _deleting(false)
    , _downloading(false)
    , _id(0)
    , _type("Invalid")
    , _networkManager(nullptr)
    , _errorCount(0)
    , _noMoreTiles(false)
    , _batchRequested(false)
    , _manager(nullptr)
    , _selected(false)
{

}

//-----------------------------------------------------------------------------
QGCCachedTileSet::~QGCCachedTileSet()
{
    // Requests still running (a set deleted while downloading, or right after Cancel) are aborted and deleted
    // before their network manager: they have no parent and would otherwise call back into a deleted set
    // (Tuleap bug #22472: app crash on Cancel Download -> Delete).
    _stopDownloads();
    delete _networkManager;
    _networkManager = nullptr;
}

//-----------------------------------------------------------------------------
QString
QGCCachedTileSet::errorCountStr() const
{
    return QGCMapEngine::numberToString(_errorCount);
}

//-----------------------------------------------------------------------------
QString
QGCCachedTileSet::totalTileCountStr() const
{
    return QGCMapEngine::numberToString(_totalTileCount);
}

//-----------------------------------------------------------------------------
QString
QGCCachedTileSet::totalTilesSizeStr() const
{
    return QGCMapEngine::bigSizeToString(_totalTileSize);
}

//-----------------------------------------------------------------------------
QString
QGCCachedTileSet::uniqueTileSizeStr() const
{
    return QGCMapEngine::bigSizeToString(_uniqueTileSize);
}

//-----------------------------------------------------------------------------
QString
QGCCachedTileSet::uniqueTileCountStr() const
{
    return QGCMapEngine::numberToString(_uniqueTileCount);
}

//-----------------------------------------------------------------------------
QString
QGCCachedTileSet::savedTileCountStr() const
{
    return QGCMapEngine::numberToString(_savedTileCount);
}

//-----------------------------------------------------------------------------
QString
QGCCachedTileSet::savedTileSizeStr() const
{
    return QGCMapEngine::bigSizeToString(_savedTileSize);
}

//-----------------------------------------------------------------------------
QString
QGCCachedTileSet::downloadStatus()
{
    if(_defaultSet) {
        return totalTilesSizeStr();
    }
    if(_totalTileCount <= _savedTileCount) {
        return savedTileSizeStr();
    } else {
        return savedTileSizeStr() + " / " + totalTilesSizeStr();
    }
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::createDownloadTask()
{
    if(!_downloading) {
        _errorCount   = 0;
        _downloading  = true;
        _noMoreTiles  = false;
        emit downloadingChanged();
        emit errorCountChanged();
    }
    QGCGetTileDownloadListTask* task = new QGCGetTileDownloadListTask(_id, TILE_BATCH_SIZE);
    connect(task, &QGCGetTileDownloadListTask::tileListFetched, this, &QGCCachedTileSet::_tileListFetched);
    if(_manager)
        connect(task, &QGCMapTask::error, _manager, &QGCMapEngineManager::taskError);
    getQGCMapEngine()->addTask(task);
    emit totalTileCountChanged();
    emit totalTilesSizeChanged();
    _batchRequested = true;
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::resumeDownloadTask()
{
    //-- Reset and download error flag (for all tiles)
    QGCUpdateTileDownloadStateTask* task = new QGCUpdateTileDownloadStateTask(_id, QGCTile::StatePending, "*");
    getQGCMapEngine()->addTask(task);
    //-- Start download
    createDownloadTask();
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::cancelDownloadTask()
{
    if(_downloading) {
        _downloading = false;
        emit downloadingChanged();
    }
    // Cancel stops the download: before, only the flag was cleared, the open requests kept finishing and each one
    // started the next, and the next tile batch switched the set back to downloading (Tuleap bug #22471).
    _stopDownloads();
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::_stopDownloads()
{
    const QList<QNetworkReply*> replies = _replies.values();
    _replies.clear();
    for (QNetworkReply* reply : replies) {
        if (reply) {
            disconnect(reply, nullptr, this, nullptr);
            reply->abort();
            delete reply;
        }
    }
    qDeleteAll(_tilesToDownload);
    _tilesToDownload.clear();
    _hybridBaseImages.clear();
    _hybridOverlayPending.clear();
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::_tileListFetched(QList<QGCTile *> tiles)
{
    _batchRequested = false;
    // a batch asked for before Cancel: drop it (Resume asks again)
    if (!_downloading) {
        qDeleteAll(tiles);
        return;
    }
    //-- Done?
    if(tiles.size() < TILE_BATCH_SIZE) {
        _noMoreTiles = true;
    }
    if(!tiles.size()) {
        _prepareDownload();                         // finishes once the queue and the open requests are done
        return;
    }
    //-- If this is the first time, create Network Manager
    if (!_networkManager) {
        _networkManager = new QNetworkAccessManager(this);
    }
    //-- Add tiles to the list
    _tilesToDownload += tiles;
    //-- Kick downloads
    _prepareDownload();
}

//-----------------------------------------------------------------------------
void QGCCachedTileSet::_doneWithDownload()
{
    if(!_errorCount) {
        _totalTileCount = _savedTileCount;
        _totalTileSize  = _savedTileSize;
        //-- Too expensive to compute the real size now. Estimate it for the time being.
        quint32 avg;
        if(_savedTileSize != 0){
            avg = _savedTileSize / _savedTileCount;
        }
        else{
            qWarning() << "QGCMapEngineManager::_doneWithDownload _savedTileSize=0 !";
            avg = 0;
        }

        _uniqueTileSize = _uniqueTileCount * avg;
    }
    emit totalTileCountChanged();
    emit totalTilesSizeChanged();
    emit savedTileSizeChanged();
    emit savedTileCountChanged();
    emit uniqueTileSizeChanged();
    _downloading = false;
    emit downloadingChanged();
    emit completeChanged();
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::_storeDownloadedTile(const QString& hash, const QString& type, const QByteArray& image, const QString& format)
{
    QString storedFormat = format;
    if (storedFormat.isEmpty()) {
        storedFormat = getQGCMapEngine()->urlFactory()->getImageFormat(type, image);
    }
    if (storedFormat.isEmpty()) {
        return;
    }
    getQGCMapEngine()->cacheTile(type, hash, image, storedFormat, _id);
    QGCUpdateTileDownloadStateTask* task = new QGCUpdateTileDownloadStateTask(_id, QGCTile::StateComplete, hash);
    getQGCMapEngine()->addTask(task);
    _savedTileSize += image.size();
    _savedTileCount++;
    emit savedTileSizeChanged();
    emit savedTileCountChanged();
    if (_savedTileCount % 10 == 0) {
        quint32 avg = _savedTileSize / _savedTileCount;
        _totalTileSize  = avg * _totalTileCount;
        _uniqueTileSize = avg * _uniqueTileCount;
        emit totalTilesSizeChanged();
        emit uniqueTileSizeChanged();
    }
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::_failHybridOverlayDownload(const QString& hash)
{
    // Leave the satellite image out of the Hybrid set so a later download requests the label again.
    if (hash.isEmpty()) {
        return;
    }
    _errorCount++;
    emit errorCountChanged();
    QGCUpdateTileDownloadStateTask* task = new QGCUpdateTileDownloadStateTask(_id, QGCTile::StateError, hash);
    getQGCMapEngine()->addTask(task);
}

//-----------------------------------------------------------------------------
bool
QGCCachedTileSet::_startHybridOverlay(const QString& hash, const QByteArray& baseImage)
{
    if (hash.length() != 29 || !downloadedTileIsImage(baseImage)) {
        return false;
    }
    const QString type = getQGCMapEngine()->hashToType(hash);
    const QHash<QString, MapProvider*> providers = getQGCMapEngine()->urlFactory()->getProviderTable();
    MapProvider* provider = providers.value(type, nullptr);
    if (!provider) {
        return false;
    }
    const int x = hash.mid(10, 8).toInt();
    const int y = hash.mid(18, 8).toInt();
    const int zoom = hash.mid(26, 3).toInt();
    const QString overlayUrl = provider->overlayTileUrl(x, y, zoom);
    if (overlayUrl.isEmpty() || !_networkManager) {
        return false;
    }
    _hybridBaseImages.insert(hash, baseImage);
    _hybridOverlayPending.insert(hash);
    const QUrl tileUrl(overlayUrl);
    QNetworkRequest request(tileUrl);
    request.setRawHeader(QByteArrayLiteral("Accept"), QByteArrayLiteral("*/*"));
    request.setRawHeader(QByteArrayLiteral("Referrer"), QByteArrayLiteral("www.vworld.kr"));
    request.setRawHeader(QByteArrayLiteral("User-Agent"), QByteArray());
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::User, hash);
#if !defined(__mobile__)
    QNetworkProxy proxy = _networkManager->proxy();
    QNetworkProxy tProxy;
    tProxy.setType(QNetworkProxy::DefaultProxy);
    _networkManager->setProxy(tProxy);
#endif
    QNetworkReply* reply = _networkManager->get(request);
    reply->setParent(nullptr);
    QGCFileDownload::setIgnoreSSLErrorsIfNeeded(*reply);
    connect(reply, &QNetworkReply::finished, this, &QGCCachedTileSet::_networkReplyFinished);
    connect(reply, &QNetworkReply::errorOccurred, this, &QGCCachedTileSet::_networkReplyError);
    _replies.insert(hash, reply);
#if !defined(__mobile__)
    _networkManager->setProxy(proxy);
#endif
    return true;
}

//-----------------------------------------------------------------------------
void QGCCachedTileSet::_prepareDownload()
{
    if (!_downloading) {
        return;                                     // cancelled: start nothing new
    }
    if(!_tilesToDownload.count()) {
        //-- Are we done? Wait for the open requests too: they still save tiles, and once done no reply comes back here.
        if(_noMoreTiles) {
            if(_replies.isEmpty()) {
                _doneWithDownload();
            }
        } else {
            if(!_batchRequested)
                createDownloadTask();
        }
        return;
    }
    //-- Prepare queue (QNetworkAccessManager has a limit for concurrent downloads)
    for(int i = _replies.count(); i < QGCMapEngine::concurrentDownloads(_type); i++) {
        if(_tilesToDownload.count()) {
            QGCTile* tile = _tilesToDownload.first();
            _tilesToDownload.removeFirst();
            QNetworkRequest request = getQGCMapEngine()->urlFactory()->getTileURL(tile->type(), tile->x(), tile->y(), tile->z(), _networkManager);
            request.setAttribute(QNetworkRequest::User, tile->hash());
#if !defined(__mobile__)
            QNetworkProxy proxy = _networkManager->proxy();
            QNetworkProxy tProxy;
            tProxy.setType(QNetworkProxy::DefaultProxy);
            _networkManager->setProxy(tProxy);
#endif
            QNetworkReply* reply = _networkManager->get(request);
            reply->setParent(0);
            QGCFileDownload::setIgnoreSSLErrorsIfNeeded(*reply);
            connect(reply, &QNetworkReply::finished, this, &QGCCachedTileSet::_networkReplyFinished);
            connect(reply, &QNetworkReply::errorOccurred, this, &QGCCachedTileSet::_networkReplyError);
            _replies.insert(tile->hash(), reply);
#if !defined(__mobile__)
            _networkManager->setProxy(proxy);
#endif
            delete tile;
            //-- Refill queue if running low
            if(!_batchRequested && !_noMoreTiles && _tilesToDownload.count() < (QGCMapEngine::concurrentDownloads(_type) * 10)) {
                //-- Request new batch of tiles
                createDownloadTask();
            }
        }
    }
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::_networkReplyFinished()
{
    //-- Figure out which reply this is
    QNetworkReply* reply = qobject_cast<QNetworkReply*>(QObject::sender());
    if(!reply) {
        qWarning() << "QGCMapEngineManager::networkReplyFinished() NULL Reply";
        return;
    }
    if (reply->error() == QNetworkReply::NoError) {
        //-- Get tile hash
        const QString hash = reply->request().attribute(QNetworkRequest::User).toString();
        if(!hash.isEmpty()) {
            if(_replies.contains(hash)) {
                _replies.remove(hash);
            } else {
                qWarning() << "QGCMapEngineManager::networkReplyFinished() Reply not in list: " << hash;
            }
            qCDebug(QGCCachedTileSetLog) << "Tile fetched" << hash;
            QByteArray image = reply->readAll();
            QString type = getQGCMapEngine()->hashToType(hash);
            if (type == UrlFactory::kCopernicusElevationProviderKey) {
                image = TerrainTile::serializeFromAirMapJson(image);
            }
            if (_hybridOverlayPending.contains(hash)) {
                _hybridOverlayPending.remove(hash);
                const QByteArray baseImage = _hybridBaseImages.take(hash);
                const QByteArray composed = composeMapOverlay(baseImage, image);
                if (!composed.isEmpty()) {
                    _storeDownloadedTile(hash, type, composed, QStringLiteral("png"));
                } else {
                    static bool loggedUnavailable = false;
                    if (!loggedUnavailable) {
                        loggedUnavailable = true;
                        qWarning() << "VWorld: hybrid overlay unavailable";
                    }
                    _failHybridOverlayDownload(hash);
                }
            } else if (_startHybridOverlay(hash, image)) {
                reply->deleteLater();
                _prepareDownload();
                return;
            } else {
                QString format = getQGCMapEngine()->urlFactory()->getImageFormat(type, image);
                _storeDownloadedTile(hash, type, image, format);
            }
            //-- Setup a new download
            _prepareDownload();
        } else {
            qWarning() << "QGCMapEngineManager::networkReplyFinished() Empty Hash";
        }
    }
    reply->deleteLater();
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::_networkReplyError(QNetworkReply::NetworkError error)
{
    //-- Figure out which reply this is
    QNetworkReply* reply = qobject_cast<QNetworkReply*>(QObject::sender());
    if (!reply) {
        return;
    }
    //-- Get tile hash
    QString hash = reply->request().attribute(QNetworkRequest::User).toString();
    if (_hybridOverlayPending.contains(hash)) {
        _hybridOverlayPending.remove(hash);
        _hybridBaseImages.remove(hash);
        if (_replies.contains(hash)) {
            _replies.remove(hash);
        }
        static bool loggedUnavailable = false;
        if (!loggedUnavailable) {
            loggedUnavailable = true;
            qWarning() << "VWorld: hybrid overlay unavailable";
        }
        _failHybridOverlayDownload(hash);
        _prepareDownload();
        reply->deleteLater();
        return;
    }
    //-- Update error count
    _errorCount++;
    emit errorCountChanged();
    qCDebug(QGCCachedTileSetLog) << "Error fetching tile" << reply->errorString();
    if(!hash.isEmpty()) {
        if(_replies.contains(hash)) {
            _replies.remove(hash);
        } else {
            qWarning() << "QGCMapEngineManager::networkReplyError() Reply not in list: " << hash;
        }
        if (error != QNetworkReply::OperationCanceledError) {
            qWarning() << "QGCMapEngineManager::networkReplyError() Error:" << reply->errorString();
        }
        QGCUpdateTileDownloadStateTask* task = new QGCUpdateTileDownloadStateTask(_id, QGCTile::StateError, hash);
        getQGCMapEngine()->addTask(task);
    } else {
        qWarning() << "QGCMapEngineManager::networkReplyError() Empty Hash";
    }
    //-- Setup a new download
    _prepareDownload();
    reply->deleteLater();
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::setManager(QGCMapEngineManager* mgr)
{
    _manager = mgr;
}

//-----------------------------------------------------------------------------
void
QGCCachedTileSet::setSelected(bool sel)
{
    _selected = sel;
    emit selectedChanged();
    if(_manager) {
        emit _manager->selectedCountChanged();
    }
}
