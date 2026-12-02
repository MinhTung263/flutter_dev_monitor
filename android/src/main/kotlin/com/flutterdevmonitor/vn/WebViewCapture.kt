package com.flutterdevmonitor.vn

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.webkit.WebView
import androidx.webkit.ScriptHandler
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.MethodChannel
import java.util.WeakHashMap

/**
 * Ghi API do trang trong WebView tự gọi, từ ĐẦU trang và trong mọi khung
 * (kể cả iframe), không cần app sửa code.
 *
 * - Mã ghi lại chèn bằng `WebViewCompat.addDocumentStartJavaScript` (chạy
 *   trước mã của trang, mọi khung); trang đẩy bản ghi về qua
 *   `addWebMessageListener` (`__devMonitorBridge`) → chuyển nguyên chuỗi
 *   sang Dart.
 * - Nhận ra WebView mới ngay khi được gắn vào cửa sổ (lắng nghe bố cục, gộp
 *   lần quét trong 100 ms) để kịp gắn trước khi trang đầu tải xong.
 * - Máy có WebView cũ không hỗ trợ hai tính năng trên: Dart tự quay về đọc
 *   định kỳ.
 * - Chỉ chạy khi HUD / dashboard đang hiển thị. Tắt: gỡ mã chèn + kênh, trang
 *   đang mở chuyển sang chỉ chuyển tiếp (không ghi).
 */
internal class WebViewCapture(private val events: MethodChannel) {
    companion object {
        const val BRIDGE = "__devMonitorBridge"
    }

    private val main = Handler(Looper.getMainLooper())
    private var hookScript = ""
    private var active = false
    private var root: View? = null
    private var scanPosted = false

    /** WebView đã gắn → mã chèn (null nếu máy không hỗ trợ). */
    private val attached = WeakHashMap<WebView, ScriptHandler?>()

    private val layoutListener = ViewTreeObserver.OnGlobalLayoutListener { scheduleScan() }

    fun start(script: String, activity: Activity?) {
        if (script.isEmpty()) return
        hookScript = script
        active = true
        setActivity(activity)
        scheduleScan()
    }

    fun stop(offScript: String) {
        active = false
        detachRoot()
        for ((wv, handler) in attached) {
            try {
                handler?.remove()
                if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
                    WebViewCompat.removeWebMessageListener(wv, BRIDGE)
                }
                if (offScript.isNotEmpty()) wv.evaluateJavascript(offScript, null)
            } catch (_: Throwable) {}
        }
        attached.clear()
    }

    fun setActivity(activity: Activity?) {
        detachRoot()
        if (!active) return
        val view = activity?.window?.decorView ?: return
        root = view
        try {
            view.viewTreeObserver.addOnGlobalLayoutListener(layoutListener)
        } catch (_: Throwable) {}
    }

    private fun detachRoot() {
        try {
            root?.viewTreeObserver?.removeOnGlobalLayoutListener(layoutListener)
        } catch (_: Throwable) {}
        root = null
    }

    private fun scheduleScan() {
        if (!active || scanPosted) return
        scanPosted = true
        main.postDelayed({
            scanPosted = false
            val r = root ?: return@postDelayed
            for (wv in findWebViews(r)) attach(wv)
        }, 100)
    }

    fun findWebViews(root: View): List<WebView> {
        val out = mutableListOf<WebView>()
        fun collect(v: View) {
            if (v is WebView) {
                if (v.isAttachedToWindow) out.add(v)
                return
            }
            if (v is ViewGroup) {
                for (i in 0 until v.childCount) collect(v.getChildAt(i))
            }
        }
        collect(root)
        return out
    }

    fun attach(wv: WebView) {
        if (!active || attached.containsKey(wv)) return
        var handler: ScriptHandler? = null
        try {
            if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
                WebViewCompat.addWebMessageListener(wv, BRIDGE, setOf("*")) { _, message, _, _, _ ->
                    val data = message.data ?: return@addWebMessageListener
                    if (!active) return@addWebMessageListener
                    if (Looper.myLooper() == Looper.getMainLooper()) {
                        events.invokeMethod("webBatch", data)
                    } else {
                        main.post { if (active) events.invokeMethod("webBatch", data) }
                    }
                }
            }
            if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
                handler = WebViewCompat.addDocumentStartJavaScript(wv, hookScript, setOf("*"))
            }
        } catch (_: Throwable) {}
        attached[wv] = handler
    }
}
