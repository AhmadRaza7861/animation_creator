package com.flipbook.draw.animation

import android.os.Build
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterShellArgs

class MainActivity : FlutterActivity() {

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
        private const val TAG = "RendererSelect"
        private val RISKY_SOC_MAKERS = listOf("mediatek", "unisoc", "spreadtrum")

        // Whole chip ids only (start of string): mt6765, mt8768, ums512, sc9863a, sp9863a.
        // Anchored so names that merely contain "mt" or "sc" don't match.
        private val RISKY_CHIP_ID = Regex("^(mt\\d{4}|ums\\d{3}|s[cp]\\d{4})")
    }
}
