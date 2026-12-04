part of '../nb_navigation_flutter.dart';

typedef OnNavigationViewReadyCallBack = void Function(
    NavigationViewController controller);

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

  /// Callback to be invoked when progress change if the user has set the callback when initializing the navigation view.
  final ProgressChangeCallback? onProgressChange;

  /// Callback to be invoked when navigation is cancelled if the user has set the callback when initializing the navigation view.
  final OnNavigationCancellingCallback? onNavigationCancelling;

  /// Callback to be invoked when arrive at waypoint if the user has set the callback when initializing the navigation view.
  final OnArriveAtWaypointCallback? onArriveAtWaypoint;

  /// Callback to be invoked when reroute from location if the user has set the callback when initializing the navigation view.
  final OnRerouteFromLocationCallback? onRerouteFromLocation;

  /// Callback to be invoked when reroute along the route if the user has set the callback when initializing the navigation view.
  final OnRerouteAlongCallback? onRerouteAlongCallback;

  /// Callback to be invoked when reroute fails if the user has set the callback when initializing the navigation view.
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

    if (widget.onNavigationViewReady != null) {
      _nbNavViewPlatform.setOnNavigationRunningCallback(() {
        widget.onNavigationViewReady!(controller);
      });
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }
}
