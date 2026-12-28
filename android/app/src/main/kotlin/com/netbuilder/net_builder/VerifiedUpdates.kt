package com.netbuilder.net_builder

import android.app.Activity
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.zip.ZipFile
import javax.net.ssl.HttpsURLConnection

/** User-initiated export only. Android's normal installer performs final signature verification.
 * No silent install, external browser, storage/installation permission, or executable launch.
 */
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
    @Volatile private var closed = false
    private fun hex(value: ByteArray) = value.joinToString("") { "%02x".format(it.toInt() and 255) }
    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val certs = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures
        return certs.orEmpty().map { hex(MessageDigest.getInstance("SHA-256").digest(it.toByteArray())) }.toSet()
    }
    @Suppress("DEPRECATION")
    private fun code(info: PackageInfo) = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
    private fun finish(saved: Boolean?, msg: String = "Could not verify or save this update.") {
        approved?.delete(); approved = null
        val result=pending; pending=null
        if (saved == null) result?.error("update_failed",msg,null) else result?.success(saved)
    }
    @Suppress("DEPRECATION")
    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if(call.method != "save") { result.notImplemented(); return }
        if(closed || pending!=null) { result.error("busy","An update is already in progress.",null); return }
        val v=call.argument<String>("version")
        val versionCode=call.argument<Number>("code")?.toLong() ?: 0L
        val size=call.argument<Number>("bytes")?.toLong() ?: 0L
        val hash=call.argument<String>("sha256")
        if(v==null || !Regex("""\d{1,8}\.\d{1,8}\.\d{1,8}""").matches(v) || size !in 1..MAX ||
            versionCode !in 1..2100000000L || hash==null || !Regex("[0-9a-f]{64}").matches(hash)) {
            result.error("invalid","Invalid update evidence.",null); return
        }
        pending=result
        pool.execute {
            var staged:File?=null
            try {
                val pm=host.packageManager
                val flags=if(Build.VERSION.SDK_INT>=28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
                val installed=pm.getPackageInfo(host.packageName,flags)
                require(installed.packageName==PKG && signers(installed)==setOf(SIGNER) && versionCode>code(installed))
                val name="NetBuilder-AI-$v-android.apk"
                val folder=File(host.cacheDir,"verified-updates").apply { mkdirs() }
                // Clear abandoned partials from earlier killed processes, never touch user files.
                folder.listFiles()?.filter { it.name.startsWith("candidate-") && it.lastModified() < System.currentTimeMillis()-86400000L }?.forEach { it.delete() }
                val file=File.createTempFile("candidate-",".apk",folder); staged=file
                check(folder.usableSpace >= size + 8L * 1024 * 1024)
                val conn=URL("https://netbuilder.vercel.app/installers/$name").openConnection() as HttpsURLConnection
                try {
                    conn.instanceFollowRedirects=false; conn.connectTimeout=12000; conn.readTimeout=15000
                    conn.setRequestProperty("Accept-Encoding","identity")
                    require(conn.responseCode==200)
                    val declared=conn.getHeaderField("Content-Length")?.toLongOrNull()
                    require(declared==null || declared==size)
                    val md=MessageDigest.getInstance("SHA-256"); var total=0L
                    val deadline=android.os.SystemClock.elapsedRealtime()+600000L
                    conn.inputStream.use { source -> file.outputStream().use { sink ->
                        val block=ByteArray(65536)
                        while(true) {
                            check(!closed && !Thread.currentThread().isInterrupted && android.os.SystemClock.elapsedRealtime()<deadline)
                            val n=source.read(block); if(n<0) break
                            total+=n; require(total<=size)
                            md.update(block,0,n); sink.write(block,0,n)
                        }
                    } }
                    require(total==size && hex(md.digest())==hash)
                } finally { conn.disconnect() }
                val apk=pm.getPackageArchiveInfo(file.absolutePath,flags) ?: error("No APK")
                val app=apk.applicationInfo ?: error("No application")
                require(apk.packageName==PKG && apk.versionName==v && code(apk)==versionCode &&
                    signers(apk)==signers(installed) && (app.flags and ApplicationInfo.FLAG_DEBUGGABLE)==0 &&
                    app.minSdkVersion<=Build.VERSION.SDK_INT)
                ZipFile(file).use { zip ->
                    // A universal Flutter APK must contain the engine and app for this device.
                    require(Build.SUPPORTED_ABIS.any { abi -> zip.getEntry("lib/$abi/libflutter.so")!=null && zip.getEntry("lib/$abi/libapp.so")!=null })
                }
                if(closed) { file.delete(); return@execute }
                ui.post {
                    if(closed) file.delete() else {
                        approved=file
                        try {
                            host.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type="application/vnd.android.package-archive"
                                putExtra(Intent.EXTRA_TITLE,name)
                            },REQUEST)
                        } catch(_:Exception) { finish(null) }
                    }
                }
            } catch(_:Exception) { staged?.delete(); ui.post { if(!closed) finish(null) } }
        }
    }
    fun picked(resultCode:Int, data:Intent?) {
        if(closed || pending==null) return
        val file=approved
        val uri=data?.data
        if(resultCode!=Activity.RESULT_OK || uri==null) { finish(false); return }
        if(file==null || uri.scheme!="content") { finish(null); return }
        pool.execute {
            try {
                host.contentResolver.openOutputStream(uri,"wt")?.use { out ->
                    file.inputStream().use { check(it.copyTo(out)==file.length()) }; out.flush()
                } ?: error("No destination")
                ui.post { if(!closed) finish(true) }
            } catch(_:Exception) {
                // ACTION_CREATE_DOCUMENT creates a user-selected, new document.
                // Remove an incomplete export if its documents provider supports it.
                runCatching { android.provider.DocumentsContract.deleteDocument(host.contentResolver,uri) }
                ui.post { if(!closed) finish(null) }
            }
        }
    }
    fun close() { closed=true; pool.shutdownNow(); finish(false) }
}