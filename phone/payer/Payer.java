package payer;

import android.app.Activity;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.os.Bundle;

/** Shows the text it is started with as a notification, then closes. */
public class Payer extends Activity {
    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        String text = getIntent().getStringExtra("text");
        NotificationManager manager = getSystemService(NotificationManager.class);
        manager.createNotificationChannel(new NotificationChannel(
            "payments", "Payments", NotificationManager.IMPORTANCE_DEFAULT));
        manager.notify(text.hashCode(), new Notification.Builder(this, "payments")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("Payment successful")
            .setContentText(text)
            .build());
        finish();
    }
}
