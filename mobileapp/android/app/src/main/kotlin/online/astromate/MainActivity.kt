package online.astromate

import android.os.PowerManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var proximityLock: PowerManager.WakeLock? = null

    // Call/chat screens: keep the screen on, and on voice calls let the ear turn the screen off
    // (so the cheek can't tap Mute/End). Called from Dart via CallService.setScreenMode.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "astromate/call_screen").setMethodCallHandler { call, result ->
            if (call.argument<Boolean>("awake") == true) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
            val pm = getSystemService(POWER_SERVICE) as PowerManager
            if (call.argument<Boolean>("proximity") == true) {
                if (proximityLock == null && pm.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) {
                    proximityLock = pm.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "astromate:call")
                        .apply { acquire(4 * 60 * 60 * 1000L) } // safety cap: 4h
                }
            } else {
                proximityLock?.let { if (it.isHeld) it.release() }
                proximityLock = null
            }
            result.success(null)
        }
    }
}
