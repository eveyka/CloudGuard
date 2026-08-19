package com.shell.cloud

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.annotation.NonNull
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

class MainActivity : AudioServiceFragmentActivity() {
    private val CHANNEL = "com.shell.cloud/file_saver"

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "saveToDownloads") {
                val tempFilePath = call.argument<String>("tempFilePath")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType")
                val subFolder = call.argument<String>("subFolder") ?: "PersonalCloud"

                if (tempFilePath == null || fileName == null) {
                    result.error("INVALID_ARGS", "Missing tempFilePath or fileName", null)
                    return@setMethodCallHandler
                }

                try {
                    val savedPath = saveFileToPublicDownloads(this, tempFilePath, fileName, mimeType, subFolder)
                    if (savedPath != null) {
                        result.success(savedPath)
                    } else {
                        result.error("SAVE_FAILED", "Could not save file to Downloads", null)
                    }
                } catch (e: Exception) {
                    result.error("EXCEPTION", e.localizedMessage, e.stackTraceToString())
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private fun saveFileToPublicDownloads(
        context: Context,
        tempFilePath: String,
        fileName: String,
        mimeType: String?,
        subFolder: String
    ): String? {
        val srcFile = File(tempFilePath)
        if (!srcFile.exists()) return null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val relativePath = if (subFolder.isNotEmpty()) {
                "${Environment.DIRECTORY_DOWNLOADS}/$subFolder"
            } else {
                Environment.DIRECTORY_DOWNLOADS
            }

            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                if (!mimeType.isNullOrEmpty()) {
                    put(MediaStore.Downloads.MIME_TYPE, mimeType)
                }
                put(MediaStore.Downloads.RELATIVE_PATH, relativePath)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }

            val resolver = context.contentResolver
            val uri: Uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: resolver.insert(MediaStore.Files.getContentUri("external"), values)
                ?: return null

            try {
                resolver.openOutputStream(uri)?.use { out ->
                    FileInputStream(srcFile).use { input ->
                        input.copyTo(out)
                    }
                }
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)

                return "Downloads/$subFolder/$fileName"
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        } else {
            val downloadDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            val targetDir = if (subFolder.isNotEmpty()) File(downloadDir, subFolder) else downloadDir
            if (!targetDir.exists()) {
                targetDir.mkdirs()
            }
            val destFile = File(targetDir, fileName)
            srcFile.copyTo(destFile, overwrite = true)

            MediaScannerConnection.scanFile(context, arrayOf(destFile.absolutePath), arrayOf(mimeType)) { _, _ -> }
            return destFile.absolutePath
        }
    }
}
