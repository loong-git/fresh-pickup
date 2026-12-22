package com.kuaintu.kuaintu_rider

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.time.Instant
import java.util.concurrent.TimeUnit

internal class RiderOrderSocketClient(private val context: Context) {
    private val prefs = context.getSharedPreferences("rider_order_socket", Context.MODE_PRIVATE)
    private val handler = Handler(Looper.getMainLooper())
    private val client = OkHttpClient.Builder()
        .pingInterval(25, TimeUnit.SECONDS)
        .retryOnConnectionFailure(true)
        .build()
    private var socket: WebSocket? = null
    private var desired = false
    private var reconnectAttempt = 0
    private val reconnect = Runnable { connect() }

    fun configure(apiBase: String?, token: String?) {
        if (!apiBase.isNullOrBlank() && !token.isNullOrBlank()) {
            prefs.edit().putString("apiBase", apiBase).putString("token", token).apply()
        }
        desired = true
        connect()
    }

    fun stop(clearCredentials: Boolean) {
        desired = false
        handler.removeCallbacks(reconnect)
        socket?.close(1000, "rider_offline")
        socket = null
        if (clearCredentials) prefs.edit().clear().apply()
        log("order.socket.stopped")
    }

    private fun connect() {
        handler.removeCallbacks(reconnect)
        if (!desired || socket != null) return
        val apiBase = prefs.getString("apiBase", null) ?: return
        val token = prefs.getString("token", null) ?: return
        val wsUrl = apiBase.trimEnd('/').replaceFirst("http://", "ws://")
            .replaceFirst("https://", "wss://") + "/ws/rider-orders"
        log("order.socket.connecting", mapOf("url" to wsUrl))
        socket = client.newWebSocket(Request.Builder().url(wsUrl).build(), object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                reconnectAttempt = 0
                webSocket.send(JSONObject().put("type", "authenticate").put("token", token).toString())
                log("order.socket.open")
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                val message = runCatching { JSONObject(text) }.getOrNull() ?: return
                when (message.optString("type")) {
                    "authenticated" -> log("order.socket.authenticated")
                    "new_order" -> handleOrder(webSocket, message.optJSONObject("event") ?: return)
                    "dispatch_closed" -> {
                        val event = message.optJSONObject("event") ?: return
                        OrderNotificationManager.cancel(context, event.optString("dispatchId"))
                        RiderOrderNotificationBridge.emit(event.put("_notificationAction", "received").toString())
                        log("order.notification.closed", mapOf("dispatchId" to event.optString("dispatchId")))
                    }
                    "error" -> log("order.socket.server_error", mapOf("code" to message.optString("code")))
                }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                socket = null
                log("order.socket.closed", mapOf("code" to code, "reason" to reason))
                scheduleReconnect()
            }

            override fun onFailure(webSocket: WebSocket, error: Throwable, response: Response?) {
                socket = null
                log("order.socket.failure", mapOf("reason" to error.toString(), "httpStatus" to response?.code))
                scheduleReconnect()
            }
        })
    }

    private fun handleOrder(webSocket: WebSocket, event: JSONObject) {
        val dispatchId = event.optString("dispatchId")
        if (dispatchId.isBlank()) return
        val seen = prefs.getStringSet("seenDispatches", emptySet())?.toMutableSet() ?: mutableSetOf()
        if (seen.add(dispatchId)) {
            while (seen.size > 100) seen.remove(seen.first())
            try {
                if (!OrderNotificationManager.show(context, event)) {
                    log("order.notification.not_displayed", mapOf("dispatchId" to dispatchId, "reason" to "expired_or_notifications_disabled"))
                    return
                }
            } catch (error: Exception) {
                log("order.notification.failed", mapOf("dispatchId" to dispatchId, "reason" to error.toString()))
                return // Do not persist dedup/ACK a failed attempt; server may retry.
            }
            prefs.edit().putStringSet("seenDispatches", seen).apply()
            log("order.notification.shown", mapOf("dispatchId" to dispatchId, "orderId" to event.optString("orderId")))
            RiderOrderNotificationBridge.emit(
                JSONObject(event.toString()).put("_notificationAction", "received").toString()
            )
        } else {
            log("order.notification.deduplicated", mapOf("dispatchId" to dispatchId))
        }
        webSocket.send(
            JSONObject().put("type", "ack").put("stage", "received")
                .put("dispatchId", dispatchId).put("receivedAt", Instant.now().toString()).toString()
        )
        log("order.notification.received_ack_sent", mapOf("dispatchId" to dispatchId))
    }

    private fun scheduleReconnect() {
        if (!desired) return
        reconnectAttempt += 1
        val delay = minOf(30_000L, 2_000L * (1L shl minOf(reconnectAttempt - 1, 4)))
        handler.removeCallbacks(reconnect)
        handler.postDelayed(reconnect, delay)
        log("order.socket.reconnect_scheduled", mapOf("delayMs" to delay, "attempt" to reconnectAttempt))
    }

    private fun log(event: String, details: Map<String, Any?> = emptyMap()) {
        val payload = JSONObject().put("tsUtc", Instant.now().toString()).put("event", event)
        details.forEach { (key, value) -> payload.put(key, value) }
        Log.i("RiderOrderDiag", payload.toString())
    }
}
