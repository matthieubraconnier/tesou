import java.io.*;
import java.nio.file.*;
import java.security.*;
import java.util.*;
import java.util.jar.*;
import java.util.zip.ZipFile;
import jdk.security.jarsigner.JarSigner;

class SignBundle {
    public static void main(String[] args) throws Exception {
        var parts = System.getenv("TESOU_SIGNING_B64").split(":", 2);
        var password = parts[0].toCharArray();
        var store = KeyStore.getInstance("PKCS12");
        store.load(new ByteArrayInputStream(Base64.getDecoder().decode(parts[1])), password);
        if (store.size() != 1) throw new SecurityException("Expected one key");
        var key = (KeyStore.PrivateKeyEntry) store.getEntry(store.aliases().nextElement(),
                new KeyStore.PasswordProtection(password));
        Arrays.fill(password, ' ');
        var fingerprint = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                .digest(key.getCertificate().getEncoded()));
        if (!fingerprint.equalsIgnoreCase(System.getenv("TESOU_CERT_SHA256")))
            throw new SecurityException("Wrong upload certificate");
        var signer = new JarSigner.Builder(key).signerName("TESOU").digestAlgorithm("SHA-256").build();
        var output = Path.of(args[1]);
        var temp = Files.createTempFile(output.toAbsolutePath().getParent(), "verified-", ".aab");
        try {
            try (var source = new ZipFile(args[0]); var out = Files.newOutputStream(temp)) {
                signer.sign(source, out);
            }
            try (var jar = new JarFile(temp.toFile(), true)) {
                if (jar.getEntry("base/manifest/AndroidManifest.xml") == null ||
                    jar.getEntry("BundleConfig.pb") == null) throw new SecurityException("Incomplete bundle");
                for (var entry : Collections.list(jar.entries())) {
                    if (entry.isDirectory() || entry.getName().matches("META-INF/(MANIFEST.MF|TESOU\\.(SF|RSA))")) continue;
                    try (var in = jar.getInputStream(entry)) { in.transferTo(OutputStream.nullOutputStream()); }
                    var signatures = entry.getCodeSigners();
                    if (signatures == null || signatures.length != 1 ||
                        !signatures[0].getSignerCertPath().getCertificates().get(0).equals(key.getCertificate()))
                        throw new SecurityException("Unexpected signer: " + entry.getName());
                }
            }
            Files.move(temp, output);
            System.out.println("Verified AAB certificate SHA-256: " + fingerprint);
        } finally { Files.deleteIfExists(temp); }
    }
}
