import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// App-wide online/offline state. Screens showing the offline copy of a feed listen for it to
/// become true and reload. Ported from `NetworkMonitor.java`.
class NetworkMonitor {
  NetworkMonitor._();

  static final NetworkMonitor instance = NetworkMonitor._();

  /// Notifies only on change, so listeners can treat `true` as "just came back online".
  final ValueNotifier<bool> online = ValueNotifier(true);
  StreamSubscription<List<ConnectivityResult>>? _sub;

  Future<void> start() async {
    if (_sub != null) return;
    final connectivity = Connectivity();
    try {
      online.value = _hasNetwork(await connectivity.checkConnectivity());
    } catch (_) {}
    _sub = connectivity.onConnectivityChanged.listen((r) => online.value = _hasNetwork(r));
  }

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none && r != ConnectivityResult.bluetooth);
}
