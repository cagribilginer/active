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
            "getAnchorPose"           -> getAnchorPose(call, result)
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
                activity.runOnUiThread {
                    result.success(mapOf(
                        "status"        to availability.name,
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
        // Category-Driven Discovery metadata. Wire-protocol parity with iOS
        // `placeTerrainAnchor`; this plugin currently owns anchor resolution
        // only — the Android billboard pipeline is not wired up yet, so these
        // args are accepted and ignored for now.
        //
        // TODO(android): mirror iconCodePoint / colorHex rendering when the
        // Android billboard pipeline lands. iOS reference: see
        // `makeCategoryBillboardNode` + `makeGlyphImage` in
        // ios/Runner/ARPlatformView.swift.
        val colorHex          = call.argument<String?>("colorHex")
        val iconCodePoint     = call.argument<Any?>("iconCodePoint") as? Number
        val iconFontFamily    = call.argument<String?>("iconFontFamily")
        if (colorHex != null || iconCodePoint != null) {
            Log.d(
                TAG,
                "[Geo] category metadata received (pending Android renderer): " +
                    "tint=$colorHex icon=$iconCodePoint/$iconFontFamily"
            )
        }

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

            val q          = headingToEusQuaternion(heading)
            val anchorId   = UUID.randomUUID().toString()
            // useTerrain: true forces resolveAnchorOnTerrainAsync even when
            // altitudeAboveTerrain == 0.0 (snaps to pavement exactly).
            val useTerrain = call.argument<Boolean>("useTerrain") ?: false

            if (altAboveTerrain > 0.0 || useTerrain) {
                // ── Terrain-relative anchor ───────────────────────────────────
                // resolveAnchorOnTerrainAsync places the anchor at
                // (altAboveTerrain) metres above the terrain surface.
                // altAboveTerrain == 0.0 + useTerrain == true snaps to pavement.
                Log.d(TAG, "[Geo] Terrain anchor: lat=$lat lng=$lng altAboveTerrain=$altAboveTerrain useTerrain=$useTerrain")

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
        val earth = arSession?.earth
        if (earth == null || earth.trackingState != TrackingState.TRACKING) {
            Log.d(TAG, "[Geo] getGeospatialAccuracy: earth not tracking yet "
                + "(state=${earth?.trackingState})")
            result.success(emptyMap<String, Any>())
            return
        }
        try {
            val pose         = earth.cameraGeospatialPose
            // ARCore Earth TRACKING with EarthState.ENABLED = VPS is active.
            val trackingMode = if (earth.earthState == Earth.EarthState.ENABLED)
                "VPS" else "INERTIAL"

            Log.d(TAG, "[Geo] getGeospatialAccuracy → hAcc=${pose.horizontalAccuracy}m "
                + "vAcc=${pose.verticalAccuracy}m hdgAcc=${pose.headingAccuracy}° "
                + "hdg=${pose.heading}° trackingMode=$trackingMode")

            result.success(mapOf(
                "horizontalAccuracy" to pose.horizontalAccuracy,
                "verticalAccuracy"   to pose.verticalAccuracy,
                "headingAccuracy"    to pose.headingAccuracy,
                "heading"            to pose.heading,
                "latitude"           to pose.latitude,
                "longitude"          to pose.longitude,
                "altitude"           to pose.altitude,
                "trackingMode"       to trackingMode,
            ))
        } catch (e: Exception) {
            Log.e(TAG, "getGeospatialAccuracy: ${e.message}")
            result.success(emptyMap<String, Any>())
        }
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

    // ─────────────────────────────────────────────────────────────────────────
    /**
     * Returns the anchor's current position in ARCore world space.
     *
     * Flutter calls this every poll cycle to "dynamically parent" the GLB node
     * to the terrain anchor — as VPS refines the device position, the anchor's
     * local-space coordinates shift and the Dart side repositions the ARNode.
     *
     * Returns: { trackingState, x, y, z }
     *   - trackingState: "TRACKING" | "PAUSED" | "STOPPED"
     *   - x, y, z: anchor.pose.translation (null when not TRACKING)
     */
    private fun getAnchorPose(call: MethodCall, result: MethodChannel.Result) {
        val anchorId = call.argument<String>("anchorId") ?: run {
            result.error("BAD_ARGS", "anchorId is required", null)
            return
        }
        val anchor = anchorMap[anchorId] ?: run {
            result.error("NOT_FOUND", "Anchor $anchorId not found", null)
            return
        }
        val state = anchor.trackingState
        if (state != TrackingState.TRACKING) {
            Log.d(TAG, "[Geo] getAnchorPose id=$anchorId state=$state (not yet TRACKING)")
            result.success(mapOf(
                "trackingState" to state.name,
                "x" to null, "y" to null, "z" to null,
            ))
            return
        }
        val t = anchor.pose.translation   // FloatArray [x, y, z]
        Log.d(TAG, "[Geo] getAnchorPose id=$anchorId x=${t[0]} y=${t[1]} z=${t[2]}")
        result.success(mapOf(
            "trackingState" to TrackingState.TRACKING.name,
            "x" to t[0].toDouble(),
            "y" to t[1].toDouble(),
            "z" to t[2].toDouble(),
        ))
    }

    // ─────────────────────────────────────────────────────────────────────────
    fun destroy() {
        anchorMap.values.forEach { it.detach() }
        anchorMap.clear()
        channel.setMethodCallHandler(null)
    }
}
