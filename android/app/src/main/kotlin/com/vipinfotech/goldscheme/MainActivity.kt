package com.vipinfotech.goldscheme

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.io.BufferedReader
import java.io.InputStreamReader

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.expensify.assistant/actions"
    private val RCS_EMAIL_CHANNEL = "com.expensify.rcs_email/bridge"
    private var pendingAction: String? = null
    private var pendingAmount: String? = null
    private var pendingNote: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        extractIntent(intent)
        deliverActionIfReady()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialAction" -> {
                    val data = HashMap<String, String?>()
                    data["action"] = pendingAction
                    data["amount"] = pendingAmount
                    data["note"] = pendingNote
                    // Reset after sending
                    pendingAction = null
                    pendingAmount = null
                    pendingNote = null
                    result.success(data)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RCS_EMAIL_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "readRcsMmsMessages" -> {
                    val limit = call.argument<Int>("limit") ?: 150
                    val messages = readRcsMmsFromTelephonyProvider(limit)
                    result.success(messages)
                }
                "drainCapturedNotifications" -> {
                    val clear = call.argument<Boolean>("clear") ?: true
                    val list = getCapturedNotifications(clear)
                    result.success(list)
                }
                "isNotificationListenerEnabled" -> {
                    result.success(isNotificationServiceEnabled())
                }
                "openNotificationListenerSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun isNotificationServiceEnabled(): Boolean {
        return try {
            val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            flat != null && flat.contains(packageName)
        } catch (e: Exception) {
            false
        }
    }

    private fun getCapturedNotifications(clear: Boolean): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        try {
            val prefs = applicationContext.getSharedPreferences(
                FinTrackerNotificationListener.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            val raw = prefs.getString(FinTrackerNotificationListener.KEY_QUEUE, "[]") ?: "[]"
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val map = HashMap<String, Any>()
                map["sender"] = obj.optString("sender", "RCS/Gmail")
                map["body"] = obj.optString("body", "")
                map["date"] = obj.optLong("date", System.currentTimeMillis())
                map["source"] = obj.optString("source", "RCS")
                list.add(map)
            }
            if (clear && list.isNotEmpty()) {
                prefs.edit().putString(FinTrackerNotificationListener.KEY_QUEUE, "[]").apply()
            }
        } catch (_: Exception) {
        }
        return list
    }

    /**
     * Reads RCS & MMS rich text messages stored in Android's Telephony MMS provider (`content://mms` & `content://mms/part`).
     * Google Messages & Samsung Messages store RCS chat / rich business card messages here.
     */
    private fun readRcsMmsFromTelephonyProvider(limit: Int): List<Map<String, Any>> {
        val results = mutableListOf<Map<String, Any>>()
        try {
            val mmsUri = Uri.parse("content://mms")
            val cursor = contentResolver.query(
                mmsUri,
                arrayOf("_id", "date", "sub"),
                null,
                null,
                "date DESC"
            ) ?: return results

            var count = 0
            cursor.use { c ->
                val idIdx = c.getColumnIndex("_id")
                val dateIdx = c.getColumnIndex("date")
                val subIdx = c.getColumnIndex("sub")

                while (c.moveToNext() && count < limit) {
                    val mmsId = if (idIdx >= 0) c.getString(idIdx) else continue
                    val rawDate = if (dateIdx >= 0) c.getLong(dateIdx) else 0L
                    // MMS dates in Android provider are often in seconds rather than milliseconds
                    val dateMillis = if (rawDate in 1..9999999999L) rawDate * 1000L else rawDate
                    val subject = if (subIdx >= 0) (c.getString(subIdx) ?: "") else ""

                    val bodyText = getMmsTextPart(mmsId)
                    if (bodyText.isNotBlank()) {
                        val sender = getMmsSenderAddress(mmsId).ifBlank { "RCS Business" }
                        val fullBody = if (subject.isNotBlank() && !bodyText.startsWith(subject)) {
                            "$subject\n$bodyText"
                        } else {
                            bodyText
                        }

                        val map = HashMap<String, Any>()
                        map["sender"] = sender
                        map["body"] = fullBody
                        map["date"] = if (dateMillis > 0) dateMillis else System.currentTimeMillis()
                        map["source"] = "RCS"
                        results.add(map)
                        count++
                    }
                }
            }
        } catch (_: Exception) {
        }
        return results
    }

    private fun getMmsTextPart(mmsId: String): String {
        val sb = StringBuilder()
        try {
            val partUri = Uri.parse("content://mms/part")
            val cursor = contentResolver.query(
                partUri,
                arrayOf("_id", "ct", "_data", "text"),
                "mid=?",
                arrayOf(mmsId),
                null
            ) ?: return ""

            cursor.use { c ->
                val idIdx = c.getColumnIndex("_id")
                val ctIdx = c.getColumnIndex("ct")
                val dataIdx = c.getColumnIndex("_data")
                val textIdx = c.getColumnIndex("text")

                while (c.moveToNext()) {
                    val ct = if (ctIdx >= 0) (c.getString(ctIdx) ?: "") else ""
                    if (ct.startsWith("text/plain") || ct.contains("json") || ct.contains("html")) {
                        val dataPath = if (dataIdx >= 0) c.getString(dataIdx) else null
                        val partText = if (dataPath != null) {
                            val partId = if (idIdx >= 0) c.getString(idIdx) else ""
                            readMmsPartStream(partId)
                        } else {
                            if (textIdx >= 0) (c.getString(textIdx) ?: "") else ""
                        }
                        if (partText.isNotBlank()) {
                            if (sb.isNotEmpty()) sb.append("\n")
                            sb.append(partText)
                        }
                    }
                }
            }
        } catch (_: Exception) {
        }
        return sb.toString()
    }

    private fun readMmsPartStream(partId: String): String {
        if (partId.isEmpty()) return ""
        val sb = StringBuilder()
        try {
            val partUri = Uri.parse("content://mms/part/$partId")
            contentResolver.openInputStream(partUri)?.use { inputStream ->
                BufferedReader(InputStreamReader(inputStream, Charsets.UTF_8)).use { reader ->
                    var line = reader.readLine()
                    while (line != null) {
                        sb.append(line).append("\n")
                        line = reader.readLine()
                    }
                }
            }
        } catch (_: Exception) {
        }
        return sb.toString().trim()
    }

    private fun getMmsSenderAddress(mmsId: String): String {
        try {
            val addrUri = Uri.parse("content://mms/$mmsId/addr")
            val cursor = contentResolver.query(
                addrUri,
                arrayOf("address", "type"),
                "msg_id=?",
                arrayOf(mmsId),
                null
            ) ?: return ""

            cursor.use { c ->
                val addrIdx = c.getColumnIndex("address")
                val typeIdx = c.getColumnIndex("type")
                var fallback = ""
                while (c.moveToNext()) {
                    val addr = if (addrIdx >= 0) (c.getString(addrIdx) ?: "") else ""
                    val type = if (typeIdx >= 0) c.getInt(typeIdx) else 0
                    // PDU PduHeaders.FROM == 137
                    if (type == 137 && addr.isNotBlank() && !addr.equals("insert-address-token", true)) {
                        return addr
                    }
                    if (fallback.isEmpty() && addr.isNotBlank() && !addr.equals("insert-address-token", true)) {
                        fallback = addr
                    }
                }
                return fallback
            }
        } catch (_: Exception) {
        }
        return ""
    }

    private fun extractIntent(intent: Intent?) {
        if (intent == null) return

        val geminiAction = intent.getStringExtra("gemini_action")
        val action = intent.getStringExtra("action")
        val chosenAction = geminiAction ?: action

        if (chosenAction != null) {
            pendingAction = chosenAction
            pendingAmount = intent.getStringExtra("amount")
            pendingNote = intent.getStringExtra("note")
        }
    }

    private fun deliverActionIfReady() {
        flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
            if (pendingAction != null) {
                val data = HashMap<String, String?>()
                data["action"] = pendingAction
                data["amount"] = pendingAmount
                data["note"] = pendingNote
                MethodChannel(messenger, CHANNEL).invokeMethod("onActionReceived", data)
                pendingAction = null
                pendingAmount = null
                pendingNote = null
            }
        }
    }
}
