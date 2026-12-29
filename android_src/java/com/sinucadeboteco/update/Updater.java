package com.sinucadeboteco.update;

import android.app.Activity;
import android.app.PendingIntent;
import android.content.Intent;
import android.content.pm.PackageInstaller;
import android.os.Build;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.OutputStream;

/** Instala o APK baixado usando o instalador de pacotes do Android. */
public final class Updater {
    static volatile String status = "";

    public static String getStatus() {
        return status;
    }

    public static void install(final Activity activity, final String path) {
        status = "Preparando a instalacao...";
        new Thread(() -> {
            PackageInstaller.Session session = null;
            try {
                PackageInstaller installer = activity.getPackageManager().getPackageInstaller();
                PackageInstaller.SessionParams params =
                        new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
                params.setAppPackageName(activity.getPackageName());
                if (Build.VERSION.SDK_INT >= 31) {
                    params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED);
                }
                int id = installer.createSession(params);
                session = installer.openSession(id);
                File apk = new File(path);
                try (InputStream in = new FileInputStream(apk);
                     OutputStream out = session.openWrite("update.apk", 0, apk.length())) {
                    byte[] buffer = new byte[65536];
                    int read;
                    while ((read = in.read(buffer)) > 0) {
                        out.write(buffer, 0, read);
                    }
                    session.fsync(out);
                }
                Intent intent = new Intent(activity, InstallReceiver.class);
                int flags = PendingIntent.FLAG_UPDATE_CURRENT;
                if (Build.VERSION.SDK_INT >= 31) {
                    flags |= PendingIntent.FLAG_MUTABLE;
                }
                PendingIntent pending = PendingIntent.getBroadcast(activity, id, intent, flags);
                status = "Aguardando a confirmacao do Quest...";
                session.commit(pending.getIntentSender());
                session.close();
            } catch (Exception e) {
                if (session != null) {
                    session.abandon();
                }
                status = "Erro ao instalar: " + e.getMessage();
            }
        }).start();
    }
}
