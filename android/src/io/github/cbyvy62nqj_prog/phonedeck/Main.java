package io.github.cbyvy62nqj_prog.phonedeck;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.Context;
import android.graphics.Color;
import android.hardware.biometrics.*;
import android.net.Uri;
import android.net.wifi.WifiManager;
import android.os.*;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.*;
import org.json.JSONObject;

public class Main extends Activity {
    private static final long GRACE = 10_000; // leaving for less than this keeps the deck unlocked
    private WebView web; private LinearLayout lock; private TextView hint;
    private volatile boolean unlocked; private boolean asking; private long leftAt;
    private CancellationSignal cancel; private WifiManager.WifiLock wifi;
    private final ExecutorService net = Executors.newFixedThreadPool(4);

    @SuppressLint("SetJavaScriptEnabled")
    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        FrameLayout root = new FrameLayout(this);
        web = new WebView(this);
        web.setBackgroundColor(0xFF0C0D0F); web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true); s.setDomStorageEnabled(true); s.setAllowFileAccess(false); s.setAllowContentAccess(false); s.setTextZoom(100);
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) { return serve(r.getUrl()); }
            @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) { recreate(); return true; }
        });
        web.addJavascriptInterface(new Bridge(), "Native");
        web.setVisibility(View.INVISIBLE);
        root.addView(web); root.addView(lock = lockView());
        setContentView(root);
        web.loadUrl("https://deck.local/index.html");
        wifi = ((WifiManager) getApplicationContext().getSystemService(WIFI_SERVICE)).createWifiLock(WifiManager.WIFI_MODE_FULL_LOW_LATENCY, "deck");
        wifi.setReferenceCounted(false);
    }

    private LinearLayout lockView() {
        LinearLayout l = new LinearLayout(this);
        l.setOrientation(LinearLayout.VERTICAL); l.setGravity(Gravity.CENTER); l.setBackgroundColor(0xFF0C0D0F); l.setClickable(true);
        TextClock t = new TextClock(this);
        t.setFormat24Hour("HH:mm"); t.setFormat12Hour("HH:mm"); t.setTextSize(88); t.setTextColor(0xFFF2F3F5); t.setGravity(Gravity.CENTER);
        t.setTypeface(android.graphics.Typeface.create("sans-serif-medium", 0)); t.setIncludeFontPadding(false);
        TextClock d = new TextClock(this);
        d.setFormat24Hour("EEEE, d MMMM"); d.setFormat12Hour("EEEE, d MMMM"); d.setTextSize(17); d.setTextColor(0xFFA2A8B3); d.setGravity(Gravity.CENTER);
        hint = new TextView(this); hint.setTextSize(16); hint.setTextColor(Color.WHITE); hint.setGravity(Gravity.CENTER); hint.setPadding(0, 60, 0, 0);
        hint.setText("Tap to unlock");
        l.addView(t); l.addView(d); l.addView(hint);
        l.setOnClickListener(v -> ask());
        return l;
    }

    /** Fingerprint, with the phone's own PIN as the way in when the sensor can't read the finger. */
    private void ask() {
        if (asking || unlocked) return;
        int how = BiometricManager.Authenticators.BIOMETRIC_STRONG | BiometricManager.Authenticators.DEVICE_CREDENTIAL;
        if (getSystemService(BiometricManager.class).canAuthenticate(how) != BiometricManager.BIOMETRIC_SUCCESS) {
            // A phone with no fingerprint or PIN has nothing to ask for. If it has one that can't be used right now, stay locked.
            if (!getSystemService(android.app.KeyguardManager.class).isDeviceSecure()) setLocked(false); else hint.setText("Can’t check your fingerprint right now. Tap to try again");
            return;
        }
        asking = true; cancel = new CancellationSignal();
        new BiometricPrompt.Builder(this).setTitle("Unlock Phone Deck").setAllowedAuthenticators(how).setConfirmationRequired(false).build()
            .authenticate(cancel, getMainExecutor(), new BiometricPrompt.AuthenticationCallback() {
                @Override public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult r) { asking = false; setLocked(false); }
                @Override public void onAuthenticationError(int code, CharSequence m) { asking = false; hint.setText("Tap to unlock"); }
            });
    }
    private void setLocked(boolean on) {
        unlocked = !on;
        lock.setVisibility(on ? View.VISIBLE : View.GONE); web.setVisibility(on ? View.INVISIBLE : View.VISIBLE);
        if (!on) { web.evaluateJavascript("window._unlocked&&_unlocked()", null); fullscreen(); }
    }
    private void fullscreen() {
        getWindow().setDecorFitsSystemWindows(false);
        WindowInsetsController c = getWindow().getInsetsController();
        if (c != null) { c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE); c.hide(WindowInsets.Type.systemBars()); }
    }

    @Override protected void onStart() {
        super.onStart(); wifi.acquire();
        if (unlocked && SystemClock.elapsedRealtime() - leftAt > GRACE) setLocked(true);
        web.onResume();
    }
    @Override protected void onResume() { super.onResume(); fullscreen(); }
    @Override public void onWindowFocusChanged(boolean f) { super.onWindowFocusChanged(f); if (f) { fullscreen(); if (!unlocked && !asked) { asked = true; ask(); } } }
    private boolean asked; // ask by itself once per visit; after that a tap asks again
    @Override protected void onStop() {
        super.onStop(); wifi.release(); web.onPause(); leftAt = SystemClock.elapsedRealtime();
        if (!asking) asked = false;
        if (!getSystemService(PowerManager.class).isInteractive()) setLocked(true); // screen turned off
    }
    @Override protected void onDestroy() { if (cancel != null) cancel.cancel(); net.shutdownNow(); web.destroy(); super.onDestroy(); }
    @Override public void onBackPressed() { web.evaluateJavascript("go(-1)", null); }

    private WebResourceResponse serve(Uri u) {
        String p = u.getPath() == null ? "" : u.getPath();
        try {
            if ("deck.local".equals(u.getHost())) {
                if (p.equals("/index.html")) return new WebResourceResponse("text/html", "utf-8", getAssets().open("index.html"));
                if (p.equals("/icons.js")) return new WebResourceResponse("text/javascript", "utf-8", getAssets().open("icons.js"));
                if (p.equals("/icon")) return icon(u.getQueryParameter("app"));
            }
        } catch (IOException ignored) {}
        return new WebResourceResponse("text/plain", "utf-8", 404, "Not found", null, new ByteArrayInputStream(new byte[0]));
    }
    /** App icons are kept on the phone so the deck looks right before the Mac answers. */
    private WebResourceResponse icon(String app) throws IOException {
        File f = new File(getCacheDir(), "icon-" + java.util.UUID.nameUUIDFromBytes(String.valueOf(app).getBytes(StandardCharsets.UTF_8)));
        if (!f.exists()) {
            Link.Reply r = Link.call(this, "GET", "/icon?app=" + Uri.encode(app), null);
            if (r.code != 200) throw new IOException();
            File t = File.createTempFile("tmp", null, getCacheDir());
            try (FileOutputStream o = new FileOutputStream(t)) { o.write(r.body); }
            t.renameTo(f);
        }
        return new WebResourceResponse("image/png", null, new FileInputStream(f));
    }

    private class Bridge {
        @JavascriptInterface public void request(int id, String method, String path, String body) {
            try { net.execute(() -> {
                Link.Reply r = unlocked ? Link.call(Main.this, method.equals("POST") ? "POST" : "GET", path, body) : new Link.Reply();
                String js = "_reply(" + id + "," + r.code + "," + JSONObject.quote(new String(r.body, StandardCharsets.UTF_8)) + ")";
                runOnUiThread(() -> { if (!isDestroyed()) web.evaluateJavascript(js, null); });
            }); } catch (RejectedExecutionException ignored) {}
        }
        @JavascriptInterface public boolean paired() { return Link.paired(Main.this); }
        @JavascriptInterface public void cancelPair() { Link.cancelPair(); }
        @JavascriptInterface public void pair(String address) {
            if (unlocked) try { net.execute(() -> Link.pair(getApplicationContext(), address, (what, text) -> runOnUiThread(() -> {
                if (!isDestroyed()) web.evaluateJavascript("_pair(" + JSONObject.quote(what) + "," + JSONObject.quote(text) + ")", null);
            }))); } catch (RejectedExecutionException ignored) {}
        }
        @JavascriptInterface public void buzz(int ms) { getSystemService(Vibrator.class).vibrate(VibrationEffect.createOneShot(Math.max(1, Math.min(2000, ms)), VibrationEffect.DEFAULT_AMPLITUDE)); }
        @JavascriptInterface public void dim(boolean on) {
            runOnUiThread(() -> { WindowManager.LayoutParams p = getWindow().getAttributes(); p.screenBrightness = on ? 0.03f : -1f; getWindow().setAttributes(p); });
        }
    }
}
