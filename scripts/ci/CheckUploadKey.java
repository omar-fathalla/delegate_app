// TAS-442: preflight for android-release.yml. Opens the upload keystore the
// same way the Android signer does (store password, alias, key password) and
// checks the certificate SHA-1 against the expected upload key. Prints only
// the public fingerprint, never a password.
//
// Usage: STORE_PASSWORD=.. KEY_PASSWORD=.. KEY_ALIAS=.. EXPECTED_SHA1=.. \
//        java scripts/ci/CheckUploadKey.java <keystore>
import java.io.FileInputStream;
import java.io.InputStream;
import java.security.Key;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.security.PrivateKey;
import java.security.cert.Certificate;

public class CheckUploadKey {
    static String env(String name) {
        String v = System.getenv(name);
        if (v == null || v.isEmpty()) fail(name + " is empty");
        return v;
    }

    static void fail(String msg) {
        System.out.println("::error::" + msg);
        System.exit(1);
    }

    public static void main(String[] args) throws Exception {
        if (args.length != 1) fail("usage: CheckUploadKey <keystore>");
        String storePass = env("STORE_PASSWORD");
        String keyPass = env("KEY_PASSWORD");
        String alias = env("KEY_ALIAS");
        String expected = env("EXPECTED_SHA1").replace(":", "").toUpperCase();

        KeyStore ks = null;
        Exception last = null;
        for (String type : new String[] {"PKCS12", "JKS"}) {
            try (InputStream in = new FileInputStream(args[0])) {
                KeyStore k = KeyStore.getInstance(type);
                k.load(in, storePass.toCharArray());
                ks = k;
                break;
            } catch (Exception e) {
                last = e;
            }
        }
        if (ks == null) fail("cannot open keystore with STORE_PASSWORD (" + last.getClass().getSimpleName() + ")");
        if (!ks.containsAlias(alias)) fail("KEY_ALIAS not found in keystore");
        if (!ks.isKeyEntry(alias)) fail("KEY_ALIAS has no private key (certificate only)");

        Key key;
        try {
            key = ks.getKey(alias, keyPass.toCharArray());
        } catch (Exception e) {
            key = null;
        }
        if (!(key instanceof PrivateKey)) fail("cannot unlock the private key with KEY_PASSWORD");

        Certificate cert = ks.getCertificate(alias);
        byte[] d = MessageDigest.getInstance("SHA-1").digest(cert.getEncoded());
        StringBuilder sb = new StringBuilder();
        for (byte b : d) sb.append(String.format("%02X", b));
        if (!sb.toString().equals(expected)) {
            fail("keystore SHA-1 " + sb + " is not the expected upload key " + expected);
        }
        System.out.println("Upload key OK: private key unlocked, SHA-1 " + sb);
    }
}
