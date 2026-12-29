package io.github.cbyvy62nqj_prog.phonedeck;

import android.content.*;

/** Receives the Mac's address, certificate fingerprint and token over the USB cable. */
public class Pair extends BroadcastReceiver {
    @Override public void onReceive(Context c, Intent i) {
        String token = i.getStringExtra("token"), pin = i.getStringExtra("pin"), host = i.getStringExtra("host");
        if (token == null || pin == null || host == null || !pin.matches("[0-9a-f]{64}")) return;
        c.getSharedPreferences("mac", 0).edit().putString("token", token).putString("pin", pin).putString("host", host).commit();
        Link.reset();
    }
}
