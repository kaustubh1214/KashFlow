package app.kashflow

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.util.Log

/** Receives new SMS, also while KashFlow is closed. */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return

        // Writing to the database must not block Android's main thread.
        val pending = goAsync()
        Thread {
            try {
                var added = false
                // A long SMS arrives in several parts from the same sender.
                for ((sender, messages) in parts.groupBy { it.originatingAddress ?: "" }) {
                    val body = messages.joinToString("") { it.messageBody ?: "" }
                    val at = messages.first().timestampMillis
                    if (InboxStore.get(context).addSms(sender, body, at)) added = true
                }
                if (added) InboxStore.onQueued?.invoke()
            } catch (e: Exception) {
                // Never log the message itself.
                Log.e("KashFlow", "Could not save an SMS: ${e.javaClass.simpleName}")
            } finally {
                pending.finish()
            }
        }.start()
    }
}
