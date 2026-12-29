package app.kashflow

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.security.MessageDigest

/**
 * A small private queue between Android and the Flutter app. Messages wait here
 * while the app is closed. Once the app has saved one, its text is erased and
 * only a fingerprint stays, so the same message is never counted again.
 */
class InboxStore private constructor(context: Context) :
    SQLiteOpenHelper(context, "kashflow_inbox.db", null, 1) {

    companion object {
        @Volatile
        private var instance: InboxStore? = null

        /** Called on any thread after a new message is queued. */
        @Volatile
        var onQueued: (() -> Unit)? = null

        fun get(context: Context): InboxStore =
            instance ?: synchronized(this) {
                instance ?: InboxStore(context.applicationContext).also { instance = it }
            }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE inbox (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                uid TEXT NOT NULL UNIQUE,
                source TEXT NOT NULL,
                sender TEXT NOT NULL,
                title TEXT NOT NULL,
                body TEXT NOT NULL,
                at INTEGER NOT NULL,
                done INTEGER NOT NULL DEFAULT 0
            )
            """.trimIndent(),
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

    fun addSms(sender: String, body: String, at: Long): Boolean {
        if (!CaptureFilter.acceptsSms(sender, body)) return false
        return add("sms", sender, "", body, at)
    }

    fun addNotification(packageName: String, title: String, body: String, at: Long): Boolean {
        if (packageName !in CaptureFilter.PAYMENT_APPS) return false
        if (!CaptureFilter.acceptsText("$title $body")) return false
        return add("notification", packageName, title, body, at)
    }

    private fun add(source: String, sender: String, title: String, body: String, at: Long): Boolean {
        val values = ContentValues().apply {
            put("uid", fingerprint("$source|$sender|$title|$body|${at / 1000}"))
            put("source", source)
            put("sender", sender)
            put("title", title)
            put("body", body)
            put("at", at)
        }
        val row = writableDatabase.insertWithOnConflict(
            "inbox", null, values, SQLiteDatabase.CONFLICT_IGNORE,
        )
        return row != -1L
    }

    fun pending(limit: Int): List<Map<String, Any>> {
        val result = mutableListOf<Map<String, Any>>()
        readableDatabase.rawQuery(
            "SELECT id, uid, source, sender, title, body, at FROM inbox WHERE done = 0 ORDER BY at, id LIMIT ?",
            arrayOf(limit.toString()),
        ).use { c ->
            while (c.moveToNext()) {
                val sender = c.getString(3)
                result.add(
                    mapOf(
                        "id" to c.getLong(0),
                        "uid" to c.getString(1),
                        "source" to c.getString(2),
                        "sender" to sender,
                        "appName" to (CaptureFilter.PAYMENT_APPS[sender] ?: ""),
                        "title" to c.getString(4),
                        "body" to c.getString(5),
                        "at" to c.getLong(6),
                    ),
                )
            }
        }
        return result
    }

    fun ack(ids: List<Long>) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            for (id in ids) {
                db.execSQL(
                    "UPDATE inbox SET done = 1, sender = '', title = '', body = '' WHERE id = ?",
                    arrayOf<Any>(id),
                )
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    /** Forgets everything, including fingerprints, so an import can start fresh. */
    fun clear() {
        writableDatabase.delete("inbox", null, null)
    }

    private fun fingerprint(text: String): String =
        MessageDigest.getInstance("SHA-256")
            .digest(text.toByteArray())
            .joinToString("") { "%02x".format(it) }
}
