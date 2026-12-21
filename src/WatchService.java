package local.captionwatch.volume;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.ContentObserver;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.SystemClock;
import android.os.UserManager;
import android.provider.Settings;
import android.view.accessibility.CaptioningManager;
import java.io.FileDescriptor;
import java.io.PrintWriter;

/** Single, non-exported service. No shell, wake locks, files or network. */
public final class WatchService extends Service implements ButtonGuard.Button, Runnable {
    private static final String KEY = "odi_captions_volume_ui_enabled";
    private static final String PERMISSION = "android.permission.WRITE_SECURE_SETTINGS";
    private static final String CHANNEL = "observer";
    private final Handler main = new Handler(Looper.getMainLooper());
    private final ButtonGuard guard = new ButtonGuard(this);
    private CaptioningManager captions;
    private boolean registered;
    private boolean queued;

    private final ContentObserver observer = new ContentObserver(main) {
        @Override public void onChange(boolean selfChange) {
            if (!registered) return;
            guard.changes++;
            if (!queued) queued = main.post(WatchService.this);
        }
    };

    @Override public boolean isShown() {
        // Public API for the volume shortcut. Direct reads of this hidden
        // Secure key can be restricted even when writing is permitted.
        return captions.isSystemAudioCaptioningUiEnabled();
    }

    @Override public boolean hide() {
        // The only write site. No key or value comes from an intent.
        return Settings.Secure.putInt(getContentResolver(), KEY, 0);
    }

    @Override public void run() {
        queued = false;
        if (!registered) return;
        long delay = guard.reconcile(SystemClock.elapsedRealtime());
        if (delay > 0) queued = main.postDelayed(this, delay);
    }

    @Override public void onCreate() {
        super.onCreate();
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel(CHANNEL,
                "Кнопка автосубтитров", NotificationManager.IMPORTANCE_LOW));
        PendingIntent stop = PendingIntent.getService(this, 0,
                new Intent(this, WatchService.class).setAction("stop"), PendingIntent.FLAG_IMMUTABLE);
        startForeground(1, new Notification.Builder(this, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_menu_view)
                .setContentTitle("Hide Live Caption Button")
                .setContentText("Скрытие кнопки автосубтитров в панели громкости")
                .setOngoing(true).setOnlyAlertOnce(true)
                .addAction(new Notification.Action.Builder((android.graphics.drawable.Icon)null,
                        "Остановить", stop).build()).build());
        if (!getSystemService(UserManager.class).isSystemUser()
                || checkSelfPermission(PERMISSION) != PackageManager.PERMISSION_GRANTED) {
            guard.state = "NO_PERMISSION";
            stopSelf();
            return;
        }
        try {
            captions = getSystemService(CaptioningManager.class);
            if (captions == null) throw new IllegalStateException("CaptioningManager unavailable");
            getContentResolver().registerContentObserver(Settings.Secure.getUriFor(KEY),
                    false, observer);
            registered = true;
        } catch (RuntimeException e) {
            guard.state = "REGISTER_ERROR";
            stopSelf();
        }
    }

    @Override public int onStartCommand(Intent intent, int flags, int id) {
        if (!registered || (intent != null && "stop".equals(intent.getAction()))) {
            stopSelf();
            return START_NOT_STICKY;
        }
        if (!queued) run();
        return START_STICKY;
    }

    // Used only on demand by "dumpsys activity ... service". Read-only.
    @Override protected void dump(FileDescriptor fd, PrintWriter out, String[] args) {
        out.println("CW3 " + guard.state + " " + guard.changes + " " + guard.fixes
                + " " + guard.errors);
    }

    @Override public IBinder onBind(Intent intent) { return null; }

    @Override public void onDestroy() {
        if (registered) {
            registered = false;
            main.removeCallbacks(this);
            getContentResolver().unregisterContentObserver(observer);
        }
        super.onDestroy();
    }
}
