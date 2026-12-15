package com.kaonashi98.weatherapp

import org.junit.Assert.*
import org.junit.Test

class LocationRequestStateTest {
    @Test fun rejectsConcurrentRequest() {
        val state = LocationRequestState<String>()
        val first = state.start("first")!!
        assertNull(state.start("second"))
        assertSame(first, state.active)
    }

    @Test fun oldCallbackCannotCompleteOrAdvanceNewRequest() {
        val state = LocationRequestState<String>()
        val old = state.start("first")!!
        assertEquals("first", state.finish(old))
        val current = state.start("second")!!
        assertNull(state.finish(old))
        assertFalse(state.advance(old, LocationRequestState.Phase.FINISHED, LocationRequestState.Phase.GEOCODING))
        assertSame(current, state.active)
        assertEquals("second", state.finish(current))
    }

    @Test fun duplicateLocationDoesNotRestartGeocoder() {
        val state = LocationRequestState<String>()
        val request = state.start("result")!!
        assertTrue(state.advance(request, LocationRequestState.Phase.PERMISSION, LocationRequestState.Phase.LOCATION))
        assertTrue(state.advance(request, LocationRequestState.Phase.LOCATION, LocationRequestState.Phase.GEOCODING))
        assertFalse(state.advance(request, LocationRequestState.Phase.LOCATION, LocationRequestState.Phase.GEOCODING))
        assertEquals("result", state.finish(request))
        assertNull(state.finish(request))
    }

    @Test fun cancelledPermissionCannotStartLocationForNextRequest() {
        val state = LocationRequestState<String>()
        val old = state.start("permission")!!
        state.finish(old)
        val next = state.start("next")!!
        assertFalse(state.advance(old, LocationRequestState.Phase.PERMISSION, LocationRequestState.Phase.LOCATION))
        assertEquals(LocationRequestState.Phase.PERMISSION, next.phase)
    }

    @Test fun acceptsOnlyRecentMonotonicLocation() {
        val now = 900_000_000_000L
        assertTrue(isUsableLocation(41.9, 12.5, now, now))
        assertTrue(isUsableLocation(41.9, 12.5, now - 300_000_000_000L, now))
        assertFalse(isUsableLocation(41.9, 12.5, now - 300_000_000_001L, now))
        assertFalse(isUsableLocation(41.9, 12.5, now + 1, now))
        assertFalse(isUsableLocation(41.9, 12.5, 0, now))
    }

    @Test fun rejectsInvalidCoordinates() {
        for ((latitude, longitude) in listOf(
            Double.NaN to 12.5, 41.9 to Double.POSITIVE_INFINITY,
            90.01 to 12.5, -90.01 to 12.5, 41.9 to 180.01, 41.9 to -180.01,
        )) {
            assertFalse(isUsableLocation(latitude, longitude, 1, 1))
        }
    }
}
