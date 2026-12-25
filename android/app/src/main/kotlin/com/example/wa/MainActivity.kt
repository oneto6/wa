package com.example.wa
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var audioTrack: AudioTrack? = null
    private val channelName = "wa/audio"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        startAudioTrack(
                            call.argument<Int>("sampleRate") ?: 48000,
                            call.argument<Int>("channels") ?: 2,
                        )
                        result.success(null)
                    }

                    "write" -> {
                        val bytes = call.arguments as ByteArray
                        audioTrack?.write(bytes, 0, bytes.size)
                        result.success(null)
                    }

                    "stop" -> {
                        audioTrack?.stop()
                        audioTrack?.release()
                        audioTrack = null
                        result.success(null)
                    }

                    else -> {
                        result.notImplemented()
                    }
                }
            }
    }

    private fun startAudioTrack(
        sampleRate: Int,
        channels: Int,
    ) {
        audioTrack?.stop()
        audioTrack?.release()
        val channelMask =
            if (channels == 1) {
                AudioFormat.CHANNEL_OUT_MONO
            } else {
                AudioFormat.CHANNEL_OUT_STEREO
            }
        val minBuffer =
            AudioTrack.getMinBufferSize(
                sampleRate,
                channelMask,
                AudioFormat.ENCODING_PCM_16BIT,
            )
        audioTrack =
            AudioTrack
                .Builder()
                .setAudioAttributes(
                    AudioAttributes
                        .Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build(),
                ).setAudioFormat(
                    AudioFormat
                        .Builder()
                        .setSampleRate(sampleRate)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(channelMask)
                        .build(),
                ).setBufferSizeInBytes(minBuffer * 2)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        audioTrack?.play()
    }
}

