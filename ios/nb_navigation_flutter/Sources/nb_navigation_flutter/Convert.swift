//
//  Convert.swift
//  nb_navigation_flutter
//
//  Created by qiuyu on 2023/2/28.
//

import Foundation
import NbmapNavigation
import NbmapCoreNavigation

public class Convert {
    static let navigationMode = [
        "car": NBNavigationMode.car,
        "truck": NBNavigationMode.truck,
        "bike": NBNavigationMode.bike,
        "motorcycle": NBNavigationMode.motocycle
    ]
    
    static let mapOptions = [
        "flexible": NBMapOption.valhalla,
        "fast": NBMapOption.none,
        "none": NBMapOption.none
    ]
    
    static let measurements = [
        "imperial": MeasurementSystem.imperial,
        "metric": MeasurementSystem.metric
    ]
    
    class func convertRouteRequestParams(arguments: Any?) -> NBNavRouteOptions? {
        guard let arguments = arguments as? String else { return nil }
        return routeOptions(from: jsonStringToDictionary(arguments))
    }

    private class func routeOptions(from options: [String: Any]) -> NBNavRouteOptions? {
        let mode = options["mode"] as? String
        guard let origin = convertWayPoint(point: options["origin"]),
              let destination = convertWayPoint(point: options["destination"]) else { return nil }
        var allWayPoints = [origin]
        if let value = options["waypoints"], !(value is NSNull) {
            guard let points = value as? [Any] else { return nil }
            for point in points {
                guard let waypoint = convertWayPoint(point: point) else { return nil }
                allWayPoints.append(waypoint)
            }
        }
        allWayPoints.append(destination)
        
        if let approaches = options["approaches"] as? [String], approaches.count == allWayPoints.count - 1 {
            for (index, approache) in approaches.enumerated() {
                allWayPoints[index + 1].allowsArrivingOnOppositeSide = approache == "unrestricted"
            }
        }
        
        let routeOptions = NBNavRouteOptions(waypoints: allWayPoints, profile: convertMode(mode: mode) ?? .car)
        
        let locale = options["language"] as? String ?? Locale.defaultLanguageValue
        routeOptions.locale = Locale.init(identifier: locale)
        
        if let unit = options["unit"] as? String, let unitValue = MeasurementSystem(description: unit) {
            routeOptions.distanceMeasurementSystem = unitValue
        }
        
        if let alternatives = options["alternatives"] as? Bool {
            routeOptions.includesAlternativeRoutes = alternatives
        }
        // Flutter uses 0 for Off. The SDK accepts only 1...3 and has a separate enable flag.
        if let count = options["altCount"] as? Int, (1...3).contains(count) {
            routeOptions.alternativeCount = count
        }
        
        if let mapOption = options["option"] as? String, let optionValue = mapOptions[mapOption] {
            routeOptions.mapOption = optionValue
        }
        
        if let departureTime = options["departureTime"] as? Int {
            routeOptions.departureTime = departureTime
        }
        
        if let overview = options["overview"] as? String, let overviewValue = RouteShapeResolution(description: overview) {
            routeOptions.routeShapeResolution = overviewValue
        }
        
        if let avoidType = options["avoid"] as? [String] {
            routeOptions.avoid = avoidType
        }

        if let hazmatType = options["hazmatType"] as? [String], let hazmatTypes = NavigationHazmatTypes(descriptions: hazmatType) {
            routeOptions.hazmatTypes = hazmatTypes
        }
        
        if let value = options["geometry"], !(value is NSNull) {
            guard let name = value as? String,
                  let format = RouteShapeFormat(description: name),
                  format == .polyline || format == .polyline6 else { return nil }
            routeOptions.shapeFormat = format
        }
        
        if let truckSize = options["truckSize"] as? [Int] {
            routeOptions.truckSize = truckSize
        }
        
        if let truckWeight = options["truckWeight"] as? Int {
            routeOptions.truckWeight = truckWeight
        }
        
        if let crossBorder = options["crossBorder"] as? Bool {
            routeOptions.crossBorder = crossBorder
        }

        if let truckAxleLoad = options["truckAxleLoad"] as? Double {
            routeOptions.truckAxleLoad = truckAxleLoad
        }
        if let value = options["truckAxleCount"], !(value is NSNull) {
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  let count = Int(exactly: number.doubleValue),
                  count >= Int(Int32.min), count <= Int(Int32.max) else { return nil }
            routeOptions.truckAxleCount = count
        }
        if let value = options["emissionClasses"], !(value is NSNull) {
            guard let classes = value as? [String] else { return nil }
            routeOptions.emissionClasses = classes.map { NBNavigationEmissionClass(rawValue: $0) }
        }
        if let value = options["fuelType"] as? String {
            routeOptions.fuelType = NBNavigationFuelType(rawValue: value)
        }
        if let value = options["tunnelRestrictionCode"] as? String {
            guard let code = NBTunnelRestrictionCode(code: value) else { return nil }
            routeOptions.tunnelRestrictionCode = code
        }
        if let value = options["honorRestrictions"], !(value is NSNull) {
            guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
            routeOptions.honorRestrictions = number.boolValue
        }

        if let allow = options["allow"] as? String {
            routeOptions.allow = allow
        }

        if let routeType = options["routeType"] as? String {
            routeOptions.routeType = NBNavigationRouteType.init(routeType)
        }
        //            routeOptions.apiEndpoint
        //            routeOptions.accessToken
        
        if let prefer = options["prefer"] as? String {
            routeOptions.prefer = NBTruckPrefer(description: prefer) ?? .none
        }
        
        if let truckType = options["truckType"] as? [String] ,
           let truckTypes = TruckTypes(descriptions: truckType) {
            routeOptions.truckTypes = truckTypes
        }
        
        if let roadInfo = options["roadInfo"] as? [String] {
            routeOptions.roadInfo = roadInfo.compactMap { NBNavigationRoadInfo(rawValue: $0) }
        }
        
        return routeOptions
            
    }
    
    class func convertMode(mode: String?) -> NBNavigationMode? {
        guard let mode = mode else {
            return nil
        }
        return navigationMode[mode]
    }
    
    class func convertWayPoint(point: Any?) -> Waypoint? {
        guard let values = point as? [Any], values.count == 2,
              let longitudeNumber = values[0] as? NSNumber,
              let latitudeNumber = values[1] as? NSNumber,
              CFGetTypeID(longitudeNumber) != CFBooleanGetTypeID(),
              CFGetTypeID(latitudeNumber) != CFBooleanGetTypeID(),
              longitudeNumber.doubleValue.isFinite, latitudeNumber.doubleValue.isFinite,
              (-180...180).contains(longitudeNumber.doubleValue),
              (-90...90).contains(latitudeNumber.doubleValue) else { return nil }
        let latitude = latitudeNumber.doubleValue
        let longitude = longitudeNumber.doubleValue
        let pointLocation = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let wayPoint = Waypoint(coordinate: pointLocation, name: "\(latitude),\(longitude)")
        return wayPoint
    }
    
    class func convertRouteOptionsToMap(routeOptions: RouteOptions) -> [String: Any] {
        var options: [String: Any] = [:]
        
        var wayPoints: [[Double]] = []
        var approaches: [String] = []

        let optionWayPoints = routeOptions.waypoints
        if !optionWayPoints.isEmpty, optionWayPoints.count > 1 {
            optionWayPoints.forEach { wayPoint in
                wayPoints.append(convertCoordinateToMap(coordinate: wayPoint.coordinate))
            }
            options["origin"] = wayPoints.first
            options["destination"] = wayPoints.last
            if optionWayPoints.count > 2 {
                options["waypoints"] = Array(wayPoints.dropFirst().dropLast())
            }
        }
        
        let forbiddenArrivingOnOppositeSide = optionWayPoints.dropFirst().contains { !$0.allowsArrivingOnOppositeSide }
        if forbiddenArrivingOnOppositeSide {
            approaches = optionWayPoints.dropFirst().compactMap { $0.allowsArrivingOnOppositeSide ? "unrestricted" : "curb" }
        }
        
        options["mode"] = routeOptions.profileIdentifier.rawValue
        options["language"] = routeOptions.locale.identifier
        options["unit"] = routeOptions.distanceMeasurementSystem.description
        options["alternatives"] = routeOptions.includesAlternativeRoutes
        options["altCount"] = routeOptions.includesAlternativeRoutes ? routeOptions.alternativeCount : 0
        // The SDK calls its fast provider "none"; Flutter's public name is fast.
        options["option"] = routeOptions.mapOption == .none ? "fast" : routeOptions.mapOption.rawValue
        options["departureTime"] = routeOptions.departureTime
        options["overview"] = routeOptions.routeShapeResolution.description
        options["avoid"] = routeOptions.avoid
        options["geometry"] = routeOptions.shapeFormat.description
        options["truckSize"] = routeOptions.truckSize.isEmpty ? nil : routeOptions.truckSize
        // Zero is the native SDK's unset sentinel, not a valid Dart truck load.
        options["truckWeight"] = routeOptions.truckWeight == 0 ? nil : routeOptions.truckWeight
        options["allow"] = routeOptions.allow
        options["routeType"] = routeOptions.routeType?.rawValue

        if (!routeOptions.hazmatTypes.isEmpty) {
            options["hazmatType"] = routeOptions.hazmatTypes.description.split(whereSeparator: { $0 == "|" || $0 == ";" }).map(String.init)
        }
        
        if (!approaches.isEmpty) {
            options["approaches"] = approaches
        }

        options["crossBorder"] = routeOptions.crossBorder
        options["truckAxleLoad"] = routeOptions.truckAxleLoad
        options["truckAxleCount"] = routeOptions.truckAxleCount == 0 ? nil : routeOptions.truckAxleCount
        options["emissionClasses"] = routeOptions.emissionClasses.map { $0.rawValue }
        options["fuelType"] = routeOptions.fuelType?.rawValue
        options["tunnelRestrictionCode"] = routeOptions.tunnelRestrictionCode.code
        options["honorRestrictions"] = routeOptions.honorRestrictions
        options["prefer"] = routeOptions.prefer.description
        options["truckType"] = routeOptions.truckTypes.description.components(separatedBy: "|")
        options["roadInfo"] = routeOptions.roadInfo.map { $0.rawValue }
        return options
    }
    
    class func convertCoordinateToMap(coordinate: CLLocationCoordinate2D) -> [Double] {
        return [coordinate.longitude, coordinate.latitude]
    }
    
    class func convertNavigationRoutes(arguments: [String: Any]) -> ([Route], Int?) {
        if let options = arguments["routeOptions"] as? String, let launcherConfig = arguments["launcherConfig"] as? [String: Any] {
                let routeOptions = convertRouteRequestParams(arguments: options)
                guard let routeOptions = routeOptions else {
                    return ([], nil)
                }
                if let singleRouteJson = launcherConfig["route"] as? String, !singleRouteJson.isEmpty {
                    guard let singleRoute = modifyRoute(routeOptions: routeOptions, routeJson: singleRouteJson) else { return ([], nil) }
                    var routes: [Route] = []
                    if let routeJsons = launcherConfig["routes"] as? [String], !routeJsons.isEmpty {
                        for jsonString in routeJsons {
                            let payload = jsonStringToDictionary(jsonString)
                            let embedded = payload["routeOptions"] as? [String: Any]
                            let ownOptions = embedded.flatMap { Convert.routeOptions(from: $0) }
                            guard let route = modifyRoute(routeOptions: ownOptions ?? routeOptions,
                                                          json: payload) else { return ([], nil) }
                            routes.append(route)
                        }
                    } else {
                        routes.append(singleRoute)
                    }
                    
                    // Find the index of the singleRoute in routes
                    let routeIndex = routes.firstIndex(where: { $0.shape == singleRoute.shape })
                    
                    // Return the routes and the routeIndex
                    return (routes, routeIndex)
                }
            }
            return ([], nil)
        
    }
    
    class func modifyRoute(routeOptions requested: NBNavRouteOptions, routeJson: String) -> Route? {
        modifyRoute(routeOptions: requested, json: jsonStringToDictionary(routeJson))
    }

    private class func modifyRoute(routeOptions requested: NBNavRouteOptions, json: [String: Any]) -> Route? {
        // Cached routes can retain a five-decimal request while carrying
        // six-decimal offline geometry. Never mutate the other alternatives.
        let format: RouteShapeFormat
        switch json["geometry_precision"] as? Int {
        case 5: format = .polyline
        case 6: format = .polyline6
        default: format = requested.shapeFormat
        }
        let routeOptions: NBNavRouteOptions
        if format == requested.shapeFormat {
            routeOptions = requested
        } else {
            guard let copy = requested.copy() as? NBNavRouteOptions else { return nil }
            copy.shapeFormat = format
            routeOptions = copy
        }
        // SDK 4.1.4 force-unwraps decoded root and step polylines. Validate the
        // complete payload before its initializer can reach those operations.
        guard routeOptions.waypoints.count >= 2,
              NavigationRouteCodec.validGeometry(json["geometry"], format: routeOptions.shapeFormat, minimumPoints: 2),
              let legs = json["legs"] as? [[String: Any]], !legs.isEmpty else { return nil }
        for leg in legs {
            guard let steps = leg["steps"] as? [[String: Any]], !steps.isEmpty else { return nil }
            for step in steps {
                if let geometry = step["geometry"], !(geometry is NSNull),
                   !NavigationRouteCodec.validGeometry(geometry, format: routeOptions.shapeFormat) { return nil }
            }
        }
        let route = Route.init(json: json, waypoints: routeOptions.waypoints, options: routeOptions)
        NavigationRouteCodec.restoreComponentResources(in: route, from: json)
        route.speechLocale = routeOptions.locale
        if json["_nbFlutterGuidanceReady"] as? Bool != true {
            route.modifyRoute()
        }

        return route
    }
    
    class func convertDirectionsRoute(arguments: [String: Any]) -> Route? {
        if let options = arguments["routeOptions"] as? String, let routeJson = arguments["route"] as? String {
            let routeOptions = convertRouteRequestParams(arguments: options)
            guard let routeOptions = routeOptions else {
                return nil
            }
            return modifyRoute(routeOptions: routeOptions, routeJson: routeJson)
        }
        return nil
        
    }
    
    class func jsonStringToDictionary(_ jsonString: String) -> [String: Any] {
        guard let jsonData = jsonString.data(using: .utf8) else {
            return [:]
        }
        
        do {
            let json = try JSONSerialization.jsonObject(with: jsonData, options: [])
            guard let dictionary = json as? [String: Any] else {
                return [:]
            }
            return dictionary
        } catch {
            return [:]
        }
    }
    
    static func speedViewStyle(from config: [String: Any]?) -> SpeedViewStyle {
        (config?["speedometerStyle"] as? String) == "square" ? .square : .circle
    }

    class func convertNavigationOptions(args: [String : Any], routes: [Route], index: Int) -> NavigationOptions? {
        var simulate = SimulationMode.onPoorGPS
        var navigationModeStyle: [NbmapNavigation.Style]? = [NavStyleManager.customDayStyle, NavStyleManager.customNightStyle]

        let config = args["launcherConfig"] as? [String: Any]
        if let config = config {
            if let isSimulate = config["shouldSimulateRoute"] as? Bool {
                simulate = isSimulate ? .always : .onPoorGPS
            }
         
            if let themeMode = config["themeMode"] as? String, let useCustom = config["useCustomNavigationStyle"] as? Bool {
                let navigationDayStyle = dayStyle(useCustom)
                let navigationNightStyle = nightStyle(useCustom)
                
                if let mapStyleUrl = config["navigationMapStyleUrl"] as? String {
                    guard let url = URL(string: mapStyleUrl), url.scheme != nil else { return nil }
                    navigationDayStyle.mapStyleURL = url
                }
                
                navigationModeStyle =
                themeMode == "light" ? [navigationDayStyle] :
                themeMode == "dark" ? [navigationNightStyle] :
                [navigationDayStyle, navigationNightStyle]
            }
        }
     
        let navigationService = NBNavigation.makeNavigationService(routes: routes, routeIndex: index, simulating: simulate)
        
        let navigationOptions = NavigationOptions(styles: navigationModeStyle, navigationService: navigationService)
        navigationOptions.speedViewStyle = speedViewStyle(from: config)
        return navigationOptions
    }
    
    class func dayStyle(_ useCustomNavigationStyle: Bool) -> Style {
        return useCustomNavigationStyle ? NavStyleManager.customDayStyle : DayStyle()
    }
    
    class func nightStyle(_ useCustomNavigationStyle: Bool) -> Style {
        return useCustomNavigationStyle ? NavStyleManager.customNightStyle : NightStyle()
    }
    
}
