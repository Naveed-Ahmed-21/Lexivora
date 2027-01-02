package com.naveed.lexivora

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Isolated Android [SpeechRecognizer] bridge that fixes persistent
 * `RemoteSpeechRecognitionService` session wedging seen with `speech_to_text`
 * 7.5.0 on Android 15 (Moto G54):
 *
 * - Always calls `cancel()`, detaches the listener, and calls `destroy()` on
 *   the previous [SpeechRecognizer] before creating a fresh instance.
 * - Emits `onError` with the exact Android error code *before* `done` so real
 *   errors (`error_busy`, `error_client`, `error_audio_error`, etc.) are never
 *   silently swallowed as `"Speech not recognized"`.
 * - Never logs spoken transcript content or personal data.
 */
class AndroidSpeechRecognizerChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, RecognitionListener {

    companion object {
        const val CHANNEL_NAME = "com.naveed.lexivora/speech_recognizer"
        private const val TAG = "LexivoraNativeSTT"
        private const val PERMISSION_REQUEST_CODE = 42061
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var recognizer: SpeechRecognizer? = null
    private var activeSessionId: Int = 0
    private var isListening: Boolean = false
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var maxListenRunnable: Runnable? = null
    private var debugLogging: Boolean = false

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        mainHandler.post {
            teardownRecognizerLocked(reason = "activity_dispose")
        }
        channel.setMethodCallHandler(null)
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != PERMISSION_REQUEST_CODE) return false
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
        log("permission_result granted=$granted")
        return true
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> {
                result.success(hasRecordAudioPermission())
            }
            "isAvailable" -> {
                result.success(isRecognitionAvailable())
            }
            "requestPermission" -> {
                debugLogging = call.argument<Boolean>("debugLogging") ?: false
                if (hasRecordAudioPermission()) {
                    result.success(true)
                    return
                }
                if (pendingPermissionResult != null) {
                    result.error("permission_busy", "Permission request already in progress", null)
                    return
                }
                pendingPermissionResult = result
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(Manifest.permission.RECORD_AUDIO),
                    PERMISSION_REQUEST_CODE,
                )
            }
            "startListening" -> {
                debugLogging = call.argument<Boolean>("debugLogging") ?: false
                val sessionId = call.argument<Int>("sessionId") ?: 0
                val listenForMs = (call.argument<Number>("listenForMs")?.toLong() ?: 15000L)
                    .coerceAtLeast(1000L)
                val pauseForMs = (call.argument<Number>("pauseForMs")?.toLong() ?: 3000L)
                    .coerceAtLeast(1000L)
                val localeId = call.argument<String>("localeId")?.takeIf { it.isNotBlank() }
                val useDictationMode = call.argument<Boolean>("useDictationMode") ?: false

                if (!hasRecordAudioPermission()) {
                    result.error("permission_denied", "Microphone permission denied", null)
                    return
                }
                if (!isRecognitionAvailable()) {
                    result.error("unavailable", "Speech recognition unavailable on this device", null)
                    return
                }

                mainHandler.post {
                    startListeningOnMain(
                        sessionId = sessionId,
                        listenForMs = listenForMs,
                        pauseForMs = pauseForMs,
                        localeId = localeId,
                        useDictationMode = useDictationMode,
                        result = result,
                    )
                }
            }
            "stopListening" -> {
                val sessionId = call.argument<Int>("sessionId") ?: activeSessionId
                mainHandler.post {
                    if (sessionId == activeSessionId && recognizer != null) {
                        cancelMaxListenTimer()
                        log("stopListening sid=$sessionId")
                        try {
                            recognizer?.stopListening()
                        } catch (exc: Exception) {
                            log("stopListening exception=${exc.javaClass.simpleName}")
                        }
                    }
                    result.success(true)
                }
            }
            "cancelListening" -> {
                val sessionId = call.argument<Int>("sessionId")
                mainHandler.post {
                    if (sessionId == null || sessionId == activeSessionId) {
                        teardownRecognizerLocked(reason = "cancel_sid_${sessionId ?: activeSessionId}")
                    }
                    result.success(true)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun startListeningOnMain(
        sessionId: Int,
        listenForMs: Long,
        pauseForMs: Long,
        localeId: String?,
        useDictationMode: Boolean,
        result: MethodChannel.Result,
    ) {
        // Always destroy any previous recognizer instance completely so Android 15
        // RemoteSpeechRecognitionService cannot stay wedged on the old caller.
        teardownRecognizerLocked(reason = "restart_for_sid_$sessionId")
        activeSessionId = sessionId

        val newRecognizer = try {
            SpeechRecognizer.createSpeechRecognizer(activity.applicationContext)
        } catch (exc: Exception) {
            log("createSpeechRecognizer failed=${exc.javaClass.simpleName}")
            result.error("unavailable", "Failed to create speech recognizer", null)
            return
        }

        newRecognizer.setRecognitionListener(this)
        recognizer = newRecognizer

        val minSpeechLengthMs = if (useDictationMode) {
            pauseForMs.coerceAtLeast(6000L).coerceAtMost(listenForMs)
        } else {
            pauseForMs.coerceAtLeast(3000L).coerceAtMost(listenForMs)
        }

        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
            )
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.packageName)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
            putExtra(
                RecognizerIntent.EXTRA_SPEECH_INPUT_MINIMUM_LENGTH_MILLIS,
                minSpeechLengthMs,
            )
            putExtra(
                RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS,
                pauseForMs,
            )
            putExtra(
                RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS,
                pauseForMs,
            )
            if (useDictationMode) {
                putExtra("android.speech.extra.DICTATION_MODE", true)
            }
            val resolvedLocale = localeId?.replace('_', '-') ?: Locale.getDefault().toLanguageTag()
            if (resolvedLocale.isNotBlank()) {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, resolvedLocale)
            }
        }

        try {
            log("startListening sid=$sessionId listenForMs=$listenForMs pauseForMs=$pauseForMs")
            isListening = true
            newRecognizer.startListening(intent)
            if (isListening && activeSessionId == sessionId && recognizer === newRecognizer) {
                scheduleMaxListenTimer(sessionId, listenForMs)
                emitStatus(sessionId, "listening")
            }
            result.success(true)
        } catch (exc: Exception) {
            log("startListening threw=${exc.javaClass.simpleName}")
            teardownRecognizerLocked(reason = "start_exception")
            result.error("interrupted", "Speech recognition could not start", null)
        }
    }

    private fun scheduleMaxListenTimer(sessionId: Int, listenForMs: Long) {
        cancelMaxListenTimer()
        val runnable = Runnable {
            if (sessionId == activeSessionId && isListening) {
                log("max_listen_reached sid=$sessionId")
                try {
                    recognizer?.stopListening()
                } catch (_: Exception) {
                    // Safe cleanup.
                }
            }
        }
        maxListenRunnable = runnable
        mainHandler.postDelayed(runnable, listenForMs)
    }

    private fun cancelMaxListenTimer() {
        maxListenRunnable?.let { mainHandler.removeCallbacks(it) }
        maxListenRunnable = null
    }

    private fun teardownRecognizerLocked(reason: String) {
        cancelMaxListenTimer()
        val current = recognizer
        recognizer = null
        isListening = false
        if (current != null) {
            log("teardown_destroy sid=$activeSessionId reason=$reason")
            try {
                current.setRecognitionListener(null)
            } catch (_: Exception) {
            }
            try {
                current.cancel()
            } catch (_: Exception) {
            }
            try {
                current.destroy()
            } catch (_: Exception) {
            }
        }
    }

    private fun hasRecordAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun isRecognitionAvailable(): Boolean {
        val ctx = activity.applicationContext
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            SpeechRecognizer.isRecognitionAvailable(ctx) ||
                SpeechRecognizer.isOnDeviceRecognitionAvailable(ctx)
        } else {
            SpeechRecognizer.isRecognitionAvailable(ctx)
        }
    }

    private fun emitStatus(sessionId: Int, status: String) {
        channel.invokeMethod(
            "onStatus",
            mapOf("sessionId" to sessionId, "status" to status),
        )
    }

    private fun emitResult(sessionId: Int, text: String, isFinal: Boolean) {
        channel.invokeMethod(
            "onResult",
            mapOf(
                "sessionId" to sessionId,
                "recognizedWords" to text,
                "isFinal" to isFinal,
            ),
        )
    }

    private fun emitError(sessionId: Int, errorMsg: String, permanent: Boolean) {
        channel.invokeMethod(
            "onError",
            mapOf(
                "sessionId" to sessionId,
                "errorMsg" to errorMsg,
                "permanent" to permanent,
            ),
        )
    }

    private fun log(message: String) {
        if (debugLogging) {
            Log.d(TAG, message)
        }
    }

    // RecognitionListener callbacks (always delivered on main thread by Android)
    override fun onReadyForSpeech(params: Bundle?) {
        log("onReadyForSpeech sid=$activeSessionId")
    }

    override fun onBeginningOfSpeech() {
        log("onBeginningOfSpeech sid=$activeSessionId")
    }

    override fun onRmsChanged(rmsdB: Float) {}

    override fun onBufferReceived(buffer: ByteArray?) {}

    override fun onEndOfSpeech() {
        val sid = activeSessionId
        log("onEndOfSpeech sid=$sid")
        if (sid > 0 && isListening) {
            emitStatus(sid, "notListening")
        }
    }

    override fun onPartialResults(partialResults: Bundle?) {
        val sid = activeSessionId
        val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
        val best = matches?.firstOrNull()?.trim().orEmpty()
        if (sid > 0 && best.isNotEmpty()) {
            log("onPartialResults sid=$sid len=${best.length}")
            emitResult(sid, best, isFinal = false)
        }
    }

    override fun onResults(results: Bundle?) {
        val sid = activeSessionId
        val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
        val best = matches?.firstOrNull()?.trim().orEmpty()
        log("onResults sid=$sid len=${best.length}")
        teardownRecognizerLocked(reason = "onResults")
        if (sid > 0) {
            emitResult(sid, best, isFinal = true)
            emitStatus(sid, "done")
        }
    }

    override fun onError(error: Int) {
        val sid = activeSessionId
        val errorMsg = when (error) {
            SpeechRecognizer.ERROR_AUDIO -> "error_audio_error"
            SpeechRecognizer.ERROR_CLIENT -> "error_client"
            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "error_permission"
            SpeechRecognizer.ERROR_NETWORK -> "error_network"
            SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "error_network_timeout"
            SpeechRecognizer.ERROR_NO_MATCH -> "error_no_match"
            SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "error_busy"
            SpeechRecognizer.ERROR_SERVER -> "error_server"
            SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "error_speech_timeout"
            SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "error_language_not_supported"
            SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "error_language_unavailable"
            SpeechRecognizer.ERROR_SERVER_DISCONNECTED -> "error_server_disconnected"
            SpeechRecognizer.ERROR_TOO_MANY_REQUESTS -> "error_too_many_requests"
            else -> "error_unknown_$error"
        }
        log("onError sid=$sid code=$error msg=$errorMsg")
        // Destroy the wedged recognizer immediately so the next retry starts fresh!
        teardownRecognizerLocked(reason = "onError_$errorMsg")
        if (sid > 0) {
            // Emit error BEFORE done so real Android errors are never swallowed!
            emitError(sid, errorMsg, permanent = true)
            emitStatus(sid, "done")
        }
    }

    override fun onEvent(eventType: Int, params: Bundle?) {}
}
