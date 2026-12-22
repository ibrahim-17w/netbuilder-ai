import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/brief_evidence_review.dart';

class BriefEvidenceScreen extends StatefulWidget {
  final NetworkIntent plan;
  const BriefEvidenceScreen({super.key, required this.plan});

  @override
  State<BriefEvidenceScreen> createState() => _BriefEvidenceScreenState();
}

class _BriefEvidenceScreenState extends State<BriefEvidenceScreen> {
  final _brief = TextEditingController();
  List<BriefEvidenceRow>? _rows;

  @override
  void dispose() {
    _brief.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String en, String arabic) => ar ? arabic : en;
    String status(BriefEvidenceState state) => switch (state) {
      BriefEvidenceState.modeled => t('Modeled', 'موجود في المخطط'),
      BriefEvidenceState.mismatch => t('Does not match', 'غير مطابق'),
      BriefEvidenceState.unproven => t('Not proven', 'غير مثبت'),
      BriefEvidenceState.unsupported => t('Not checked here', 'لا يُفحص هنا'),
    };
    return Scaffold(
      appBar: AppBar(title: Text(t('Requirement coverage', 'تغطية المتطلبات'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            t(
              'Review the current model without changing it. This does not prove a saved file or a working network. Paste up to 24 requirements, one per line.',
              'راجع المخطط الحالي دون تعديله. لا يثبت هذا أن الملف المحفوظ أو الشبكة يعملان. ألصق حتى ٢٤ متطلبًا، كل متطلب في سطر.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('evidence-brief-input'),
            controller: _brief,
            minLines: 3,
            maxLines: 6,
            maxLength: 3000,
            decoration: InputDecoration(
              labelText: t('Source brief', 'وصف المتطلبات'),
            ),
            onChanged: (_) {
              if (_rows != null) setState(() => _rows = null);
            },
          ),
          Text(
            t(
              'For exact matches use examples like these:',
              'للمطابقة الدقيقة استخدم أمثلة كهذه:',
            ),
          ),
          const Text(
            '3 PCs\nDepartment Engineering uses VLAN 20\nDHCP pool Lab on R1\nDNS on SRV1',
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              key: const Key('review-brief-evidence'),
              onPressed: () => setState(
                () =>
                    _rows = BriefEvidenceReview.check(widget.plan, _brief.text),
              ),
              child: Text(t('Check this plan', 'افحص المخطط')),
            ),
          ),
          if (_rows?.isEmpty ?? false)
            Text(
              t(
                'Enter at least one requirement.',
                'أدخل متطلبًا واحدًا على الأقل.',
              ),
            ),
          for (final row in _rows ?? const <BriefEvidenceRow>[])
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status(row.state),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    Text(row.requirement),
                    if (row.objects.isNotEmpty)
                      SelectableText(
                        row.objects.join('\n'),
                        textDirection: TextDirection.ltr,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
