import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/main.dart';
import 'package:net_builder/screens/pkt_viewer_screen.dart';
import 'package:net_builder/services/incoming_pkt_service.dart';
import 'package:net_builder/widgets/topology_canvas.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('IncomingPktFile.fromMap', () {
    test('parses valid file payload', () {
      final parsed = IncomingPktFile.fromMap({
        'path': '/data/user/0/com.netbuilder.net_builder/cache/123-lab.pkt',
        'name': 'lab.pkt',
      });
      expect(parsed, isNotNull);
      expect(
        parsed!.path,
        '/data/user/0/com.netbuilder.net_builder/cache/123-lab.pkt',
      );
      expect(parsed.name, 'lab.pkt');
      expect(parsed.hasError, isFalse);
      expect(parsed.error, isNull);
    });

    test('parses error payload without crashing', () {
      final parsed = IncomingPktFile.fromMap({
        'error': 'Permission denied',
        'name': 'secret.pkt',
      });
      expect(parsed, isNotNull);
      expect(parsed!.hasError, isTrue);
      expect(parsed.error, 'Permission denied');
      expect(parsed.name, 'secret.pkt');
    });

    test('returns null for non-map or empty payloads', () {
      expect(IncomingPktFile.fromMap(null), isNull);
      expect(IncomingPktFile.fromMap('bad'), isNull);
      expect(IncomingPktFile.fromMap(<String, Object?>{}), isNull);
      expect(IncomingPktFile.fromMap({'path': '   ', 'name': ''}), isNull);
    });
  });

  group('IncomingPktService', () {
    test('start fetches initial file and streams warm-start files', () async {
      const channel = MethodChannel('test.incoming_pkt.service');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getInitialFile') {
          return {'path': '/cache/1-office.pkt', 'name': 'office.pkt'};
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final service = IncomingPktService(channel: channel, enabled: true);
      addTearDown(service.dispose);

      final received = <IncomingPktFile>[];
      final sub = service.files.listen(received.add);
      addTearDown(sub.cancel);

      final initial = await service.start();
      expect(initial, isNotNull);
      expect(initial!.path, '/cache/1-office.pkt');
      expect(initial.name, 'office.pkt');

      await _dispatchPlatformCall(channel.name, 'onIncomingFile', {
        'path': '/cache/2-branch.pkt',
        'name': 'branch.pkt',
      });
      await pumpEventQueue();

      expect(received, hasLength(1));
      expect(received.single.path, '/cache/2-branch.pkt');
      expect(received.single.name, 'branch.pkt');
    });

    test('disabled service returns null without invoking channel', () async {
      const channel = MethodChannel('test.incoming_pkt.disabled');
      var called = false;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        called = true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final service = IncomingPktService(channel: channel, enabled: false);
      addTearDown(service.dispose);

      expect(await service.start(), isNull);
      expect(called, isFalse);
    });
  });

  group('NetBuilderApp incoming .pkt routing', () {
    testWidgets(
      'opens cold-start and replaces warm-start .pkt in PktViewerScreen',
      (tester) async {
        const channel = MethodChannel('test.incoming_pkt.cold_warm');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getInitialFile') {
            return {
              'path': 'assets/labs/starter-trunk-repair.pkt',
              'name': 'Campus Lab.pkt',
            };
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final service = IncomingPktService(channel: channel, enabled: true);
        addTearDown(service.dispose);

        await tester.pumpWidget(NetBuilderApp(incomingPktService: service));
        await _finishViewerLoading(tester);

        expect(find.byType(PktViewerScreen), findsOneWidget);
        expect(find.text('Campus Lab.pkt'), findsOneWidget);
        expect(find.text('Decoded file'), findsOneWidget);
        expect(find.text('6 devices'), findsOneWidget);
        expect(find.text('5 cables'), findsOneWidget);
        expect(find.byType(TopologyCanvas), findsOneWidget);

        // Warm-start arrival replaces the viewer route cleanly instead of
        // stacking multiple viewers.
        await _dispatchPlatformCall(channel.name, 'onIncomingFile', {
          'path': 'assets/labs/starter-ospf-area.pkt',
          'name': 'OSPF Exam.pkt',
        });
        await _finishViewerLoading(tester);

        expect(find.byType(PktViewerScreen), findsOneWidget);
        expect(find.text('OSPF Exam.pkt'), findsOneWidget);
        expect(find.text('Campus Lab.pkt'), findsNothing);
        expect(find.byType(TopologyCanvas), findsOneWidget);

        await tester.tap(find.text('Edit layout'));
        await tester.pumpAndSettle();
        await tester.drag(
          find.bySemanticsLabel(RegExp(r'^[^ ]+ R1\.')),
          const Offset(35, 27),
        );
        await tester.pumpAndSettle();
        expect(find.text('Edited lab'), findsOneWidget);
        await _dispatchPlatformCall(channel.name, 'onIncomingFile', {
          'path': 'assets/labs/starter-trunk-repair.pkt',
          'name': 'Campus Lab.pkt',
        });
        await _finishViewerLoading(tester);
        expect(find.text('Campus Lab.pkt'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('OSPF Exam.pkt'), findsOneWidget);
        expect(find.text('Edited lab'), findsOneWidget);
      },
    );

    testWidgets('shows snackbar instead of crashing on native error payload', (
      tester,
    ) async {
      const channel = MethodChannel('test.incoming_pkt.error');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getInitialFile') {
          return {'error': 'Could not read shared file.', 'name': 'broken.pkt'};
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final service = IncomingPktService(channel: channel, enabled: true);
      addTearDown(service.dispose);

      await tester.pumpWidget(NetBuilderApp(incomingPktService: service));
      await tester.pumpAndSettle();

      expect(find.byType(PktViewerScreen), findsNothing);
      expect(find.text('Could not read shared file.'), findsOneWidget);
    });
  });

  group('Android native manifest and MainActivity contract', () {
    test('registers .pkt intent filters and incoming file channel', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(manifest, contains('android.intent.action.VIEW'));
      expect(manifest, contains('android.intent.action.SEND'));
      expect(manifest, contains('.*\\\\.pkt'));
      expect(manifest, contains('application/octet-stream'));

      final activity = File(
        'android/app/src/main/kotlin/com/netbuilder/net_builder/MainActivity.kt',
      ).readAsStringSync();
      expect(activity, contains('com.netbuilder.net_builder/incoming_files'));
      expect(activity, contains('getInitialFile'));
      expect(activity, contains('onIncomingFile'));
      expect(activity, contains('FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY'));
    });
  });
}

Future<void> _dispatchPlatformCall(
  String channelName,
  String method,
  Object? arguments,
) async {
  final data = const StandardMethodCodec().encodeMethodCall(
    MethodCall(method, arguments),
  );
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(channelName, data, (_) {});
}

Future<void> _finishViewerLoading(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    final hasViewer = find.byType(PktViewerScreen).evaluate().isNotEmpty;
    final hasSpinner = find
        .byType(CircularProgressIndicator)
        .evaluate()
        .isNotEmpty;
    if (hasViewer && !hasSpinner) break;
  }
  await tester.pumpAndSettle();
}
