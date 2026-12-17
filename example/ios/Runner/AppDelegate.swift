import UIKit
import Flutter
import CoreLocation
import nb_navigation_flutter
import NbmapCoreNavigation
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
        let settings = FlutterMethodChannel(name: "example/navigation_settings", binaryMessenger: messenger)
        settings.setMethodCallHandler { call, result in
            switch call.method {
            case "startLog":
                let available = !NbLogger.shared.isCSVLogging()
                if available { NbLogger.shared.startCSVSession() }
                result(available)
            case "stopLog":
                NbLogger.shared.stopCSVSession()
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
        let discovery = FlutterMethodChannel(name: "example/offline_discovery", binaryMessenger: messenger)
        discovery.setMethodCallHandler { call, result in
            switch call.method {
            case "offline/regionsAround", "offline/regionsAlongRoute":
                Self.discoverOfflineRegions(call, result: result)
            default: result(FlutterMethodNotImplemented)
            }
        }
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
    
    private static func discoverOfflineRegions(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any], let country = args["country"] as? String else {
            result(FlutterError(code: "INVALID_ARGUMENTS", message: "Select a country first.", details: nil))
            return
        }
        let options = OfflineCountyQueryOptions(supportedCountries: [country])
        Task { @MainActor in
            do {
                let catalog: OfflineRegionCatalog
                var coordinates: [[Double]] = []
                if call.method == "offline/regionsAlongRoute",
                   let json = args["request"] as? String,
                   let params = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
                   let origin = params["origin"] as? [Double], origin.count == 2,
                   let destination = params["destination"] as? [Double], destination.count == 2 {
                    let request = DiscoveryRouteOptions(coordinates: [
                        CLLocationCoordinate2D(latitude: origin[1], longitude: origin[0]),
                        CLLocationCoordinate2D(latitude: destination[1], longitude: destination[0])
                    ], profileIdentifier: .car)
                    request.shapeFormat = .polyline6
                    request.routeShapeResolution = .full
                    request.mapOption = .none
                    var config = NBNavigation.getRoutingConfig()
                    config.mode = .onlineOnly
                    let response = try await NBNavigation.fetchRoute(options: request, routingConfig: config)
                    guard let route = response.routes.first, let points = route.coordinates, points.count >= 2 else {
                        result(FlutterError(code: "NO_ROUTE", message: "No route was found.", details: nil))
                        return
                    }
                    coordinates = points.map { [$0.latitude, $0.longitude] }
                    catalog = try await NBNavigation.getCountiesAlongRoute(route: route, options: options)
                } else if let latitude = args["latitude"] as? Double,
                          let longitude = args["longitude"] as? Double,
                          let radius = args["radiusMeters"] as? Double {
                    catalog = try await NBNavigation.getCountiesInRadius(
                        latitude: latitude, longitude: longitude, radiusMeters: radius, options: options)
                } else {
                    result(FlutterError(code: "INVALID_ARGUMENTS", message: "Select an area or a route.", details: nil))
                    return
                }
                let rows = catalog.leaves.map {
                    ["regionId": $0.regionId, "name": $0.displayName, "routingSizeBytes": $0.totalSizeBytes] as [String: Any]
                }
                result(["regions": rows, "coordinates": coordinates])
            } catch {
                result(FlutterError(code: "REGION_DISCOVERY_FAILED", message: error.localizedDescription, details: nil))
            }
        }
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

private final class DiscoveryRouteOptions: NavigationRouteOptions {
    override var accessToken: String { NGLAccountManager.accessToken ?? "" }
    override var apiKeyHeaderName: String? { NGLAccountManager.apiKeyHeaderName }
    override var apiEndpoint: URL {
        URL(string: RoutingApiUtils.shared().baseUri) ?? super.apiEndpoint
    }
}
