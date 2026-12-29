import Flutter
import Foundation
import CoreLocation
import NbmapCoreNavigation
import NbmapNavigation
import UIKit
@testable import nb_navigation_flutter

/// Standalone simulator checks using the built plugin and actual SDK binaries.
/// No API key, network access, or downloaded regions are required.
@main
struct NavigationRegressionTests {
    @MainActor
    static func main() throws {
        precondition(Convert.speedViewStyle(from: nil) == .circle)
        precondition(Convert.speedViewStyle(from: [:]) == .circle)
        precondition(Convert.speedViewStyle(from: ["speedometerStyle": "circle"]) == .circle)
        precondition(Convert.speedViewStyle(from: ["speedometerStyle": "future"]) == .circle)
        precondition(Convert.speedViewStyle(from: ["speedometerStyle": "square", "showSpeedometer": false]) == .square)
        print("PASS: speedometer style is independent of visibility and defaults to circle")
        let options = Convert.convertRouteRequestParams(arguments: """
        {"origin":[-120.2,38.5],"destination":[-120.95,40.7],"geometry":"polyline"}
        """)!
        let json = """
        {"distance":1000,"duration":100,"geometry":"_p~iF~ps|U_ulLnnqC",
         "_nbFlutterGuidanceReady":true,"legs":[{"distance":{"value":1000},
         "duration":{"value":100},"steps":[{"distance":{"value":1000},
         "duration":{"value":100},"geometry":"_p~iF~ps|U_ulLnnqC",
         "maneuver":{"maneuver_type":"depart","coordinate":{"latitude":38.5,"longitude":-120.2}},
         "intersections":[{"location":{"latitude":38.5,"longitude":-120.2},
         "bearings":[0.5,90.25,180.75],"entry":[true,true,true],"intersection_in":1,"intersection_out":2}],
         "bannerInstructions":[{"distanceAlongGeometry":100,"primary":{"type":"turn","components":[
         {"type":"icon","imageURL":"https://example.test/sign@3x.png?key=a","label":"A1","abbr":"A","abbr_priority":2}]},
         "sub":{"components":[{"type":"lane","directions":["left","straight"],"active":true}]}}]}]}]}
        """
        let original = Convert.modifyRoute(routeOptions: options, routeJson: json)!
        // The offline engine returns polyline6 even for a polyline request.
        let offlineOptions = options.copy() as! NBNavRouteOptions
        offlineOptions.shapeFormat = .polyline6
        let offlineJson = json.replacingOccurrences(of: "_p~iF~ps|U_ulLnnqC", with: "_izlhA~rlgdF_{geC~ywl@")
        let offline = Convert.modifyRoute(routeOptions: offlineOptions, routeJson: offlineJson)!
        let cached = try NavigationRouteCodec.encode(offline)
        let payload = Convert.jsonStringToDictionary(cached)
        precondition(payload["geometry_precision"] as? Int == 6)
        precondition((payload["routeOptions"] as? [String: Any])?["geometry"] as? String == "polyline6")
        let restoredOffline = Convert.modifyRoute(routeOptions: options, routeJson: cached)!
        precondition(options.shapeFormat == .polyline)
        precondition(restoredOffline.routeOptions.shapeFormat == .polyline6)
        precondition(restoredOffline.coordinates!.first!.latitude == 38.5)
        precondition(abs(restoredOffline.legs[0].steps[0].coordinates!.last!.longitude + 120.95) < 1e-6)
        print("PASS: cached offline route and step precision override the original request independently")
        let encoded = try NavigationRouteCodec.encode(original)
        precondition(Convert.jsonStringToDictionary(encoded)["geometry_precision"] as? Int == 5)
        let decoded = Convert.modifyRoute(routeOptions: options, routeJson: encoded)!
        let step = decoded.legs[0].steps[0]
        let intersection = step.intersections![0]
        precondition(intersection.approachIndex == 1 && intersection.outletIndex == 2)
        precondition(intersection.headings == [0.5, 90.25, 180.75])
        let banner = step.instructionsDisplayedAlongStep![0]
        let component = banner.primaryInstruction!.components[0] as! VisualInstructionComponent
        precondition(component.imageURL?.absoluteString == "https://example.test/sign@3x.png?key=a")
        precondition(component.abbreviationPriority == 2 && component.label == "A1")
        let lane = banner.tertiaryInstruction!.components[0] as! LaneIndicationComponent
        precondition(lane.isUsable && lane.indications.contains(.left) && lane.indications.contains(.straightAhead))

        let roadJson = json.replacingOccurrences(of: "\"maneuver_type\":\"depart\"", with: "\"maneuver_type\":\"roundabout\"")
            .replacingOccurrences(of: "\"maneuver\":{", with: "\"name\":\"Exit Road\",\"rotary_name\":\"Test Circle\",\"ref\":\"R1\",\"destinations\":\"D1: Town\",\"exits\":\"7A\",\"pronunciation\":\"exit\",\"rotary_pronunciation\":\"circle\",\"maneuver\":{")
        let fused = Convert.modifyRoute(routeOptions: options, routeJson: roadJson)!
        fused.json = nil
        let restored = Convert.modifyRoute(routeOptions: options, routeJson: try NavigationRouteCodec.encode(fused))!.legs[0].steps[0]
        precondition(restored.names == ["Test Circle"] && restored.exitNames == ["Exit Road"])
        precondition(restored.codes == ["R1"] && restored.exitCodes == ["7A"])
        precondition(restored.destinationCodes == ["D1"] && restored.destinations == ["Town"])
        precondition(restored.phoneticNames == ["circle"] && restored.phoneticExitNames == ["exit"])
        let legacyReference = Convert.modifyRoute(routeOptions: options,
            routeJson: roadJson.replacingOccurrences(of: "\"ref\":\"R1\"", with: "\"reference\":\"R1\""))!
        let restoredReference = Convert.modifyRoute(routeOptions: options,
            routeJson: try NavigationRouteCodec.encode(legacyReference))!
        precondition(restoredReference.legs[0].steps[0].codes == ["R1"])
        let clearedReference = Convert.modifyRoute(routeOptions: options,
            routeJson: roadJson.replacingOccurrences(of: "\"ref\":\"R1\"", with: "\"ref\":null,\"reference\":null"))!
        let clearedOutput = Convert.jsonStringToDictionary(try NavigationRouteCodec.encode(clearedReference))
        let clearedStep = ((clearedOutput["legs"] as! [[String: Any]])[0]["steps"] as! [[String: Any]])[0]
        precondition(clearedStep["ref"] == nil && clearedStep["reference"] == nil)
        print("PASS: fused routes without original JSON preserve road, exit and roundabout metadata")

        let invalid = Convert.modifyRoute(routeOptions: options,
            routeJson: json.replacingOccurrences(of: "\"intersection_out\":2", with: "\"intersection_out\":99"))!
        let safe = Convert.modifyRoute(routeOptions: options, routeJson: try NavigationRouteCodec.encode(invalid))!
        precondition(safe.legs[0].steps[0].intersections![0].outletIndex == -1)
        print("PASS: native route round trip preserves lanes, images and bounded intersection indices")

        for (error, code, number): (Error, String, Int) in [
            (NavigationError.engineNotInitialized(message: "engine"), "ENGINE_NOT_INITIALIZED", -1001),
            (NavigationError.dataNotReady(message: "data"), "OFFLINE_DATA_NOT_READY", -1002),
            (NavigationError.dataVersionMismatch(message: "version", details: nil), "OFFLINE_DATA_VERSION_MISMATCH", -1003),
            (NavigationError.invalidRequest(message: "invalid"), "INVALID_ARGUMENT", -1004),
            (NavigationError.timeout(message: "timeout"), "TIMEOUT", -1005),
            (NavigationError.interrupted(message: "cancel"), "INTERRUPTED", -1006),
            (URLError(.notConnectedToInternet), "NETWORK_UNAVAILABLE", -1007),
            (URLError(.timedOut), "TIMEOUT", -1005),
            (URLError(.cancelled), "INTERRUPTED", -1006),
            (CancellationError(), "INTERRUPTED", -1006),
            (NSError(domain: "NBDirectionsErrorDomain", code: 401, userInfo: [NSLocalizedDescriptionKey: "Invalid key"]), "HTTP_ERROR", 401),
        ] {
            let response = NavigationBridgeError.routeResponse(error)
            precondition(response["errorCode"] as? Int == number)
            precondition((response["errorDetails"] as? [String: Any])?["code"] as? String == code)
        }
        print("PASS: HTTP status and common offline error codes agree with Android")

        let errors: [(NavigationError, String)] = [
            (.invalidConfig(message: "bad", details: nil), "INVALID_ARGUMENT"),
            (.unsupportedAction(message: "bad"), "UNSUPPORTED_ACTION"),
            (.executionFailed(message: "bad", details: nil), "EXECUTION_FAILED"),
            (.internalError(message: "bad"), "INTERNAL_ERROR"),
            (.insufficientMemory(message: "bad", details: nil), "INSUFFICIENT_MEMORY"),
            (.regionNotFound(message: "bad", details: nil), "OFFLINE_REGION_NOT_FOUND"),
            (.regionAlreadyActive(message: "bad", details: nil), "OFFLINE_REGION_ALREADY_ACTIVE"),
            (.regionNotDownloading(message: "bad", details: nil), "OFFLINE_REGION_NOT_DOWNLOADING"),
            (.regionNotPaused(message: "bad", details: nil), "OFFLINE_REGION_NOT_PAUSED"),
            (.regionDeleteFailed(message: "bad", details: nil), "OFFLINE_REGION_DELETE_FAILED"),
            (.regionCancelFailed(message: "bad", details: nil), "OFFLINE_REGION_CANCEL_FAILED"),
            (.regionInvalidState(message: "bad", details: nil), "OFFLINE_REGION_INVALID_STATE"),
            (.engineSuperseded(message: "bad"), "INTERRUPTED"),
        ]
        for (error, code) in errors {
            let value = NavigationBridgeError.flutterError(error)
            precondition(value.code == code)
            precondition((value.details as! [String: Any])["nativeCode"] as? Int == Int(error.numericCode))
        }
        let wrapped = NSError(domain: "NBDirectionsErrorDomain", code: -1, userInfo: [NSUnderlyingErrorKey: NavigationError.dataNotReady(message: "not installed")])
        precondition(NavigationBridgeError.routeResponse(wrapped)["errorCode"] as? Int == -1002)
        print("PASS: all NavigationError cases retain their stable native code, including wrapped offline errors")
        for (number, code) in [(3, "OFFLINE_DATA_NOT_READY"), (8, "TIMEOUT"), (14, "OFFLINE_REGION_NOT_DOWNLOADING")] {
            precondition(NavigationBridgeError.flutterError(NSError(domain: "com.valhalla.mobile.sdk", code: number)).code == code)
        }

        let unsetTruck = Convert.convertRouteRequestParams(arguments: """
        {"origin":[-120.2,38.5],"destination":[-120.95,40.7],"mode":"truck"}
        """)!
        precondition(Convert.convertRouteOptionsToMap(routeOptions: unsetTruck)["truckWeight"] == nil)
        precondition(Convert.convertRouteOptionsToMap(routeOptions: unsetTruck)["truckSize"] == nil)
        print("PASS: unset native truck weight is absent in exported Dart options")

        for value: Any in [true, 5.5, 0, -1, Int64.max, "5"] {
            do { _ = try OfflineNavigationHandler.regionId(["regionId": value]); preconditionFailure("Invalid ID accepted") }
            catch { precondition(NavigationBridgeError.flutterError(error).code == "INVALID_ARGUMENT") }
        }
        for value: Any in [1, Int32.max, 5.0] {
            let id = try OfflineNavigationHandler.regionId(["regionId": value])
            precondition(id > 0)
        }
        let codec = FlutterStandardMessageCodec.sharedInstance()
        let upgraded = Convert.convertRouteRequestParams(arguments: """
        {"origin":[-120.2,38.5],"destination":[-120.95,40.7],"geometry":"polyline","mode":"truck","truckAxleCount":6,"fuelType":"lng","tunnelRestrictionCode":"B|D","emissionClasses":["euro5","euro6"],"honorRestrictions":true,"hazmatType":["gas","flammable_liquid","toxic"],"roadInfo":["toll_distance","toll_cost","toll_info","hazard","fixed_speed_camera","toll"],"language":"zh-Hant-TW"}
        """)!
        let upgradedMap = codec.decode(codec.encode(Convert.convertRouteOptionsToMap(routeOptions: upgraded))) as! [String: Any]
        precondition(upgradedMap["fuelType"] as? String == "lng")
        precondition(upgradedMap["tunnelRestrictionCode"] as? String == "B|D")
        precondition(upgradedMap["truckAxleCount"] as? Int == 6)
        precondition(upgradedMap["honorRestrictions"] as? Bool == true)
        precondition(upgradedMap["emissionClasses"] as? [String] == ["euro5", "euro6"])
        precondition(Set(upgradedMap["hazmatType"] as! [String]) == Set(["gas", "flammable_liquid", "toxic"]))
        precondition(upgradedMap["roadInfo"] as? [String] == ["toll_distance", "toll_cost", "toll_info", "hazard", "fixed_speed_camera", "toll"])
        precondition(upgradedMap["language"] as? String == "zh-Hant-TW")
        print("PASS: new truck, emission, restriction, multi-hazmat and toll options survive Flutter codec")

        func encodedRoadInfo(_ fields: [String: Any]) throws -> [String: Any] {
            var raw = Convert.jsonStringToDictionary(json)
            raw["road_info"] = fields
            let payload = try JSONSerialization.data(withJSONObject: raw)
            let route = Convert.modifyRoute(routeOptions: options,
                routeJson: String(decoding: payload, as: UTF8.self))!
            return Convert.jsonStringToDictionary(try NavigationRouteCodec.encode(route))["road_info"] as! [String: Any]
        }
        let speedOnly = try encodedRoadInfo(["max_speed": [["offset": 0, "length": 1, "value": 50]]])
        precondition(speedOnly["toll_info"] == nil && speedOnly["truck_route"] == nil)
        let emptyLocations = try encodedRoadInfo(["toll_distance": 0, "toll_info": []])
        precondition((emptyLocations["toll_info"] as? [Any])?.isEmpty == true)
        let partial = try encodedRoadInfo([
            "toll_distance": 550,
            "toll_cost": ["maximum_toll_cost": 6.15, "currency": "USD"],
            "toll_info": [["name": "Exit", "latitude": 0], ["name": "Gate", "latitude": 1, "longitude": 2]]
        ])
        let partialCost = partial["toll_cost"] as! [String: Any]
        precondition(partialCost["minimum_toll_cost"] == nil && partialCost["maximum_toll_cost"] as? Double == 6.15)
        let places = partial["toll_info"] as! [[String: Any]]
        precondition(places.count == 2 && places[0]["longitude"] == nil)
        print("PASS: missing, empty and partial road information remain distinct")

        let laneJSON = json.replacingOccurrences(of: #""entry":[true,true,true]"#,
            with: #""entry":[true],"lanes":[{"valid":true,"indications":["left"],"active":true,"valid_indication":"left"}]"#)
        let laneRoute = Convert.modifyRoute(routeOptions: options, routeJson: laneJSON)!
        let laneOutput = Convert.jsonStringToDictionary(try NavigationRouteCodec.encode(laneRoute))
        let laneLeg = (laneOutput["legs"] as! [[String: Any]])[0]
        let laneStep = (laneLeg["steps"] as! [[String: Any]])[0]
        let junction = (laneStep["intersections"] as! [[String: Any]])[0]
        let laneData = (junction["lanes"] as! [[String: Any]])[0]
        precondition(laneData["active"] as? Bool == true && laneData["valid_indication"] as? String == "left")
        precondition(junction["entry"] as? [Bool] == [true])

        let primaryOptions = #"{"origin":[-120.2,38.5],"destination":[-120.95,40.7],"geometry":"polyline","roadInfo":["max_speed"]}"#
        let alternativeOptions = primaryOptions.replacingOccurrences(of: "max_speed", with: "toll_cost")
        var alternativeJSON = Convert.jsonStringToDictionary(json)
        alternativeJSON["routeOptions"] = Convert.jsonStringToDictionary(alternativeOptions)
        let alternativeText = String(decoding: try JSONSerialization.data(withJSONObject: alternativeJSON), as: UTF8.self)
        let launched = Convert.convertNavigationRoutes(arguments: ["routeOptions": primaryOptions,
            "launcherConfig": ["route": json, "routes": [json, alternativeText]]])
        precondition(launched.0.count == 2)
        precondition(launched.0[0].routeOptions.roadInfo.map { $0.rawValue } == ["max_speed"])
        precondition(launched.0[1].routeOptions.roadInfo.map { $0.rawValue } == ["toll_cost"])

        var extras = Convert.jsonStringToDictionary(json)
        extras["road_info"] = ["toll_distance": 0,
                               "hazard": [["offset": 0, "latitude": 38.5, "longitude": -120.2, "value": "curve"]],
                               "fixed_speed_camera": [],
                               "toll": [["offset": 0, "length": 2, "value": "hgv"]], "toll_cost": ["minimum_toll_cost": 1.5, "maximum_toll_cost": 2.5, "currency": "USD"],
                               "toll_info": [["name": "Gate", "latitude": 38.5, "longitude": -120.2]]]
        extras["restriction_violations"] = [["type": "height", "limit": 0, "vehicle_value": 4.5, "offset": 0]]
        let extrasRoute = Convert.modifyRoute(routeOptions: options,
            routeJson: String(decoding: try JSONSerialization.data(withJSONObject: extras), as: UTF8.self))!
        extrasRoute.json = nil
        let extrasMap = Convert.jsonStringToDictionary(try NavigationRouteCodec.encode(extrasRoute))
        let tolls = extrasMap["road_info"] as! [String: Any]
        precondition((tolls["hazard"] as! [[String: Any]])[0]["value"] as? String == "curve")
        precondition((tolls["fixed_speed_camera"] as! [Any]).isEmpty)
        precondition((tolls["toll"] as! [[String: Any]])[0]["value"] as? String == "hgv")
        let noPath = NavigationError.routeNotPossibleUnderRestrictions(message: "restricted", details: "{}")
        precondition(NavigationBridgeError.flutterError(noPath).code == "ROUTE_NOT_POSSIBLE_UNDER_RESTRICTIONS")
        precondition(NavigationBridgeError.flutterError(OfflineEmissionClassError()).code == "OFFLINE_EMISSION_CLASS")
        precondition(tolls["toll_distance"] as? Int == 0)
        precondition((tolls["toll_cost"] as! [String: Any])["currency"] as? String == "USD")
        precondition((tolls["toll_info"] as! [[String: Any]]).count == 1)
        let violations = extrasMap["restriction_violations"] as! [[String: Any]]
        precondition(violations.count == 1 && violations[0]["offset"] as? Int == 0)
        let restrictionError = NSError(domain: "NBDirectionsErrorDomain", code: 422,
            userInfo: [NBDirectionsRestrictionViolationsKey: extrasRoute.restrictionViolations])
        let errorMap = NavigationBridgeError.routeResponse(restrictionError)["errorDetails"] as! [String: Any]
        precondition((errorMap["restrictionViolations"] as! [[String: Any]]).count == 1)
        print("PASS: fused routes and API failures retain tolls and restriction records without raw JSON")

        let defaultConfig = try OfflineNavigationHandler.dataConfiguration([:])
        precondition(defaultConfig == nil)
        let fixedConfig = try OfflineNavigationHandler.dataConfiguration(["dataRootUrl": "https://example.test/release", "ambientVersion": "1.0.1"])!
        precondition(fixedConfig.offline.latestUrl == nil && fixedConfig.offline.ambientVersion == "1.0.1")
        for invalid: [String: Any] in [["latestUrl": true], ["latestUrl": "/relative"],
            ["dataRootUrl": "https://example.test"], ["ambientVersion": "1.0.1"],
            ["latestUrl": "https://example.test/latest.json", "ambientVersion": "1.0.1"]] {
            do { _ = try OfflineNavigationHandler.dataConfiguration(invalid); preconditionFailure("Invalid data source accepted") }
            catch { precondition(NavigationBridgeError.flutterError(error).code == "INVALID_ARGUMENT") }
        }
        for invalid: Any in [[], [true], ["bel", ""], "bel"] {
            do { _ = try OfflineNavigationHandler.countries(["countries": invalid]); preconditionFailure("Invalid countries accepted") }
            catch { precondition(NavigationBridgeError.flutterError(error).code == "INVALID_ARGUMENT") }
        }
        let countryCatalog = OfflineCountryCatalog(updated: "2026-11-19", countries: [
            OfflineCountry(code: "bel", name: "Belgium", path: "bel/",
                nav: OfflineCountryDataInfo(version: "r1", sizeBytes: 5_000_000_000, itemCount: 3))])
        let countryWire = codec.decode(codec.encode(OfflineNavigationHandler.countryCatalogMap(countryCatalog))) as! [String: Any]
        let country = (countryWire["countries"] as! [[String: Any]])[0]
        precondition((country["routing"] as! [String: Any])["sizeBytes"] as? Int64 == 5_000_000_000)
        precondition(country["maps"] is NSNull)
        print("PASS: country catalogs preserve 64-bit counters; malformed data sources and selections fail safely")
        for state in [NBNavigation.OfflineTaskState.notStarted, .queued, .running, .paused, .partial, .failed, .completed] {
            let task = NBNavigation.OfflineSubtaskProgress(state: state, percent: 150)
            let wire = codec.decode(codec.encode(OfflineNavigationHandler.subtaskMap(task))) as! [String: Any]
            precondition(wire["state"] as? String == state.rawValue)
            precondition(wire["percent"] as? Int == 100)
            precondition(wire["downloaded"] is NSNull && wire["total"] is NSNull)
        }
        let emptyProgress = NBNavigation.OfflineRegionProgress(regionId: Int64(Int32.max), routeNetwork: nil, mapTile: nil, overallState: .notStarted, overallPercent: -5)
        let wireProgress = codec.decode(codec.encode(OfflineNavigationHandler.progressMap(emptyProgress))) as! [String: Any]
        precondition(wireProgress["routing"] is NSNull && wireProgress["mapTiles"] is NSNull)
        precondition(wireProgress["overallPercent"] as? Int == 0)
        print("PASS: native ID boundaries, all progress states, clamping and nulls use Flutter's actual message codec")

        precondition(NavigationRouteCodec.destinationText(nil, codes: ["A", "B"]) == nil)
        precondition(NavigationRouteCodec.destinationText(["X", "Y"], codes: ["A", "B"]) == "A,B: X,Y")
        precondition(NavigationRouteCodec.destinationText(["X", "Y"], codes: nil) == "X,Y")
        print("PASS: destinations preserve guide codes without inventing missing destinations")

        precondition(NavigationRouteCodec.polyline([], precision: 1e6).isEmpty)
        let tinyNegative = CLLocationCoordinate2D(latitude: -0.000001, longitude: -0.000001)
        let tinyPositive = CLLocationCoordinate2D(latitude: 0.000001, longitude: 0.000001)
        precondition(NavigationRouteCodec.polyline([tinyNegative], precision: 1e6) == "@@")
        precondition(NavigationRouteCodec.polyline([tinyNegative, tinyPositive], precision: 1e6) == "@@CC")
        precondition(NavigationRouteCodec.polyline([tinyNegative, tinyPositive], precision: 1e5) == "????")
        print("PASS: empty, single negative point and crossing-zero polylines match known precision vectors")

        for format in [RouteShapeFormat.polyline, .polyline6] {
            fused.routeOptions.shapeFormat = format
            let first = try NavigationRouteCodec.encode(fused)
            let decoded = Convert.modifyRoute(routeOptions: fused.routeOptions as! NBNavRouteOptions, routeJson: first)!
            let before = fused.coordinates!, after = decoded.coordinates!
            precondition(before.count == after.count)
            for (a, b) in zip(before, after) {
                precondition(abs(a.latitude - b.latitude) < 0.00001 && abs(a.longitude - b.longitude) < 0.00001)
            }
            let second = try NavigationRouteCodec.encode(decoded)
            precondition(NSDictionary(dictionary: Convert.jsonStringToDictionary(first)).isEqual(to: Convert.jsonStringToDictionary(second)), "Codec must be idempotent")
        }
        print("PASS: polyline/polyline6 coordinates and guidance survive repeated codec round trips")

        for point: Any in [[], [1], [1, 2, 3], [true, 2], ["1", 2], [181, 0], [0, 91], [Double.nan, 0], [0, Double.infinity]] {
            precondition(Convert.convertWayPoint(point: point) == nil)
        }
        precondition(Convert.convertWayPoint(point: [0, 0]) != nil)
        precondition(Convert.convertWayPoint(point: [-180.0, -90.0]) != nil)
        for changed: [String: Any] in [
            ["origin": []], ["destination": [1]], ["waypoints": ["invalid"]],
            ["waypoints": [[1]]], ["waypoints": "invalid"], ["geometry": "unknown"],
            ["geometry": true], ["origin": [true, 0]], ["origin": NSNull()],
            ["truckAxleCount": true], ["truckAxleCount": 6.5], ["honorRestrictions": 1],
            ["emissionClasses": ["euro6", true]]
        ] {
            var value: [String: Any] = ["origin": [-120.2, 38.5], "destination": [-120.95, 40.7]]
            value.merge(changed) { _, new in new }
            let text = String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
            precondition(Convert.convertRouteRequestParams(arguments: text) == nil)
            var reply: [String: Any]?
            RouteFetcherHandler().handleMethodCallResult(call: FlutterMethodCall(methodName: MethodID.NAVIGATION_FETCH_ROUTE, arguments: text)) {
                reply = $0 as? [String: Any]
            }
            precondition(reply?["errorCode"] as? Int == -1004)
        }
        print("PASS: malformed coordinates, waypoint types and geometry options return INVALID_ARGUMENT without trapping")
        for duration in [Double.nan, Double.infinity, -Double.infinity] {
            var formatted: String?
            RouteFetcherHandler().handleMethodCallResult(call: FlutterMethodCall(
                methodName: MethodID.NAVIGATION_GET_FORMATTED_ROUTE_DURATION, arguments: ["duration": duration])) {
                formatted = $0 as? String
            }
            precondition(formatted == "")
            var received = false
            RouteFetcherHandler().handleMethodCallResult(call: FlutterMethodCall(
                methodName: MethodID.NAVIGATION_CAPTURE_ROUTE_DURATION_SYMBOL,
                arguments: ["duration": duration, "isPrimaryRoute": true])) {
                precondition($0 == nil); received = true
            }
            precondition(received)
        }
        print("PASS: nonfinite durations never reach Foundation formatting or native symbol rendering")

        for approaches in [[], ["curb", "unrestricted", "curb"]] {
            let request: [String: Any] = [
                "origin": [-77.1, 38.8], "destination": [-77.2, 38.9],
                "waypoints": [[-77.12, 38.82], [-77.14, 38.84]],
                "approaches": approaches
            ]
            let text = String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
            let input = Convert.convertRouteRequestParams(arguments: text)!
            let expected = approaches.isEmpty ? [true, true, true, true] : [true, false, true, false]
            precondition(input.waypoints.map { $0.allowsArrivingOnOppositeSide } == expected)
            let output = Convert.convertRouteOptionsToMap(routeOptions: input)
            precondition((output["approaches"] as? [String] ?? []) == approaches)
        }
        print("PASS: approaches apply to intermediate stops and destination in order, excluding the origin")

        for count in 0...3 {
            let input = Convert.convertRouteRequestParams(arguments: """
            {"origin":[-77.1,38.8],"destination":[-77.2,38.9],"alternatives":\(count > 0),"altCount":\(count)}
            """)!
            precondition(input.includesAlternativeRoutes == (count > 0))
            precondition(input.alternativeCount == (count == 0 ? options.alternativeCount : count))
            let output = codec.decode(codec.encode(Convert.convertRouteOptionsToMap(routeOptions: input))) as! [String: Any]
            precondition(output["alternatives"] as? Bool == (count > 0))
            precondition(output["altCount"] as? Int == count)
        }
        for count: Any? in [nil, NSNull(), -1, 4] {
            var request: [String: Any] = [
                "origin": [-77.1, 38.8], "destination": [-77.2, 38.9], "alternatives": true
            ]
            request["altCount"] = count
            let text = String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)
            let input = Convert.convertRouteRequestParams(arguments: text)!
            precondition(input.includesAlternativeRoutes && input.alternativeCount == options.alternativeCount)
        }
        print("PASS: alternative counts round-trip through Flutter and preserve the SDK default when unset or invalid")

        for name in ["fast", "none", "flexible"] {
            let text = "{\"origin\":[-120.2,38.5],\"destination\":[-120.95,40.7],\"option\":\"\(name)\"}"
            let input = Convert.convertRouteRequestParams(arguments: text)!
            let output = codec.decode(codec.encode(Convert.convertRouteOptionsToMap(routeOptions: input))) as! [String: Any]
            precondition(output["option"] as? String == (name == "flexible" ? "flexible" : "fast"))
            let restored = Convert.convertRouteRequestParams(arguments: String(decoding: try JSONSerialization.data(withJSONObject: output), as: UTF8.self))!
            precondition(restored.mapOption == input.mapOption)
        }
        print("PASS: fast/flexible providers and legacy none options survive the real Flutter message codec")

        for bad: Any in [NSNull(), 12, "_", "?", "\u{0080}", "\u{0000}", String(repeating: "~", count: 12)] {
            for isStep in [false, true] {
                var value = Convert.jsonStringToDictionary(json)
                if isStep {
                    var legs = value["legs"] as! [[String: Any]]
                    var steps = legs[0]["steps"] as! [[String: Any]]
                    steps[0]["geometry"] = bad
                    legs[0]["steps"] = steps
                    value["legs"] = legs
                } else { value["geometry"] = bad }
                let text = String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
                // Missing step geometry is supported by the SDK; malformed
                // non-null step geometry and missing root geometry are not.
                if isStep && bad is NSNull { continue }
                precondition(Convert.modifyRoute(routeOptions: options, routeJson: text) == nil)
            }
        }
        for format in [RouteShapeFormat.polyline, .polyline6] {
            let precision = format == .polyline ? 1e5 : 1e6
            let limits = [CLLocationCoordinate2D(latitude: -90, longitude: -180), CLLocationCoordinate2D(latitude: 90, longitude: 180)]
            precondition(NavigationRouteCodec.validGeometry(NavigationRouteCodec.polyline(limits, precision: precision), format: format, minimumPoints: 2))
            let outside = [CLLocationCoordinate2D(latitude: 91, longitude: 0)]
            precondition(!NavigationRouteCodec.validGeometry(NavigationRouteCodec.polyline(outside, precision: precision), format: format))
            precondition(NavigationRouteCodec.validGeometry("", format: format))
            precondition(!NavigationRouteCodec.validGeometry("", format: format, minimumPoints: 2))
        }
        print("PASS: truncated, non-ASCII, oversized and out-of-range root/step polylines are rejected safely")

        let invalidRoute = "{\"geometry\":\"_\",\"legs\":[]}"
        let validOptions = "{\"origin\":[-120.2,38.5],\"destination\":[-120.95,40.7]}"
        let invalidArguments: [String: Any] = ["routeOptions": validOptions, "launcherConfig": ["route": invalidRoute], "route": invalidRoute]
        let launcher = NavigationLauncherHandler()
        for method in [MethodID.NAVIGATION_LAUNCH_NAVIGATION, MethodID.NAVIGATION_PREVIEW_NAVIGATION] {
            var reply: FlutterError?
            launcher.handleMethodCallResult(call: FlutterMethodCall(methodName: method, arguments: invalidArguments)) { reply = $0 as? FlutterError }
            precondition(reply?.code == "INVALID_ARGUMENT")
        }
        let badStyle: [String: Any] = ["routeOptions": "{\"origin\":[-120.2,38.5],\"destination\":[-120.95,40.7],\"geometry\":\"polyline\"}", "launcherConfig": [
            "route": json, "themeMode": "system", "useCustomNavigationStyle": true,
            "navigationMapStyleUrl": "https://["]]
        var styleError: FlutterError?
        launcher.handleMethodCallResult(call: FlutterMethodCall(methodName: MethodID.NAVIGATION_LAUNCH_NAVIGATION, arguments: badStyle)) {
            styleError = $0 as? FlutterError
        }
        precondition(styleError?.code == "INVALID_ARGUMENT" && styleError?.message?.contains("URL") == true)
        let styleView = EmbeddedNavigationView(messenger: RetainingMessenger(), frame: .zero, viewId: 98, args: badStyle)
        styleError = nil
        _ = styleView.onListen(withArguments: nil, eventSink: { styleError = $0 as? FlutterError })
        precondition(styleError?.code == "INVALID_ARGUMENT" && styleError?.message?.contains("URL") == true)
        styleView.onMethodCall(methodCall: FlutterMethodCall(methodName: "stopNavigation", arguments: nil)) { _ in }
        print("PASS: invalid map style URL rejected before creating a navigation service")
        let invalidView = EmbeddedNavigationView(messenger: RetainingMessenger(), frame: .zero, viewId: 99, args: invalidArguments)
        var initializationError: FlutterError?
        precondition(invalidView.onListen(withArguments: nil, eventSink: { initializationError = $0 as? FlutterError }) == nil)
        precondition(initializationError?.code == "INVALID_ARGUMENT")
        invalidView.onMethodCall(methodCall: FlutterMethodCall(methodName: "stopNavigation", arguments: nil)) { _ in }
        print("PASS: fullscreen, preview and embedded launch paths safely reject malformed cached routes")

        let fetcher = RouteFetcherHandler()
        for args: [String: Any] in [
            ["clickPoint": [], "coordinates": []],
            ["clickPoint": [38.5, -120.2], "coordinates": [[[38.5]]]],
            ["clickPoint": [Double.nan, -120.2], "coordinates": []]
        ] {
            var replied = false
            fetcher.handleMethodCallResult(call: FlutterMethodCall(methodName: "route/findSelectedRouteIndex", arguments: args)) {
                precondition(($0 as? FlutterError)?.code == "INVALID_ARGUMENT")
                replied = true
            }
            precondition(replied)
        }
        var selected: Int?
        fetcher.handleMethodCallResult(call: FlutterMethodCall(methodName: "route/findSelectedRouteIndex", arguments: [
            "clickPoint": [38.5, -120.2], "coordinates": [[], [[38.5, -120.2]], [[38.5, -120.2], [38.51, -120.21]]]
        ])) { selected = $0 as? Int }
        precondition(selected == 2, "Empty routes must not crash or shift the original route index")
        print("PASS: malformed and empty route-selection geometry cannot crash native code")

        let messenger = RetainingMessenger()
        for id in 1...20 {
            weak var released: EmbeddedNavigationView?
            autoreleasepool {
                var view: EmbeddedNavigationView? = EmbeddedNavigationView(
                    messenger: messenger, frame: .zero, viewId: Int64(id), args: nil)
                released = view
                view!.onMethodCall(methodCall: FlutterMethodCall(methodName: "stopNavigation", arguments: nil)) { _ in }
                view = nil
            }
            precondition(released == nil, "Event handler retained a disposed navigation view")
            precondition(messenger.handlers.isEmpty, "Channel handlers were not removed")
        }
        print("PASS: 20 native embedded views release their handlers and deallocate")

        let modal = ModalPreviewNavigationController(rootViewController: UIViewController())
        modal.loadViewIfNeeded()
        modal.beginAppearanceTransition(true, animated: false)
        modal.endAppearanceTransition()
        let close = modal.topViewController!.navigationItem.leftBarButtonItem!
        precondition(close.target === modal && modal.responds(to: close.action))
        print("PASS: modal preview supplies a container-owned close action")
    }
}

/// Models Flutter's strong retention of registered stream handlers.
private final class RetainingMessenger: NSObject, FlutterBinaryMessenger {
    var handlers: [String: FlutterBinaryMessageHandler] = [:]
    private var channels: [FlutterBinaryMessengerConnection: String] = [:]
    private var sequence: FlutterBinaryMessengerConnection = 0

    func send(onChannel channel: String, message: Data?) {}
    func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) {
        callback?(nil)
    }
    func setMessageHandlerOnChannel(_ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?) -> FlutterBinaryMessengerConnection {
        sequence += 1
        handlers[channel] = handler
        channels[sequence] = channel
        return sequence
    }
    func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {
        if let channel = channels.removeValue(forKey: connection) { handlers.removeValue(forKey: channel) }
    }
}
