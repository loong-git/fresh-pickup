package com.kuaintu.kuaintu_rider

import android.Manifest
import android.app.ActivityManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.content.Intent
import android.content.IntentFilter
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.content.pm.ApplicationInfo
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.LocationSettingsRequest
import org.json.JSONObject
import java.time.Instant
import java.util.UUID

internal object RiderLocationEventBridge {
    @Volatile
    var sink: EventChannel.EventSink? = null

    private val mainHandler = Handler(Looper.getMainLooper())

    fun emit(location: Map<String, Any?>) {
        mainHandler.post { sink?.success(location) }
    }
}

internal object RiderOrderNotificationBridge {
    @Volatile
    var sink: EventChannel.EventSink? = null
    private val pending = ArrayDeque<String>()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Synchronized
    fun attach(events: EventChannel.EventSink?) {
        sink = events
        while (events != null && pending.isNotEmpty()) events.success(pending.removeFirst())
    }

    @Synchronized
    fun detach() {
        sink = null
    }

    fun emit(eventJson: String) {
        mainHandler.post {
            synchronized(this) {
                val current = sink
                if (current == null) {
                    // A destroyed activity must not accumulate unbounded order events.
                    while (pending.size >= 100) pending.removeFirst()
                    pending.addLast(eventJson)
                } else current.success(eventJson)
            }
        }
    }
}

class MainActivity : FlutterActivity() {
    private val channelName = "kuaintu_rider/permissions"
    private val notificationRequestCode = 4102
    private var notificationPermissionResult: MethodChannel.Result? = null
    private var diagnosticsRegistered = false
    private var connectivityManager: ConnectivityManager? = null

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val event = when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> "screen.off"
                Intent.ACTION_SCREEN_ON -> "screen.on"
                else -> return
            }
            logDiagnostic(event)
        }
    }

    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            logDiagnostic("network.available")
        }

        override fun onLost(network: Network) {
            logDiagnostic("network.lost")
        }

        override fun onCapabilitiesChanged(
            network: Network,
            capabilities: NetworkCapabilities
        ) {
            logDiagnostic(
                "network.capabilities",
                mapOf(
                    "internet" to capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET),
                    "validated" to capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
                )
            )
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleOrderNotificationIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleOrderNotificationIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerDiagnostics()
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "kuaintu_rider/native_location")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    RiderLocationEventBridge.sink = events
                    logDiagnostic("location.event_channel.attached")
                }

                override fun onCancel(arguments: Any?) {
                    RiderLocationEventBridge.sink = null
                    logDiagnostic("location.event_channel.detached")
                }
            })
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "kuaintu_rider/order_notification_click")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    RiderOrderNotificationBridge.attach(events)
                }

                override fun onCancel(arguments: Any?) {
                    RiderOrderNotificationBridge.detach()
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openLegalDocument" -> {
                        val uri = android.net.Uri.parse(call.argument<String>("url").orEmpty())
                        if (uri.scheme != "https" || uri.host.isNullOrBlank() ||
                            uri.userInfo != null || (uri.port != -1 && uri.port != 443)) {
                            result.error("invalid_document_url", "Only HTTPS legal documents are supported", null)
                        } else {
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                                result.success(true)
                            } catch (_: android.content.ActivityNotFoundException) {
                                result.success(false)
                            }
                        }
                    }
                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS
                            ) == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled())
                        } else if (notificationPermissionResult != null) {
                            result.success(false)
                        } else {
                            notificationPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                notificationRequestCode
                            )
                        }
                    }
                    "isNativeLocationServiceRunning" ->
                        result.success(isNativeLocationServiceRunning())
                    "diagnoseLocation" -> diagnoseLocation(result)
                    "startNativeLocationService" -> {
                        val intent = Intent(this, RiderLocationService::class.java)
                            .setAction(RiderLocationService.ACTION_START)
                            .putExtra("orderApiBase", call.argument<String>("apiBase"))
                            .putExtra("orderToken", call.argument<String>("token"))
                        try {
                            ContextCompat.startForegroundService(this, intent)
                            result.success(true)
                        } catch (error: Exception) {
                            logDiagnostic("location.service.start_failed", mapOf("reason" to error.toString()))
                            result.error("location_service_start_failed", error.message, null)
                        }
                    }
                    "stopNativeLocationService" -> {
                        val stopped = stopService(Intent(this, RiderLocationService::class.java))
                        getSharedPreferences("rider_order_socket", Context.MODE_PRIVATE).edit().clear().apply()
                        logDiagnostic("location.service.stop_requested", mapOf("stopped" to stopped))
                        result.success(stopped)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleOrderNotificationIntent(intent: Intent?) {
        val eventJson = intent?.getStringExtra(OrderNotificationManager.EXTRA_ORDER_EVENT) ?: return
        intent.removeExtra(OrderNotificationManager.EXTRA_ORDER_EVENT)
        RiderOrderNotificationBridge.emit(eventJson)
        logDiagnostic("order.notification.opened")
    }

    private fun diagnoseLocation(result: MethodChannel.Result) {
        val details = nativeLocationState().toMutableMap()
        try {
            val request = LocationSettingsRequest.Builder().build()
            LocationServices.getSettingsClient(this)
                .checkLocationSettings(request)
                .addOnCompleteListener { task ->
                    details["fusedSettingsSuccess"] = task.isSuccessful
                    if (task.isSuccessful) {
                        val states = task.result?.locationSettingsStates
                        details["fusedGpsUsable"] = states?.isGpsUsable == true
                        details["fusedNetworkUsable"] = states?.isNetworkLocationUsable == true
                    } else {
                        val error = task.exception
                        details["fusedSettingsException"] = error?.javaClass?.simpleName
                        details["fusedSettingsMessage"] = error?.message
                        if (error is ApiException) {
                            details["fusedSettingsStatusCode"] = error.statusCode
                            details["fusedSettingsStatusMessage"] = error.statusMessage
                        }
                    }
                    logDiagnostic("location.native_comparison", details)
                    result.success(details)
                }
        } catch (error: Exception) {
            details["fusedSettingsSuccess"] = false
            details["fusedSettingsException"] = error.javaClass.simpleName
            details["fusedSettingsMessage"] = error.message
            logDiagnostic("location.native_comparison", details)
            result.success(details)
        } catch (error: LinkageError) {
            details["fusedSettingsSuccess"] = false
            details["fusedSettingsException"] = error.javaClass.simpleName
            details["fusedSettingsMessage"] = error.message
            logDiagnostic("location.native_comparison", details)
            result.success(details)
        }
    }

    private fun nativeLocationState(): Map<String, Any?> {
        val locationManager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val gpsEnabled = runCatching {
            locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER)
        }.getOrDefault(false)
        val networkEnabled = runCatching {
            locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
        }.getOrDefault(false)
        val locationEnabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            locationManager.isLocationEnabled
        } else {
            gpsEnabled || networkEnabled
        }
        val fineGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val coarseGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val foregroundServiceType = locationForegroundServiceType()
        val locationServiceTypeDeclared = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            foregroundServiceType and ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION != 0
        val locationServicePermissionRequired = Build.VERSION.SDK_INT >= 34
        val locationServicePermissionGranted = !locationServicePermissionRequired ||
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.FOREGROUND_SERVICE_LOCATION
            ) == PackageManager.PERMISSION_GRANTED

        return mapOf(
            "locationEnabled" to locationEnabled,
            "gpsProviderEnabled" to gpsEnabled,
            "networkProviderEnabled" to networkEnabled,
            "fineLocationGranted" to fineGranted,
            "coarseLocationGranted" to coarseGranted,
            "foregroundServiceType" to foregroundServiceType,
            "locationServiceTypeDeclared" to locationServiceTypeDeclared,
            "locationServicePermissionRequired" to locationServicePermissionRequired,
            "locationServicePermissionGranted" to locationServicePermissionGranted,
            "wakeLockGranted" to (ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.WAKE_LOCK
            ) == PackageManager.PERMISSION_GRANTED),
            "locationServiceRunning" to isNativeLocationServiceRunning()
        )
    }

    @Suppress("DEPRECATION")
    private fun locationForegroundServiceType(): Int {
        val component = ComponentName(
            packageName,
            "$packageName.RiderLocationService"
        )
        val serviceInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getServiceInfo(
                component,
                PackageManager.ComponentInfoFlags.of(0)
            )
        } else {
            packageManager.getServiceInfo(component, 0)
        }
        return serviceInfo.foregroundServiceType
    }

    private fun registerDiagnostics() {
        if (!isDebugBuild() || diagnosticsRegistered) return
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(screenReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(screenReceiver, filter)
        }
        connectivityManager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        try {
            connectivityManager?.registerDefaultNetworkCallback(networkCallback)
        } catch (error: Exception) {
            logDiagnostic("network.callback.registration_failed", mapOf("reason" to error.toString()))
        }
        diagnosticsRegistered = true
        logDiagnostic("android.diagnostics.registered")
    }

    private fun isNativeLocationServiceRunning(): Boolean {
        @Suppress("DEPRECATION")
        return (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager)
            .getRunningServices(Int.MAX_VALUE)
            .any { it.service.className == "$packageName.RiderLocationService" }
    }

    private fun logDiagnostic(event: String, details: Map<String, Any?> = emptyMap()) {
        if (!isDebugBuild()) return
        val payload = JSONObject()
            .put("tsUtc", Instant.now().toString())
            .put("eventId", UUID.randomUUID().toString())
            .put("event", event)
        details.forEach { (key, value) -> payload.put(key, value) }
        Log.i("RiderLocationDiag", payload.toString())
    }

    private fun isDebugBuild(): Boolean =
        applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

    override fun onDestroy() {
        if (diagnosticsRegistered) {
            try {
                unregisterReceiver(screenReceiver)
            } catch (_: IllegalArgumentException) {
            }
            try {
                connectivityManager?.unregisterNetworkCallback(networkCallback)
            } catch (_: Exception) {
            }
            logDiagnostic("android.diagnostics.unregistered")
            diagnosticsRegistered = false
        }
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notificationRequestCode) {
            notificationPermissionResult?.success(
                grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED &&
                    androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled()
            )
            notificationPermissionResult = null
        }
    }
}
