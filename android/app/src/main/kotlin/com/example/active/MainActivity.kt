package com.example.active

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    private lateinit var geospatialPlugin: GeospatialPlugin

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Register the Geospatial platform-channel plugin
        geospatialPlugin = GeospatialPlugin(
            activity  = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::geospatialPlugin.isInitialized) {
            geospatialPlugin.destroy()
        }
    }
}
