package app.kashflow

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Reads payment notifications from the apps in [CaptureFilter.PAYMENT_APPS].
 * Notifications from every other app are ignored without being read.
 */
class PaymentNotificationListener : NotificationListenerService() {
    private val io: ExecutorService = Executors.newSingleThreadExecutor()

    override fun onListenerConnected() {
        // Payments that arrived before access was granted and are still showing.
        val showing = try {
            activeNotifications
        } catch (e: Exception) {
            null
        }
        showing?.forEach { handle(it) }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = handle(sbn)

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    private fun handle(sbn: StatusBarNotification) {
        val app = sbn.packageName
        if (app !in CaptureFilter.PAYMENT_APPS) return
        val notification = sbn.notification ?: return
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val extras = notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val body = (
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)
            )?.toString() ?: ""
        val at = if (notification.`when` > 0) notification.`when` else sbn.postTime

        io.execute {
            try {
                if (InboxStore.get(applicationContext).addNotification(app, title, body, at)) {
                    InboxStore.onQueued?.invoke()
                }
            } catch (e: Exception) {
                Log.e("KashFlow", "Could not save a notification: ${e.javaClass.simpleName}")
            }
        }
    }
}
