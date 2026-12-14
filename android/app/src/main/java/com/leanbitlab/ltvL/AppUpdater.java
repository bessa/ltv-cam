package com.leanbitlab.ltvL;

import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInstaller;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;

/**
 * LTV Cam fork: downloads a release APK and installs it through a PackageInstaller
 * session (Android then asks the user to confirm the update).
 */
public class AppUpdater implements MethodChannel.MethodCallHandler {
    static final String CHANNEL = "ltvl/updater";

    private final Context context;
    private final Handler main = new Handler(Looper.getMainLooper());
    private volatile boolean busy = false;

    AppUpdater(Context context, BinaryMessenger messenger) {
        this.context = context.getApplicationContext();
        new MethodChannel(messenger, CHANNEL).setMethodCallHandler(this);
    }

    @Override
    public void onMethodCall(io.flutter.plugin.common.MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "canInstall" -> result.success(canInstall());
            case "openInstallPermission" -> result.success(openInstallPermission());
            case "downloadAndInstall" -> {
                String url = call.argument("url");
                if (url == null || !url.startsWith("https://")) {
                    result.error("BAD_URL", "Only https downloads are allowed", null);
                } else if (busy) {
                    result.error("BUSY", "An update is already downloading", null);
                } else {
                    busy = true;
                    new Thread(() -> {
                        try {
                            File apk = download(url);
                            install(apk);
                            main.post(() -> result.success(true));
                        } catch (Exception e) {
                            main.post(() -> result.error("FAILED", String.valueOf(e.getMessage()), null));
                        } finally {
                            busy = false;
                        }
                    }, "ltv-updater").start();
                }
            }
            default -> result.notImplemented();
        }
    }

    private boolean canInstall() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true;
        return context.getPackageManager().canRequestPackageInstalls();
    }

    private boolean openInstallPermission() {
        Intent[] intents = {
            new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + context.getPackageName())),
            new Intent(Settings.ACTION_SECURITY_SETTINGS),
            new Intent(Settings.ACTION_SETTINGS),
        };
        for (Intent intent : intents) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            try {
                context.startActivity(intent);
                return true;
            } catch (Exception ignored) {
            }
        }
        return false;
    }

    private File download(String url) throws Exception {
        File dir = new File(context.getCacheDir(), "update");
        dir.mkdirs();
        File out = new File(dir, "LTvCam-update.apk");
        HttpURLConnection conn = null;
        String current = url;
        // GitHub release assets redirect to another https host; follow by hand (max 5 hops).
        for (int hop = 0; hop < 5; hop++) {
            conn = (HttpURLConnection) new URL(current).openConnection();
            conn.setInstanceFollowRedirects(false);
            conn.setConnectTimeout(15000);
            conn.setReadTimeout(30000);
            conn.setRequestProperty("User-Agent", "LTV-Cam-updater");
            int code = conn.getResponseCode();
            if (code >= 300 && code < 400) {
                String next = conn.getHeaderField("Location");
                conn.disconnect();
                if (next == null || !next.startsWith("https://")) throw new Exception("Bad redirect");
                current = next;
                continue;
            }
            if (code != 200) throw new Exception("Download failed: HTTP " + code);
            break;
        }
        try (InputStream in = conn.getInputStream(); OutputStream os = new FileOutputStream(out)) {
            byte[] buf = new byte[64 * 1024];
            int n;
            while ((n = in.read(buf)) > 0) os.write(buf, 0, n);
        } finally {
            conn.disconnect();
        }
        if (out.length() < 1024 * 1024) throw new Exception("Downloaded file is too small");
        return out;
    }

    private void install(File apk) throws Exception {
        PackageInstaller installer = context.getPackageManager().getPackageInstaller();
        PackageInstaller.SessionParams params =
            new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
        params.setAppPackageName(context.getPackageName());
        params.setSize(apk.length());
        int id = installer.createSession(params);
        try (PackageInstaller.Session session = installer.openSession(id)) {
            try (InputStream in = new FileInputStream(apk);
                 OutputStream out = session.openWrite("base.apk", 0, apk.length())) {
                byte[] buf = new byte[64 * 1024];
                int n;
                while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                session.fsync(out);
            }
            Intent done = new Intent(context, UpdateInstallReceiver.class);
            int flags = PendingIntent.FLAG_UPDATE_CURRENT;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) flags |= PendingIntent.FLAG_MUTABLE;
            PendingIntent pending = PendingIntent.getBroadcast(context, id, done, flags);
            session.commit(pending.getIntentSender());
        }
    }
}
