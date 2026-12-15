package com.kaonashi98.weatherapp

/** Ownership and phase checks shared by permission, location and geocoder callbacks. */
internal class LocationRequestState<T> {
    enum class Phase { PERMISSION, LOCATION, GEOCODING, FINISHED }

    class Request<T>(val value: T) {
        var phase: Phase = Phase.PERMISSION
            internal set
    }

    var active: Request<T>? = null
        private set

    fun start(value: T): Request<T>? {
        if (active != null) return null
        return Request(value).also { active = it }
    }

    fun owns(request: Request<T>): Boolean = active === request

    fun advance(request: Request<T>, from: Phase, to: Phase): Boolean {
        if (!owns(request) || request.phase != from) return false
        request.phase = to
        return true
    }

    fun finish(request: Request<T>): T? {
        if (!owns(request)) return null
        active = null
        request.phase = Phase.FINISHED
        return request.value
    }
}

internal fun isUsableLocation(
    latitude: Double,
    longitude: Double,
    recordedAtNanos: Long,
    nowNanos: Long,
): Boolean = latitude.isFinite() && longitude.isFinite() &&
    latitude in -90.0..90.0 && longitude in -180.0..180.0 &&
    recordedAtNanos > 0 && recordedAtNanos <= nowNanos &&
    nowNanos - recordedAtNanos <= 300_000_000_000L
