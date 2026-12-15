package com.leanbitlab.ltvL;

import android.accessibilityservice.AccessibilityService;
import android.content.Intent;
import android.os.SystemClock;
import android.util.Log;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityEvent;

public class LauncherAccessibilityService extends AccessibilityService {
    private static final String TAG = "LtvHome";
    // Camera fork: Google TV always opens its own home screen (wake, boot, Home sent
    // by adb/scrcpy, which skips the key filter below). When it comes up, LTV Cam
    // is brought back on top, so it behaves as the default launcher.
    private static final String GOOGLE_HOME_PACKAGE = "com.google.android.apps.tv.launcherx";
    private static final String GOOGLE_HOME_ACTIVITY = "com.google.android.apps.tv.launcherx.home.HomeActivity";
    private static final String OLD_GOOGLE_HOME_PACKAGE = "com.google.android.tvlauncher";
    // Flutter's shared_preferences file; the switch lives in Settings > Interface > Home layout.
    private static final String PREFS = "FlutterSharedPreferences";
    private static final String TAKE_OVER_KEY = "flutter.take_over_google_home";

    private long lastLaunch;

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        if (event == null || event.getEventType() != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return;
        CharSequence pkg = event.getPackageName();
        CharSequence cls = event.getClassName();
        if (pkg == null || cls == null) return;
        String p = pkg.toString(), c = cls.toString();
        boolean googleHome = (GOOGLE_HOME_PACKAGE.equals(p) && GOOGLE_HOME_ACTIVITY.equals(c))
                || (OLD_GOOGLE_HOME_PACKAGE.equals(p) && c.endsWith(".MainActivity"));
        if (!googleHome || !takeOverEnabled()) return;
        long now = SystemClock.elapsedRealtime();
        if (now - lastLaunch < 1000) return;
        lastLaunch = now;
        Log.i(TAG, "Google TV home shown (" + c + "), opening LTV Cam");
        openLauncher();
    }

    private boolean takeOverEnabled() {
        try {
            return getSharedPreferences(PREFS, MODE_PRIVATE).getBoolean(TAKE_OVER_KEY, true);
        } catch (RuntimeException e) {
            return true;
        }
    }

    private void openLauncher() {
        Intent intent = new Intent(this, MainActivity.class);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        startActivity(intent);
    }

    @Override
    public void onInterrupt() {
        // Not used
    }

    @Override
    protected boolean onKeyEvent(KeyEvent event) {
        if (event.getKeyCode() == KeyEvent.KEYCODE_HOME) {
            if (event.getAction() == KeyEvent.ACTION_DOWN) {
                lastLaunch = SystemClock.elapsedRealtime();
                openLauncher();
            }
            return true; // Consume Home key event
        }
        return super.onKeyEvent(event);
    }
}
