import 'dart:io';
import 'package:net_builder/services/labs/lab_submission_service.dart';
import 'package:net_builder/services/pkt/pkt_native_export_parity.dart';
import 'package:net_builder/services/pkt_plan_import_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt/pkt_config_preservation.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/widgets/pkt_acceptance_pack.dart';

void main() {
  test(
    'two real saved labs expose retained and changed IOS config before export',
    () async {
      final original = File('test/fixtures/labs/trunk-correct.pkt');
      final before = await original.readAsBytes();
      final plan = PktPlanImportService.fromBytes(before).intent;
      expect(plan.importedConfigDigests, isNotEmpty);
      expect(
        plan.toPlannerJson().containsKey('importedConfigDigests'),
        isFalse,
      );
      final unchanged = await LabSubmissionService.inspectFile(
        path: original.path,
      );
      final kept = await NativeExportParity.inspect(
        original,
        plan,
        unchanged.audit,
        {},
      );
      expect(
        kept.any((s) => s.contains('imported IOS line occurrences matched')),
        isTrue,
      );
      final other = File('test/fixtures/labs/trunk-implicit-all.pkt');
      final inspected = await LabSubmissionService.inspectFile(
        path: other.path,
      );
      final changes = await NativeExportParity.inspect(
        other,
        plan,
        inspected.audit,
        {},
      );
      expect(
        changes.any((s) => s.contains('Possible config loss')),
        isTrue,
        reason: changes.join('\n'),
      );
      expect(await original.readAsBytes(), before);
    },
  );
  test('unsupported lines remain scoped to interface and duplicate counts', () {
    final raw = [
      'interface FastEthernet0/1',
      ' custom unmodeled',
      ' custom unmodeled',
      '!',
      'interface FastEthernet0/2',
      '!',
    ];
    final base = PktConfigPreservation.fingerprint(raw);
    expect(base.join(), isNot(contains('custom')));
    final plan = NetworkIntent(
      projectName: 'my import',
      importedConfigDigests: {'S': base},
    );
    final same = NetworkIntent.fromJson(
      plan.toJson(),
    ).copyWith(projectName: 'rebuild');
    expect(
      PktConfigPreservation.compare(same.importedConfigDigests, {
        'S': base,
      }).single,
      contains('all 4'),
    );
    final moved = PktConfigPreservation.fingerprint([
      'interface FastEthernet0/1',
      ' custom unmodeled',
      '!',
      'interface FastEthernet0/2',
      ' custom unmodeled',
    ]);
    expect(
      PktConfigPreservation.compare({'S': base}, {'S': moved}).single,
      contains('1 missing'),
    );
    expect(
      PktConfigPreservation.compare({'S': base}, {}).single,
      contains('unverified'),
    );
  });
  test(
    'manual acceptance pack binds file, both endpoints and policy, never a simulated pass',
    () {
      final text = nativeAcceptancePack(
        'revision123',
        'PC1',
        '10.0.1.2',
        '10.0.1.1',
        'PC2',
        '10.0.2.2',
        '10.0.2.1',
      );
      for (final bit in [
        'revision123',
        'NOT RUN',
        'ipconfig /renew',
        'nslookup',
        'From PC1 to PC2',
        'From PC2 to PC1',
        'isolate',
        'ping 10.0.1.1',
        'ping 10.0.2.1',
      ]) {
        expect(text, contains(bit));
      }
    },
  );
}
