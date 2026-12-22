import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/pkt_verification.dart';
import 'package:net_builder/services/network_advice_evidence.dart';
import 'package:net_builder/services/network_study_entry.dart';
import 'package:net_builder/widgets/pkt_verification_status.dart';

const _note = NetworkStudyEntry(
  id: 'provenance-test',
  title: 'Test',
  titleAr: 'اختبار',
  aliases: [],
  english: 'Example explanation',
  arabic: 'شرح تجريبي',
  sourceLabel: 'RFC 2328; Cisco configuration guide',
);
const _unsourced = NetworkStudyEntry(
  id: 'unsourced-test',
  title: 'Test',
  titleAr: 'اختبار',
  aliases: [],
  english: 'No cited source',
  arabic: 'دون مرجع',
);

void main() {
  test(
    'only existing sources are shown, never promoted to release-level support',
    () {
      final english = NetworkAdviceEvidence.study(_note, arabic: false);
      expect(
        english,
        contains('Standards and specification references: RFC 2328'),
      );
      expect(
        english,
        contains('Documentation references: Cisco configuration guide'),
      );
      expect(
        NetworkAdviceEvidence.study(_note, arabic: true),
        contains('المعايير'),
      );
      expect(
        NetworkAdviceEvidence.study(_unsourced, arabic: false),
        'No cited source',
      );
      expect(
        NetworkAdviceEvidence.unknownVersionSupport(
          'Does GNS3 version 2.2.54 support this?',
          arabic: false,
        ),
        contains('GNS3 2.2.54'),
      );
      expect(
        NetworkAdviceEvidence.unknownVersionSupport(
          'هل يدعم Packet Tracer 8.2.2 هذا البروتوكول؟',
          arabic: true,
        ),
        contains('غير متحقّق'),
      );
      expect(
        NetworkAdviceEvidence.unknownVersionSupport(
          'Generate a Packet Tracer lab with HSRP support',
          arabic: false,
        ),
        isNull,
      );
    },
  );

  testWidgets(
    'compact Arabic saved-file passes do not become native runtime passes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: PktVerificationStatus(
              verification: PktVerificationSummary(
                generatedState: PktVerificationCheckState.passed,
                readBackState: PktVerificationCheckState.passed,
              ),
            ),
          ),
        ),
      );
      final native = tester.getSemantics(
        find.byKey(const ValueKey('pkt-verification-native-open')),
      );
      expect(native.label, contains('لم يُفحص'));
      expect(find.textContaining('يبقى التوافق'), findsOneWidget);
      expect(find.textContaining('إفادة المستخدم'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
}
