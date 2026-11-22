package com.taisen.retroyt.tv;

import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import java.io.*;
import java.net.InetAddress;
import java.nio.charset.StandardCharsets;
import java.security.KeyPairGenerator;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Locale;
import javax.net.ssl.KeyManagerFactory;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLServerSocket;
import javax.net.ssl.SSLSocket;
import org.json.JSONObject;

final class LocalReceiver implements AutoCloseable {
    interface Listener { void command(JSONObject command); }

    static final int PORT = 47737;
    private static final String ALIAS = "retroyt-tv";
    private final SSLServerSocket server;
    private final Listener listener;
    private final byte[] pairingCode;
    private int failures;
    private long retryAfter;
    final String code;
    final String fingerprint;

    LocalReceiver(InetAddress address, Listener listener) throws Exception {
        this.listener = listener;
        code = String.format(Locale.ROOT, "%08d", new SecureRandom().nextInt(100_000_000));
        pairingCode = code.getBytes(StandardCharsets.US_ASCII);
        KeyStore store = KeyStore.getInstance("AndroidKeyStore");
        store.load(null);
        if (!store.containsAlias(ALIAS)) {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA", "AndroidKeyStore");
            generator.initialize(new KeyGenParameterSpec.Builder(ALIAS,
                KeyProperties.PURPOSE_SIGN | KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(2048)
                .setDigests(KeyProperties.DIGEST_SHA256, KeyProperties.DIGEST_SHA384, KeyProperties.DIGEST_SHA512)
                .setSignaturePaddings(KeyProperties.SIGNATURE_PADDING_RSA_PKCS1, KeyProperties.SIGNATURE_PADDING_RSA_PSS)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_RSA_PKCS1).build());
            generator.generateKeyPair();
        }
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(store.getCertificate(ALIAS).getEncoded());
        StringBuilder pin = new StringBuilder(32);
        for (int i = 0; i < 16; i++) pin.append(String.format(Locale.ROOT, "%02X", digest[i] & 0xff));
        fingerprint = pin.toString();
        KeyManagerFactory managers = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm());
        managers.init(store, null);
        SSLContext tls = SSLContext.getInstance("TLS");
        tls.init(managers.getKeyManagers(), null, null);
        server = (SSLServerSocket) tls.getServerSocketFactory().createServerSocket(PORT, 4, address);
        server.setEnabledProtocols(new String[]{"TLSv1.2"});
    }

    void receive() {
        while (!server.isClosed()) {
            try (SSLSocket client = (SSLSocket) server.accept()) {
                client.setSoTimeout(2500);
                handle(client);
            } catch (IOException | RuntimeException ignored) {
                // A partial request or failed handshake only closes this connection.
            }
        }
    }

    private void handle(SSLSocket client) throws IOException {
        if (System.nanoTime() < retryAfter) { respond(client, "429 Too Many Requests"); return; }
        InputStream input = new BufferedInputStream(client.getInputStream());
        if (!"POST /control HTTP/1.1".equals(readLine(input, 128))) {
            respond(client, "404 Not Found"); return;
        }
        String codeHeader = "";
        int contentLength = -1;
        int bytes = 0;
        while (true) {
            String line = readLine(input, 1024);
            bytes += line.length() + 2;
            if (bytes > 8192) throw new IOException("Oversized headers");
            if (line.isEmpty()) break;
            int colon = line.indexOf(':');
            if (colon < 1) throw new IOException("Malformed header");
            String name = line.substring(0, colon).toLowerCase(Locale.ROOT);
            String value = line.substring(colon + 1).trim();
            if ("x-retroyt-code".equals(name)) codeHeader = value;
            if ("content-length".equals(name)) contentLength = Integer.parseInt(value);
            if ("transfer-encoding".equals(name)) throw new IOException("Unsupported encoding");
        }
        if (!MessageDigest.isEqual(pairingCode, codeHeader.getBytes(StandardCharsets.US_ASCII))) {
            if (++failures >= 5) {
                retryAfter = System.nanoTime() + 30_000_000_000L;
                failures = 0;
            }
            respond(client, "403 Forbidden");
            return;
        }
        failures = 0;
        if (contentLength < 2 || contentLength > 16384) { respond(client, "400 Bad Request"); return; }
        byte[] body = new byte[contentLength];
        new DataInputStream(input).readFully(body);
        try {
            JSONObject command = new JSONObject(new String(body, StandardCharsets.UTF_8));
            if (!TvActivity.isValid(command)) { respond(client, "400 Bad Request"); return; }
            listener.command(command);
            respond(client, "202 Accepted");
        } catch (org.json.JSONException error) {
            respond(client, "400 Bad Request");
        }
    }

    private static String readLine(InputStream input, int limit) throws IOException {
        ByteArrayOutputStream line = new ByteArrayOutputStream();
        while (line.size() <= limit) {
            int value = input.read();
            if (value == -1) break;
            if (value == '\r' && input.read() == '\n') return line.toString("US-ASCII");
            if (value < 32 || value > 126) throw new IOException("Invalid HTTP line");
            line.write(value);
        }
        throw new IOException("Incomplete or oversized HTTP line");
    }

    private static void respond(SSLSocket client, String status) throws IOException {
        byte[] response = ("HTTP/1.1 " + status + "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            .getBytes(StandardCharsets.US_ASCII);
        client.getOutputStream().write(response);
        client.getOutputStream().flush();
    }

    @Override public void close() throws IOException { server.close(); }
}
