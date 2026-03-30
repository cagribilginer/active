package com.example.active

import android.app.Activity
import android.util.Log
import com.google.ar.core.*
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import kotlin.math.cos
import kotlin.math.sin

/**
 * Handles ARCore Geospatial API calls from Flutter via MethodChannel.
 *
 * Channel: com.example.active/ar_geospatial
 *
 * ┌──────────────────────────────────────────────────────────────────┐
 * │  Method                  │ Args (Map)                │ Returns   │
 * ├──────────────────────────────────────────────────────────────────┤
 * │  initArSession           │ —                         │ void      │
 * │  checkGeospatialSupport  │ —                         │ Boolean   │
 * │  checkVpsAvailability    │ latitude, longitude       │ Map       │
 * │  placeGeospatialAnchor   │ lat,lng,alt,heading,      │ Map       │
 * │                          │ altitudeAboveTerrain      │           │
 * │  removeAnchor            │ anchorId                  │ void      │
 * │  getGeospatialAccuracy   │ —                         │ Map       │
 * └──────────────────────────────────────────────────────────────────┘
 */
class GeospatialPlugin(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG     = "GeospatialPlugin"
        private const val CHANNEL = "com.example.active/ar_geospatial"
    }

    private val channel = MethodChannel(messenger, CHANNEL)

    /** Live ARCore session — injected from MainActivity once the AR view is ready. */
    var arSession: Session? = null

    /** Registry of Flutter UUID → ARCore Anchor for world-locked anchors. */
    private val anchorMap = mutableMapOf<String, Anchor>()

    /** Latest VPS availability sampled from checkVpsAvailabilityAsync. */
    @Volatile private var lastVpsAvailability: String = "UNKNOWN"

    /** Native geospatial confidence scalar in the normalized range [0, 1]. */
    @Volatile private var lastGeospatialConfidence: Double = 0.0

    init {
        channel.setMethodCallHandler(this)
    }

    // ─────────────────────────────────────────────────────────────────────────
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initArSession"           -> initArSession(result)
            "checkGeospatialSupport"  -> checkGeospatialSupport(result)
            "checkVpsAvailability"    -> checkVpsAvailability(call, result)
            "placeGeospatialAnchor"   -> placeGeospatialAnchor(call, result)
            "removeAnchor"            -> removeAnchor(call, result)
            "getGeospatialAccuracy"   -> getGeospatialAccuracy(result)
            else                      -> result.notImplemented()
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    /**
     * Configures the ARCore session for Geospatial mode.
     * Must be called once after the AR view has started.
     */
    private fun initArSession(result: MethodChannel.Result) {
        try {
            val session = arSession ?: Session(activity).also { arSession = it }

            val config = Config(session).apply {
                geospatialMode   = Config.GeospatialMode.ENABLED
                planeFindingMode = Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL
                updateMode       = Config.UpdateMode.LATEST_CAMERA_IMAGE
                cloudAnchorMode  = Config.CloudAnchorMode.DISABLED
            }
            session.configure(config)
            session.resume()
            Log.d(TAG, "ARCore session configured with GeospatialMode.ENABLED")
            result.success(null)
        } catch (e: Exception) {
            Log.e(TAG, "initArSession failed: ${e.message}")
            result.error("INIT_FAILED", e.message, null)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    /**
     * Returns [true] if the device supports ARCore Geospatial API.
     */
    private fun checkGeospatialSupport(result: MethodChannel.Result) {
        try {
            val availability = ArCoreApk.getInstance()
                .checkAvailability(activity)
            if (!availability.isSupported) {
                result.success(false)
                return
            }
            val tempSession = Session(activity)
            val supported   = tempSession.isGeospatialModeSupported(
                Config.GeospatialMode.ENABLED)
            tempSession.close()
            result.success(supported)
        } catch (e: Exception) {
            Log.e(TAG, "checkGeospatialSupport: ${e.message}")
            result.error("CHECK_FAILED", e.message, null)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    /**
     * Asynchronously checks VPS availability at the given GPS coordinates.
     */
    private fun checkVpsAvailability(call: MethodCall, result: MethodChannel.Result) {
        val lat = (call.argument<Any>("latitude")  as Number).toDouble()
        val lng = (call.argument<Any>("longitude") as Number).toDouble()

        val session = arSession ?: run {
            result.error("NO_SESSION",
                "AR session not initialised — call initArSession first.", null)
            return
        }

        val earth = session.earth
        if (earth == null) {
            Log.w(TAG, "[VPS] earth is null — session may not have started yet")
        } else {
            val es = earth.earthState
            val ts = earth.trackingState
            Log.d(TAG, "[VPS] EarthState=$es  TrackingState=$ts")

            when (es) {
                Earth.EarthState.ENABLED ->
                    Log.d(TAG, "[VPS] EarthState=ENABLED ✓")
                Earth.EarthState.ERROR_INTERNAL ->
                    Log.e(TAG, "[VPS] EarthState=ERROR_INTERNAL — internal ARCore error")
                Earth.EarthState.ERROR_NOT_AUTHORIZED ->
                    Log.e(TAG, "[VPS] EarthState=ERROR_NOT_AUTHORIZED — check API key / billing")
                Earth.EarthState.ERROR_RESOURCE_EXHAUSTED ->
                    Log.e(TAG, "[VPS] EarthState=ERROR_RESOURCE_EXHAUSTED — quota exceeded")
                else ->
                    Log.w(TAG, "[VPS] EarthState=$es (unexpected value)")
            }

            if (ts == TrackingState.TRACKING) {
                val pose = earth.cameraGeospatialPose
                Log.d(TAG, "[VPS] GeospatialPose → lat=${pose.latitude} lng=${pose.longitude} " +
                    "alt=${pose.altitude} hAcc=${pose.horizontalAccuracy}m " +
                    "vAcc=${pose.verticalAccuracy}m hdgAcc=${pose.headingAccuracy}°")
            } else {
                Log.w(TAG, "[VPS] TrackingState=$ts — GeospatialPose not yet available")
            }
        }

        val earthStateName    = earth?.earthState?.name    ?: "UNKNOWN"
        val trackingStateName = earth?.trackingState?.name ?: "UNKNOWN"

        try {
            session.checkVpsAvailabilityAsync(lat, lng) { availability ->
                Log.d(TAG, "[VPS] checkVpsAvailabilityAsync result → ${availability.name}  (lat=$lat, lng=$lng)")
                lastVpsAvailability = normalizeVpsAvailability(availability.name)
                activity.runOnUiThread {
                    result.success(mapOf(
                        "status"        to lastVpsAvailability,
                        "latitude"      to lat,
                        "longitude"     to lng,
                        "earthState"    to earthStateName,
                        "trackingState" to trackingStateName,
                    ))
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "[VPS] checkVpsAvailabilityAsync threw: ${e.message}")
            result.error("VPS_CHECK_FAILED", e.message, null)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    /**
     * Creates a world-locked Geospatial anchor.
     *
     * Terrain-relative anchoring strategy:
     *   - If `altitudeAboveTerrain` > 0: use [Earth.resolveAnchorOnTerrainAsync].
     *     The anchor snaps to the physical terrain surface + the given offset,
     *     which produces eye-level placement without knowing the WGS84 altitude.
     *   - Otherwise: use [Earth.createAnchor] with the supplied absolute WGS84
     *     `altitude` value.
     *
     * Returns:
     * ```
     * { anchorId, label, placedAt, pose: {lat, lng, alt, heading, hAcc, vAcc, hdgAcc} }
     * ```
     */
    private fun placeGeospatialAnchor(call: MethodCall, result: MethodChannel.Result) {
        val lat               = (call.argument<Any>("latitude")             as Number).toDouble()
        val lng               = (call.argument<Any>("longitude")            as Number).toDouble()
        val alt               = (call.argument<Any>("altitude")             as Number).toDouble()
        val heading           = (call.argument<Any>("heading")              as Number).toDouble()
        val altAboveTerrain   = (call.argument<Any>("altitudeAboveTerrain") as? Number)?.toDouble() ?: 0.0
        val label             = call.argument<String?>("label")

        val session = arSession ?: run {
            result.error("NO_SESSION", "AR session not initialised.", null)
            return
        }

        try {
            val earth = session.earth
            if (earth == null || earth.trackingState != TrackingState.TRACKING) {
                result.error("NOT_TRACKING",
                    "Earth is not tracking yet. Walk around to initialise VPS.", null)
                return
            }
            if (earth.earthState != Earth.EarthState.ENABLED) {
                result.error("EARTH_NOT_ENABLED",
                    "GeospatialMode is not enabled. earthState=${earth.earthState}", null)
                return
            }

            val q        = headingToEusQuaternion(heading)
            val anchorId = UUID.randomUUID().toString()

            if (altAboveTerrain > 0.0) {
                // ── Terrain-relative anchor ───────────────────────────────────
                // resolveAnchorOnTerrainAsync places the anchor at
                // (altAboveTerrain) metres above the terrain surface, so a value
                // of 1.5 produces eye-level placement regardless of absolute altitude.
                Log.d(TAG, "[Geo] Terrain anchor: lat=$lat lng=$lng altAboveTerrain=$altAboveTerrain m")

                earth.resolveAnchorOnTerrainAsync(
                    lat, lng, altAboveTerrain,
                    q[0], q[1], q[2], q[3],
                ) { anchor, terrainState ->
                    activity.runOnUiThread {
                        if (anchor != null && anchor.trackingState != TrackingState.STOPPED) {
                            anchorMap[anchorId] = anchor
                            Log.d(TAG, "[Geo] Terrain anchor resolved id=$anchorId state=$terrainState")
                            val pose = earth.cameraGeospatialPose
                            result.success(mapOf(
                                "anchorId" to anchorId,
                                "label"    to label,
                                "placedAt" to java.time.Instant.now().toString(),
                                "pose"     to mapOf(
                                    "latitude"           to lat,
                                    "longitude"          to lng,
                                    "altitude"           to alt,
                                    "heading"            to heading,
                                    "horizontalAccuracy" to pose.horizontalAccuracy,
                                    "verticalAccuracy"   to pose.verticalAccuracy,
                                    "headingAccuracy"    to pose.headingAccuracy,
                                ),
                            ))
                        } else {
                            Log.e(TAG, "[Geo] Terrain anchor failed: state=$terrainState")
                            result.error("TERRAIN_ANCHOR_FAILED",
                                "resolveAnchorOnTerrainAsync failed: $terrainState", null)
                        }
                    }
                }
            } else {
                // ── Absolute altitude anchor ──────────────────────────────────
                Log.d(TAG, "[Geo] Absolute anchor: lat=$lat lng=$lng alt=$alt m WGS84")
                val anchor = earth.createAnchor(lat, lng, alt, q[0], q[1], q[2], q[3])
                anchorMap[anchorId] = anchor

                val pose = earth.cameraGeospatialPose
                result.success(mapOf(
                    "anchorId" to anchorId,
                    "label"    to label,
                    "placedAt" to java.time.Instant.now().toString(),
                    "pose"     to mapOf(
                        "latitude"           to lat,
                        "longitude"          to lng,
                        "altitude"           to alt,
                        "heading"            to heading,
                        "horizontalAccuracy" to pose.horizontalAccuracy,
                        "verticalAccuracy"   to pose.verticalAccuracy,
                        "headingAccuracy"    to pose.headingAccuracy,
                    ),
                ))
            }
        } catch (e: Exception) {
            Log.e(TAG, "placeGeospatialAnchor: ${e.message}")
            result.error("ANCHOR_FAILED", e.message, null)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    private fun removeAnchor(call: MethodCall, result: MethodChannel.Result) {
        val anchorId = call.argument<String>("anchorId") ?: run {
            result.error("BAD_ARGS", "anchorId is required", null)
            return
        }
        anchorMap.remove(anchorId)?.detach()
        Log.d(TAG, "Removed anchor id=$anchorId")
        result.success(null)
    }

    // ─────────────────────────────────────────────────────────────────────────
    /**
     * Returns the current ARCore Geospatial pose accuracy values.
     *
     * Reads [GeospatialPose] fields from the live session and maps to:
     *   horizontalAccuracy  — metres
     *   verticalAccuracy    — metres
     *   headingAccuracy     — degrees
     *   heading             — true-north heading from GeospatialPose
     *   latitude            — device latitude  (for GPS offset computation)
     *   longitude           — device longitude
     *   trackingMode        — "VPS" when Earth is TRACKING (ARCore VPS active),
     *                         "INERTIAL" when Earth is PAUSED/initialising
     *
     * Returns an empty map if the Earth is not yet tracking so Flutter stays
     * in the "waiting" confidence state.
     */
    private fun getGeospatialAccuracy(result: MethodChannel.Result) {
        val session = arSession
        val earth = session?.earth
        if (session == null || earth == null) {
            lastVpsAvailability = "UNKNOWN"
            Log.d(TAG, "[Geo] getGeospatialAccuracy: no active AR session")
            result.success(mapOf(
                "trackingMode" to "INERTIAL",
                "vpsAvailability" to lastVpsAvailability,
                "geospatialConfidence" to lastGeospatialConfidence,
            ))
            return
        }

        if (earth.earthState != Earth.EarthState.ENABLED) {
            lastVpsAvailability = "UNSUPPORTED"
        }

        if (earth.trackingState != TrackingState.TRACKING) {
            Log.d(TAG, "[Geo] getGeospatialAccuracy: earth not tracking yet "
                + "(state=${earth.trackingState})")
            result.success(mapOf(
                "trackingMode" to "INERTIAL",
                "vpsAvailability" to lastVpsAvailability,
                "geospatialConfidence" to lastGeospatialConfidence,
            ))
            return
        }

        try {
            val pose = earth.cameraGeospatialPose

            // Keep VPS availability live for the current geospatial pose.
            refreshVpsAvailability(session, pose.latitude, pose.longitude)

            val nativeConfidence = extractNativePoseConfidence(pose)
                ?: confidenceFromAccuracy(
                    horizontalAccuracy = pose.horizontalAccuracy.toDouble(),
                    verticalAccuracy = pose.verticalAccuracy.toDouble(),
                )
            lastGeospatialConfidence = nativeConfidence.coerceIn(0.0, 1.0)

            val hasVpsMatch =
                lastVpsAvailability == "AVAILABLE" &&
                pose.horizontalAccuracy < 10.0 &&
                pose.verticalAccuracy < 10.0

            val trackingMode = if (hasVpsMatch) "VPS" else "INERTIAL"

            Log.d(TAG, "[Geo] getGeospatialAccuracy → hAcc=${pose.horizontalAccuracy}m "
                + "vAcc=${pose.verticalAccuracy}m hdgAcc=${pose.headingAccuracy}° "
                + "hdg=${pose.heading}° trackingMode=$trackingMode "
                + "vpsAvailability=$lastVpsAvailability "
                + "confidence=$lastGeospatialConfidence")

            result.success(mapOf(
                "horizontalAccuracy" to pose.horizontalAccuracy,
                "verticalAccuracy"   to pose.verticalAccuracy,
                "headingAccuracy"    to pose.headingAccuracy,
                "heading"            to pose.heading,
                "latitude"           to pose.latitude,
                "longitude"          to pose.longitude,
                "altitude"           to pose.altitude,
                "trackingMode"       to trackingMode,
                "vpsAvailability"    to lastVpsAvailability,
                "geospatialConfidence" to lastGeospatialConfidence,
            ))
        } catch (e: Exception) {
            Log.e(TAG, "getGeospatialAccuracy: ${e.message}")
            result.success(mapOf(
                "trackingMode" to "INERTIAL",
                "vpsAvailability" to "UNKNOWN",
                "geospatialConfidence" to lastGeospatialConfidence,
            ))
        }
    }

    private fun normalizeVpsAvailability(raw: String?): String {
        val value = raw?.uppercase() ?: return "UNKNOWN"
        return when {
            value == "AVAILABLE" -> "AVAILABLE"
            value.contains("UNSUPPORTED") || value.contains("NOT_SUPPORTED") -> "UNSUPPORTED"
            value.contains("UNAVAILABLE") -> "UNAVAILABLE"
            value.contains("UNKNOWN") -> "UNKNOWN"
            else -> "UNKNOWN"
        }
    }

    private fun refreshVpsAvailability(session: Session, lat: Double, lng: Double) {
        try {
            session.checkVpsAvailabilityAsync(lat, lng) { availability ->
                lastVpsAvailability = normalizeVpsAvailability(availability.name)
            }
        } catch (e: Exception) {
            Log.w(TAG, "[VPS] refresh failed: ${e.message}")
            lastVpsAvailability = "UNKNOWN"
        }
    }

    private fun extractNativePoseConfidence(pose: GeospatialPose): Double? {
        return try {
            // ARCore API surfaces may differ by version; use reflection to
            // avoid compile-time breakage when getConfidence is absent.
            val method = pose.javaClass.methods.firstOrNull {
                it.name == "getConfidence" && it.parameterCount == 0
            }
            val raw = (method?.invoke(pose) as? Number)?.toDouble() ?: return null
            if (raw > 1.0) (raw / 100.0).coerceIn(0.0, 1.0) else raw.coerceIn(0.0, 1.0)
        } catch (_: Exception) {
            null
        }
    }

    private fun confidenceFromAccuracy(
        horizontalAccuracy: Double,
        verticalAccuracy: Double,
    ): Double {
        val h = (1.0 - ((horizontalAccuracy - 2.0) / 18.0)).coerceIn(0.0, 1.0)
        val v = (1.0 - ((verticalAccuracy - 2.0) / 18.0)).coerceIn(0.0, 1.0)
        return ((h + v) / 2.0).coerceIn(0.0, 1.0)
    }

    // ─────────────────────────────────────────────────────────────────────────
    /**
     * Converts a compass heading (degrees CW from true North) into an
     * East-Up-South (EUS) quaternion expected by ARCore's [Earth.createAnchor]
     * and [Earth.resolveAnchorOnTerrainAsync].
     *
     * @return FloatArray [qx, qy, qz, qw]
     */
    private fun headingToEusQuaternion(headingDegrees: Double): FloatArray {
        val rad = Math.toRadians(headingDegrees)
        return floatArrayOf(
            0f,
            sin(rad / 2).toFloat(),
            0f,
            cos(rad / 2).toFloat(),
        )
    }

    fun destroy() {
        anchorMap.values.forEach { it.detach() }
        anchorMap.clear()
        channel.setMethodCallHandler(null)
    }
}
