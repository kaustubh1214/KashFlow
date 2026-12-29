package app.kashflow

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.provider.Telephony
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "kashflow/capture"
        const val SMS_REQUEST = 41
        val SMS_PERMISSIONS = arrayOf(Manifest.permission.RECEIVE_SMS, Manifest.permission.READ_SMS)
    }

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var smsResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val created = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        created.setMethodCallHandler { call, result -> handle(call, result) }
        channel = created
        InboxStore.onQueued = { main.post { channel?.invokeMethod("queued", null) } }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        InboxStore.onQueued = null
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(
                mapOf("sms" to hasSms(), "notifications" to hasNotificationAccess()),
            )
            "requestSms" -> requestSms(result)
            "openNotificationAccess" -> {
                open(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                result.success(null)
            }
            "openAppSettings" -> {
                open(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null),
                    ),
                )
                result.success(null)
            }
            "importSms" -> {
                val days = call.argument<Int>("days") ?: 90
                background(result) { importSms(days) }
            }
            "pending" -> {
                val limit = call.argument<Int>("limit") ?: 200
                background(result) { InboxStore.get(this).pending(limit) }
            }
            "ack" -> {
                val ids = call.argument<List<Number>>("ids").orEmpty().map { it.toLong() }
                background(result) {
                    InboxStore.get(this).ack(ids)
                    null
                }
            }
            "clear" -> background(result) {
                InboxStore.get(this).clear()
                null
            }
            else -> result.notImplemented()
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("capture", e.javaClass.simpleName, null) }
            }
        }
    }

    private fun open(intent: Intent) {
        try {
            startActivity(intent)
        } catch (e: Exception) {
            startActivity(Intent(Settings.ACTION_SETTINGS))
        }
    }

    private fun hasSms(): Boolean =
        SMS_PERMISSIONS.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    private fun hasNotificationAccess(): Boolean =
        Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            .orEmpty()
            .split(":")
            .any { it.startsWith("$packageName/") }

    private fun requestSms(result: MethodChannel.Result) {
        if (hasSms()) {
            result.success(true)
            return
        }
        if (smsResult != null) {
            result.success(false)
            return
        }
        smsResult = result
        requestPermissions(SMS_PERMISSIONS, SMS_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != SMS_REQUEST) return
        smsResult?.success(hasSms())
        smsResult = null
    }

    /** Queues older bank SMS. Returns how many new ones were found. */
    private fun importSms(days: Int): Int {
        if (!hasSms()) return 0
        val since = System.currentTimeMillis() - days * 24L * 60 * 60 * 1000
        val store = InboxStore.get(this)
        var added = 0
        contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(
                Telephony.Sms.ADDRESS,
                Telephony.Sms.BODY,
                Telephony.Sms.DATE,
                Telephony.Sms.DATE_SENT,
            ),
            "${Telephony.Sms.DATE} >= ?",
            arrayOf(since.toString()),
            "${Telephony.Sms.DATE} ASC",
        )?.use { c ->
            while (c.moveToNext()) {
                val sender = c.getString(0) ?: continue
                val body = c.getString(1) ?: continue
                // The sent time matches what SmsReceiver sees, so an SMS that
                // was caught live is not added again here.
                val sent = c.getLong(3)
                val at = if (sent > 0) sent else c.getLong(2)
                if (store.addSms(sender, body, at)) added++
            }
        }
        return added
    }
}
