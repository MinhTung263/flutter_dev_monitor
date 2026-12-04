package com.flutterdevmonitor.vn

import android.app.ActivityManager
import android.app.usage.StorageStatsManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.PowerManager
import android.os.Build
import android.os.Debug
import android.os.Environment
import android.os.Process
import android.os.StatFs
import android.os.storage.StorageManager
import android.app.Activity
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File

class FlutterDevMonitorPlugin : FlutterPlugin, MethodCallHandler, ActivityAware {
    private lateinit var channel: MethodChannel
    private var activity: Activity? = null
    private var capture: WebViewCapture? = null
    private lateinit var applicationContext: Context
    private var lastDiskUsedCheckTime: Long = 0
    private var cachedAppDiskUsed: Double = 0.0
    private val backgroundExecutor = java.util.concurrent.Executors.newSingleThreadExecutor()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        channel = MethodChannel(
            binding.binaryMessenger,
            "flutter_dev_monitor/system_monitor"
        )
        channel.setMethodCallHandler(this)
        capture = WebViewCapture(
            MethodChannel(binding.binaryMessenger, "flutter_dev_monitor/webview")
        )
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "getSystemHardware" -> {
                val mainHandler = android.os.Handler(android.os.Looper.getMainLooper())
                backgroundExecutor.execute {
                    try {
                        val stats = getHardwareStats()
                        mainHandler.post {
                            result.success(stats)
                        }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("ERROR", e.message, null)
                        }
                    }
                }
            }
            "getDeviceModel" -> {
                // Đọc thuộc tính hệ thống có thể chậm (vài ms/thuộc tính) →
                // chạy nền, trả kết quả về luồng chính.
                val mainHandler = android.os.Handler(android.os.Looper.getMainLooper())
                backgroundExecutor.execute {
                    val name = try { resolveDeviceDisplayName() } catch (_: Exception) {
                        "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}"
                    }
                    val release = android.os.Build.VERSION.RELEASE
                    mainHandler.post { result.success("$name • Android $release") }
                }
            }
            "getProcessUptimeMs" -> {
                // Thời gian từ lúc tiến trình khởi động (Android 7+).
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    result.success(
                        android.os.SystemClock.elapsedRealtime() -
                            Process.getStartElapsedRealtime()
                    )
                } else {
                    result.success(null)
                }
            }
            "getTheme" -> {
                val prefs = applicationContext.getSharedPreferences(
                    "flutter_dev_monitor", android.content.Context.MODE_PRIVATE)
                result.success(prefs.getBoolean("dark_theme", false))
            }
            "setTheme" -> {
                val isDark = call.arguments as? Boolean ?: true
                applicationContext.getSharedPreferences(
                    "flutter_dev_monitor", android.content.Context.MODE_PRIVATE)
                    .edit().putBoolean("dark_theme", isDark).apply()
                result.success(null)
            }
            "pollWebViews" -> {
                val script = call.arguments as? String
                if (script == null) {
                    result.success(emptyList<Any>())
                } else {
                    pollWebViews(script, result)
                }
            }
            "startWebViewCapture" -> {
                capture?.start(call.arguments as? String ?: "", activity)
                result.success(null)
            }
            "stopWebViewCapture" -> {
                capture?.stop(call.arguments as? String ?: "")
                result.success(null)
            }
            "getOverlayConfig" -> {
                val prefs = applicationContext.getSharedPreferences(
                    "flutter_dev_monitor", android.content.Context.MODE_PRIVATE)
                val jsonStr = prefs.getString("overlay_config", null)
                if (jsonStr != null) {
                    try {
                        val map = org.json.JSONObject(jsonStr)
                        val resultData = mutableMapOf<String, Any>()
                        val keys = map.keys()
                        while (keys.hasNext()) {
                            val key = keys.next()
                            resultData[key] = map.get(key)
                        }
                        result.success(resultData)
                        return
                    } catch (_: Exception) {}
                }
                result.success(mapOf<String, Any>())
            }
            "saveOverlayConfig" -> {
                val dict = call.arguments as? Map<String, Any>
                if (dict != null) {
                    val jsonStr = org.json.JSONObject(dict).toString()
                    applicationContext.getSharedPreferences(
                        "flutter_dev_monitor", android.content.Context.MODE_PRIVATE)
                        .edit().putString("overlay_config", jsonStr).apply()
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // ── WebView (API do trang web tự gọi) ─────────────────────────────────

    /** Chạy [script] trong mọi WebView đang hiển thị của Activity; trả về
     *  chuỗi kết quả của từng cái. Lệnh gọi kênh chạy sẵn trên luồng UI. */
    private fun pollWebViews(script: String, result: Result) {
        val root = activity?.window?.decorView
        if (root == null) {
            result.success(emptyList<Any>())
            return
        }
        val webViews = mutableListOf<WebView>()
        fun collect(v: View) {
            if (v is WebView) {
                if (v.isShown) webViews.add(v)
                return
            }
            if (v is ViewGroup) {
                for (i in 0 until v.childCount) collect(v.getChildAt(i))
            }
        }
        collect(root)
        // Đang bật ghi: gắn mã chèn + kênh cho WebView chưa gắn.
        for (wv in webViews) capture?.attach(wv)
        if (webViews.isEmpty()) {
            result.success(emptyList<Any>())
            return
        }
        val outputs = mutableListOf<Map<String, Any>>()
        var pending = webViews.size
        for (wv in webViews) {
            val id = System.identityHashCode(wv)
            try {
                // evaluateJavascript trả về kết quả đã mã hoá JSON (chuỗi
                // nằm trong ngoặc kép) — Dart tự giải mã.
                wv.evaluateJavascript(script) { value ->
                    if (value != null && value != "null") {
                        outputs.add(mapOf("id" to id, "json" to value))
                    }
                    pending--
                    if (pending == 0) result.success(outputs)
                }
            } catch (_: Throwable) {
                pending--
                if (pending == 0) result.success(outputs)
            }
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        capture?.setActivity(binding.activity)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
        capture?.setActivity(null)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        capture?.setActivity(binding.activity)
    }

    override fun onDetachedFromActivity() {
        activity = null
        capture?.setActivity(null)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        try {
            backgroundExecutor.shutdown()
        } catch (_: Exception) {}
    }

    // ── Tên máy ─────────────────────────────────────────────────────────
    //
    // Android không có API công khai trả tên thương mại (Build.MODEL chỉ là mã
    // như "SM-S928B"). Không dùng thư viện ngoài, lấy theo thứ tự:
    // 1. Thuộc tính "marketname" do hãng ghi trong ROM (Xiaomi/Redmi/POCO,
    //    Oppo/Realme/OnePlus, Vivo, Huawei/Honor, Motorola, …).
    // 2. Settings.Global.DEVICE_NAME (Android 7.1+) — tên máy trong Cài đặt,
    //    Samsung & nhiều hãng mặc định là tên thương mại ("Galaxy S24 Ultra").
    // 3. Hãng + mã máy.
    // Luôn kèm mã máy trong ngoặc để vẫn chính xác nếu người dùng đã đổi tên.
    private val marketNameProps = listOf(
        "ro.product.marketname",
        "ro.product.vendor.marketname",
        "ro.product.odm.marketname",
        "ro.product.system.marketname",
        "ro.vendor.product.marketname",
        "ro.vendor.oplus.market.name",
        "ro.oppo.market.name",
        "ro.vivo.market.name",
        "ro.config.marketing_name",
        "ro.config.devicename",
        "ro.product.display_name",
    )

    private fun resolveDeviceDisplayName(): String {
        val model = android.os.Build.MODEL.orEmpty().trim()
        val brand = android.os.Build.BRAND.orEmpty().trim().let {
            if (it.isNotEmpty()) it[0].uppercaseChar() + it.substring(1)
            else android.os.Build.MANUFACTURER.orEmpty()
        }

        var marketing: String? = null
        for (key in marketNameProps) {
            val v = readSystemProperty(key)
            if (!v.isNullOrBlank()) { marketing = v; break }
        }
        if (marketing.isNullOrBlank() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N_MR1) {
            try {
                marketing = android.provider.Settings.Global.getString(
                    applicationContext.contentResolver,
                    android.provider.Settings.Global.DEVICE_NAME,
                )?.trim()
            } catch (_: Exception) {}
        }

        val m = marketing?.trim().orEmpty()
        if (m.isEmpty() || m.equals(model, ignoreCase = true)) {
            return if (model.startsWith(brand, ignoreCase = true)) model else "$brand $model"
        }
        return if (model.isNotEmpty() && !m.contains(model, ignoreCase = true)) "$m ($model)" else m
    }

    /** Đọc system property qua android.os.SystemProperties (nhanh); lỗi thì
     *  dùng lệnh `getprop` (không cần quyền gì). */
    private fun readSystemProperty(key: String): String? {
        try {
            val cls = Class.forName("android.os.SystemProperties")
            val get = cls.getMethod("get", String::class.java)
            val v = (get.invoke(null, key) as? String)?.trim()
            if (!v.isNullOrEmpty()) return v
            return null
        } catch (_: Throwable) {}
        return try {
            val p = Runtime.getRuntime().exec(arrayOf("getprop", key))
            val v = p.inputStream.bufferedReader().use { it.readLine() }?.trim()
            p.destroy()
            if (v.isNullOrEmpty()) null else v
        } catch (_: Throwable) { null }
    }

    private fun getHardwareStats(): Map<String, Any> {
        val ramUsed = getRamUsedMb()
        val ramTotal = getRamTotalMb()
        val ramFree = getRamFreeMb()
        val appDiskUsed = getAppDiskUsedMb()
        val diskTotal = getDiskTotalGb()
        val diskFree = getDiskFreeGb()

        return mapOf(
            "ramUsed" to ramUsed,
            "ramTotal" to ramTotal,
            "deviceRam" to ramTotal,
            "deviceRamFree" to ramFree,
            "batteryTemp" to getBatteryTempC(),
            "thermalStatus" to getThermalStatus(),
            "isSimulator" to isEmulator,
            "appDiskUsed" to appDiskUsed,
            "diskTotal" to diskTotal,
            "diskFree" to diskFree
        )
    }

    private fun getRamUsedMb(): Double {
        var ramUsed = 0.0

        // 1. Debug.getMemoryInfo cho CHÍNH process này — số liệu tươi mỗi lần gọi,
        //    khớp cột "Total PSS" của Android Studio Profiler / dumpsys meminfo.
        try {
            val memInfo = Debug.MemoryInfo()
            Debug.getMemoryInfo(memInfo)
            if (memInfo.totalPss > 0) {
                ramUsed = memInfo.totalPss / 1024.0
            }
        } catch (_: Exception) {}

        // 2. ActivityManager.getProcessMemoryInfo: từ Android 10 bị giới hạn tần
        //    suất (trả lại cùng một mẫu trong nhiều phút) nên chỉ dùng dự phòng.
        if (ramUsed <= 0.0) {
            try {
                val actManager = applicationContext.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
                if (actManager != null) {
                    val memInfos = actManager.getProcessMemoryInfo(intArrayOf(Process.myPid()))
                    if (memInfos.isNotEmpty() && memInfos[0].totalPss > 0) {
                        ramUsed = memInfos[0].totalPss / 1024.0
                    }
                }
            } catch (_: Exception) {}
        }

        // 3. Runtime heap + native heap (luôn > 0)
        if (ramUsed <= 0.0) {
            try {
                val runtime = Runtime.getRuntime()
                val heapUsed = runtime.totalMemory() - runtime.freeMemory()
                val nativeUsed = Debug.getNativeHeapAllocatedSize()
                ramUsed = (heapUsed + nativeUsed) / (1024.0 * 1024.0)
            } catch (_: Exception) {}
        }
        return Math.round(ramUsed * 10.0) / 10.0
    }

    /// Nhiệt độ pin (°C) từ cảm biến của pin — đọc intent "dính" của hệ
    /// thống (không đăng ký nhận liên tục, không tốn pin). -1000 nếu lỗi.
    private fun getBatteryTempC(): Double {
        try {
            val intent = applicationContext.registerReceiver(
                null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            val tenths = intent?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
                ?: Int.MIN_VALUE
            if (tenths != Int.MIN_VALUE) return tenths / 10.0
        } catch (_: Exception) {}
        return -1000.0
    }

    /// Mức nóng hệ thống (Android 10+): 0 không, 1 nhẹ, 2 vừa, 3 nặng,
    /// 4 nghiêm trọng, 5 khẩn cấp, 6 sắp tắt máy. -1 nếu không hỗ trợ.
    private fun getThermalStatus(): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return -1
        return try {
            val pm = applicationContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
            pm?.currentThermalStatus ?: -1
        } catch (_: Exception) { -1 }
    }

    /// Emulator: cảm biến nhiệt / pin là giá trị giả cố định.
    private val isEmulator: Boolean by lazy {
        val fp = Build.FINGERPRINT.orEmpty()
        val hw = Build.HARDWARE.orEmpty()
        fp.startsWith("generic") || fp.contains("emulator") ||
            hw.contains("goldfish") || hw.contains("ranchu") ||
            Build.MODEL.orEmpty().contains("sdk_gphone") ||
            Build.PRODUCT.orEmpty().contains("sdk")
    }

    /// RAM cả máy còn dùng được (MB) — `MemoryInfo.availMem`; -1 nếu lỗi.
    private fun getRamFreeMb(): Double {
        try {
            val actManager = applicationContext.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            val sysMemInfo = ActivityManager.MemoryInfo()
            actManager?.getMemoryInfo(sysMemInfo)
            if (sysMemInfo.availMem > 0) {
                return sysMemInfo.availMem / (1024.0 * 1024.0)
            }
        } catch (_: Exception) {}
        return -1.0
    }

    private fun getRamTotalMb(): Double {
        try {
            val actManager = applicationContext.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            val sysMemInfo = ActivityManager.MemoryInfo()
            actManager?.getMemoryInfo(sysMemInfo)
            if (sysMemInfo.totalMem > 0) {
                return sysMemInfo.totalMem / (1024.0 * 1024.0)
            }
        } catch (_: Exception) {}
        return 4096.0
    }

    private fun getAppDiskUsedMb(): Double {
        val now = System.currentTimeMillis()
        if (lastDiskUsedCheckTime > 0L && now - lastDiskUsedCheckTime < 60000) {
            return cachedAppDiskUsed
        }
        lastDiskUsedCheckTime = now

        // 1. Android 8.0+ (API 26+) StorageStatsManager: instantaneous and 100% permission-safe
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val storageStatsManager = applicationContext.getSystemService(Context.STORAGE_STATS_SERVICE) as? StorageStatsManager
                val appInfo = applicationContext.applicationInfo
                if (storageStatsManager != null && appInfo != null) {
                    val stats = storageStatsManager.queryStatsForUid(appInfo.storageUuid, appInfo.uid)
                    // dataBytes ĐÃ bao gồm cacheBytes (cache là tập con) — cộng
                    // thêm cacheBytes như trước sẽ đếm cache 2 lần.
                    val dataBytes = stats.dataBytes
                    if (dataBytes > 0) {
                        cachedAppDiskUsed = Math.round((dataBytes / (1024.0 * 1024.0)) * 10.0) / 10.0
                        lastDiskUsedCheckTime = now
                        return cachedAppDiskUsed
                    }
                }
            } catch (_: Exception) {}
        }

        // 2. Safe directory traversal (skips lib symlinks and suppresses permission errors on Xiaomi)
        try {
            var totalBytes = 0L
            val dirsToScan = mutableListOf<File>()

            applicationContext.filesDir?.let { dirsToScan.add(it) }
            applicationContext.cacheDir?.let { dirsToScan.add(it) }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                applicationContext.codeCacheDir?.let { dirsToScan.add(it) }
            }
            try {
                applicationContext.externalCacheDir?.let { dirsToScan.add(it) }
                applicationContext.getExternalFilesDir(null)?.let { dirsToScan.add(it) }
            } catch (_: Exception) {}

            try {
                val dataDir = File(applicationContext.applicationInfo.dataDir)
                File(dataDir, "databases").takeIf { it.exists() }?.let { dirsToScan.add(it) }
                File(dataDir, "shared_prefs").takeIf { it.exists() }?.let { dirsToScan.add(it) }
                File(dataDir, "app_flutter").takeIf { it.exists() }?.let { dirsToScan.add(it) }
            } catch (_: Exception) {}

            for (dir in dirsToScan) {
                totalBytes += getDirBytesSafe(dir)
            }

            cachedAppDiskUsed = Math.round((totalBytes / (1024.0 * 1024.0)) * 10.0) / 10.0
            lastDiskUsedCheckTime = now
        } catch (_: Exception) {}

        return cachedAppDiskUsed
    }

    private fun getDiskTotalGb(): Double {
        // 1. StorageStatsManager.getTotalBytes(UUID_DEFAULT) reports true device flash capacity (API 26+)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val storageStatsManager = applicationContext.getSystemService(Context.STORAGE_STATS_SERVICE) as? StorageStatsManager
                if (storageStatsManager != null) {
                    val totalBytes = storageStatsManager.getTotalBytes(StorageManager.UUID_DEFAULT)
                    if (totalBytes > 0) {
                        return roundToCommercialStorageTier(totalBytes)
                    }
                }
            } catch (_: Exception) {}
        }

        // 2. Fallback: StatFs on Environment.getDataDirectory() (/data)
        try {
            val stat = StatFs(Environment.getDataDirectory().path)
            if (stat.totalBytes > 0) {
                return roundToCommercialStorageTier(stat.totalBytes)
            }
        } catch (_: Exception) {}

        // 3. Fallback: applicationInfo.dataDir
        try {
            val stat = StatFs(applicationContext.applicationInfo.dataDir)
            if (stat.totalBytes > 0) {
                return roundToCommercialStorageTier(stat.totalBytes)
            }
        } catch (_: Exception) {}

        return 0.0
    }

    private fun getDiskFreeGb(): Double {
        return try {
            val stat = StatFs(Environment.getDataDirectory().path)
            Math.round((stat.availableBytes / (1024.0 * 1024.0 * 1024.0)) * 10.0) / 10.0
        } catch (_: Exception) {
            0.0
        }
    }

    private fun roundToCommercialStorageTier(bytes: Long): Double {
        if (bytes <= 0) return 0.0
        val gbDecimal = bytes / 1_000_000_000.0
        val gbBinary = bytes / (1024.0 * 1024.0 * 1024.0)

        // Matches commercial advertised storage tiers (accounting for OEM system partition reservations)
        val standardTiers = doubleArrayOf(16.0, 32.0, 64.0, 128.0, 256.0, 512.0, 1024.0)
        for (tier in standardTiers) {
            if (gbDecimal in (tier * 0.70)..(tier * 1.08) || gbBinary in (tier * 0.65)..(tier * 1.05)) {
                return tier
            }
        }
        return Math.round(gbBinary * 10.0) / 10.0
    }

    private fun getDirBytesSafe(dir: File?): Long {
        if (dir == null || !dir.exists()) return 0L
        return try {
            dir.walkTopDown()
                .onFail { _, _ -> /* Suppress permission/access errors safely on MIUI/Xiaomi */ }
                .filter { file ->
                    try {
                        !file.name.equals("lib", ignoreCase = true) && file.isFile
                    } catch (_: Exception) {
                        false
                    }
                }
                .sumOf { file ->
                    try {
                        file.length()
                    } catch (_: Exception) {
                        0L
                    }
                }
        } catch (_: Exception) {
            0L
        }
    }
}
