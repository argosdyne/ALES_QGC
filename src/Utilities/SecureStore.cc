/****************************************************************************
 * AQGC — secure store, see SecureStore.h
 ****************************************************************************/

#include "SecureStore.h"

#include <QSettings>

#ifdef Q_OS_WIN
#include <windows.h>
#include <wincrypt.h>
#endif
#ifdef Q_OS_ANDROID
#include <QAndroidJniEnvironment>
#include <QAndroidJniObject>
#include <QMutex>
#endif

namespace {
    const char* kGroup = "SecureStore";

#ifdef Q_OS_WIN
    QByteArray dpapi(const QByteArray& in, bool encrypt)
    {
        DATA_BLOB src;
        src.pbData = reinterpret_cast<BYTE*>(const_cast<char*>(in.constData()));
        src.cbData = static_cast<DWORD>(in.size());
        DATA_BLOB out = {};
        const BOOL ok = encrypt
            ? CryptProtectData(&src, L"alesQGC secret", nullptr, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN, &out)
            : CryptUnprotectData(&src, nullptr, nullptr, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN, &out);
        if (!ok) {
            return QByteArray();
        }
        QByteArray result(reinterpret_cast<const char*>(out.pbData), static_cast<int>(out.cbData));
        SecureZeroMemory(out.pbData, out.cbData);
        LocalFree(out.pbData);
        return result;
    }
#endif

#ifdef Q_OS_ANDROID
    const char*      kJavaClass = "org/mavlink/qgroundcontrol/SecureKeystore";
    const QByteArray kMagic     = QByteArrayLiteral("AKS1");     ///< marks a Keystore blob (older builds stored plain)

    /// SecureKeystore.encrypt / decrypt: byte[] in, byte[] out (null = failed)
    QByteArray keystoreCall(const char* method, const QByteArray& in)
    {
        QAndroidJniEnvironment env;
        jbyteArray arr = env->NewByteArray(in.size());
        if (!arr) {
            return QByteArray();
        }
        env->SetByteArrayRegion(arr, 0, in.size(), reinterpret_cast<const jbyte*>(in.constData()));
        QAndroidJniObject res = QAndroidJniObject::callStaticObjectMethod(kJavaClass, method, "([B)[B", arr);
        env->DeleteLocalRef(arr);
        if (env->ExceptionCheck()) {
            env->ExceptionClear();
            return QByteArray();
        }
        if (!res.isValid()) {
            return QByteArray();
        }
        jbyteArray out = res.object<jbyteArray>();
        const jsize n = env->GetArrayLength(out);
        QByteArray result(n, Qt::Uninitialized);
        env->GetByteArrayRegion(out, 0, n, reinterpret_cast<jbyte*>(result.data()));
        return result;
    }

    bool keystoreAvailable()
    {
        static QMutex mutex;
        static int    state = -1;     // -1 not asked yet, 0 no, 1 yes
        QMutexLocker lock(&mutex);
        if (state < 0) {
            state = QAndroidJniObject::callStaticMethod<jboolean>(kJavaClass, "available", "()Z") ? 1 : 0;
            QAndroidJniEnvironment env;
            if (env->ExceptionCheck()) {
                env->ExceptionClear();
                state = 0;
            }
        }
        return state == 1;
    }
#endif
}

bool SecureStore::osProtected()
{
#if defined(Q_OS_WIN)
    return true;
#elif defined(Q_OS_ANDROID)
    return keystoreAvailable();
#else
    return false;
#endif
}

QString SecureStore::protectTag()
{
#if defined(Q_OS_WIN)
    return QStringLiteral("dpapi");
#elif defined(Q_OS_ANDROID)
    return keystoreAvailable() ? QStringLiteral("aks") : QStringLiteral("none");
#else
    return QStringLiteral("none");
#endif
}

QByteArray SecureStore::protect(const QByteArray& plain)
{
#if defined(Q_OS_WIN)
    return dpapi(plain, true);
#elif defined(Q_OS_ANDROID)
    if (!keystoreAvailable()) {
        return plain;
    }
    const QByteArray blob = keystoreCall("encrypt", plain);
    return blob.isEmpty() ? QByteArray() : kMagic + blob;
#else
    return plain;
#endif
}

QByteArray SecureStore::unprotect(const QByteArray& blob)
{
#if defined(Q_OS_WIN)
    return dpapi(blob, false);
#elif defined(Q_OS_ANDROID)
    if (!blob.startsWith(kMagic)) {
        return blob;                    // stored in plain text by an older build (re-saved encrypted by get())
    }
    return keystoreAvailable() ? keystoreCall("decrypt", blob.mid(kMagic.size())) : QByteArray();
#else
    return blob;
#endif
}

void SecureStore::put(const QString& name, const QByteArray& value)
{
    QByteArray stored = protect(value);
#ifdef Q_OS_ANDROID
    if (stored.isEmpty() && !value.isEmpty()) {
        stored = value;                 // keystore failed: keep the value (as older builds did) rather than lose it
    }
#endif
    QSettings settings;
    settings.beginGroup(QString::fromLatin1(kGroup));
    settings.setValue(name, stored.toBase64());
    settings.endGroup();
}

QByteArray SecureStore::get(const QString& name)
{
    QSettings settings;
    settings.beginGroup(QString::fromLatin1(kGroup));
    const QByteArray blob = QByteArray::fromBase64(settings.value(name).toByteArray());
    settings.endGroup();
    if (blob.isEmpty()) {
        return QByteArray();
    }
#ifdef Q_OS_ANDROID
    if (!blob.startsWith(kMagic) && keystoreAvailable()) {
        put(name, blob);                // plain value of an older build: encrypt it now
        return blob;
    }
#endif
    return unprotect(blob);
}

void SecureStore::remove(const QString& name)
{
    QSettings settings;
    settings.beginGroup(QString::fromLatin1(kGroup));
    settings.remove(name);
    settings.endGroup();
}

bool SecureStore::contains(const QString& name)
{
    QSettings settings;
    settings.beginGroup(QString::fromLatin1(kGroup));
    const bool has = settings.contains(name);
    settings.endGroup();
    return has;
}

void SecureStore::protectStored()
{
#ifdef Q_OS_ANDROID
    if (!keystoreAvailable()) {
        return;
    }
    for (const QString& name : names()) {
        get(name);                      // re-saves a plain value encrypted
    }
#endif
}

QStringList SecureStore::names()
{
    QSettings settings;
    settings.beginGroup(QString::fromLatin1(kGroup));
    const QStringList keys = settings.allKeys();
    settings.endGroup();
    return keys;
}
