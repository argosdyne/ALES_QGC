/****************************************************************************
 * AQGC — data on this device, for Simple UI S65 Security & privacy / S67 Delete my data (Figma 118:39104,
 * 118:39319; CE RED 3.3(e), EN 18031-2 deletion, 2026-11-17). Exposed as corePlugin.privacyData.
 *
 * Categories (keys used by QML): "logs" (telemetry + downloaded logs + crash files), "media" (videos and photos),
 * "missions" (saved plans), "accounts" (passwords, keys, tokens in SecureStore + the MAVLink signing key),
 * "settings" (all app settings, applied at the next start). The map cache is handled in QML (mapEngineManager).
 * Data on the drone is never touched. Folder scans and deletions run in a worker thread.
 ****************************************************************************/
#pragma once

#include <QFutureWatcher>
#include <QObject>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>

class LinkSecurity;

class PrivacyData : public QObject
{
    Q_OBJECT
public:
    explicit PrivacyData(LinkSecurity* linkSecurity, QObject* parent = nullptr);

    Q_PROPERTY(bool         busy        READ busy        NOTIFY busyChanged)
    /// key → { files: int, bytes: double, plans: int (missions only) }
    Q_PROPERTY(QVariantMap  sizes       READ sizes       NOTIFY sizesChanged)
    /// stored accounts and keys, plain names only: "NTRIP", "Altitude Angel", "Radio", "Map tokens", "OTA", "Link key", "Camera"
    Q_PROPERTY(QStringList  accounts    READ accounts    NOTIFY accountsChanged)
    /// "" (checking) | "verified" | "unsigned" | "invalid" | "android" (the system checks the APK at install)
    Q_PROPERTY(QString      signature   READ signature   NOTIFY signatureChanged)
    Q_PROPERTY(QString      signer      READ signer      NOTIFY signatureChanged)
    /// newest first
    Q_PROPERTY(QStringList  securityLog READ securityLog NOTIFY securityLogChanged)
    /// last delete: "" | "deleted" | "restart" (app settings are cleared at the next start)
    Q_PROPERTY(QString      result      READ result      NOTIFY resultChanged)
    Q_PROPERTY(bool         canOpenFolder READ canOpenFolder CONSTANT)
    Q_PROPERTY(bool         secretsEncrypted READ secretsEncrypted CONSTANT)   ///< SecureStore protected by the OS (Windows DPAPI; Android not yet)
    // Tuleap #26536 / #26657 (Figma S114): free space on this device, checked at start and every 60 s (smallest of the
    // app data, save and temp folders). low: < 500 MB (cleared at 1 GB); critical: < 200 MB (cleared at 300 MB), the
    // flight log is then not started (MAVLinkProtocol). settingsRestored: settings came back from their backup at start.
    Q_PROPERTY(int          storageFreeMB   READ storageFreeMB   NOTIFY storageChanged)
    Q_PROPERTY(bool         storageLow      READ storageLow      NOTIFY storageChanged)
    Q_PROPERTY(bool         storageCritical READ storageCritical NOTIFY storageChanged)
    Q_PROPERTY(bool         settingsRestored READ settingsRestored CONSTANT)

    Q_INVOKABLE void refresh            ();
    Q_INVOKABLE void deleteData         (const QStringList& keys);
    Q_INVOKABLE void openFolder         ();
    Q_INVOKABLE void reloadSecurityLog  ();
    Q_INVOKABLE void clearResult        ();
    /// one line in the security log (e.g. tuning changed in flight, S76); never pass a secret
    Q_INVOKABLE void logEvent           (const QString& source, const QString& text);

    // S90 save-folder picker (desktop): drive roots, folder state, new folder
    Q_INVOKABLE QStringList drives      () const;
    Q_INVOKABLE QVariantMap folderInfo  (const QString& path) const;    ///< exists, writable, freeBytes, parent ("" at a root)
    Q_INVOKABLE QString     makeFolder  (const QString& parent, const QString& name) const;   ///< new path, "" on failure

    bool        busy        () const { return _busy; }
    QVariantMap sizes       () const { return _sizes; }
    QStringList accounts    () const { return _accounts; }
    QString     signature   () const { return _signature; }
    QString     signer      () const { return _signer; }
    QStringList securityLog () const { return _securityLog; }
    QString     result      () const { return _result; }
    bool        canOpenFolder() const;
    bool        secretsEncrypted() const;
    int         storageFreeMB   () const { return _storageFreeMB; }
    bool        storageLow      () const { return _storageLow; }
    bool        storageCritical () const { return _storageCritical; }
    bool        settingsRestored() const;

signals:
    void busyChanged        ();
    void sizesChanged       ();
    void accountsChanged    ();
    void signatureChanged   ();
    void securityLogChanged ();
    void resultChanged      ();
    void storageChanged     ();

private:
    QVariantMap _folders        () const;   ///< key → QStringList of folders
    void        _updateAccounts ();
    void        _checkSignature ();
    void        _setBusy        (bool busy);
    void        _checkStorage   ();

    LinkSecurity*               _linkSecurity = nullptr;
    QFutureWatcher<QVariantMap> _scanWatcher;
    QFutureWatcher<void>        _deleteWatcher;
    QFutureWatcher<QStringList> _signatureWatcher;
    bool        _busy = false;
    QVariantMap _sizes;
    QStringList _accounts;
    QString     _signature;
    QString     _signer;
    QStringList _securityLog;
    QString     _result;
    QString     _pendingResult;
    QTimer      _storageTimer;
    int         _storageFreeMB   = -1;     ///< -1 = unknown
    bool        _storageLow      = false;
    bool        _storageCritical = false;
};
