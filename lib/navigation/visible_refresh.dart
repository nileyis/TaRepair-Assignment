import 'dart:async';

import 'package:flutter/widgets.dart';

/// Reloads only the foreground screen after a report changes or the app resumes.
mixin VisibleRefresh<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<void> _changes;
  bool _refreshing = false;
  bool _refreshRequested = false;

  bool get refreshEnabled => true;
  Stream<void> get reportChanges;
  Future<void> refreshVisibleData();

  @override
  void initState() {
    super.initState();
    _changes = reportChanges.listen((_) => _refresh());
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  bool get _isVisible =>
      mounted &&
      refreshEnabled &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<void> _refresh() async {
    if (!_isVisible) return;
    if (_refreshing) {
      _refreshRequested = true;
      return;
    }

    _refreshing = true;
    try {
      do {
        _refreshRequested = false;
        await refreshVisibleData();
      } while (_refreshRequested && _isVisible);
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _changes.cancel();
    _lifecycle.dispose();
    super.dispose();
  }
}
