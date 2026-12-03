import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show immutable, kIsWeb;
import 'package:flutter/services.dart';

/// A `.pkt` file delivered to the Android app via "Open with" or "Share".
@immutable
class IncomingPktFile {
  final String path;
  final String name;
  final String? error;

  const IncomingPktFile({required this.path, required this.name, this.error});

  bool get hasError => error != null && error!.trim().isNotEmpty;

  static IncomingPktFile? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final path = '${raw['path'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    final rawError = raw['error'];
    final error = rawError == null ? null : '$rawError'.trim();
    final hasError = error != null && error.isNotEmpty;
    if (path.isEmpty && !hasError) return null;
    final resolvedName = name.isNotEmpty
        ? name
        : (path.isEmpty ? 'incoming.pkt' : path.split(RegExp(r'[\\/]')).last);
    return IncomingPktFile(
      path: path,
      name: resolvedName,
      error: hasError ? error : null,
    );
  }
}

/// Receives `.pkt` files opened from outside the app on Android.
class IncomingPktService {
  static const String channelName = 'com.netbuilder.net_builder/incoming_files';

  static final IncomingPktService instance = IncomingPktService();

  final MethodChannel _channel;
  final bool _enabled;
  final StreamController<IncomingPktFile> _controller =
      StreamController<IncomingPktFile>.broadcast();

  IncomingPktService({MethodChannel? channel, bool? enabled})
    : _channel = channel ?? const MethodChannel(channelName),
      _enabled = enabled ?? (!kIsWeb && Platform.isAndroid);

  bool get isEnabled => _enabled;

  Stream<IncomingPktFile> get files => _controller.stream;

  /// Hooks the platform channel handler for warm starts and fetches any
  /// pending cold-start file.
  Future<IncomingPktFile?> start() async {
    if (!_enabled) return null;
    _channel.setMethodCallHandler(_onMethodCall);
    try {
      final raw = await _channel.invokeMethod<Object?>('getInitialFile');
      return IncomingPktFile.fromMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> _onMethodCall(MethodCall call) async {
    if (call.method != 'onIncomingFile') return;
    final file = IncomingPktFile.fromMap(call.arguments);
    if (file != null && !_controller.isClosed) {
      _controller.add(file);
    }
  }

  void dispose() {
    if (_enabled) {
      _channel.setMethodCallHandler(null);
    }
    _controller.close();
  }
}
