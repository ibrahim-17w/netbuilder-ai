import 'package:flutter/material.dart';

enum PortEvidence {
  adminDisabled,
  carrierAbsent,
  lineProtocolDown,
  portOperational,
}

final class InterfaceStateSample {
  final String id, name, output;
  final PortEvidence answer;
  const InterfaceStateSample(this.id, this.name, this.output, this.answer);

  static const samples = [
    InterfaceStateSample(
      'admin',
      'GigabitEthernet0/1',
      'GigabitEthernet0/1 is administratively down, line protocol is down',
      PortEvidence.adminDisabled,
    ),
    InterfaceStateSample(
      'carrier',
      'GigabitEthernet0/2',
      'GigabitEthernet0/2 is down, line protocol is down',
      PortEvidence.carrierAbsent,
    ),
    InterfaceStateSample(
      'protocol',
      'Serial0/0/0',
      'Serial0/0/0 is up, line protocol is down',
      PortEvidence.lineProtocolDown,
    ),
    InterfaceStateSample(
      'up',
      'GigabitEthernet0/3',
      'GigabitEthernet0/3 is up, line protocol is up',
      PortEvidence.portOperational,
    ),
  ];
}

class InterfaceStateLessonTile extends StatelessWidget {
  final bool arabic;
  const InterfaceStateLessonTile({super.key, required this.arabic});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.settings_ethernet),
    title: Text(arabic ? 'قراءة حالة الواجهة' : 'Read an interface state'),
    subtitle: Text(
      arabic
          ? 'ميّز بين الإيقاف الإداري وحالة الوصلة والبروتوكول.'
          : 'Tell administrative shutdown from physical link and line protocol.',
    ),
    onTap: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InterfaceStateLessonScreen(arabic: arabic),
      ),
    ),
  );
}

class InterfaceStateLessonScreen extends StatefulWidget {
  final bool arabic;
  const InterfaceStateLessonScreen({super.key, required this.arabic});

  @override
  State<InterfaceStateLessonScreen> createState() =>
      _InterfaceStateLessonState();
}

class _InterfaceStateLessonState extends State<InterfaceStateLessonScreen> {
  int _index = 0;
  PortEvidence? _answer;
  bool _submitted = false;
  String t(String en, String ar) => widget.arabic ? ar : en;

  String _label(PortEvidence value) => switch (value) {
    PortEvidence.adminDisabled => t(
      'Disabled by local configuration',
      'أوقفتها الإعدادات المحلية',
    ),
    PortEvidence.carrierAbsent => t(
      'The physical link is not up',
      'الوصلة الفيزيائية ليست مرفوعة',
    ),
    PortEvidence.lineProtocolDown => t(
      'Carrier is up; line protocol is down',
      'الإشارة موجودة لكن بروتوكول الخط متوقف',
    ),
    PortEvidence.portOperational => t(
      'Both interface and protocol are up',
      'الواجهة وبروتوكول الخط يعملان',
    ),
  };

  String _explanation(PortEvidence answer) => switch (answer) {
    PortEvidence.adminDisabled => t(
      '“Administratively down” indicates an explicit local shutdown. Check the intended port configuration first; this sample does not tell you whether the cable is healthy.',
      'عبارة administratively down تدل على إيقاف محلي صريح. افحص إعداد المنفذ المقصود أولاً؛ هذه العينة لا تثبت سلامة الكابل.',
    ),
    PortEvidence.carrierAbsent => t(
      'The interface is down without an administrative shutdown. Check the cable or optic, peer port, and physical compatibility. The output alone does not identify the failed part.',
      'الواجهة متوقفة دون إيقاف إداري. افحص الكابل أو الوحدة الضوئية والمنفذ المقابل والتوافق الفيزيائي. لا يحدد الخرج وحده الجزء المعطّل.',
    ),
    PortEvidence.lineProtocolDown => t(
      'The serial interface has carrier, but its line protocol is down. Compare both ends’ encapsulation and keepalives. This is not proof of local shutdown or of a broken cable.',
      'واجهة الاتصال التسلسلي تستقبل الإشارة، لكن بروتوكول الخط متوقف. قارن تغليف الطرفين ورسائل التحقق من الاستمرارية. هذا لا يثبت إيقافاً محلياً أو تلف الكابل.',
    ),
    PortEvidence.portOperational => t(
      'This sample reports up/up. That supports local link operation, not end-to-end reachability; verify addressing and the actual planned path separately.',
      'تظهر العينة up/up، ما يدعم عمل الوصلة المحلية فقط ولا يثبت إمكانية الوصول من طرف إلى طرف. افحص العنونة والمسار المخطط بشكل منفصل.',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final sample = InterfaceStateSample.samples[_index];
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('Read an interface state', 'قراءة حالة الواجهة')),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t(
                  'Read the sample output before choosing. This lesson runs no commands and connects to no device.',
                  'اقرأ الخرج التجريبي قبل الاختيار. هذا التمرين لا ينفّذ أوامر ولا يتّصل بأي جهاز.',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: const Key('interface-state-sample'),
                initialValue: _index,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('Sample', 'العينة')),
                items: [
                  for (var i = 0; i < InterfaceStateSample.samples.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${i + 1} · ${InterfaceStateSample.samples[i].name}',
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (i) {
                  if (i == null) return;
                  setState(() {
                    _index = i;
                    _answer = null;
                    _submitted = false;
                  });
                },
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    'R1# show interfaces ${sample.name}\n${sample.output}',
                    key: const Key('interface-state-output'),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
              ),
              Text(
                t(
                  'What can you conclude from these two states?',
                  'ماذا تستنتج من الحالتين؟',
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final value in PortEvidence.values)
                    ChoiceChip(
                      key: ValueKey('interface-state-${value.name}'),
                      label: Text(_label(value)),
                      selected: _answer == value,
                      onSelected: (_) => setState(() {
                        _answer = value;
                        _submitted = false;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('interface-state-check'),
                onPressed: _answer == null
                    ? null
                    : () => setState(() => _submitted = true),
                child: Text(t('Check the evidence', 'تحقّق من الاستنتاج')),
              ),
              if (_submitted)
                Card(
                  key: const Key('interface-state-resolution'),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _answer == sample.answer
                              ? t('Correct', 'صحيح')
                              : t(
                                  'Read the two states again',
                                  'راجع الحالتين مجدداً',
                                ),
                        ),
                        const SizedBox(height: 6),
                        Text(_explanation(sample.answer)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
