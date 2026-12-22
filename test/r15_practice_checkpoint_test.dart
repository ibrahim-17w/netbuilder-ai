import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/predict_network_screen.dart';
import 'package:net_builder/screens/vlan_tagging_lesson_screen.dart';
import 'package:net_builder/services/labs/lab_compatibility.dart';
import 'package:net_builder/services/labs/lab_grading.dart';
import 'package:net_builder/services/labs/prediction_checkpoint_store.dart';
import 'package:net_builder/widgets/pkt_compatibility_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final ar in [false, true]) {
    final lang = ar ? 'Arabic' : 'English';
    String tr(String en, String arabic) => ar ? arabic : en;
    testWidgets(
      '$lang resumes exact branch, prediction, evidence, and resets',
      (t) async {
        const other = MaterialApp(home: Scaffold(body: Text('Other route')));
        final practice = MaterialApp(home: PredictNetworkScreen(arabic: ar));
        await t.pumpWidget(practice);
        await t.pumpAndSettle();
        await tap(t, find.text('VLAN'));
        await tap(t, find.text(tr('Yes', 'نعم')));
        await tap(t, find.text(tr('Reveal answer', 'اكشف الإجابة')));
        expect(find.byKey(const Key('prediction-contrast')), findsOneWidget);
        await tap(
          t,
          find.text(tr('Change one condition', 'غيّر شرطاً واحداً')),
        );
        await tap(t, find.text(tr('No', 'لا')));
        await tap(t, find.text(tr('Reveal answer', 'اكشف الإجابة')));
        expect(find.byKey(const Key('prediction-contrast')), findsOneWidget);
        final state = await PredictionCheckpointStore.read();
        expect(state, (
          lesson: 1,
          variant: true,
          prediction: false,
          revealed: true,
        ));
        await t.pumpWidget(other);
        await t.pumpWidget(practice);
        await t.pumpAndSettle();
        expect(find.byKey(const Key('prediction-contrast')), findsNothing);
        await tap(t, find.text(tr('Resume checkpoint', 'استئناف المتابعة')));
        expect(find.byKey(const Key('prediction-contrast')), findsOneWidget);
        expect(
          t
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'VLAN'))
              .selected,
          isTrue,
        );
        expect(
          t
              .widget<ChoiceChip>(
                find.widgetWithText(ChoiceChip, tr('No', 'لا')),
              )
              .selected,
          isTrue,
        );
        await tap(t, find.text(tr('Reset checkpoint', 'مسح نقطة المتابعة')));
        expect(await PredictionCheckpointStore.read(), isNull);
        expect(find.byKey(const Key('prediction-contrast')), findsNothing);
      },
    );

    testWidgets('$lang offers a separate alternative without awarding points', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 730);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      PktCompatibilityReport report({bool exam = false}) =>
          PktCompatibilityReport(
            fileName: 'fixture.pkt',
            byteSize: 12,
            hash: 'fixture',
            state: PktCompatibilityState.partial,
            savedVersion: '9',
            formatRoot: 'fixture',
            decoded: true,
            deviceCount: 2,
            linkCount: 1,
            inventoryComplete: false,
            configRead: 0,
            configCapable: 2,
            limitations: const [],
            repair: const PktCompatibilityRepair.unavailable(),
            examActive: exam,
            grade: const PktCompatibilityGrade(
              summary: '0 earned; 1 pending',
              summaryAr: 'صفر نقاط؛ هدف معلق',
              earned: 0,
              totalPoints: 1,
              assessed: 0,
              pending: 1,
              objectives: [
                PktCompatibilityObjective(
                  title: 'Original trunk objective',
                  titleAr: 'الهدف الأصلي للوصلة',
                  status: PktCompatibilityCheck.notChecked,
                  requirementType: LabRequirementType.trunkCarries,
                  observed: 'Missing configuration',
                  observedAr: 'التكوين غير متاح',
                ),
                PktCompatibilityObjective(
                  title: 'Unverified OSPF',
                  titleAr: 'OSPF غير متحقق منه',
                  status: PktCompatibilityCheck.notChecked,
                  requirementType: LabRequirementType.ospfProcesses,
                  observed: 'Missing configuration',
                  observedAr: 'التكوين غير متاح',
                ),
              ],
            ),
          );
      Widget host(PktCompatibilityReport data) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PktCompatibilityPanel(report: data, arabic: ar),
          ),
        ),
      );
      final data = report();
      await t.pumpWidget(host(data));
      final button = find.text(
        tr('Try simulator-only practice', 'جرّب التدريب بالمحاكاة فقط'),
      );
      expect(button, findsOneWidget);
      await tap(t, button);
      expect(
        find.textContaining(
          tr('Changed practice objective', 'الهدف التدريبي البديل'),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          tr('not equivalent evidence', 'وليس دليلاً مكافئًا'),
        ),
        findsOneWidget,
      );
      await tap(t, find.text(tr('Cancel', 'إلغاء')));
      expect(find.byType(VlanTaggingLessonScreen), findsNothing);
      await tap(t, button);
      await tap(t, find.text(tr('Open separate practice', 'فتح تمرين منفصل')));
      expect(find.byType(VlanTaggingLessonScreen), findsOneWidget);
      await tap(t, find.byType(BackButton));
      expect(data.grade!.pending, 1);
      expect(data.grade!.earned, 0);
      expect(button, findsOneWidget);
      await t.pumpWidget(host(report(exam: true)));
      expect(button, findsNothing);
    });
  }
}
