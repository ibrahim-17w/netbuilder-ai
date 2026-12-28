import 'dart:convert';
import 'dart:typed_data';
import 'package:net_builder/services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/screens/plan_engineering_review.dart';
import 'package:net_builder/services/plan_resource_ledger.dart';

class Capture extends Fake implements FileDialogs {
  String? output;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
    String? mimeType,
  }) async {
    expect(fileName, 'network-handoff.csv');
    output = utf8.decode(bytes);
    return Uri.file(fileName);
  }
}

void main() {
  final p = NetworkIntent.parseSimple(
    'lan',
    '1 router, 1 switch and 2 PCs on LAN 192.168.8.0/24',
  );
  test(
    'handoff follows saved addressing, never renumbers and exposes growth',
    () {
      final before = p.toJson(includeSecrets: false).toString();
      final l = PlanResourceLedger(p, growth: 5);
      for (final a in p.addressing) {
        expect(l.rows.any((r) => r[0] == a.node && r[5] == a.ipCidr), isTrue);
      }
      expect(l.addresses.join(' '), contains('after 5 planned'));
      expect(l.hardware, isNotEmpty);
      expect(l.rows.where((r) => r[0] == 'PC1').first[7], isNotEmpty);
      expect(l.csv, contains('"Portable label"'));
      expect(p.toJson(includeSecrets: false).toString(), before);
    },
  );
  testWidgets(
    'engineering review opens actual worksheet and explicitly offers CSV',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: PlanEngineeringReview(plan: p, brief: '', style: 'tree'),
        ),
      );
      await t.tap(find.text('Plan resource worksheet'));
      await t.pumpAndSettle();
      expect(find.text('Addresses and DHCP exclusions'), findsOneWidget);
      await t.enterText(find.byType(TextField), '5');
      await t.pump();
      expect(find.textContaining('after 5 planned'), findsWidgets);
      await t.scrollUntilVisible(
        find.text('Export handoff CSV'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      final previous = FileDialogs.instance;
      final capture = Capture();
      FileDialogs.instance = capture;
      addTearDown(() => FileDialogs.instance = previous);
      expect(capture.output, isNull);
      await t.tap(find.text('Export handoff CSV'));
      await t.pumpAndSettle();
      expect(capture.output, contains('"PC1"'));
      expect(find.text('CSV saved.'), findsOneWidget);
    },
  );
}
