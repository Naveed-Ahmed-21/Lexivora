package com.naveed.lexivora

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var speechRecognizerChannel: AndroidSpeechRecognizerChannel? = null
    private var secureStorageChannel: SecureStorageChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        speechRecognizerChannel = AndroidSpeechRecognizerChannel(
            activity = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
        secureStorageChannel = SecureStorageChannel(
            context = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        val handled = speechRecognizerChannel?.onRequestPermissionsResult(
            requestCode = requestCode,
            grantResults = grantResults,
        ) ?: false
        if (!handled) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    override fun onDestroy() {
        speechRecognizerChannel?.dispose()
        speechRecognizerChannel = null
        secureStorageChannel?.dispose()
        secureStorageChannel = null
        super.onDestroy()
    }
}
