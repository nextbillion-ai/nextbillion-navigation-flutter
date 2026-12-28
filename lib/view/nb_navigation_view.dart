part of '../nb_navigation_flutter.dart';

typedef OnNavigationViewReadyCallBack = void Function(
    NavigationViewController controller);

/// Embeds navigation and uses the latest callbacks after each widget rebuild.
class NBNavigationView extends StatefulWidget {
  const NBNavigationView({
    super.key,
    required this.navigationOptions,
    this.onNavigationViewReady,
    this.onProgressChange,
    this.onNavigationCancelling,
    this.onArriveAtWaypoint,
    this.onRerouteFromLocation,
    this.onRerouteAlongCallback,
    this.onRerouteFailureCallback,
    this.onNavigationError,
  });

  /// The configuration for the navigation view.
  final NavigationLauncherConfig? navigationOptions;

  /// Callback to be invoked when the navigation view is ready.
  final OnNavigationViewReadyCallBack? onNavigationViewReady;

  /// Called when navigation progress changes.
  final ProgressChangeCallback? onProgressChange;

  /// Called when navigation is cancelled.
  final OnNavigationCancellingCallback? onNavigationCancelling;

  /// Called on arrival. The waypoint index can be available without a location.
  final OnArriveAtWaypointCallback? onArriveAtWaypoint;

  /// Called when rerouting starts. The location can be null.
  final OnRerouteFromLocationCallback? onRerouteFromLocation;

  /// Called when the navigation service reports a new route.
  final OnRerouteAlongCallback? onRerouteAlongCallback;

  /// Called when rerouting fails.
  final OnRerouteFailureCallback? onRerouteFailureCallback;

  /// Reports native view initialization or progress-stream errors. If absent,
  /// errors are reported through Flutter's normal error handler.
  final ValueChanged<Object>? onNavigationError;

  @override
  State<NBNavigationView> createState() => _NBNavigationViewState();
}

class _NBNavigationViewState extends State<NBNavigationView> {
  NavigationViewController? _controller;

  final NBNavigationViewPlatform _nbNavViewPlatform =
      NBNavigationViewPlatform.createInstance();

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> creationParams = <String, dynamic>{};
    if (widget.navigationOptions != null) {
      creationParams['launcherConfig'] = widget.navigationOptions!.toJson();
      if (Platform.isIOS) {
        creationParams["routeOptions"] =
            jsonEncode(widget.navigationOptions!.route.routeOptions);
      }
    }
    return _nbNavViewPlatform.buildView(creationParams, _onPlatformViewCreated);
  }

  Future<void> _onPlatformViewCreated(int id) async {
    await _nbNavViewPlatform.initPlatform(id);
    if (!mounted) {
      try {
        await _nbNavViewPlatform.stopNavigation();
      } finally {
        _nbNavViewPlatform.dispose();
      }
      return;
    }
    final NavigationViewController controller = NavigationViewController(
      navViewPlatform: _nbNavViewPlatform,
      onProgressChange: widget.onProgressChange,
      onNavigationCancelling: widget.onNavigationCancelling,
      arriveAtWaypointCallback: widget.onArriveAtWaypoint,
      onRerouteFromLocationCallback: widget.onRerouteFromLocation,
      onRerouteAlongCallback: widget.onRerouteAlongCallback,
      onRerouteFailureCallback: widget.onRerouteFailureCallback,
      onNavigationError: widget.onNavigationError,
    );
    _controller = controller;

    _nbNavViewPlatform.setOnNavigationRunningCallback(() {
      if (mounted) widget.onNavigationViewReady?.call(controller);
    });
  }

  @override
  void didUpdateWidget(covariant NBNavigationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller
      ?..onProgressChange = widget.onProgressChange
      ..onNavigationCancelling = widget.onNavigationCancelling
      ..arriveAtWaypointCallback = widget.onArriveAtWaypoint
      ..onRerouteFromLocationCallback = widget.onRerouteFromLocation
      ..onRerouteAlongCallback = widget.onRerouteAlongCallback
      ..onRerouteFailureCallback = widget.onRerouteFailureCallback
      ..onNavigationError = widget.onNavigationError
      .._bindCallbacks();
  }

  @override
  void dispose() {
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }
}
