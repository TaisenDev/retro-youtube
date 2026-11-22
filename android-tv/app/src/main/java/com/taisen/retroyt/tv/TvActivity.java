package com.taisen.retroyt.tv;

import android.app.Activity;
import android.graphics.Color;
import android.net.Uri;
import android.net.ConnectivityManager;
import android.net.LinkAddress;
import android.net.LinkProperties;
import android.net.nsd.NsdManager;
import android.net.nsd.NsdServiceInfo;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.ui.PlayerView;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.util.Locale;
import org.json.JSONObject;

public final class TvActivity extends Activity {
    private PlayerView video;
    private ExoPlayer player;
    private TextView pairing;
    private LocalReceiver receiver;
    private NsdManager.RegistrationListener registration;
    private String pairingText;
    private volatile int generation;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        FrameLayout stage = new FrameLayout(this);
        stage.setBackgroundColor(0xff141413);
        video = new PlayerView(this);
        stage.addView(video, new FrameLayout.LayoutParams(-1, -1));
        pairing = new TextView(this);
        pairing.setTextColor(Color.WHITE);
        pairing.setTextSize(24);
        pairing.setGravity(Gravity.CENTER);
        pairing.setPadding(48, 32, 48, 32);
        pairing.setBackgroundColor(0xff242420);
        stage.addView(pairing, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
        setContentView(stage);
    }

    @Override protected void onStart() {
        super.onStart();
        player = new ExoPlayer.Builder(this).build();
        video.setPlayer(player);
        player.addListener(new Player.Listener() {
            @Override public void onPlayerError(PlaybackException error) {
                showPairing("La TV no pudo reproducir el video. Vuelve a enviarlo desde el iPad.");
            }
        });
        showPairing("Preparando conexión local…");
        final int run = ++generation;
        new Thread(() -> startReceiver(run), "RetroYT local receiver").start();
    }

    @Override protected void onStop() {
        generation++;
        if (registration != null) {
            try { getSystemService(NsdManager.class).unregisterService(registration); }
            catch (IllegalArgumentException ignored) { }
            registration = null;
        }
        try { if (receiver != null) receiver.close(); } catch (java.io.IOException ignored) { }
        receiver = null;
        video.setPlayer(null);
        player.release();
        player = null;
        super.onStop();
    }

    private void startReceiver(int run) {
        try {
            InetAddress address = localAddress();
            LocalReceiver local = new LocalReceiver(address, command -> runOnUiThread(() -> {
                if (generation == run) handle(command);
            }));
            runOnUiThread(() -> {
                if (generation != run) {
                    try { local.close(); } catch (java.io.IOException ignored) { }
                    return;
                }
                receiver = local;
                advertise(local, run);
                new Thread(local::receive, "RetroYT TLS").start();
            });
        } catch (Exception error) {
            runOnUiThread(() -> {
                if (generation == run) showPairing("Conecta la TV a tu red local y vuelve a abrir RetroYT TV.");
            });
        }
    }

    private InetAddress localAddress() throws Exception {
        ConnectivityManager network = getSystemService(ConnectivityManager.class);
        LinkProperties links = network.getLinkProperties(network.getActiveNetwork());
        if (links != null) {
            for (LinkAddress link : links.getLinkAddresses()) {
                InetAddress address = link.getAddress();
                if (address instanceof Inet4Address && address.isSiteLocalAddress()) return address;
            }
        }
        throw new java.io.IOException("No private IPv4 address");
    }

    private void advertise(LocalReceiver local, int run) {
        NsdServiceInfo service = new NsdServiceInfo();
        service.setServiceName("RetroYT TV " + android.os.Build.MODEL);
        service.setServiceType("_retroyt._tcp.");
        service.setPort(LocalReceiver.PORT);
        service.setAttribute("fingerprint", local.fingerprint);
        registration = new NsdManager.RegistrationListener() {
            @Override public void onServiceRegistered(NsdServiceInfo info) {
                runOnUiThread(() -> {
                    if (generation != run) return;
                    pairingText = info.getServiceName() + "\n\nDisponible en RetroYT → TV\n\nHuella: "
                        + local.fingerprint.substring(0, 16) + "\n" + local.fingerprint.substring(16)
                        + "\nCódigo: " + local.code;
                    if (player.getCurrentMediaItem() == null) showPairing(pairingText);
                });
            }
            @Override public void onRegistrationFailed(NsdServiceInfo info, int error) {
                runOnUiThread(() -> {
                    if (generation == run) showPairing("No se pudo anunciar RetroYT TV en la red local.");
                });
            }
            @Override public void onUnregistrationFailed(NsdServiceInfo info, int error) { }
            @Override public void onServiceUnregistered(NsdServiceInfo info) { }
        };
        showPairing("Anunciando RetroYT TV en la red local…");
        getSystemService(NsdManager.class).registerService(service, NsdManager.PROTOCOL_DNS_SD, registration);
    }

    static boolean isValid(JSONObject command) {
        String action = command.optString("action");
        if ("pause".equals(action) || "play".equals(action) || "stop".equals(action)) return true;
        if (!"load".equals(action)) return false;
        Uri url = Uri.parse(command.optString("url"));
        String host = url.getHost();
        if (host == null) return false;
        host = host.toLowerCase(Locale.ROOT);
        return "https".equals(url.getScheme()) && url.getUserInfo() == null &&
            (url.getPort() == -1 || url.getPort() == 443) &&
            (host.equals("googlevideo.com") || host.endsWith(".googlevideo.com"));
    }

    private void handle(JSONObject command) {
        switch (command.optString("action")) {
            case "pause": player.pause(); break;
            case "play": player.play(); break;
            case "stop":
                player.stop();
                player.clearMediaItems();
                showPairing(pairingText);
                break;
            case "load":
                MediaItem.Builder item = new MediaItem.Builder().setUri(command.optString("url"));
                if (command.optBoolean("hls")) item.setMimeType(MimeTypes.APPLICATION_M3U8);
                player.setMediaItem(item.build(), Math.max(0, command.optLong("positionMs")));
                pairing.setVisibility(View.GONE);
                video.requestFocus();
                player.prepare();
                player.play();
                break;
        }
    }

    private void showPairing(String text) {
        pairing.setText(text);
        pairing.setVisibility(View.VISIBLE);
    }
}
