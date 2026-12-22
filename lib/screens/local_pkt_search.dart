import 'package:flutter/material.dart';

class LocalPktHit {
  final String name;
  final String hash;
  final String revision;
  final String? path;
  const LocalPktHit({
    required this.name,
    required this.hash,
    this.revision = '',
    this.path,
  });

  bool get exactHash => RegExp(r'^[a-f0-9]{64}$').hasMatch(hash);

  bool matches(String query) {
    final words = query.trim().toLowerCase().split(RegExp(r'\s+'));
    final fields = [name.toLowerCase(), hash, revision.toLowerCase()];
    return words.every((word) => fields.any((field) => field.contains(word)));
  }
}

Future<LocalPktHit?> searchLocalPkt(
  BuildContext context,
  List<LocalPktHit> entries,
  bool arabic,
) {
  String t(String en, String ar) => arabic ? ar : en;
  var query = '';
  return showDialog<LocalPktHit>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final shown = entries.where((entry) => entry.matches(query)).toList();
        return Directionality(
          textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
          child: AlertDialog(
            title: Text(
              t('Find local .pkt files', 'البحث في ملفات .pkt المحلية'),
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      labelText: t(
                        'Filename, plan revision, or SHA-256',
                        'الاسم أو نسخة المخطط أو بصمة SHA-256',
                      ),
                    ),
                    onChanged: (value) => update(() => query = value),
                  ),
                  if (shown.isEmpty)
                    Text(
                      t(
                        'No matching local records.',
                        'لا توجد سجلات محلية مطابقة.',
                      ),
                    ),
                  if (shown.isNotEmpty)
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: shown.length,
                        itemBuilder: (_, index) {
                          final row = shown[index];
                          return ListTile(
                            title: Text(
                              row.name,
                              textDirection: TextDirection.ltr,
                            ),
                            subtitle: Text(
                              [
                                if (row.revision.isNotEmpty)
                                  '${t('Plan revision', 'نسخة المخطط')}: ${row.revision}',
                                row.hash,
                              ].join('\n'),
                              textDirection: TextDirection.ltr,
                            ),
                            onTap: () => Navigator.pop(context, row),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t('Close', 'إغلاق')),
              ),
            ],
          ),
        );
      },
    ),
  );
}
