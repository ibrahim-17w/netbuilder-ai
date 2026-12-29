package com.netbuilder.net_builder

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.netbuilder.net_builder/incoming_files"
        private const val MAX_BYTES = 80L * 1024L * 1024L
        private const val MAX_CACHED_FILES = 24
        private const val MAX_PENDING_FILES = 8
        private const val MAX_CACHE_AGE_MS = 24L * 60L * 60L * 1000L
    }

    private val verifiedUpdates by lazy { VerifiedUpdates(this) }
    private var updateChannel: MethodChannel? = null
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private val pendingPayloads = ArrayDeque<Map<String, String>>()
    private var initialFileRequest: MethodChannel.Result? = null
    private var stagingCount = 0
    private var overflowed = false
    private var destroyed = false
    private var flutterReady = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        updateChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.netbuilder.net_builder/verified_updates").also { it.setMethodCallHandler(verifiedUpdates::handle) }
        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = methodChannel
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getExportWorkspace" -> result.success(
                    runCatching {
                        val writable = cacheDir.isDirectory && filesDir.isDirectory &&
                            cacheDir.canWrite() && filesDir.canWrite()
                        val available = minOf(
                            android.os.StatFs(cacheDir.absolutePath).availableBytes,
                            android.os.StatFs(filesDir.absolutePath).availableBytes,
                        )
                        mapOf("writable" to writable, "available" to available)
                    }.getOrNull()
                )
                "getInitialFile" -> {
                    flutterReady = true
                    initialFileRequest?.success(null)
                    initialFileRequest = result
                    drainIncoming()
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Platform activity result callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if(requestCode==VerifiedUpdates.REQUEST) { verifiedUpdates.picked(resultCode,data); return }
        super.onActivityResult(requestCode,resultCode,data)
    }

    override fun onDestroy() {
        destroyed = true
        updateChannel?.setMethodCallHandler(null)
        verifiedUpdates.close()
        initialFileRequest?.success(null)
        initialFileRequest = null
        channel?.setMethodCallHandler(null)
        channel = null
        ioExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null || destroyed) return
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return
        val uri = extractUri(intent) ?: return
        if (uri.scheme != "content" && uri.scheme != "file") return
        if (stagingCount + pendingPayloads.size >= MAX_PENDING_FILES) {
            overflowed = true
            return
        }
        stagingCount++
        ioExecutor.execute {
            val payload = stageUriToCache(uri)
            mainHandler.post {
                if (destroyed) return@post
                stagingCount--
                pendingPayloads.addLast(payload)
                drainIncoming()
            }
        }
    }

    // Copies use one executor. Keep completed items until Flutter has called
    // getInitialFile and receives the first one; then deliver later arrivals
    // in that same order without replacing an earlier launch payload.
    private fun drainIncoming() {
        if (destroyed || !flutterReady) return
        val bridge = channel ?: return
        val waiting = initialFileRequest
        if (waiting != null) {
            if (pendingPayloads.isEmpty() && stagingCount > 0) return
            initialFileRequest = null
            waiting.success(pendingPayloads.removeFirstOrNull())
        }
        while (pendingPayloads.isNotEmpty()) {
            bridge.invokeMethod("onIncomingFile", pendingPayloads.removeFirst())
        }
        if (stagingCount == 0 && overflowed) {
            overflowed = false
            bridge.invokeMethod("onIncomingFile", mapOf(
                "error" to "Several files are waiting. Open the remaining file again after reviewing them.",
            ))
        }
    }

    private fun extractUri(intent: Intent): Uri? {
        return when (intent.action) {
            Intent.ACTION_VIEW -> {
                intent.data ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
            }
            Intent.ACTION_SEND -> {
                val streamUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                }
                streamUri ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
            }
            else -> null
        }
    }

    private fun stageUriToCache(uri: Uri): Map<String, String> {
        val displayName = resolveDisplayName(uri)
        var destFile: File? = null
        try {
            val cacheDirRoot = File(cacheDir, "incoming_pkt").apply { mkdirs() }
            pruneIncomingCache(cacheDirRoot)
            val safeName = sanitizeFileName(displayName)
            destFile = File(cacheDirRoot, "${java.util.UUID.randomUUID()}-$safeName")
            val input = openStreamForUri(uri)
                ?: return mapOf(
                    "error" to "Could not open '$displayName' because Android denied read access.",
                    "name" to displayName,
                )
            var total = 0L
            input.use { stream ->
                FileOutputStream(destFile).use { out ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = stream.read(buffer)
                        if (read <= 0) break
                        total += read
                        if (total > MAX_BYTES) {
                            destFile.delete()
                            return mapOf(
                                "error" to "'$displayName' is larger than the 80 MB limit.",
                                "name" to displayName,
                            )
                        }
                        out.write(buffer, 0, read)
                    }
                    out.flush()
                }
            }
            return mapOf(
                "path" to destFile.absolutePath,
                "name" to displayName,
            )
        } catch (e: Exception) {
            destFile?.delete()
            return mapOf(
                "error" to "Could not open '$displayName': ${e.message ?: e.javaClass.simpleName}",
                "name" to displayName,
            )
        }
    }

    private fun openStreamForUri(uri: Uri): InputStream? {
        contentResolver.openInputStream(uri)?.let { return it }
        if (uri.scheme == "file") {
            val path = uri.path
            if (!path.isNullOrBlank()) {
                return File(path).inputStream()
            }
        }
        return null
    }

    private fun resolveDisplayName(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (index >= 0 && cursor.moveToFirst()) {
                        val name = cursor.getString(index)?.trim()
                        if (!name.isNullOrEmpty()) return name
                    }
                }
        } catch (_: Exception) {
        }
        val segment = uri.lastPathSegment?.substringAfterLast('/')?.substringAfterLast(':')?.trim()
        return if (!segment.isNullOrEmpty()) segment else "incoming.pkt"
    }

    private fun sanitizeFileName(raw: String): String {
        val cleaned = raw
            .replace(Regex("""[\\/\r\n\t\u0000]+"""), "_")
            .replace("..", "_")
            .trim()
        val limited = if (cleaned.length > 120) cleaned.substring(cleaned.length - 120) else cleaned
        return if (limited.isEmpty()) "incoming.pkt" else limited
    }

    private fun pruneIncomingCache(dir: File) {
        val files = dir.listFiles()?.toList() ?: return
        val cutoff = System.currentTimeMillis() - MAX_CACHE_AGE_MS
        val survivors = mutableListOf<File>()
        for (file in files) {
            if (!file.isFile) continue
            if (file.lastModified() < cutoff) {
                file.delete()
            } else {
                survivors.add(file)
            }
        }
        if (survivors.size > MAX_CACHED_FILES) {
            survivors.sortBy { it.lastModified() }
            val removeCount = survivors.size - MAX_CACHED_FILES
            for (i in 0 until removeCount) {
                survivors[i].delete()
            }
        }
    }
}
