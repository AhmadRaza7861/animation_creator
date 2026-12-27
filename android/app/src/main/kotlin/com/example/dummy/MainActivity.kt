package com.flipbook.draw.animation

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterShellArgs
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    // ---- "Open with Clipax" (.clipax project files) -------------------------
    // The opened file is copied into the cache on a background thread and its
    // path handed to Dart ("onFile", or "takePendingFile" if Dart isn't
    // listening yet). Dart imports it as a new project and deletes the copy.

    private var incomingChannel: MethodChannel? = null
    private var pendingIncomingPath: String? = null
    private var dartListening = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        incomingChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INCOMING_CHANNEL).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takePendingFile" -> {
                        dartListening = true
                        result.success(pendingIncomingPath)
                        pendingIncomingPath = null
                    }
                    "stopListening" -> {
                        dartListening = false
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null || intent.action != Intent.ACTION_VIEW) return
        if (intent.getBooleanExtra(EXTRA_HANDLED, false)) return // activity recreated
        val uri = intent.data ?: return
        intent.putExtra(EXTRA_HANDLED, true)
        Thread {
            val path = try {
                copyToCache(uri)
            } catch (t: Throwable) {
                Log.w(TAG_INCOMING, "Could not read opened file: $t")
                null
            }
            runOnUiThread {
                if (path == null) return@runOnUiThread
                val channel = incomingChannel
                if (dartListening && channel != null) {
                    channel.invokeMethod("onFile", path)
                } else {
                    pendingIncomingPath = path
                }
            }
        }.start()
    }

    private fun copyToCache(uri: Uri): String? {
        var name = "project.clipax"
        if (uri.scheme == "content") {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst() && !c.isNull(0)) name = c.getString(0)
            }
        } else {
            uri.lastPathSegment?.let { name = it }
        }
        name = name.replace(Regex("[^\\p{L}\\p{N}._ -]"), "_").trim().trimStart('.')
        if (name.isEmpty()) name = "project.clipax"
        if (name.length > 80) name = name.takeLast(80)

        val dir = File(cacheDir, "clipax_incoming_${System.currentTimeMillis()}")
        if (!dir.mkdirs()) return null
        val out = File(dir, name)
        val input = contentResolver.openInputStream(uri) ?: return null
        input.use { src ->
            out.outputStream().use { dst ->
                val buf = ByteArray(64 * 1024)
                var total = 0L
                while (true) {
                    val n = src.read(buf)
                    if (n < 0) break
                    total += n
                    if (total > MAX_INCOMING_BYTES) {
                        dst.close()
                        dir.deleteRecursively()
                        Log.w(TAG_INCOMING, "Opened file is too large")
                        return null
                    }
                    dst.write(buf, 0, n)
                }
            }
        }
        return out.absolutePath
    }

    /**
     * Impeller stays ON by default. It is turned OFF (Skia renderer) only on
     * chipsets where it crashed in production (Play Console, v1.0.6):
     *  - SIGSEGV in libGLESv2_mtk.so / libsrv_um.so (MediaTek + PowerVR GPU)
     *  - SIGSEGV in impeller::SetClipScissor (MediaTek Helio G85, Vulkan)
     * Unisoc chips ship the same PowerVR GPUs, so they are included too.
     *
     * `--enable-impeller=false` is allowed in release builds (unlike the old
     * `enable-software-rendering` extra, which Flutter ignores in release).
     * The engine reads these args once, when it is created in onCreate.
     */
    override fun getFlutterShellArgs(): FlutterShellArgs {
        val args = super.getFlutterShellArgs()
        val useSkia = isImpellerRiskyChipset()
        if (useSkia) {
            args.add(FlutterShellArgs.ARG_DISABLE_IMPELLER)
        }
        Log.i(
            TAG,
            "Renderer: ${if (useSkia) "Skia (Impeller disabled)" else "Impeller (default)"}" +
                " soc=${socInfo()} hardware=${Build.HARDWARE} board=${Build.BOARD}"
        )
        return args
    }

    private fun isImpellerRiskyChipset(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val maker = Build.SOC_MANUFACTURER.lowercase()
            if (RISKY_SOC_MAKERS.any { maker.contains(it) }) return true
            if (RISKY_CHIP_ID.containsMatchIn(Build.SOC_MODEL.lowercase())) return true
        }
        // Android < 12 (no SOC_* fields): MediaTek/Unisoc report the chip id,
        // e.g. hardware "mt6765", board "mt6762", hardware "ums512".
        return RISKY_CHIP_ID.containsMatchIn(Build.HARDWARE.lowercase()) ||
            RISKY_CHIP_ID.containsMatchIn(Build.BOARD.lowercase())
    }

    private fun socInfo(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            "${Build.SOC_MANUFACTURER}/${Build.SOC_MODEL}"
        } else {
            "n/a"
        }

    companion object {
        private const val INCOMING_CHANNEL = "clipax/incoming_file"
        private const val EXTRA_HANDLED = "clipax_incoming_handled"
        private const val TAG_INCOMING = "ClipaxIncoming"
        private const val MAX_INCOMING_BYTES = 1024L * 1024L * 1024L
        private const val TAG = "RendererSelect"
        private val RISKY_SOC_MAKERS = listOf("mediatek", "unisoc", "spreadtrum")

        // Whole chip ids only (start of string): mt6765, mt8768, ums512, sc9863a, sp9863a.
        // Anchored so names that merely contain "mt" or "sc" don't match.
        private val RISKY_CHIP_ID = Regex("^(mt\\d{4}|ums\\d{3}|s[cp]\\d{4})")
    }
}
