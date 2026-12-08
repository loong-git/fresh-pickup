package com.kuaintu.kuaintu_rider

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import org.json.JSONObject

internal object OrderNotificationManager {
    const val CHANNEL_ID = "rider_new_orders"
    const val EXTRA_ORDER_EVENT = "rider_order_event"

    fun cancel(context: Context, dispatchId: String) {
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .cancel(dispatchId.hashCode())
    }

    fun show(context: Context, event: JSONObject): Boolean {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "新订单提醒",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "人工派单和新配送订单提醒"
                    enableVibration(true)
                    lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                }
            )
        }
        if (!manager.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE) return false
        val dispatchId = event.optString("dispatchId")
        val intent = Intent(context, MainActivity::class.java).apply {
            action = "com.kuaintu.kuaintu_rider.OPEN_DISPATCH.$dispatchId"
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_ORDER_EVENT, event.toString())
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            dispatchId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        // Channel visibility may already be user-configured. Never put an
        // address/phone/order identity in the notification's public content.
        val summary = "收到新的配送邀请，请解锁后进入订单查看详情"
        val remainingMs = event.optLong("expiresAtMillis", 0L) - System.currentTimeMillis()
        if (event.has("expiresAtMillis") && remainingMs <= 0L) return false
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("快兔配送 · 新配送订单")
            .setContentText(summary)
            .setStyle(NotificationCompat.BigTextStyle().bigText(summary))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_EVENT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setTimeoutAfter(if (remainingMs > 0L) remainingMs else 0L)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setContentIntent(pendingIntent)
            .build()
        manager.notify(dispatchId.hashCode(), notification)
        return true
    }
}
