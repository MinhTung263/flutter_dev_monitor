import Flutter
import UIKit
import WebKit
import os

public class FlutterDevMonitorPlugin: NSObject, FlutterPlugin {
    private var lastDiskUsedCheckTime: Double = 0
    private var cachedAppDiskUsed: Double = 0.0
    private var isScanningDisk: Bool = false
    private let diskLock = NSLock()

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "flutter_dev_monitor/system_monitor",
            binaryMessenger: registrar.messenger()
        )
        let instance = FlutterDevMonitorPlugin()
        registrar.addMethodCallDelegate(instance, channel: channel)
        WebViewCapture.shared.events = FlutterMethodChannel(
            name: "flutter_dev_monitor/webview",
            binaryMessenger: registrar.messenger()
        )
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "getSystemHardware":
            DispatchQueue.global(qos: .background).async { [weak self] in
                guard let self = self else {
                    result(nil)
                    return
                }
                let stats = self.getIosHardwareStats()
                DispatchQueue.main.async {
                    result(stats)
                }
            }
        case "getDeviceModel":
            var systemInfo = utsname()
            uname(&systemInfo)
            let machineMirror = Mirror(reflecting: systemInfo.machine)
            let machine = machineMirror.children.reduce("") { identifier, element in
                guard let value = element.value as? Int8, value != 0 else { return identifier }
                return identifier + String(UnicodeScalar(UInt8(value)))
            }
            let systemVersion = UIDevice.current.systemVersion
            // Simulator: uname trả "arm64"/"x86_64" — Xcode đặt sẵn tên & mã máy
            // giả lập trong biến môi trường, đúng 100% kể cả máy mới.
            let env = ProcessInfo.processInfo.environment
            result([
                "machine": machine,
                "systemVersion": systemVersion,
                "simulatorName": env["SIMULATOR_DEVICE_NAME"] ?? "",
                "simulatorModel": env["SIMULATOR_MODEL_IDENTIFIER"] ?? ""
            ])
        case "getProcessUptimeMs":
            // Thời gian từ lúc tiến trình khởi động (kinfo_proc.p_starttime).
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.stride
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
            if sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 {
                let start = info.kp_proc.p_starttime
                let startMs = Double(start.tv_sec) * 1000 + Double(start.tv_usec) / 1000
                let nowMs = Date().timeIntervalSince1970 * 1000
                result(Int(nowMs - startMs))
            } else {
                result(nil)
            }
        case "getTheme":
            let saved = UserDefaults.standard.object(forKey: "flutter_dev_monitor_dark_theme")
            result(saved as? Bool ?? false)
        case "setTheme":
            if let isDark = call.arguments as? Bool {
                UserDefaults.standard.set(isDark, forKey: "flutter_dev_monitor_dark_theme")
            }
            result(nil)
        case "pollWebViews":
            guard let script = call.arguments as? String else {
                result([])
                return
            }
            pollWebViews(script: script, result: result)
        case "startWebViewCapture":
            WebViewCapture.shared.start(hookScript: call.arguments as? String ?? "")
            result(nil)
        case "stopWebViewCapture":
            WebViewCapture.shared.stop(offScript: call.arguments as? String ?? "")
            result(nil)
        case "getOverlayConfig":
            let saved = UserDefaults.standard.dictionary(forKey: "flutter_dev_monitor_overlay_config")
            result(saved ?? [:])
        case "saveOverlayConfig":
            if let dict = call.arguments as? [String: Any] {
                UserDefaults.standard.set(dict, forKey: "flutter_dev_monitor_overlay_config")
            }
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - WebView (API do trang web tự gọi)

    /// Chạy [script] trong khung chính của mọi WKWebView đang hiển thị, trả
    /// về chuỗi kết quả của từng cái. Đang bật ghi thì gắn luôn mã chèn lúc
    /// tải + kênh đẩy cho WebView chưa gắn (đã tạo trước khi monitor bật).
    private func pollWebViews(script: String, result: @escaping FlutterResult) {
        var webViews: [WKWebView] = []
        func collect(_ view: UIView) {
            if let web = view as? WKWebView {
                if !web.isHidden && web.window != nil { webViews.append(web) }
                return
            }
            for sub in view.subviews { collect(sub) }
        }
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        for window in windows { collect(window) }
        if webViews.isEmpty {
            result([])
            return
        }
        var outputs: [[String: Any]] = []
        let group = DispatchGroup()
        for web in webViews {
            WebViewCapture.shared.attach(web)
            let id = ObjectIdentifier(web).hashValue
            group.enter()
            web.evaluateJavaScript(script) { value, _ in
                if let json = value as? String {
                    outputs.append(["id": id, "json": json])
                }
                group.leave()
            }
        }
        group.notify(queue: .main) { result(outputs) }
    }

    /// RAM cả máy còn dùng được (MB): trang trống + trang không hoạt động
    /// (hệ điều hành thu hồi được ngay). Simulator: của máy Mac. -1 nếu lỗi.
    private func systemFreeRamMb() -> Double {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kerr == KERN_SUCCESS else { return -1 }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let pages = UInt64(stats.free_count) + UInt64(stats.inactive_count)
        return Double(pages * UInt64(pageSize)) / (1024.0 * 1024.0)
    }

    private func getIosHardwareStats() -> [String: Any] {
        let mb = 1024.0 * 1024.0
        let deviceRam = Double(ProcessInfo.processInfo.physicalMemory) / mb

        // RAM: phys_footprint — đúng con số Xcode Memory gauge & jetsam dùng.
        // resident_size (cách cũ) tính cả trang dùng chung nên lệch nhiều.
        var ramUsed = 0.0
        var vmInfo = task_vm_info_data_t()
        var vmCount = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let vmKerr: kern_return_t = withUnsafeMutablePointer(to: &vmInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(vmCount)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &vmCount)
            }
        }
        if vmKerr == KERN_SUCCESS {
            ramUsed = Double(vmInfo.phys_footprint) / mb
        } else {
            var info = mach_task_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
            let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
                }
            }
            if kerr == KERN_SUCCESS { ramUsed = Double(info.resident_size) / mb }
        }

        // Tổng RAM: trên máy thật dùng GIỚI HẠN của app (footprint + phần còn
        // được cấp trước khi bị jetsam kill) thay vì RAM cả máy. Simulator trả 0
        // → dùng RAM máy (chính là RAM của Mac).
        var ramTotal = deviceRam
        var ramIsAppLimit = false
        if #available(iOS 13.0, *) {
            let available = Double(os_proc_available_memory()) / mb
            if available > 0 {
                ramTotal = ramUsed + available
                ramIsAppLimit = true
            }
        }

        #if targetEnvironment(simulator)
        let isSimulator = true
        #else
        let isSimulator = false
        #endif

        let now = Date().timeIntervalSince1970
        var shouldScan = false
        diskLock.lock()
        if !isScanningDisk && (now - lastDiskUsedCheckTime > 300 || lastDiskUsedCheckTime == 0) {
            isScanningDisk = true
            lastDiskUsedCheckTime = now
            shouldScan = true
        }
        let currentCachedDisk = cachedAppDiskUsed
        diskLock.unlock()

        var appDiskUsed = currentCachedDisk
        if shouldScan {
            let homePath = NSHomeDirectory()
            let computed = getDirectorySize(url: URL(fileURLWithPath: homePath))
            diskLock.lock()
            cachedAppDiskUsed = computed
            appDiskUsed = computed
            isScanningDisk = false
            diskLock.unlock()
        }

        let gb = 1024.0 * 1024.0 * 1024.0
        var diskTotal: Double = 0.0
        var diskFree: Double = 0.0
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let values = try? home.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]) {
            // "Important usage" = dung lượng trống mà Cài đặt hiển thị (tính cả
            // phần hệ thống có thể dọn được), sát thực tế hơn systemFreeSize.
            if let total = values.volumeTotalCapacity { diskTotal = Double(total) / gb }
            if let free = values.volumeAvailableCapacityForImportantUsage {
                diskFree = Double(free) / gb
            }
        }
        if diskTotal <= 0,
           let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()) {
            if let space = attrs[.systemSize] as? Int64 { diskTotal = Double(space) / gb }
            if let freeSpace = attrs[.systemFreeSize] as? Int64 { diskFree = Double(freeSpace) / gb }
        }

        return [
            "ramUsed": ramUsed,
            "ramTotal": ramTotal,
            "ramIsAppLimit": ramIsAppLimit,
            "deviceRam": deviceRam,
            "deviceRamFree": systemFreeRamMb(),
            // Mức nóng iOS dùng để tự hạ hiệu năng: 0 bình thường, 1 ấm,
            // 2 nóng, 3 rất nóng. iOS không cho app đọc nhiệt độ (°C).
            "thermalState": ProcessInfo.processInfo.thermalState.rawValue,
            "isSimulator": isSimulator,
            "appDiskUsed": appDiskUsed,
            "diskTotal": diskTotal,
            "diskFree": diskFree
        ]
    }

    private func getDirectorySize(url: URL) -> Double {
        let fileManager = FileManager.default
        var totalSize: UInt64 = 0
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey],
            options: [],
            errorHandler: nil
        ) else { return 0 }

        for case let fileURL as URL in enumerator {
            // Dung lượng thực chiếm trên đĩa (theo block), giống Cài đặt.
            if let v = try? fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey]) {
                if let allocated = v.totalFileAllocatedSize {
                    totalSize += UInt64(allocated)
                } else if let size = v.fileSize {
                    totalSize += UInt64(size)
                }
            }
        }
        return Double(totalSize) / (1024.0 * 1024.0)
    }
}

// MARK: - Ghi API của WebView
//
// Để chung file với plugin: app dùng plugin theo đường dẫn local không cần
// chạy lại `pod install` khi thêm phần này.

/// Ghi API do trang trong WKWebView tự gọi, từ ĐẦU trang và trong mọi khung
/// (kể cả iframe), không cần app sửa code.
///
/// * Mã ghi lại được chèn bằng `WKUserScript` lúc trang bắt đầu tải
///   (`forMainFrameOnly: false`), trang đẩy bản ghi về qua script message
///   handler `__devMonitor` → chuyển nguyên chuỗi sang Dart (không xử lý gì
///   trên luồng chính).
/// * WebView tạo SAU khi bật: gắn ngay lúc khởi tạo (bọc
///   `-[WKWebView initWithFrame:configuration:]`) nên bắt được trang đầu.
///   WebView tạo TRƯỚC: gắn ở lần đọc định kỳ (áp dụng từ lần tải sau; trang
///   đang mở được bọc muộn bằng `evaluateJavaScript`).
/// * Chỉ chạy khi HUD / dashboard đang hiển thị. Tắt: gỡ message handler →
///   mã trong trang tự chuyển sang chỉ chuyển tiếp (không ghi); WebView tạo
///   mới không bị gắn gì.
final class WebViewCapture: NSObject, WKScriptMessageHandler {
    static let shared = WebViewCapture()
    static let handlerName = "__devMonitor"

    var events: FlutterMethodChannel?
    private var hookScript = ""
    private var active = false
    private var creationHookInstalled = false
    /// Đã thêm WKUserScript (không gỡ riêng được — mã tự ngủ khi tắt).
    private let withScript = NSHashTable<WKUserContentController>.weakObjects()
    /// Đang có message handler (gỡ khi tắt).
    private let withHandler = NSHashTable<WKUserContentController>.weakObjects()

    func start(hookScript: String) {
        guard !hookScript.isEmpty else { return }
        self.hookScript = hookScript
        active = true
        installCreationHook()
    }

    func stop(offScript: String) {
        active = false
        for ucc in withHandler.allObjects {
            ucc.removeScriptMessageHandler(forName: Self.handlerName)
        }
        withHandler.removeAllObjects()
        // Trang đang mở có thể đã được bọc kiểu "luôn ghi" (bọc muộn).
        guard !offScript.isEmpty else { return }
        for web in visibleWebViews() {
            web.evaluateJavaScript(offScript, completionHandler: nil)
        }
    }

    func attach(_ web: WKWebView) {
        attach(web.configuration.userContentController)
    }

    func attach(_ ucc: WKUserContentController) {
        guard active, !hookScript.isEmpty else { return }
        if !withScript.contains(ucc) {
            ucc.addUserScript(WKUserScript(
                source: hookScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            ))
            withScript.add(ucc)
        }
        if !withHandler.contains(ucc) {
            // Thêm trùng tên sẽ ném lỗi → gỡ trước cho chắc.
            ucc.removeScriptMessageHandler(forName: Self.handlerName)
            ucc.add(self, name: Self.handlerName)
            withHandler.add(ucc)
        }
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard active, let body = message.body as? String else { return }
        events?.invokeMethod("webBatch", arguments: body)
    }

    private func visibleWebViews() -> [WKWebView] {
        var out: [WKWebView] = []
        func collect(_ view: UIView) {
            if let web = view as? WKWebView {
                if web.window != nil { out.append(web) }
                return
            }
            for sub in view.subviews { collect(sub) }
        }
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for window in ws.windows { collect(window) }
        }
        return out
    }

    /// Gắn mã vào cấu hình TRƯỚC khi WKWebView khởi tạo (cấu hình được sao
    /// chép lúc init, nhưng userContentController là cùng một đối tượng).
    /// Cài một lần, chỉ khi monitor bật; lúc tắt chỉ còn một phép so sánh.
    private func installCreationHook() {
        guard !creationHookInstalled else { return }
        creationHookInstalled = true
        let sel = #selector(WKWebView.init(frame:configuration:))
        guard let method = class_getInstanceMethod(WKWebView.self, sel) else { return }
        // Unmanaged: init "nuốt" self và trả về đối tượng đã retain — chuyển
        // nguyên, không để ARC thêm / bớt tham chiếu.
        typealias InitFn = @convention(c) (
            Unmanaged<AnyObject>, Selector, CGRect, WKWebViewConfiguration
        ) -> Unmanaged<AnyObject>
        let original = unsafeBitCast(method_getImplementation(method), to: InitFn.self)
        let block: @convention(block) (
            Unmanaged<AnyObject>, CGRect, WKWebViewConfiguration
        ) -> Unmanaged<AnyObject> = { obj, frame, config in
            WebViewCapture.shared.attach(config.userContentController)
            return original(obj, sel, frame, config)
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}
