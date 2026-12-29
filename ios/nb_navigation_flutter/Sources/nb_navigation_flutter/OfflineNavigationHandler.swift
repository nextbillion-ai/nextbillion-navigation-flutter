import Flutter
import Foundation
import Nbmap
import NbmapCoreNavigation
import UIKit

/// Page/subscription ownership belongs to Flutter; downloads belong to Navigation.
final class OfflineNavigationHandler: NSObject, FlutterPlugin, FlutterStreamHandler {
    private let registrar: FlutterPluginRegistrar
    private let methods: FlutterMethodChannel
    private let events: FlutterEventChannel
    private var sink: FlutterEventSink?
    private var progressEpoch = 0
    private var subscription: NBNavigation.OfflineProgressSubscription?
    private var pending: [UUID: FlutterResult] = [:]
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var pageId: String?
    private var closed = false
    private static weak var pageOwner: OfflineNavigationHandler?

    static func register(with registrar: FlutterPluginRegistrar) {
        let handler = OfflineNavigationHandler(registrar: registrar)
        registrar.addMethodCallDelegate(handler, channel: handler.methods)
        registrar.publish(handler)
    }

    private init(registrar: FlutterPluginRegistrar) {
        self.registrar = registrar
        methods = FlutterMethodChannel(name: "nb_navigation_flutter/offline", binaryMessenger: registrar.messenger())
        events = FlutterEventChannel(name: "nb_navigation_flutter/offline/events", binaryMessenger: registrar.messenger())
        super.init()
        events.setStreamHandler(self)
    }

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard !closed else { result(FlutterError(code: "DETACHED", message: "Flutter engine detached", details: nil)); return }
        let requestId = UUID()
        pending[requestId] = result
        tasks[requestId] = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let value = try await self.perform(call)
                self.finish(requestId, value)
            } catch {
                self.finish(requestId, NavigationBridgeError.flutterError(error))
            }
        }
    }

    private func finish(_ id: UUID, _ value: Any?) {
        tasks.removeValue(forKey: id)
        pending.removeValue(forKey: id)?(value)
    }

    @MainActor
    private func perform(_ call: FlutterMethodCall) async throws -> Any? {
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "configure":
            let mode: RouteMode
            switch args["routeMode"] as? String {
            case "onlineOnly": mode = .onlineOnly
            case "offlineOnly": mode = .offlineOnly
            case "onlinePreferred": mode = .onlinePreferred
            case "offlinePreferred": mode = .offlinePreferred
            case "smart": mode = .smart
            default: throw BridgeFailure("INVALID_ARGUMENT", "Unknown routeMode")
            }
            if args["networkPolicy"] as? String == "unmetered" {
                throw BridgeFailure("UNSUPPORTED_NETWORK_POLICY", "unmetered downloads are supported on Android only")
            }
            guard let policyName = args["networkPolicy"] as? String,
                  let policy = NBNavigation.OfflineDownloadNetworkPolicy(rawValue: policyName) else {
                throw BridgeFailure("INVALID_ARGUMENT", "Unknown networkPolicy")
            }
            // Preserve the SDK's map runtime configuration, including its CDN.
            NBNavigation.setRoutingConfig(RoutingConfig(mode: mode))
            NBNavigation.setDownloadNetworkPolicy(policy)
            return nil
        case "getConfiguration":
            let mode: String
            switch NBNavigation.getRoutingConfig().mode {
            case .onlineOnly: mode = "onlineOnly"
            case .offlineOnly: mode = "offlineOnly"
            case .onlinePreferred: mode = "onlinePreferred"
            case .offlinePreferred: mode = "offlinePreferred"
            case .smart: mode = "smart"
            }
            return ["routeMode": mode, "networkPolicy": NBNavigation.getDownloadNetworkPolicy().rawValue]
        case "isMapDownloadSupported":
            return !(NGLAccountManager.accessToken ?? "").isEmpty && NBNavigation.isOfflineMapDownloadSupported
        case "endDownloadPage":
            if pageId == args["pageId"] as? String { closePage() }
            return nil
        case "getCurrentOfflineDataSource":
            try requireAccount()
            return NBNavigation.currentOfflineDataSource.rawValue
        case "getDataEngineVersion":
            return NBNavigation.offlineDataEngineVersion()
        case "switchOfflineDataSource":
            try requireAccount()
            guard let raw = args["source"] as? String, let source = OfflineDataSource(rawValue: raw) else {
                throw BridgeFailure("INVALID_ARGUMENT", "Unknown offline provider")
            }
            let config = try Self.dataConfiguration(args)
            let previous = NBNavigation.currentOfflineDataSource
            defer {
                // A failed initialization can still leave the tile server switched.
                if previous != NBNavigation.currentOfflineDataSource || !NBNavigation.isOfflineInitialized {
                    closePage()
                    detachProgress()
                    sink?([])
                }
                attachProgress()
            }
            try await NBNavigation.switchOfflineDataSource(source, config: config)
            return nil
        case "initialize":
            try requireAccount()
            guard (NGLRegionalOffline.self as AnyClass).responds(to:
                NSSelectorFromString("configureWithMapsBaseUrl:ambientBaseUrl:catalogSources:")) else {
                throw BridgeFailure("UNSUPPORTED_MAPS_SDK",
                    "Navigation 4.3.0 requires an iOS Maps SDK that supports regional offline configuration.")
            }
            try await NBNavigation.initializeOffline(config: try Self.dataConfiguration(args))
            attachProgress()
            return nil
        case "shutdown":
            closePage()
            detachProgress()
            await NBNavigation.shutdownOffline()
            return nil
        default: break
        }
        let initializedMethods: Set<String> = ["listCountries", "syncRegions", "fetchRegions", "listInstalledMapRegions", "downloadRegion",
            "pauseRegion", "resumeRegion", "cancelRegion", "deleteRegion", "getPreviewStatus", "healthCheck",
            "getRegionBoundary", "beginDownloadPage", "refreshMapResources"]
        guard initializedMethods.contains(call.method) else { return FlutterMethodNotImplemented }
        try requireAccount()
        guard NBNavigation.isOfflineInitialized else {
            throw BridgeFailure("ENGINE_NOT_INITIALIZED", "Call NBNavigation.offline.initialize first")
        }
        switch call.method {
        case "listCountries":
            let catalog = try await NBNavigation.listOfflineCountries(syncMode: args["force"] as? Bool == true ? .force : .auto)
            return Self.countryCatalogMap(catalog)
        case "syncRegions":
            _ = try await NBNavigation.syncOfflineRegionList(syncMode: args["force"] as? Bool == true ? .force : .auto,
                                                            countries: try Self.countries(args))
            _ = try await NBNavigation.listOfflineMapCatalog()
            return nil
        case "fetchRegions":
            let selection: [String]
            if let countries = try Self.countries(args) {
                selection = countries
            } else {
                guard let country = args["country"] as? String,
                      !country.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw BridgeFailure("INVALID_ARGUMENT", "country must not be blank")
                }
                selection = [country.trimmingCharacters(in: .whitespacesAndNewlines)]
            }
            let result = await NBNavigation.fetchRegionLists(countries: selection)
            return [
                "regions": result.regionRows.map(Self.regionMap),
                "routingError": result.routeError as Any,
                "mapError": result.mapError as Any,
                "installedMapError": result.mapInstalledError as Any,
                "updatedAtMs": Self.milliseconds(result.updatedAt),
            ] as [String: Any]
        case "listInstalledMapRegions":
            return try await NBNavigation.listInstalledMapTileRegions().map { region in
                ["regionId": region.regionId, "name": region.displayName,
                 "totalBytes": region.totalBytes, "packageCount": region.packageCount,
                 "version": region.regionVersion as Any, "packagesComplete": region.allPackagesOk] as [String: Any]
            }
        case "downloadRegion", "pauseRegion", "resumeRegion", "cancelRegion", "deleteRegion":
            let id = try Self.regionId(args)
            let action: NBNavigation.OfflineRegionManageAction
            switch call.method {
            case "downloadRegion": action = .download
            case "pauseRegion": action = .pause
            case "resumeRegion": action = .resume
            case "cancelRegion": action = .cancel
            default: action = .delete
            }
            // Run both Navigation APIs independently so partial success is never
            // hidden by the first failing subsystem. The SDK owns both tasks.
            async let routing = Self.manage(kind: .routing, action: action, regionId: id)
            async let map = Self.manage(kind: .map, action: action, regionId: id)
            return await ["regionId": id, "routing": routing, "mapTiles": map] as [String: Any]
        case "getPreviewStatus":
            let status = try await NBNavigation.offlineMapPreviewStatus()
            return ["stylesReady": status.styleJsonCached, "previewBundleReady": status.previewBundleReady,
                    "spritesReady": status.spritesReady, "tileJsonReady": status.tileJsonReady]
        case "healthCheck":
            let health = try await NBNavigation.checkOfflineHealth()
            return ["state": health.state, "sdkVersion": health.sdkVersion,
                    "engineVersion": health.engineVersion, "datasetVersion": health.datasetVersion,
                    "schemaVersion": health.schemaVersion, "loadedTileCount": health.loadedTileCount,
                    "dataRoot": health.dataRoot] as [String: Any]
        case "getRegionBoundary":
            let id = try Self.regionId(args)
            do {
                return try await NBNavigation.getOfflineRegionBoundary(regionId: id,
                    fetchDetailIfMissing: false).geoJson
            } catch {
                // The native missing-detail error can be thrown before the
                // facade's empty-string fallback can fetch anything. Keep local
                // reads offline and explicitly warm detail only when requested.
                guard args["fetchIfMissing"] as? Bool != false,
                      NavigationBridgeError.flutterError(error).code == "OFFLINE_DATA_NOT_READY" else { throw error }
                _ = try await NBNavigation.fetchOfflineRegionDetailSummary(regionId: id)
                return try await NBNavigation.getOfflineRegionBoundary(regionId: id,
                    fetchDetailIfMissing: false).geoJson
            }
        case "beginDownloadPage":
            guard let id = args["pageId"] as? String, !id.isEmpty else {
                throw BridgeFailure("INVALID_ARGUMENT", "pageId is required")
            }
            guard let owner = registrar.viewController else {
                throw BridgeFailure("NO_ACTIVITY", "A view controller is required")
            }
            Self.pageOwner?.closePage()
            pageId = id
            Self.pageOwner = self
            NBNavigation.beginDownloadPageWithOwner(owner)
            return nil
        case "refreshMapResources":
            await withCheckedContinuation { continuation in
                NBNavigation.refreshOfflineMapEngineOnMapResume { continuation.resume() }
            }
            return nil
        default: return FlutterMethodNotImplemented
        }
    }

    private func requireAccount() throws {
        guard !(NGLAccountManager.accessToken ?? "").isEmpty else {
            throw BridgeFailure("NOT_INITIALIZED", "Initialize the NextBillion account first")
        }
    }

    static func countries(_ args: [String: Any]) throws -> [String]? {
        guard let value = args["countries"] else { return nil }
        guard let values = value as? [String], !values.isEmpty else {
            throw BridgeFailure("INVALID_ARGUMENT", "countries must be a nonempty string list")
        }
        let result = values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard result.allSatisfy({ !$0.isEmpty }) else {
            throw BridgeFailure("INVALID_ARGUMENT", "countries must not contain blank values")
        }
        return result
    }

    static func dataConfiguration(_ args: [String: Any]) throws -> OfflineInitializeConfig? {
        let keys = ["latestUrl", "dataRootUrl", "ambientVersion"]
        guard keys.contains(where: { args[$0] != nil }) else { return nil }
        var values: [String: String] = [:]
        for key in keys where args[key] != nil {
            guard let value = args[key] as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw BridgeFailure("INVALID_ARGUMENT", "\(key) must be a nonblank string")
            }
            values[key] = value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard (values["latestUrl"] != nil && values["dataRootUrl"] == nil && values["ambientVersion"] == nil)
                || (values["latestUrl"] == nil && values["dataRootUrl"] != nil && values["ambientVersion"] != nil) else {
            throw BridgeFailure("INVALID_ARGUMENT", "Set latestUrl or dataRootUrl with ambientVersion")
        }
        for key in ["latestUrl", "dataRootUrl"] where values[key] != nil {
            guard let url = URL(string: values[key]!), ["http", "https"].contains(url.scheme ?? ""),
                  !(url.host ?? "").isEmpty else {
                throw BridgeFailure("INVALID_ARGUMENT", "\(key) must be an absolute HTTP(S) URL")
            }
        }
        if let version = values["ambientVersion"],
           version.range(of: "^[A-Za-z0-9][A-Za-z0-9._-]*$", options: .regularExpression) == nil {
            throw BridgeFailure("INVALID_ARGUMENT", "ambientVersion must be a version identifier")
        }
        return OfflineInitializeConfig(offline: .init(dataRootUrl: values["dataRootUrl"],
            ambientVersion: values["ambientVersion"], latestUrl: values["latestUrl"]))
    }

    static func countryCatalogMap(_ catalog: OfflineCountryCatalog) -> [String: Any] {
        func dataInfo(_ info: OfflineCountryDataInfo) -> [String: Any] {
            ["version": info.version, "sizeBytes": info.sizeBytes, "itemCount": info.itemCount]
        }
        return ["updated": catalog.updated, "countries": catalog.countries.map { country -> [String: Any] in
            ["code": country.code, "iso2": country.iso2, "iso3": country.iso3, "name": country.name,
             "path": country.path, "adminLevel": country.adminLevel, "regionCount": country.regionCount,
             "routing": country.nav.map(dataInfo) as Any, "maps": country.maps.map(dataInfo) as Any,
             "dataset": country.dataset, "updated": country.updated]
        }]
    }

    static func regionId(_ args: [String: Any]) throws -> Int64 {
        guard let value = args["regionId"] as? NSNumber,
              CFGetTypeID(value) != CFBooleanGetTypeID(),
              value.doubleValue.isFinite,
              value.doubleValue == Double(value.int64Value),
              value.int64Value > 0, value.int64Value <= Int64(Int32.max) else {
            throw BridgeFailure("INVALID_ARGUMENT", "regionId must be a positive 32-bit integer")
        }
        return value.int64Value
    }

    @MainActor
    private static func manage(kind: NBNavigation.OfflineRegionKind,
                               action: NBNavigation.OfflineRegionManageAction,
                               regionId: Int64) async -> [String: Any] {
        do {
            let result = try await NBNavigation.manageOfflineRegion(kind: kind, action: action, regionId: regionId)
            return ["state": result.state, "errorCode": result.errorCode,
                    "message": result.message as Any, "updatedAtMs": milliseconds(result.updatedAt)]
        } catch {
            let failure = NavigationBridgeError.flutterError(error)
            let nativeCode = (error as? NavigationError).map { Int($0.numericCode) } ?? (error as NSError).code
            return ["state": "FAILED", "errorCode": nativeCode == 0 ? -1 : nativeCode,
                    "message": failure.message as Any, "code": failure.code,
                    "details": failure.details as Any]
        }
    }

    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        sink = events
        attachProgress()
        return nil
    }
    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        sink = nil
        detachProgress()
        return nil
    }
    private func detachProgress() {
        progressEpoch &+= 1
        subscription?.cancel()
        subscription = nil
    }
    private func attachProgress() {
        guard !closed, sink != nil, subscription == nil, NBNavigation.isOfflineInitialized else { return }
        let epoch = progressEpoch
        subscription = NBNavigation.observeOfflineRegionProgress { [weak self] rows in
            guard let self, !self.closed, epoch == self.progressEpoch else { return }
            self.sink?(rows.map(Self.progressMap))
        }
    }
    @MainActor
    private func closePage() {
        if Self.pageOwner === self {
            NBNavigation.endDownloadPage()
            Self.pageOwner = nil
        }
        pageId = nil
    }
    func detachFromEngine(for registrar: FlutterPluginRegistrar) {
        MainActor.assumeIsolated { closePage() }
        detachProgress()
        sink = nil
        closed = true
        let replies = Array(pending.values)
        pending.removeAll()
        // Detaching a Flutter engine must not cancel SDK-owned downloads.
        // In-flight native completions find no pending Flutter result below.
        tasks.removeAll()
        replies.forEach { $0(FlutterError(code: "DETACHED", message: "Flutter engine detached", details: nil)) }
        events.setStreamHandler(nil)
    }

    private static func milliseconds(_ date: Date) -> Int64 { Int64(date.timeIntervalSince1970 * 1_000) }
    private static func regionMap(_ row: NBNavigation.OfflineRegionListRow) -> [String: Any] {
        ["regionId": row.regionId, "name": row.displayName, "country": row.country as Any,
         "adminL1": row.adminL1 as Any, "adminL2": row.adminL2 as Any, "adminL3": row.adminL3 as Any,
         "catalogName": row.routeRegion?.name as Any, "adminLevel": row.routeRegion?.adminLevel as Any,
         "adminType": row.routeRegion?.adminType as Any, "source": row.routeRegion?.source as Any,
         "hasRouting": row.routeRegion != nil, "hasMapTiles": row.mapRegion != nil,
         "routingSizeBytes": row.routeSizeBytes as Any, "mapSizeBytes": row.mapSizeBytes as Any,
         "routingVersion": row.routeRegion?.version as Any, "mapVersion": row.mapRegion?.version as Any,
         "routingInstalled": row.routeRegion?.isDownloaded ?? false,
         "routingPartial": row.routeRegion?.isPartial ?? false,
         "routingUpdateAvailable": row.routeRegion?.updateAvailable ?? false,
         "mapUpdateAvailable": row.mapRegion?.updateAvailable ?? false,
         "routingTilesDone": row.routeRegion?.tilesDone as Any,
         "routingTilesTotal": row.routeRegion?.tilesTotal as Any]
    }
    static func progressMap(_ value: NBNavigation.OfflineRegionProgress) -> [String: Any] {
        ["regionId": value.regionId, "routing": value.routeNetwork.map(subtaskMap) as Any,
         "mapTiles": value.mapTile.map(subtaskMap) as Any, "overallState": value.overallState.rawValue,
         "overallPercent": value.overallPercent, "updatedAtMs": milliseconds(value.updatedAt)]
    }
    static func subtaskMap(_ value: NBNavigation.OfflineSubtaskProgress) -> [String: Any] {
        ["state": value.state.rawValue, "percent": value.percent,
         "downloaded": value.downloaded as Any, "total": value.total as Any,
         "message": value.message as Any, "error": value.error as Any]
    }
}

struct BridgeFailure: Error {
    let code: String
    let message: String
    init(_ code: String, _ message: String) { self.code = code; self.message = message }
}

enum NavigationBridgeError {
    /// Positive values retain HTTP status. Negative values are bridge-defined
    /// and stable across Android/iOS; Swift enum ordinals are never public codes.
    static func routeResponse(_ error: Error) -> [String: Any] {
        let failure = flutterError(error)
        let native = error as NSError
        var details = failure.details as? [String: Any] ?? [:]
        var code = failure.code
        var status: Int?
        var current: NSError? = native
        var visited = Set<ObjectIdentifier>()
        while let value = current, visited.insert(ObjectIdentifier(value)).inserted {
            if !value.navigationRestrictionViolations.isEmpty {
                details["restrictionViolations"] = value.navigationRestrictionViolations.map(NavigationRouteCodec.restrictionMap)
            }
            let underlying = flutterError(value)
            if underlying.code != "EXECUTION_FAILED" {
                code = underlying.code
                details.merge(underlying.details as? [String: Any] ?? [:]) { _, new in new }
            }
            // Some SDK routing providers use NBDirectionsErrorDomain for URL
            // failures while retaining the Foundation URL error number.
            if !(value is NavigationError) {
                switch value.code {
                case NSURLErrorTimedOut: code = "TIMEOUT"
                case NSURLErrorCancelled: code = "INTERRUPTED"
                case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
                     NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                     NSURLErrorDNSLookupFailed: code = "NETWORK_UNAVAILABLE"
                default: break
                }
            }
            if !(value is NavigationError), value.domain != NSURLErrorDomain,
               (400...599).contains(value.code) { status = value.code }
            current = value.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        if code == "OFFLINE_DATA_VERSION_MISMATCH" {
            status = nil
        } else if status != nil { code = "HTTP_ERROR" }
        details["recoverable"] = status.map { $0 >= 500 } ?? ["NETWORK_UNAVAILABLE", "TIMEOUT", "INTERRUPTED", "OFFLINE_DATA_NOT_READY"].contains(code)
        let codes = ["ENGINE_NOT_INITIALIZED": -1001, "OFFLINE_DATA_NOT_READY": -1002,
                     "OFFLINE_DATA_VERSION_MISMATCH": -1003, "INVALID_ARGUMENT": -1004,
                     "TIMEOUT": -1005, "INTERRUPTED": -1006, "NETWORK_UNAVAILABLE": -1007]
        details["code"] = code
        return ["message": failure.message ?? "Route request failed",
                "errorCode": status ?? codes[code] ?? -1, "errorDetails": details]
    }

    static func flutterError(_ error: Error) -> FlutterError {
        if let failure = error as? BridgeFailure {
            return FlutterError(code: failure.code, message: failure.message, details: ["recoverable": false])
        }
        let native = error as NSError
        let code: String
        switch error {
        case NavigationError.routeNotPossibleUnderRestrictions: code = "ROUTE_NOT_POSSIBLE_UNDER_RESTRICTIONS"
        case is OfflineEmissionClassError: code = "OFFLINE_EMISSION_CLASS"
        case NavigationError.engineNotInitialized: code = "ENGINE_NOT_INITIALIZED"
        case NavigationError.dataNotReady: code = "OFFLINE_DATA_NOT_READY"
        case NavigationError.dataVersionMismatch: code = "OFFLINE_DATA_VERSION_MISMATCH"
        case NavigationError.invalidConfig, NavigationError.invalidRequest: code = "INVALID_ARGUMENT"
        case NavigationError.timeout: code = "TIMEOUT"
        case NavigationError.interrupted, is CancellationError: code = "INTERRUPTED"
        case NavigationError.regionNotFound: code = "OFFLINE_REGION_NOT_FOUND"
        case NavigationError.regionAlreadyActive: code = "OFFLINE_REGION_ALREADY_ACTIVE"
        case NavigationError.regionNotDownloading: code = "OFFLINE_REGION_NOT_DOWNLOADING"
        case NavigationError.regionNotPaused: code = "OFFLINE_REGION_NOT_PAUSED"
        case NavigationError.regionDeleteFailed: code = "OFFLINE_REGION_DELETE_FAILED"
        case NavigationError.regionCancelFailed: code = "OFFLINE_REGION_CANCEL_FAILED"
        case NavigationError.regionInvalidState: code = "OFFLINE_REGION_INVALID_STATE"
        case NavigationError.internalError: code = "INTERNAL_ERROR"
        case NavigationError.insufficientMemory: code = "INSUFFICIENT_MEMORY"
        case NavigationError.unsupportedAction: code = "UNSUPPORTED_ACTION"
        case NavigationError.engineSuperseded: code = "INTERRUPTED"
        default:
            if native.domain == "com.valhalla.mobile.sdk" {
                // The C SDK sometimes returns NSError instead of the Swift
                // NavigationError wrapper. These are stable numeric SDK codes.
                code = [1: "INVALID_ARGUMENT", 2: "ENGINE_NOT_INITIALIZED", 3: "OFFLINE_DATA_NOT_READY",
                        4: "OFFLINE_DATA_VERSION_MISMATCH", 5: "UNSUPPORTED_ACTION", 6: "INVALID_ARGUMENT",
                        7: "EXECUTION_FAILED", 8: "TIMEOUT", 9: "INTERRUPTED", 10: "INTERNAL_ERROR",
                        11: "INSUFFICIENT_MEMORY", 12: "OFFLINE_REGION_NOT_FOUND", 13: "OFFLINE_REGION_ALREADY_ACTIVE",
                        14: "OFFLINE_REGION_NOT_DOWNLOADING", 15: "OFFLINE_REGION_NOT_PAUSED",
                        16: "OFFLINE_REGION_DELETE_FAILED", 17: "OFFLINE_REGION_CANCEL_FAILED",
                        18: "OFFLINE_REGION_INVALID_STATE", 23: "INTERRUPTED", 24: "ROUTE_NOT_POSSIBLE_UNDER_RESTRICTIONS"][native.code] ?? "EXECUTION_FAILED"
            } else if native.domain == NSURLErrorDomain {
                switch native.code {
                case NSURLErrorTimedOut: code = "TIMEOUT"
                case NSURLErrorCancelled: code = "INTERRUPTED"
                default: code = "NETWORK_UNAVAILABLE"
                }
            } else { code = "EXECUTION_FAILED" }
        }
        var details: [String: Any] = [
            "nativeCode": (error as? NavigationError).map { Int($0.numericCode) } ?? native.code,
            "nativeDomain": native.domain,
            "recoverable": ["NETWORK_UNAVAILABLE", "TIMEOUT", "INTERRUPTED", "OFFLINE_DATA_NOT_READY"].contains(code),
        ]
        if let navigation = error as? NavigationError {
            details["nativeErrorType"] = navigation.code
            switch navigation {
            case .routeNotPossibleUnderRestrictions(_, let value), .invalidConfig(_, let value), .dataVersionMismatch(_, let value),
                 .executionFailed(_, let value), .insufficientMemory(_, let value),
                 .regionNotFound(_, let value), .regionAlreadyActive(_, let value),
                 .regionNotDownloading(_, let value), .regionNotPaused(_, let value),
                 .regionDeleteFailed(_, let value), .regionCancelFailed(_, let value),
                 .regionInvalidState(_, let value): details["nativeDetails"] = value
            default: break
            }
        }
        return FlutterError(code: code, message: (error as? NavigationError)?.message ?? native.localizedDescription,
                            details: details)
    }
}
