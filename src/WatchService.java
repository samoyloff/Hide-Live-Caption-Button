package local.captionwatch.volume;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.database.ContentObserver;
import android.net.Uri;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.provider.Settings;
import android.util.Log;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;

/** No network, root, Binder interface or settings-write permission. */
public final class WatchService extends Service {
    private static final String CHANNEL = "observer";
    private static final String KEY = "odi_captions_volume_ui_enabled";
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Runnable changed = new Runnable() {
        @Override public void run() { signal("cw-change"); }
    };
    private final ContentObserver observer = new ContentObserver(main) {
        @Override public void onChange(boolean self, Uri uri) { onChange(self); }
        @Override public void onChange(boolean self) {
            main.removeCallbacks(changed);
            main.postDelayed(changed, 150);
        }
    };
    private File dir;
    private boolean registered;

    // Closing a private file signals the module. No commands or values are exchanged.
    private void signal(String name) {
        try (FileOutputStream stream = new FileOutputStream(new File(dir, name))) {
            stream.write(1);
        } catch (IOException e) {
            Log.e("CaptionWatch", "Signal failed", e);
        }
    }

    @Override public void onCreate() {
        super.onCreate();
        dir = createDeviceProtectedStorageContext().getDataDir();
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel(CHANNEL,
                "Наблюдение за кнопкой", NotificationManager.IMPORTANCE_LOW));
        Intent stop = new Intent(this, WatchService.class).setAction("stop");
        PendingIntent pi = PendingIntent.getService(this, 0, stop, PendingIntent.FLAG_IMMUTABLE);
        Notification n = new Notification.Builder(this, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_menu_view)
                .setContentTitle("CaptionWatch")
                .setContentText("Слежение за кнопкой субтитров в панели громкости")
                .setOnlyAlertOnce(true).setOngoing(true)
                .addAction(new Notification.Action.Builder((android.graphics.drawable.Icon)null,
                        "Остановить", pi).build()).build();
        startForeground(1, n);
        try {
            getContentResolver().registerContentObserver(Settings.Secure.getUriFor(KEY),
                    false, observer);
            registered = true;
        } catch (RuntimeException e) {
            signal("cw-error");
            Log.e("CaptionWatch", "Cannot register ContentObserver", e);
            stopSelf();
        }
    }

    @Override public int onStartCommand(Intent intent, int flags, int id) {
        if (!registered || (intent != null && "stop".equals(intent.getAction()))) {
            stopSelf();
            return START_NOT_STICKY;
        }
        signal("cw-ready");
        return START_STICKY;
    }
    @Override public IBinder onBind(Intent intent) { return null; }
    @Override public void onDestroy() {
        if (registered) {
            getContentResolver().unregisterContentObserver(observer);
            main.removeCallbacks(changed);
            signal("cw-stop");
        }
        super.onDestroy();
    }
}
