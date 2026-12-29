package com.sinucadeboteco.update;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInstaller;

/** Recebe o resultado do instalador. */
public final class InstallReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        int result = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
        if (result == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            Intent confirm = intent.getParcelableExtra(Intent.EXTRA_INTENT);
            if (confirm == null) {
                Updater.status = "O Quest nao abriu a tela de confirmacao";
                return;
            }
            confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            try {
                context.startActivity(confirm);
                Updater.status = "Confirme a instalacao na janela do Quest";
            } catch (Exception e) {
                Updater.status = "Nao abriu a confirmacao: " + e.getMessage();
            }
        } else if (result == PackageInstaller.STATUS_SUCCESS) {
            Updater.status = "Atualizado! Abra o jogo de novo";
        } else {
            Updater.status = "Falhou (" + result + "): "
                    + intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
        }
    }
}
