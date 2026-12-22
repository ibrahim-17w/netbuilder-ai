import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/labs/lab_submission_service.dart';

class VerifiedPkt {
  static const key = 'pkt.latest_user_verified.v1';
  static Future<({String hash, String name})?> latest() async {
    final value = (await SharedPreferences.getInstance()).getString(key);
    if (value == null) return null;
    final map = jsonDecode(value);
    if (map is! Map || map['hash'] is! String || map['name'] is! String)
      return null;
    return (hash: map['hash'] as String, name: map['name'] as String);
  }

  static Future<void> keep(LabFileInspection data, {Directory? root}) async {
    await LabFileArchive.keep(data, root: root);
    if (!await (await SharedPreferences.getInstance()).setString(
      key,
      jsonEncode({'hash': data.hash, 'name': data.name}),
    )) {
      throw StateError('Could not store the verified revision.');
    }
  }
}

Future<bool> showPktChecklist(
  BuildContext context,
  LabFileInspection file,
  bool ar,
) async {
  String t(String en, String arabic) => ar ? arabic : en;
  final answers = <int>{};
  final checks = [
    t(
      'I reopened this exact file in the target app.',
      'أعدت فتح هذا الملف نفسه في التطبيق المستهدف.',
    ),
    t(
      'I compared device and link counts with the saved design.',
      'قارنت عدد الأجهزة والوصلات بالتصميم المحفوظ.',
    ),
    t(
      'I tested the required behavior, including permitted and blocked paths where applicable.',
      'اختبرت السلوك المطلوب بما فيه المسارات المسموحة والمحظورة عند الحاجة.',
    ),
  ];
  return await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: Text(t('Reopen checklist', 'قائمة التحقق بعد الفتح')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t('Saved file:', 'الملف المحفوظ:') +
                        ' ' +
                        file.name +
                        ' · ' +
                        file.hash.substring(0, 12),
                  ),
                  Text(
                    t('Expected from saved file', 'المتوقع من الملف المحفوظ') +
                        ': ' +
                        file.evidence.devices.length.toString() +
                        ' ' +
                        t('devices', 'أجهزة') +
                        ', ' +
                        file.evidence.links.length.toString() +
                        ' ' +
                        t('links', 'وصلات'),
                  ),
                  Text(
                    t(
                      'Your observations, not an automated connectivity test:',
                      'ملاحظاتك أنت، وليست اختبار اتصال آلياً:',
                    ),
                  ),
                  for (var i = 0; i < checks.length; i++)
                    CheckboxListTile(
                      value: answers.contains(i),
                      title: Text(checks[i]),
                      onChanged: (value) => update(() {
                        if (value == true) {
                          answers.add(i);
                        } else {
                          answers.remove(i);
                        }
                      }),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(t('Cancel', 'إلغاء')),
              ),
              FilledButton(
                onPressed: answers.length == checks.length
                    ? () => Navigator.pop(context, true)
                    : null,
                child: Text(
                  t('Keep verified copy', 'احتفظ بالنسخة المتحقق منها'),
                ),
              ),
            ],
          ),
        ),
      ) ??
      false;
}
