final class LocalRehearsal<T> {
  LocalRehearsal(T baseline, {required T Function(T) copy})
    : _copy = copy,
      _baseline = copy(baseline),
      _working = copy(baseline);

  final T Function(T) _copy;
  final T _baseline;
  T _working;
  final _checkpoints = <({int id, String name, T snapshot})>[];
  int _nextId = 1;
  bool _closed = false;

  T get working {
    _requireOpen();
    return _copy(_working);
  }

  List<({int id, String name})> get checkpoints {
    _requireOpen();
    return List.unmodifiable(
      _checkpoints.map((entry) => (id: entry.id, name: entry.name)),
    );
  }

  void edit(T Function(T) update) {
    _requireOpen();
    _working = _copy(update(_copy(_working)));
  }

  int addCheckpoint(String name) {
    _requireOpen();
    final label = name.trim();
    if (label.isEmpty || label.length > 80) {
      throw ArgumentError('Checkpoint names must have 1–80 characters.');
    }
    if (_checkpoints.length >= 20) {
      throw StateError('This rehearsal already has 20 checkpoints.');
    }
    final snapshot = _copy(_working);
    final id = _nextId++;
    _checkpoints.add((id: id, name: label, snapshot: snapshot));
    return id;
  }

  void restore(int checkpointId) {
    _requireOpen();
    final entry = _checkpoints.firstWhere(
      (entry) => entry.id == checkpointId,
      orElse: () => throw ArgumentError('Unknown checkpoint.'),
    );
    _working = _copy(entry.snapshot);
  }

  void resetToStart() {
    _requireOpen();
    _working = _copy(_baseline);
  }

  void discard() {
    _closed = true;
    _checkpoints.clear();
  }

  void _requireOpen() {
    if (_closed) throw StateError('This rehearsal was discarded.');
  }
}
