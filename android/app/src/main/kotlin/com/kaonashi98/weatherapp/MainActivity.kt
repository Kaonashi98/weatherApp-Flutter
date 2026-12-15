package com.kaonashi98.weatherapp

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

private typealias LocationRequest = LocationRequestState.Request<MethodChannel.Result>
private typealias Phase = LocationRequestState.Phase

class MainActivity : FlutterActivity() {
    private val requests = LocationRequestState<MethodChannel.Result>()
    private var permissionRequest: LocationRequest? = null
    private var activeLocationListener: LocationListener? = null
    private var timeout: Runnable? = null
    private var stopped = false
    private val handler = Handler(Looper.getMainLooper())
    private val locationManager: LocationManager
        get() = getSystemService(Context.LOCATION_SERVICE) as LocationManager

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_CHANNEL)
            .setMethodCallHandler(::handleLocationCall)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "language") {
                    WeatherWidgetProvider.setLanguage(applicationContext, call.arguments as? String)
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "automatic") {
                    result.success(WeatherWidgetProvider.automatic(applicationContext, call.arguments as? Boolean))
                    return@setMethodCallHandler
                }
                if (call.method != "update") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                WeatherWidgetProvider.saveAndUpdate(applicationContext, call.arguments)
                result.success(null)
            }
    }

    private fun handleLocationCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "getCurrentLocation") {
            result.notImplemented()
            return
        }
        if (stopped) {
            result.error("locationUnavailable", "L'app non è in primo piano.", null)
            return
        }
        if (permissionRequest != null || requests.active != null) {
            result.error("locationInProgress", "Una richiesta di posizione è già attiva.", null)
            return
        }
        val request = requests.start(result) ?: return
        if (hasLocationPermission()) {
            requestLocation(request)
        } else {
            permissionRequest = request
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION),
                LOCATION_PERMISSION_REQUEST,
            )
        }
    }

    private fun hasLocationPermission(): Boolean = ContextCompat.checkSelfPermission(
        this, Manifest.permission.ACCESS_COARSE_LOCATION,
    ) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != LOCATION_PERMISSION_REQUEST) return
        val request = permissionRequest ?: return
        permissionRequest = null
        if (!requests.owns(request)) return
        if (hasLocationPermission()) {
            requestLocation(request)
        } else {
            finishWithError(request, "permissionDenied", "Il permesso di posizione non è stato concesso.")
        }
    }

    @Suppress("DEPRECATION")
    private fun requestLocation(request: LocationRequest) {
        if (!requests.advance(request, Phase.PERMISSION, Phase.LOCATION)) return
        val manager = locationManager
        val enabled = try {
            manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
        } catch (_: Exception) {
            false
        }
        if (!enabled || stopped) {
            finishWithError(request, "locationUnavailable", "Localizzazione non attiva.")
            return
        }
        val lastKnown = try {
            manager.getLastKnownLocation(LocationManager.NETWORK_PROVIDER)
        } catch (_: SecurityException) {
            finishWithError(request, "permissionDenied", "Permesso di posizione non disponibile.")
            return
        } catch (_: Exception) {
            null
        }
        fun useRecentLocationOrFail() {
            if (!requests.owns(request) || request.phase != Phase.LOCATION) return
            if (lastKnown != null && isUsable(lastKnown)) reverseGeocode(request, lastKnown)
            else finishWithError(request, "locationUnavailable", "Posizione non disponibile.")
        }
        val listener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                if (isUsable(location)) reverseGeocode(request, location)
            }

            @Deprecated("Deprecated in Android")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
            override fun onProviderEnabled(provider: String) = Unit
            override fun onProviderDisabled(provider: String) {
                if (request.phase == Phase.LOCATION) {
                    finishWithError(request, "locationUnavailable", "Localizzazione disattivata.")
                }
            }
        }
        activeLocationListener = listener
        armTimeout(request, LOCATION_TIMEOUT_MS) { useRecentLocationOrFail() }
        try {
            manager.requestSingleUpdate(LocationManager.NETWORK_PROVIDER, listener, Looper.getMainLooper())
        } catch (_: SecurityException) {
            finishWithError(request, "permissionDenied", "Permesso di posizione non disponibile.")
        } catch (_: Exception) {
            useRecentLocationOrFail()
        }
    }

    private fun isUsable(location: Location): Boolean = isUsableLocation(
        location.latitude, location.longitude, location.elapsedRealtimeNanos,
        SystemClock.elapsedRealtimeNanos(),
    )

    private fun reverseGeocode(request: LocationRequest, location: Location) {
        if (!requests.advance(request, Phase.LOCATION, Phase.GEOCODING)) return
        stopLocationUpdates()
        armTimeout(request, GEOCODING_TIMEOUT_MS) {
            finishWithError(request, "locationUnavailable", "Geocodifica non disponibile. Riprova.")
        }
        if (!Geocoder.isPresent()) {
            finishWithError(request, "locationUnavailable", "Geocodifica del dispositivo non disponibile.")
            return
        }
        val geocoder = Geocoder(applicationContext, WeatherWidgetProvider.appLocale(applicationContext))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            try {
                geocoder.getFromLocation(location.latitude, location.longitude, 1,
                    object : Geocoder.GeocodeListener {
                        override fun onGeocode(addresses: MutableList<Address>) {
                            handler.post { deliverAddress(request, location, addresses.firstOrNull()) }
                        }
                        override fun onError(errorMessage: String?) {
                            handler.post {
                                finishWithError(request, "locationUnavailable", "Geocodifica non disponibile.")
                            }
                        }
                    },
                )
            } catch (_: Exception) {
                finishWithError(request, "locationUnavailable", "Geocodifica non disponibile.")
            }
            return
        }
        Thread {
            val address = try {
                @Suppress("DEPRECATION")
                geocoder.getFromLocation(location.latitude, location.longitude, 1)?.firstOrNull()
            } catch (_: Exception) {
                null
            }
            handler.post { deliverAddress(request, location, address) }
        }.start()
    }

    private fun deliverAddress(request: LocationRequest, location: Location, address: Address?) {
        if (!requests.owns(request) || request.phase != Phase.GEOCODING) return
        val city = address?.locality?.takeIf(String::isNotBlank)
            ?: address?.subAdminArea?.takeIf(String::isNotBlank)
        val country = address?.countryName?.takeIf(String::isNotBlank)
        if (city == null || country == null) {
            finishWithError(request, "locationUnavailable", "Località non identificabile.")
            return
        }
        val result = finish(request) ?: return
        result.success(mapOf(
            "latitude" to location.latitude, "longitude" to location.longitude,
            "name" to city, "country" to country, "countryCode" to address.countryCode,
            "admin1" to address.adminArea, "admin2" to address.subAdminArea,
        ))
    }

    private fun armTimeout(request: LocationRequest, delay: Long, action: () -> Unit) {
        cancelTimeout()
        val expectedPhase = request.phase
        timeout = Runnable {
            if (requests.owns(request) && request.phase == expectedPhase) action()
        }.also { handler.postDelayed(it, delay) }
    }

    private fun cancelTimeout() {
        timeout?.let(handler::removeCallbacks)
        timeout = null
    }

    private fun stopLocationUpdates() {
        val listener = activeLocationListener ?: return
        activeLocationListener = null
        try {
            locationManager.removeUpdates(listener)
        } catch (_: Exception) {
            // Callback obsolete ignorate anche se Android non rimuove il listener.
        }
    }

    private fun finish(request: LocationRequest): MethodChannel.Result? {
        val result = requests.finish(request) ?: return null
        cancelTimeout()
        stopLocationUpdates()
        return result
    }

    private fun finishWithError(request: LocationRequest, code: String, message: String) {
        finish(request)?.error(code, message, null)
    }

    override fun onStart() {
        super.onStart()
        stopped = false
    }

    override fun onStop() {
        stopped = true
        requests.active?.let { finishWithError(it, "locationUnavailable", "Richiesta interrotta.") }
        super.onStop()
    }

    override fun onDestroy() {
        requests.active?.let { finishWithError(it, "locationUnavailable", "Richiesta interrotta.") }
        cancelTimeout()
        stopLocationUpdates()
        super.onDestroy()
    }

    companion object {
        private const val LOCATION_CHANNEL = "weatherapp/location"
        private const val WIDGET_CHANNEL = "weatherapp/widget"
        private const val LOCATION_PERMISSION_REQUEST = 4102
        private const val LOCATION_TIMEOUT_MS = 12_000L
        private const val GEOCODING_TIMEOUT_MS = 8_000L
    }
}
