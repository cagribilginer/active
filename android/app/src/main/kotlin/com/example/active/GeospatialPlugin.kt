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
 * │  Method                  │ Args (Map)           │ Returns        │
 * ├──────────────────────────────────────────────────────────────────┤
 * │  initArSession           │ —                    │ void           │
 * │  checkGeospatialSupport  │ —                    │ Boolean        │
 * │  checkVpsAvailability    │ latitude, longitude  │ Map            │
 * │  placeGeospatialAnchor   │ lat,lng,alt,heading  │ Map            │
 * │  removeAnchor            │ anchorId             │ void           │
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
     *
     * Checks:
     *  1. ARCore is installed / up-to-date.
     *  2. The device supports [Config.GeospatialMode.ENABLED].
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
     *
     * Returns: `{ status: String, latitude: Double, longitude: Double }`
     * Status mirrors ARCore's VpsAvailability enum name, e.g. "AVAILABLE".
     */
    private fun checkVpsAvailability(call: MethodCall, result: MethodChannel.Result) {
        val lat = (call.argument<Any>("latitude")  as Number).toDouble()
        val lng = (call.argument<Any>("longitude") as Number).toDouble()

        val session = arSession ?: run {
            result.error("NO_SESSION",
                "AR session not initialised — call initArSession first.", null)
            return
        }

        try {
            session.checkVpsAvailabilityAsync(lat, lng) { availability ->
                activity.runOnUiThread {
                    result.success(mapOf(
                        "status"    to availability.name,   // "AVAILABLE", "UNAVAILABLE", etc.
                        "latitude"  to lat,
                        "longitude" to lng,
                    ))
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "checkVpsAvailability: ${e.message}")
            result.error("VPS_CHECK_FAILED", e.message, null)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    /**
     * Creates a world-locked Geospatial anchor attached to the ARCore Earth.
     *
     * The anchor remains fixed in physical space regardless of how the camera moves.
     *
     * Returns:
     * ```
     * {
     *   anchorId:  String (UUID),
     *   label:     String?,
     *   placedAt:  String (ISO-8601),
     *   pose: {
     *     latitude, longitude, altitude, heading,
     *     horizontalAccuracy, verticalAccuracy, headingAccuracy
     *   }
     * }
     * ```
     */
    private fun placeGeospatialAnchor(call: MethodCall, result: MethodChannel.Result) {
        val lat     = (call.argument<Any>("latitude")  as Number).toDouble()
        val lng     = (call.argument<Any>("longitude") as Number).toDouble()
        val alt     = (call.argument<Any>("altitude")  as Number).toDouble()
        val heading = (call.argument<Any>("heading")   as Number).toDouble()
        val label   = call.argument<String?>("label")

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

            // Convert compass heading → East-Up-South quaternion
            val q = headingToEusQuaternion(heading)

            // Create world-locked anchor
            val anchor = earth.createAnchor(
                lat, lng, alt,
                q[0], q[1], q[2], q[3],   // qx, qy, qz, qw
            )

            val anchorId = UUID.randomUUID().toString()
            anchorMap[anchorId] = anchor
            Log.d(TAG, "Placed Geospatial anchor id=$anchorId at ($lat, $lng, $alt)")

            val pose = earth.cameraGeospatialPose
            result.success(mapOf(
                "anchorId"  to anchorId,
                "label"     to label,
                "placedAt"  to java.time.Instant.now().toString(),
                "pose"      to mapOf(
                    "latitude"           to lat,
                    "longitude"          to lng,
                    "altitude"           to alt,
                    "heading"            to heading,
                    "horizontalAccuracy" to pose.horizontalAccuracy,
                    "verticalAccuracy"   to pose.verticalAccuracy,
                    "headingAccuracy"    to pose.headingAccuracy,
                ),
            ))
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
     * Converts a compass heading (degrees CW from true North) into an
     * East-Up-South (EUS) quaternion expected by ARCore's [Earth.createAnchor].
     *
     * Rotation is around the Y-axis (Up):
     *   qx = 0
     *   qy = sin(heading_rad / 2)
     *   qz = 0
     *   qw = cos(heading_rad / 2)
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
