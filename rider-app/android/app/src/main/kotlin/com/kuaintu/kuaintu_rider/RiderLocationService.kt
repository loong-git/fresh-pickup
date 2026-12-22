package com.kuaintu.kuaintu_rider

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.time.Instant
import java.util.UUID

class RiderLocationService : Service(), LocationListener {
    companion object {
        const val ACTION_START = "com.kuaintu.kuaintu_rider.location.START"
        private const val NOTIFICATION_CHANNEL = "rider_location_service"
        private const val NOTIFICATION_ID = 75416
        private const val LOG_TAG = "RiderLocationDiag"
    }

    private var locationManager: LocationManager? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val activeProviders = mutableSetOf<String>()
    private lateinit var orderSocket: RiderOrderSocketClient

    override fun onCreate() {
        super.onCreate()
        orderSocket = RiderOrderSocketClient(applicationContext)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != ACTION_START) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        orderSocket.configure(
            intent.getStringExtra("orderApiBase"),
            intent.getStringExtra("orderToken")
        )
        if (activeProviders.isNotEmpty()) {
            log("location.service.already_running", mapOf("providers" to activeProviders.toList()))
            return START_NOT_STICKY
        }
        try {
            startAsForeground()
            acquireWakeLock()
            startLocationUpdates()
            log("location.service.started", mapOf("providers" to activeProviders.toList()))
        } catch (error: Exception) {
            log("location.service.start_failed", mapOf("reason" to error.toString()))
            stopSelf(startId)
        }
        return START_NOT_STICKY
    }

    private fun startAsForeground() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    NOTIFICATION_CHANNEL,
                    "骑手在线定位",
                    NotificationManager.IMPORTANCE_LOW
                )
            )
        }
        val notification: Notification = NotificationCompat.Builder(this, NOTIFICATION_CHANNEL)
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentTitle("快兔配送正在上线")
            .setContentText("在线期间共享最新位置以支持配送任务")
            .setOngoing(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun acquireWakeLock() {
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "KuaituRider::Location")
            .apply {
                setReferenceCounted(false)
                acquire()
            }
        log("location.service.wakelock_acquired")
    }

    private fun startLocationUpdates() {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) !=
                PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) !=
                PackageManager.PERMISSION_GRANTED
        ) {
            throw SecurityException("Location permission is not granted")
        }

        val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        locationManager = manager
        listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER).forEach { provider ->
            val enabled = runCatching { manager.isProviderEnabled(provider) }.getOrDefault(false)
            if (!enabled) {
                log("native.location.provider_unavailable", mapOf("provider" to provider))
                return@forEach
            }
            try {
                manager.requestLocationUpdates(provider, 15_000L, 0f, this, mainLooper)
                activeProviders.add(provider)
                log("native.location.subscription_created", mapOf("provider" to provider))
            } catch (error: Exception) {
                log(
                    "native.location.subscription_failed",
                    mapOf("provider" to provider, "reason" to error.toString())
                )
            }
        }
        if (activeProviders.isEmpty()) {
            throw IllegalStateException("No enabled location provider accepted updates")
        }
    }

    override fun onLocationChanged(location: Location) {
        val provider = location.provider ?: "unknown"
        val capturedAt = Instant.ofEpochMilli(location.time).toString()
        val accuracy = if (location.hasAccuracy()) location.accuracy.toDouble() else 0.0
        log(
            "native.location.sample",
            mapOf("provider" to provider, "capturedAtUtc" to capturedAt, "accuracyMeters" to accuracy)
        )
        RiderLocationEventBridge.emit(
            mapOf(
                "latitude" to location.latitude,
                "longitude" to location.longitude,
                "accuracy" to accuracy,
                "altitude" to if (location.hasAltitude()) location.altitude else 0.0,
                "altitudeAccuracy" to 0.0,
                "heading" to if (location.hasBearing()) location.bearing.toDouble() else 0.0,
                "headingAccuracy" to 0.0,
                "speed" to if (location.hasSpeed()) location.speed.toDouble() else 0.0,
                "speedAccuracy" to 0.0,
                "timestamp" to location.time,
                "provider" to provider,
                "isMocked" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && location.isMock)
            )
        )
    }

    override fun onProviderEnabled(provider: String) {
        log("native.location.provider_enabled", mapOf("provider" to provider))
    }

    override fun onProviderDisabled(provider: String) {
        log("native.location.provider_disabled", mapOf("provider" to provider))
    }

    override fun onDestroy() {
        orderSocket.stop(clearCredentials = false)
        runCatching { locationManager?.removeUpdates(this) }
        activeProviders.forEach { provider ->
            log("native.location.subscription_cancelled", mapOf("provider" to provider))
        }
        activeProviders.clear()
        wakeLock?.let { lock -> if (lock.isHeld) lock.release() }
        wakeLock = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        log("location.service.stopped")
        super.onDestroy()
    }

    private fun log(event: String, details: Map<String, Any?> = emptyMap()) {
        val payload = JSONObject()
            .put("tsUtc", Instant.now().toString())
            .put("eventId", UUID.randomUUID().toString())
            .put("event", event)
        details.forEach { (key, value) -> payload.put(key, value) }
        Log.i(LOG_TAG, payload.toString())
    }
}
