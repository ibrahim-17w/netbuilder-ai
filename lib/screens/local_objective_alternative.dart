import 'package:flutter/material.dart';

import '../services/labs/lab_grading.dart';
import 'offline_practice_lessons_screen.dart';
import 'vlan_tagging_lesson_screen.dart';

enum LocalObjectiveAlternative {
  dhcpLease,
  allowedVlan;

  static LocalObjectiveAlternative? supportedFor(
    LabRequirementType? original,
  ) => switch (original) {
    LabRequirementType.dhcpPool || LabRequirementType.hostsDhcp => dhcpLease,
    LabRequirementType.trunkCarries => allowedVlan,
    _ => null,
  };
}

Future<void> showLocalObjectiveAlternative(
  BuildContext context, {
  required LocalObjectiveAlternative alternative,
  required String original,
  required bool arabic,
}) async {
  String t(String en, String ar) => arabic ? ar : en;
  final name = switch (alternative) {
    LocalObjectiveAlternative.dhcpLease => t(
      'Predict a lease in a one-server, directly connected DHCP exercise.',
      'توقّع منح إيجار في تمرين DHCP مبسّط بخادم متصل مباشرةً.',
    ),
    LocalObjectiveAlternative.allowedVlan => t(
      'Follow one example VLAN across a simulated two-switch trunk.',
      'تتبّع شبكة VLAN واحدة عبر وصلة صاعدة بين مبدّلين في المحاكاة.',
    ),
  };
  final approved = await showDialog<bool>(
    context: context,
    builder: (dialog) => Directionality(
      textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
      child: AlertDialog(
        title: Text(t('Simulator-only alternative', 'بديل للمحاكاة فقط')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${t('Original objective (not checked)', 'الهدف الأصلي (لم يُفحص)')}: $original',
              ),
              const SizedBox(height: 8),
              Text(
                '${t('Changed practice objective', 'الهدف التدريبي البديل')}: $name',
              ),
              const SizedBox(height: 8),
              Text(
                t(
                  'This is a separate, simplified simulator exercise. It is not equivalent evidence. Your original objective, saved file and grade stay unchanged.',
                  'هذا تمرين محاكاة منفصل ومبسّط، وليس دليلاً مكافئًا. لا يتغيّر هدفك الأصلي ولا الملف المحفوظ ولا درجتك.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(t('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(t('Open separate practice', 'فتح تمرين منفصل')),
          ),
        ],
      ),
    ),
  );
  if (approved != true || !context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Directionality(
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
        child: switch (alternative) {
          LocalObjectiveAlternative.dhcpLease => OfflinePracticeLessonScreen(
            lesson: OfflinePracticeLesson.dhcp,
            arabic: arabic,
          ),
          LocalObjectiveAlternative.allowedVlan => VlanTaggingLessonScreen(
            arabic: arabic,
          ),
        },
      ),
    ),
  );
}
