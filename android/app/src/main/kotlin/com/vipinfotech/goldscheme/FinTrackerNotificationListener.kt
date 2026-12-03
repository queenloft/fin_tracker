package com.vipinfotech.goldscheme

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

class FinTrackerNotificationListener : NotificationListenerService() {

    companion object {
        const val PREFS_NAME = "fintracker_rcs_gmail_bridge"
        const val KEY_QUEUE = "captured_queue"

        private val WATCHED_PACKAGES = setOf(
            "com.google.android.apps.messaging", // Google Messages (RCS & SMS)
            "com.samsung.android.messaging",     // Samsung Messages (RCS & SMS)
            "com.android.mms",                   // Default MMS/RCS
            "com.google.android.gm",             // Gmail
            "com.microsoft.office.outlook",      // Outlook
            "com.google.android.apps.nbu.paisa.user", // Google Pay
            "com.phonepe.app",                   // PhonePe
            "net.one97.paytm",                   // Paytm
            "com.dreamplug.androidapp",          // CRED
            "in.amazon.mShop.android.shopping"   // Amazon Pay
        )
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return

        val pkg = sbn.packageName ?: return
        // Ignore our own app's notifications
        if (pkg == applicationContext.packageName) return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim() ?: ""
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim() ?: ""
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.trim() ?: ""

        val body = if (bigText.length >= text.length && bigText.isNotEmpty()) bigText else text
        if (body.isEmpty()) return

        val combinedLower = "$title $body".lowercase()

        // Filter: either from watched messaging/email/payment package OR looks like a bank/card alert
        val isWatchedPkg = WATCHED_PACKAGES.contains(pkg)
        val hasFinancialMarker = combinedLower.contains("₹") ||
                combinedLower.contains("rs.") ||
                combinedLower.contains("rs ") ||
                combinedLower.contains("inr") ||
                combinedLower.contains("credited") ||
                combinedLower.contains("debited") ||
                combinedLower.contains("credit alert") ||
                combinedLower.contains("payment received") ||
                combinedLower.contains("money received") ||
                combinedLower.contains("total amount due") ||
                combinedLower.contains("credit card") ||
                combinedLower.contains("statement") ||
                combinedLower.contains("a/c") ||
                combinedLower.contains("upi")

        if (!hasFinancialMarker) return
        if (!isWatchedPkg && !combinedLower.contains("bank") && !combinedLower.contains("a/c") && !combinedLower.contains("card")) {
            return
        }

        val source = when {
            pkg.contains("gm") || pkg.contains("outlook") -> "Gmail"
            pkg.contains("messaging") || pkg.contains("mms") -> "RCS"
            else -> "Notification"
        }

        val sender = if (title.isNotEmpty()) title else pkg
        val fullBody = if (source == "Gmail" && title.isNotEmpty() && !body.startsWith(title)) {
            "$title\n$body"
        } else {
            body
        }

        saveCapturedItem(
            sender = sender,
            body = fullBody,
            timestamp = sbn.postTime,
            source = source,
            subText = subText
        )
    }

    private fun saveCapturedItem(
        sender: String,
        body: String,
        timestamp: Long,
        source: String,
        subText: String
    ) {
        try {
            val prefs = applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val rawJson = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
            val arr = JSONArray(rawJson)

            // Deduplicate identical body within 2 minutes
            for (i in 0 until arr.length()) {
                val existing = arr.optJSONObject(i) ?: continue
                val existingBody = existing.optString("body", "")
                val existingTime = existing.optLong("date", 0L)
                if (existingBody == body && kotlin.math.abs(timestamp - existingTime) < 120_000L) {
                    return
                }
            }

            val obj = JSONObject().apply {
                put("sender", sender)
                put("body", body)
                put("date", timestamp)
                put("source", source)
                put("subText", subText)
            }
            arr.put(obj)

            // Cap queue at 150 items
            val trimmed = if (arr.length() > 150) {
                val next = JSONArray()
                for (i in (arr.length() - 150) until arr.length()) {
                    next.put(arr.get(i))
                }
                next
            } else {
                arr
            }

            prefs.edit().putString(KEY_QUEUE, trimmed.toString()).apply()
        } catch (_: Exception) {
        }
    }
}
