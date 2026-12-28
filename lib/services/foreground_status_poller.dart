import 'dart:async';

/// Keeps the sidecar status indicator current only while a workspace is active.
/// A request already in flight may finish after pause, but cannot re-arm polling.
class ForegroundStatusPoller {
  ForegroundStatusPoller(this.refresh);

  final Future<Duration> Function() refresh;
  Timer? _timer;
  int _generation = 0;
  bool _active = false;
  bool _disposed = false;

  void setActive(bool active) {
    if (_disposed || _active == active) return;
    _active = active;
    _timer?.cancel();
    final generation = ++_generation;
    if (active) _schedule(Duration.zero, generation);
  }

  void _schedule(Duration delay, int generation) {
    _timer = Timer(delay, () async {
      if (!_active || generation != _generation) return;
      var next = const Duration(seconds: 20);
      try {
        next = await refresh();
      } catch (_) {
        // Don't spin on a failed status request.
      }
      if (_active && generation == _generation) {
        _schedule(
          next < const Duration(seconds: 2) ? const Duration(seconds: 2) : next,
          generation,
        );
      }
    });
  }

  void dispose() {
    setActive(false);
    _disposed = true;
  }
}
