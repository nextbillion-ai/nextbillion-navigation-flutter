import UIKit
import Flutter
import CoreLocation
import nb_navigation_flutter
import NbmapNavigation
import Nbmap

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, CLLocationManagerDelegate {
    private let permissionChannelName = "nb_navigation_flutter_example/permissions"
    private var locationManager: CLLocationManager?
    private var pendingPermissionResult: FlutterResult?
    private let sampledNavigationControllers = NSHashTable<UIViewController>.weakObjects()
    private let sampledNavigationMaps = NSHashTable<NGLMapView>.weakObjects()
    #if DEBUG || OFFLINE_ACCEPTANCE_UI_TEST
    private var offlineAcceptanceHost: OfflineAcceptanceTestHost?
    #endif

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        customStyle()
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        let messenger = engineBridge.applicationRegistrar.messenger()
        configurePermissionChannel(messenger: messenger)
        let regressionChannel = FlutterMethodChannel(name: "example/offline_regression", binaryMessenger: messenger)
        regressionChannel.setMethodCallHandler { [weak self] call, result in
            switch call.method {
            case "documents":
                result(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path)
            case "memory":
                var info = mach_task_basic_info()
                var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
                let status = withUnsafeMutablePointer(to: &info) { pointer in
                    pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                        task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
                    }
                }
                var snapshot: [String: Any] = ["pid": ProcessInfo.processInfo.processIdentifier]
                if status == KERN_SUCCESS { snapshot["residentBytes"] = info.resident_size }
                // Track only weak references to sampled live navigation objects.
                // RSS includes caches; these counts help distinguish retention.
                if let self {
                    func sample(_ view: UIView) {
                        if let controller = view.next as? NavigationViewController {
                            self.sampledNavigationControllers.add(controller)
                        }
                        if let map = view as? NGLMapView { self.sampledNavigationMaps.add(map) }
                        view.subviews.forEach(sample)
                    }
                    for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
                        for window in scene.windows {
                            if let view = window.rootViewController?.viewIfLoaded { sample(view) }
                        }
                    }
                    snapshot["sampledLiveNavigationControllers"] = self.sampledNavigationControllers.allObjects.count
                    snapshot["sampledLiveMaps"] = self.sampledNavigationMaps.allObjects.count
                }
                result(snapshot)
            default: result(FlutterMethodNotImplemented)
            }
        }
        #if DEBUG || OFFLINE_ACCEPTANCE_UI_TEST
        if ProcessInfo.processInfo.environment["OFFLINE_ACCEPTANCE_UI_TEST"] == "1" {
            offlineAcceptanceHost = OfflineAcceptanceTestHost(messenger: messenger)
        }
        #endif
    }
    
    func customStyle() {
        NavStyleManager.customDayStyle = CustomDayStyle()
        NavStyleManager.customNightStyle = CustomNightStyle()
    }
    
    private func configurePermissionChannel(messenger: FlutterBinaryMessenger) {
        let permissionChannel = FlutterMethodChannel(
            name: permissionChannelName,
            binaryMessenger: messenger
        )

        permissionChannel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else {
                result(false)
                return
            }

            switch call.method {
            case "requestLocationPermission":
                self.requestLocationPermission(result: result)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private func requestLocationPermission(result: @escaping FlutterResult) {
        let status = CLLocationManager.authorizationStatus()
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            result(true)
        case .restricted, .denied:
            result(false)
        case .notDetermined:
            if pendingPermissionResult != nil {
                result(
                    FlutterError(
                        code: "permission_request_in_progress",
                        message: "Location permission request is already in progress.",
                        details: nil
                    )
                )
                return
            }
            pendingPermissionResult = result
            let manager = CLLocationManager()
            manager.delegate = self
            locationManager = manager
            manager.requestWhenInUseAuthorization()
        @unknown default:
            result(false)
        }
    }

    @available(iOS 14.0, *)
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard let result = pendingPermissionResult else {
            return
        }
        let status = manager.authorizationStatus
        resolvePermissionResult(result: result, status: status)
    }

    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        guard let result = pendingPermissionResult else {
            return
        }
        resolvePermissionResult(result: result, status: status)
    }

    private func resolvePermissionResult(result: FlutterResult, status: CLAuthorizationStatus) {
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            result(true)
            pendingPermissionResult = nil
            locationManager = nil
        case .denied, .restricted:
            result(false)
            pendingPermissionResult = nil
            locationManager = nil
        case .notDetermined:
            break
        @unknown default:
            result(false)
            pendingPermissionResult = nil
            locationManager = nil
        }
    }
}
