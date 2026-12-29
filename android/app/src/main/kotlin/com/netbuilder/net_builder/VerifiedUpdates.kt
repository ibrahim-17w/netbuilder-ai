package com.netbuilder.net_builder

import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.zip.ZipFile
import javax.net.ssl.HttpsURLConnection

/** User-initiated export only. Verify the complete APK before enabling the document picker. */
internal class VerifiedUpdates(private val host: Activity) {
    companion object {
        const val REQUEST = 0x4e42
        private const val PKG = "com.netbuilder.net_builder"
        private const val SIGNER = "2725f9009a16a901095e824daff520d591625c43e0fe0e02b4f24dc89846b01f"
        private const val MAX = 256L * 1024 * 1024
    }

    private val pool = Executors.newSingleThreadExecutor()
    private val ui = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var approved: File? = null
    private var approvedSize = 0L
    @Volatile private var closed = false
    @Volatile private var cancelRequested = false
    @Volatile private var connection: HttpsURLConnection? = null
    @Volatile private var phase = "idle"
    @Volatile private var received = 0L
    @Volatile private var expected = 0L

    private class UpdateFailure(val reason: String) : Exception(reason)

    private fun hex(value: ByteArray) = value.joinToString("") { "%02x".format(it.toInt() and 255) }

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val certs = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures
        return certs.orEmpty().map { hex(MessageDigest.getInstance("SHA-256").digest(it.toByteArray())) }.toSet()
    }

    @Suppress("DEPRECATION")
    private fun code(info: PackageInfo) = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    private fun finish(saved: Boolean?, reason: String = "update_failed") {
        if (saved == true) approved?.delete()
        approved = null
        approvedSize = 0L
        phase = "idle"
        val result = pending
        pending = null
        if (saved == null) result?.error(reason, "Could not verify or save this update.", null)
        else result?.success(saved)
    }

    private fun checkCancelled() {
        if (closed || cancelRequested || Thread.currentThread().isInterrupted) {
            throw UpdateFailure("cancelled")
        }
    }

    @Suppress("DEPRECATION")
    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "progress" -> {
                result.success(mapOf("phase" to phase, "received" to received, "expected" to expected))
                return
            }
            "cancel" -> {
                val canCancel = pending != null && (phase == "download" || phase == "verify")
                if (canCancel) {
                    cancelRequested = true
                    // Interrupt a blocked read without waiting for its socket timeout on UI.
                    val active = connection
                    if (active != null) Thread { runCatching { active.disconnect() } }.start()
                }
                result.success(canCancel)
                return
            }
            "save" -> Unit
            else -> { result.notImplemented(); return }
        }
        if (closed || pending != null) {
            result.error("busy", "An update is already in progress.", null)
            return
        }
        val v = call.argument<String>("version")
        val versionCode = call.argument<Number>("code")?.toLong() ?: 0L
        val size = call.argument<Number>("bytes")?.toLong() ?: 0L
        val hash = call.argument<String>("sha256")
        val immutablePath = call.argument<Boolean>("immutablePath") == true
        if (v == null || !Regex("""\d{1,8}\.\d{1,8}\.\d{1,8}""").matches(v) ||
            size !in 1..MAX || versionCode !in 1..2100000000L ||
            hash == null || !Regex("[0-9a-f]{64}").matches(hash)) {
            result.error("invalid", "Invalid update evidence.", null)
            return
        }
        pending = result
        cancelRequested = false
        received = 0L
        expected = size
        phase = "download"
        pool.execute {
            var staged: File? = null
            try {
                checkCancelled()
                val pm = host.packageManager
                val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
                val installed = pm.getPackageInfo(host.packageName, flags)
                if (installed.packageName != PKG || signers(installed) != setOf(SIGNER) ||
                    versionCode <= code(installed)) throw UpdateFailure("verification_failed")
                val base = if (immutablePath) "$v+$versionCode" else v
                val name = "NetBuilder-AI-$base-android.apk"
                val folder = File(host.cacheDir, "verified-updates").apply { mkdirs() }
                if (!folder.isDirectory) throw UpdateFailure("storage_failed")
                val file = File(folder, "candidate-$versionCode-$hash.apk")
                staged = file
                val cutoff = System.currentTimeMillis() - 86400000L
                folder.listFiles()?.filter {
                    it != file && it.name.startsWith("candidate-")
                }?.sortedByDescending { it.lastModified() }?.forEachIndexed { index, prior ->
                    if (index > 0 || prior.lastModified() < cutoff) prior.delete()
                }
                if (file.length() > size && !file.delete()) throw UpdateFailure("storage_failed")
                if (folder.usableSpace < maxOf(0L, size - file.length()) + 8L * 1024 * 1024) {
                    throw UpdateFailure("storage_failed")
                }
                received = file.length()
                if (received != size) download(file, name, size)
                checkCancelled()
                phase = "verify"
                val digest = MessageDigest.getInstance("SHA-256")
                if (file.length() != size) throw UpdateFailure("verification_failed")
                file.inputStream().use { source ->
                    val block = ByteArray(65536)
                    while (true) {
                        checkCancelled()
                        val n = source.read(block)
                        if (n < 0) break
                        digest.update(block, 0, n)
                    }
                }
                if (hex(digest.digest()) != hash) throw UpdateFailure("verification_failed")
                val apk = pm.getPackageArchiveInfo(file.absolutePath, flags) ?: throw UpdateFailure("verification_failed")
                val app = apk.applicationInfo ?: throw UpdateFailure("verification_failed")
                if (apk.packageName != PKG || apk.versionName != v || code(apk) != versionCode ||
                    signers(apk) != signers(installed) || (app.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0 ||
                    app.minSdkVersion > Build.VERSION.SDK_INT) throw UpdateFailure("verification_failed")
                ZipFile(file).use { zip ->
                    val compatible = Build.SUPPORTED_ABIS.any { abi ->
                        zip.getEntry("lib/$abi/libflutter.so") != null && zip.getEntry("lib/$abi/libapp.so") != null
                    }
                    if (!compatible) throw UpdateFailure("verification_failed")
                }
                checkCancelled()
                ui.post {
                    if (!closed) {
                        if (cancelRequested) {
                            finish(false)
                            return@post
                        }
                        approved = file
                        approvedSize = size
                        phase = "choose"
                        try {
                            host.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "application/vnd.android.package-archive"
                                putExtra(Intent.EXTRA_TITLE, name)
                            }, REQUEST)
                        } catch (_: Exception) { finish(null, "save_failed") }
                    }
                }
            } catch (error: Exception) {
                val failedPhase = phase
                val reason = when {
                    cancelRequested || closed -> "cancelled"
                    error is UpdateFailure -> error.reason
                    error is IOException && failedPhase == "download" -> "network_failed"
                    failedPhase == "verify" -> "verification_failed"
                    else -> "update_failed"
                }
                if (reason == "verification_failed") staged?.delete()
                ui.post { if (!closed) finish(if (reason == "cancelled") false else null, reason) }
            }
        }
    }

    private fun download(file: File, name: String, size: Long) {
        val offset = file.length()
        val conn = URL("https://netbuilder.vercel.app/installers/$name").openConnection() as HttpsURLConnection
        connection = conn
        try {
            conn.instanceFollowRedirects = false
            conn.connectTimeout = 12000
            conn.readTimeout = 15000
            conn.setRequestProperty("Accept-Encoding", "identity")
            if (offset > 0) conn.setRequestProperty("Range", "bytes=$offset-")
            checkCancelled()
            val status = conn.responseCode
            if (conn.contentEncoding?.lowercase()?.let { it != "identity" } == true) {
                throw UpdateFailure("verification_failed")
            }
            val start = when {
                status == 200 -> 0L // Server ignored Range: truncate and re-download safely.
                status == 206 && offset > 0 -> {
                    val expectedRange = "bytes $offset-${size - 1}/$size"
                    if (conn.getHeaderField("Content-Range") != expectedRange) {
                        throw UpdateFailure("verification_failed")
                    }
                    offset
                }
                status == 416 && offset > 0 -> throw UpdateFailure("verification_failed")
                else -> throw UpdateFailure("network_failed")
            }
            val declared = conn.getHeaderField("Content-Length")?.toLongOrNull()
            if (declared != null && declared != size - start) throw UpdateFailure("verification_failed")
            // On HTTP 200 the file is opened without append, reclaiming its
            // old partial bytes. They do not also count for a resumed 206.
            val reclaimedOnRestart = if (start == 0L) file.length() else 0L
            if (file.parentFile!!.usableSpace + reclaimedOnRestart < size - start + 8L * 1024 * 1024) {
                throw UpdateFailure("storage_failed")
            }
            received = start
            val deadline = SystemClock.elapsedRealtime() + 600000L
            conn.inputStream.use { source ->
                val sink = try { java.io.FileOutputStream(file, start > 0) }
                    catch (_: IOException) { throw UpdateFailure("storage_failed") }
                sink.use {
                    val block = ByteArray(65536)
                    while (true) {
                        checkCancelled()
                        if (SystemClock.elapsedRealtime() >= deadline) throw UpdateFailure("network_failed")
                        val n = source.read(block)
                        if (n < 0) break
                        if (received + n > size) throw UpdateFailure("verification_failed")
                        try { it.write(block, 0, n) }
                        catch (_: IOException) { throw UpdateFailure("storage_failed") }
                        received += n
                    }
                }
            }
            if (received != size) throw UpdateFailure("network_failed")
        } finally {
            connection = null
            conn.disconnect()
        }
    }

    fun picked(resultCode: Int, data: Intent?) {
        if (closed || pending == null) return
        val file = approved
        val size = approvedSize
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { finish(false); return }
        if (file == null || uri.scheme != "content") { finish(null, "save_failed"); return }
        phase = "write"
        pool.execute {
            try {
                host.contentResolver.openOutputStream(uri, "wt")?.use { out ->
                    file.inputStream().use { check(it.copyTo(out) == size) }
                    out.flush()
                } ?: error("No destination")
                ui.post { if (!closed) finish(true) }
            } catch (_: Exception) {
                // This is the newly selected export, never a previously installed APK.
                runCatching { android.provider.DocumentsContract.deleteDocument(host.contentResolver, uri) }
                ui.post { if (!closed) finish(null, "save_failed") }
            }
        }
    }

    fun close() {
        closed = true
        cancelRequested = true
        val active = connection
        if (active != null) Thread { runCatching { active.disconnect() } }.start()
        pool.shutdownNow()
        finish(false)
    }
}
