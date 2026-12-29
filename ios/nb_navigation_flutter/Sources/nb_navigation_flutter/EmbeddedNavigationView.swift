//
//  EmbeddedNavigationView.swift
//  nb_navigation_flutter
//
//  Created by qiuyu on 2024/6/25.
//

import Foundation
import Flutter
import NbmapNavigation
import NbmapCoreNavigation
import UIKit
import Foundation
import UserNotifications
import AVFoundation
import Nbmap

public class EmbeddedNavigationView : NSObject, FlutterPlatformView, FlutterStreamHandler
{
    
    var frame: CGRect
    var viewId: Int64 = 0
    
    var messenger: FlutterBinaryMessenger
    var channel: FlutterMethodChannel
    var eventChannel: FlutterEventChannel
    var navigationController: NavigationViewController?
    var _eventSink: FlutterEventSink? = nil
    private var disposed = false
    private var initializationError: FlutterError?
    private var readyNotified = false
    
    
    init(messenger: FlutterBinaryMessenger, frame: CGRect, viewId: Int64, args: Any?) {
        self.frame = frame
        self.viewId = viewId
        
        self.messenger = messenger
        
        self.channel = FlutterMethodChannel(name: "flutter_nb_navigation/\(viewId)", binaryMessenger: messenger)
        self.eventChannel = FlutterEventChannel(name: "flutter_nb_navigation/\(viewId)/events", binaryMessenger: messenger)
        
        
        super.init()
        
        self.channel.setMethodCallHandler { [weak self] in self?.onMethodCall(methodCall: $0, result: $1) }
        self.eventChannel.setStreamHandler(self)
        
        guard let args = args as? [String : Any] else {
            initializationError = FlutterError(code: "INVALID_ARGUMENT", message: "Missing navigation configuration", details: nil)
            return
        }
        
        let (routes, routeIndex)  =  Convert.convertNavigationRoutes(arguments: args)

        if routes.isEmpty || routeIndex == nil {
            initializationError = FlutterError(code: "INVALID_ARGUMENT", message: "No valid navigation route", details: nil)
            return
        }
        var enableDissolvedRoute = true
        var showSpeed = true
        var darkModeInTunnel = true

        if let config = args["launcherConfig"] as? [String : Any] {
            if let dissolvedRoute = config["enableDissolvedRouteLine"] as? Bool {
                enableDissolvedRoute = dissolvedRoute
            }
            if let showSpeedometer = config["showSpeedometer"] as? Bool {
                showSpeed = showSpeedometer
            }
            if let tunnelDarkMode = config["darkModeInTunnel"] as? Bool {
                darkModeInTunnel = tunnelDarkMode
            }
        }
        guard let navigationOptions = Convert.convertNavigationOptions(args: args, routes: routes, index: routeIndex ?? 0) else {
            initializationError = FlutterError(code: "INVALID_ARGUMENT", message: "Invalid navigation map style URL", details: nil)
            return
        }
        navigationController = NavigationViewController(for: routes, routeIndex: routeIndex, navigationOptions: navigationOptions)
        navigationController?.delegate = self
        navigationController?.routeLineTracksTraversal = enableDissolvedRoute
        navigationController?.usesNightStyleWhileInTunnel = darkModeInTunnel
        
        navigationController?.showsArrivalWaypointSheet = false
        navigationController?.showsSpeed = showSpeed
        if let navigationView = navigationController?.view {
            let insets = navigationView.safeAreaInsets
            if let label = (navigationView.subviews.first) {
                
                label.center = CGPoint(x: navigationView.center.x, y: navigationView.center.y + insets.top)
            }
        }
        
        
    }
    
    
    
    public func view() -> UIView {
        return navigationController?.view ?? UIView()
    }
    
    func onMethodCall(methodCall: FlutterMethodCall, result: @escaping FlutterResult) {
        switch methodCall.method {
        case "stopNavigation":
            dispose()
            result(nil)
            break
            
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func dispose() {
        guard !disposed else { return }
        disposed = true
        _eventSink = nil
        navigationController?.delegate = nil
        // End the complete SDK session while its controller is still alive.
        // 4.1.4's deinit fallback reads weak view data during ornaments teardown;
        // stopping only the service leaves that fallback able to trap on exit.
        navigationController?.endNavigation()
        navigationController = nil
        eventChannel.setStreamHandler(nil)
        channel.setMethodCallHandler(nil)
    }
    
    public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        guard !disposed else { return FlutterError(code: "DISPOSED", message: "Navigation view disposed", details: nil) }
        if let initializationError {
            // Emit an event error: failing the listen handshake is reported as
            // an uncaught Flutter framework error instead of a stream error.
            events(initializationError)
            return nil
        }
        _eventSink = events
        // Match Android's ready handshake after Dart has registered its
        // per-view callbacks. Progress alone did not expose the controller on
        // iOS, leaving onNavigationViewReady permanently uncalled.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.disposed, !self.readyNotified,
                  self._eventSink != nil, self.navigationController != nil else { return }
            self.readyNotified = true
            self.channel.invokeMethod("onNavigationReady", arguments: true)
        }
        return nil
    }
    
    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        _eventSink = nil
        return nil
    }
    
}

extension EmbeddedNavigationView: NavigationViewControllerDelegate {
    
    public func navigationViewController(_ navigationViewController: NavigationViewController, didUpdate progress: RouteProgress, with location: CLLocation, rawLocation: CLLocation) {
        var resultMap = [String: Any?]()
        
        resultMap["location"] = [
            "latitude": location.coordinate.latitude,
            "longitude": location.coordinate.longitude]
        
        resultMap["distanceRemaining"] = progress.distanceRemaining
        resultMap["durationRemaining"] = progress.durationRemaining
        resultMap["currentLegIndex"] = progress.legIndex
        resultMap["currentStepIndex"] = progress.currentLegProgress.stepIndex
        resultMap["distanceTraveled"] = progress.distanceTraveled
        resultMap["fractionTraveled"] = progress.fractionTraveled
        resultMap["remainingWaypoints"] = progress.remainingWaypoints.count
        resultMap["isFinalLeg"] = progress.isFinalLeg
        
        var stepProgressMap = [
            "durationRemaining": progress.currentLegProgress.currentStepProgress.durationRemaining,
            "distanceRemaining": progress.currentLegProgress.currentStepProgress.distanceRemaining,
            "distanceTraveled": progress.currentLegProgress.currentStepProgress.distanceTraveled,
            "fractionTraveled": progress.currentLegProgress.currentStepProgress.fractionTraveled,
        ]
        resultMap["currentLegProgress"] = [
            "durationRemaining":  progress.currentLegProgress.durationRemaining,
            "distanceRemaining":  progress.currentLegProgress.distanceRemaining,
            "distanceTraveled":  progress.currentLegProgress.distanceTraveled,
            "fractionTraveled":  progress.currentLegProgress.fractionTraveled,
            "currentStepIndex": progress.currentLegProgress.stepIndex,
            "currentStepProgress": stepProgressMap
        ]
        
        _eventSink?(resultMap)
    }
    
    public func navigationViewControllerDidDismiss(_ navigationViewController: NavigationViewController, byCanceling canceled: Bool) {
        channel.invokeMethod("onNavigationCancelling", arguments: nil)
    }
    
    public func navigationViewController(_ navigationViewController: NavigationViewController, willRerouteFrom location: CLLocation) {
        var resultMap = [String: Any?]()
        resultMap["location"] = [
            "latitude": location.coordinate.latitude,
            "longitude": location.coordinate.longitude]
        channel.invokeMethod("willRerouteFromLocation", arguments: resultMap)
    }
    
    public func navigationViewController(_ navigationViewController: NavigationViewController, didRerouteAlong route: Route) {
        do {
            channel.invokeMethod("onRerouteAlong", arguments: try NavigationRouteCodec.encode(route))
        } catch {
            channel.invokeMethod("onRerouteFailure", arguments: error.localizedDescription)
        }
    }
    
    public func navigationViewController(_ navigationViewController: NavigationViewController, didFailToRerouteWith error: any Error) {
        channel.invokeMethod("onRerouteFailure", arguments: error.localizedDescription)
    }
    
    public func navigationViewController(_ navigationViewController: NavigationViewController, didArriveAt waypoint: Waypoint) {
        let waypointIndex = navigationViewController.navigationService.routeProgress.legIndex
        let waypointLocation = waypoint.coordinate
        var resultMap = [String: Any?]()
    
        resultMap["location"] = [
                    "latitude": waypointLocation.latitude,
                    "longitude": waypointLocation.longitude]
    
        resultMap["arrivedWaypointIndex"] = waypointIndex
        channel.invokeMethod("onArriveAtWaypoint", arguments: resultMap)
    }
    
}
