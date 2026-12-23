/****************************************************************************
 * AQGC — small secure store for secrets (CE RED 3.3(d)/(e), EN 18031 SSM, Figma 00 Overview §10, 2026-11-17).
 * Windows: DPAPI (current user) → base64 in QSettings group "SecureStore". Android (6+): AES-256-GCM with a key kept in
 * the Android Keystore (android/src/.../SecureKeystore.java, bug #41571); blob = "AKS1" + iv + ciphertext. Values an
 * older build stored in plain text are encrypted on their first read. Other platforms / older Android: app-private
 * settings. Values are never logged or exported by this class.
 ****************************************************************************/
#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>

namespace SecureStore {
    /// true when values are protected by the OS (Windows DPAPI, Android Keystore); false = app-private settings only
    bool        osProtected ();
    void        put         (const QString& name, const QByteArray& value);
    QByteArray  get         (const QString& name);          ///< empty when missing or unreadable
    void        remove      (const QString& name);
    bool        contains    (const QString& name);
    QStringList names       ();                             ///< stored names (never the values)
    /// Android: encrypt every value an older build stored in plain text (at start). Elsewhere nothing to do.
    void        protectStored();

    // raw helpers: Windows DPAPI / Android Keystore. Empty = failed. Without OS protection they return the input.
    QByteArray  protect     (const QByteArray& plain);
    QByteArray  unprotect   (const QByteArray& blob);
    /// how protect() protects, for callers that store the blob themselves: "dpapi" | "aks" | "none"
    QString     protectTag  ();
}
