package com.zidhan.mytrack

import android.content.ContentValues
import android.content.pm.PackageManager
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isMapsConfigured" -> result.success(mapsApiKey().isNotBlank())
                "saveToGallery" -> {
                    val name = call.argument<String>("fileName")
                    val bytes = call.argument<ByteArray>("bytes")
                    val mime = call.argument<String>("mimeType") ?: "image/png"
                    if (name.isNullOrBlank() || bytes == null) {
                        result.error("INVALID_ARGS", "Missing fileName or bytes", null)
                    } else {
                        try {
                            result.success(saveToGallery(name, bytes, mime))
                        } catch (e: Exception) {
                            result.error("SAVE_FAILED", e.message, null)
                        }
                    }
                }
                "saveToDownloads" -> {
                    val name = call.argument<String>("fileName")
                    val content = call.argument<String>("content")
                    val mime = call.argument<String>("mimeType") ?: "application/octet-stream"
                    if (name.isNullOrBlank() || content == null) {
                        result.error("INVALID_ARGS", "Missing fileName or content", null)
                    } else {
                        try {
                            result.success(saveToDownloads(name, content.toByteArray(Charsets.UTF_8), mime))
                        } catch (e: Exception) {
                            result.error("SAVE_FAILED", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Reads the Maps key injected into the manifest at build time (empty when not configured). */
    private fun mapsApiKey(): String =
        try {
            val info = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
            info.metaData?.getString("com.google.android.geo.API_KEY").orEmpty()
        } catch (_: Exception) {
            ""
        }

    private fun saveToGallery(fileName: String, bytes: ByteArray, mimeType: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Images.Media.MIME_TYPE, mimeType)
                put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/MY TRACK")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val resolver = contentResolver
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Cannot create gallery entry")
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Cannot open gallery output stream")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return "Pictures/MY TRACK/$fileName"
        }
        val dir = File(getExternalFilesDir(Environment.DIRECTORY_PICTURES), "MY TRACK").apply { mkdirs() }
        val file = File(dir, fileName)
        file.writeBytes(bytes)
        return file.absolutePath
    }

    private fun saveToDownloads(fileName: String, bytes: ByteArray, mimeType: String): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/MY TRACK")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Cannot create download entry")
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Cannot open download output stream")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return "Downloads/MY TRACK/$fileName"
        }
        val dir = File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), "MY TRACK").apply { mkdirs() }
        val file = File(dir, fileName)
        file.writeBytes(bytes)
        return file.absolutePath
    }

    private companion object {
        const val CHANNEL = "mytrack/config"
    }
}
