package org.mavlink.qgroundcontrol;

/* AQGC — Android Keystore for SecureStore (src/Utilities/SecureStore, bug #41571, Figma S64b / S65, EN 18031).
 * One AES-256-GCM key made inside the Android Keystore (alias below). It never leaves the keystore: the app only
 * asks it to encrypt / decrypt. Blob = [iv length][iv][ciphertext + 16-byte tag]. Needs Android 6 (API 23);
 * on older devices available() is false and SecureStore keeps the old app-private storage.
 * Errors return null (never throw into JNI) and never log the values.
 */

import android.os.Build;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Log;

import java.security.KeyStore;

import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

public class SecureKeystore {
    private static final String TAG      = "SecureKeystore";
    private static final String STORE    = "AndroidKeyStore";
    private static final String ALIAS    = "alesqgc_securestore_v1";
    private static final String CIPHER   = "AES/GCM/NoPadding";
    private static final int    TAG_BITS = 128;

    private static synchronized SecretKey key() throws Exception {
        KeyStore ks = KeyStore.getInstance(STORE);
        ks.load(null);
        if (ks.containsAlias(ALIAS)) {
            KeyStore.Entry entry = ks.getEntry(ALIAS, null);
            if (entry instanceof KeyStore.SecretKeyEntry) {
                return ((KeyStore.SecretKeyEntry) entry).getSecretKey();
            }
            ks.deleteEntry(ALIAS);
        }
        KeyGenerator gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE);
        gen.init(new KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build());
        return gen.generateKey();
    }

    /** true when the keystore key exists or could be made (Android 6+) */
    public static boolean available() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return false;
        }
        try {
            return key() != null;
        } catch (Throwable e) {
            Log.w(TAG, "keystore not available: " + e.getClass().getSimpleName());
            return false;
        }
    }

    public static byte[] encrypt(byte[] plain) {
        if (plain == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return null;
        }
        try {
            Cipher c = Cipher.getInstance(CIPHER);
            c.init(Cipher.ENCRYPT_MODE, key());
            byte[] iv = c.getIV();
            byte[] ct = c.doFinal(plain);
            byte[] out = new byte[1 + iv.length + ct.length];
            out[0] = (byte) iv.length;
            System.arraycopy(iv, 0, out, 1, iv.length);
            System.arraycopy(ct, 0, out, 1 + iv.length, ct.length);
            return out;
        } catch (Throwable e) {
            Log.w(TAG, "encrypt failed: " + e.getClass().getSimpleName());
            return null;
        }
    }

    public static byte[] decrypt(byte[] blob) {
        if (blob == null || blob.length < 2 || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return null;
        }
        try {
            int ivLen = blob[0] & 0xff;
            if (ivLen < 12 || 1 + ivLen + TAG_BITS / 8 > blob.length) {
                return null;
            }
            Cipher c = Cipher.getInstance(CIPHER);
            c.init(Cipher.DECRYPT_MODE, key(), new GCMParameterSpec(TAG_BITS, blob, 1, ivLen));
            return c.doFinal(blob, 1 + ivLen, blob.length - 1 - ivLen);
        } catch (Throwable e) {
            Log.w(TAG, "decrypt failed: " + e.getClass().getSimpleName());
            return null;
        }
    }
}
