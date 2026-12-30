package io.github.cbyvy62nqj_prog.phonedeck;

import android.content.*;
import android.net.nsd.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.cert.*;
import java.util.*;
import java.util.concurrent.*;
import javax.net.ssl.*;
import org.json.JSONObject;

/** Encrypted link to the paired Mac. Only the certificate pinned during USB pairing is accepted. */
final class Link {
    static final int PORT = 7322;
    // Identity is the pinned certificate, not the address. One shared object, or Android won't reuse connections.
    private static final HostnameVerifier ANY_NAME = (n, s) -> true;
    static final class Reply { int code; byte[] body = new byte[0]; String type = "application/json"; }

    private static volatile String host;          // address that last worked
    private static volatile SSLSocketFactory tls;
    private static volatile String tlsPin;
    private static volatile boolean finding;
    private static volatile long lastFind;
    static void reset() { host = null; tls = null; lastFind = 0; }

    private static SharedPreferences prefs(Context c) { return c.getSharedPreferences("mac", 0); }

    private static synchronized SSLSocketFactory factory(final String pin) throws Exception {
        if (tls != null && pin.equals(tlsPin)) return tls;
        X509TrustManager tm = new X509TrustManager() {
            public void checkClientTrusted(X509Certificate[] c, String a) throws CertificateException { throw new CertificateException(); }
            public void checkServerTrusted(X509Certificate[] c, String a) throws CertificateException {
                try {
                    StringBuilder s = new StringBuilder();
                    for (byte b : MessageDigest.getInstance("SHA-256").digest(c[0].getEncoded())) s.append(String.format("%02x", b));
                    if (!s.toString().equals(pin)) throw new CertificateException("not the paired Mac");
                } catch (java.security.NoSuchAlgorithmException e) { throw new CertificateException(e); }
            }
            public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
        };
        SSLContext x = SSLContext.getInstance("TLS");
        x.init(null, new TrustManager[]{tm}, null);
        tlsPin = pin;
        return tls = x.getSocketFactory();
    }

    static Reply call(Context c, String method, String path, String body) {
        Reply r = new Reply();
        String token = prefs(c).getString("token", null);
        if (token == null) { r.code = 401; return r; }
        String h = host;
        if (h == null) h = find(c);
        if (h == null) return r;
        try { return send(c, h, token, method, path, body, 2500, 9000); }
        catch (Exception e) { if (h.equals(host)) host = null; return r; }
    }

    private static Reply send(Context c, String h, String token, String method, String path, String body, int connect, int read) throws Exception {
        return open(h, factory(prefs(c).getString("pin", "")), token, method, path, body, connect, read);
    }
    private static Reply open(String h, SSLSocketFactory f, String token, String method, String path, String body, int connect, int read) throws Exception {
        HttpsURLConnection u = (HttpsURLConnection) new URL("https", h, PORT, path).openConnection(Proxy.NO_PROXY);
        u.setSSLSocketFactory(f);
        u.setHostnameVerifier(ANY_NAME);
        u.setConnectTimeout(connect); u.setReadTimeout(read); u.setInstanceFollowRedirects(false);
        u.setRequestMethod(method); u.setRequestProperty("X-Deck-Token", token);
        if (method.equals("POST")) {
            byte[] b = body.getBytes(StandardCharsets.UTF_8);
            u.setDoOutput(true); u.setFixedLengthStreamingMode(b.length);
            try (OutputStream o = u.getOutputStream()) { o.write(b); }
        }
        Reply r = new Reply();
        r.code = u.getResponseCode();
        if (u.getContentType() != null) r.type = u.getContentType();
        InputStream in = r.code < 400 ? u.getInputStream() : u.getErrorStream();
        if (in != null) try (InputStream i = in) {
            ByteArrayOutputStream o = new ByteArrayOutputStream(); byte[] b = new byte[16384]; int n;
            while ((n = i.read(b)) > 0) o.write(b, 0, n);
            r.body = o.toByteArray();
        }
        return r;
    }

    interface Progress { void at(String what, String text); }
    private static volatile int pairRun;
    static void cancelPair() { pairRun++; }
    static boolean paired(Context c) { return prefs(c).getString("token", null) != null; }

    private static String sha(byte[] b) throws Exception {
        StringBuilder s = new StringBuilder();
        for (byte x : MessageDigest.getInstance("SHA-256").digest(b)) s.append(String.format("%02x", x));
        return s.toString();
    }

    /**
     * Pairs without a cable. This phone commits to a random number before it sees the Mac's, and the code on both
     * screens is made from both numbers and the certificate this phone sees, so a machine in between shows a different code.
     */
    static void pair(Context c, String typed, Progress p) {
        final int run = ++pairRun;
        final String[] seen = {null};
        try {
            X509TrustManager tm = new X509TrustManager() {
                public void checkClientTrusted(X509Certificate[] c, String a) throws CertificateException { throw new CertificateException(); }
                public void checkServerTrusted(X509Certificate[] c, String a) throws CertificateException {
                    try {
                        String f = sha(c[0].getEncoded());
                        if (seen[0] == null) seen[0] = f; else if (!seen[0].equals(f)) throw new CertificateException("changed");
                    } catch (CertificateException e) { throw e; } catch (Exception e) { throw new CertificateException(e); }
                }
                public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
            };
            SSLContext x = SSLContext.getInstance("TLS"); x.init(null, new TrustManager[]{tm}, null);
            SSLSocketFactory f = x.getSocketFactory();
            byte[] r = new byte[32]; new java.security.SecureRandom().nextBytes(r);
            String mine = sha(r), start = "{\"commit\":\"" + sha(mine.getBytes(StandardCharsets.UTF_8)) + "\"}", h = null, why = null;
            JSONObject o = null;
            List<String> hosts = new ArrayList<>();
            typed = typed.replaceAll("[,;\\s]+", "."); // some number pads only offer a comma
            if (typed.matches("[0-9.]{7,15}")) hosts.add(typed); else { hosts.addAll(discover(c)); hosts.add("127.0.0.1"); }
            for (String t : hosts) {
                seen[0] = null;
                try {
                    Reply a = open(t, f, "", "POST", "/pair/start", start, 2500, 9000);
                    o = new JSONObject(new String(a.body, StandardCharsets.UTF_8));
                    if (a.code == 200) { h = t; break; }
                    why = o.optString("error");
                } catch (Exception ignored) {}
            }
            if (run != pairRun) return;
            if (h == null) { p.at(why != null ? "failed" : "lost", why != null ? why : "No Mac found. Check Phone Deck is running on it and both are on the same Wi-Fi, or type the address the Mac shows."); return; }
            String id = o.getString("id"), theirs = o.getString("nonce");
            Reply a = open(h, f, "", "POST", "/pair/open", new JSONObject().put("id", id).put("nonce", mine).toString(), 2500, 9000);
            if (a.code != 200) { p.at("failed", "Pairing didn\u2019t start. Try again."); return; }
            long n = Long.parseLong(sha((seen[0] + ":" + mine + ":" + theirs).getBytes(StandardCharsets.UTF_8)).substring(0, 8), 16) % 1000000;
            p.at("code", String.format(Locale.ROOT, "%06d", n));
            for (int i = 0; i < 120 && run == pairRun; i++) {
                Thread.sleep(1000);
                a = open(h, f, "", "POST", "/pair/result", new JSONObject().put("id", id).toString(), 2500, 9000);
                o = new JSONObject(new String(a.body, StandardCharsets.UTF_8));
                if (a.code != 200) { if (run == pairRun) p.at("failed", "The Mac said no. Nothing was paired."); return; }
                if (o.has("token") && run == pairRun) {
                    prefs(c).edit().putString("token", o.getString("token")).putString("pin", seen[0]).putString("host", h).commit();
                    reset(); p.at("done", ""); return;
                }
            }
            if (run == pairRun) p.at("failed", "Nobody confirmed the code on the Mac. Try again.");
        } catch (Exception e) { if (run == pairRun) p.at("failed", "The connection dropped. Try again."); }
    }

    private static boolean works(Context c, String h) {
        try { return send(c, h, prefs(c).getString("token", ""), "GET", "/state", null, 1500, 3000).code != 0; } catch (Exception e) { return false; }
    }

    /** Tries the last Wi-Fi address, then the network's own directory, then the cable. */
    private static String find(Context c) {
        synchronized (Link.class) {
            if (host != null) return host;
            if (finding || System.currentTimeMillis() - lastFind < 1500) return null;
            finding = true;
        }
        try {
            String saved = prefs(c).getString("host", "");
            if (!saved.isEmpty() && works(c, saved)) return host = saved;
            if (works(c, "127.0.0.1")) return host = "127.0.0.1";
            for (String h : discover(c)) if (works(c, h)) { prefs(c).edit().putString("host", h).apply(); return host = h; }
            return null;
        } finally { lastFind = System.currentTimeMillis(); finding = false; }
    }

    private static List<String> discover(Context c) {
        final LinkedBlockingQueue<String> out = new LinkedBlockingQueue<>();
        final NsdManager m = (NsdManager) c.getSystemService(Context.NSD_SERVICE);
        final List<String> all = new ArrayList<>();
        NsdManager.DiscoveryListener l = new NsdManager.DiscoveryListener() {
            public void onStartDiscoveryFailed(String t, int e) {} public void onStopDiscoveryFailed(String t, int e) {}
            public void onDiscoveryStarted(String t) {} public void onDiscoveryStopped(String t) {} public void onServiceLost(NsdServiceInfo i) {}
            public void onServiceFound(NsdServiceInfo i) {
                try { m.resolveService(i, new NsdManager.ResolveListener() {
                    public void onResolveFailed(NsdServiceInfo i, int e) {}
                    public void onServiceResolved(NsdServiceInfo i) {
                        byte[] ip = i.getAttributes().get("ip"); // what the Mac says its own address is
                        if (ip != null && new String(ip, StandardCharsets.UTF_8).matches("[0-9.]{7,15}")) out.add(new String(ip, StandardCharsets.UTF_8));
                        if (i.getHost() instanceof Inet4Address) out.add(i.getHost().getHostAddress());
                    }
                }); } catch (RuntimeException ignored) {}
            }
        };
        try {
            m.discoverServices("_phonedeck._tcp", NsdManager.PROTOCOL_DNS_SD, l);
            String h = out.poll(5, TimeUnit.SECONDS);
            while (h != null) { if (!all.contains(h)) all.add(h); h = out.poll(300, TimeUnit.MILLISECONDS); }
        } catch (Exception ignored) {} finally { try { m.stopServiceDiscovery(l); } catch (RuntimeException ignored) {} }
        return all;
    }
}
