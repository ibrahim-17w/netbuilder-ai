import 'package:flutter/material.dart';
import '../widgets/accessible_readout.dart';
import '../services/labs/packet_journey.dart';

class PacketJourneyTile extends StatelessWidget {
  const PacketJourneyTile({super.key, this.arabic = false});
  final bool arabic;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.swap_horiz),
    title: Text(arabic ? 'رحلة الحزمة' : 'Packet Journey'),
    subtitle: Text(
      arabic
          ? 'شاهد تعلّم ARP وعناوين MAC في مختبر محلي.'
          : 'See ARP and switch MAC learning in a local practice network.',
    ),
    onTap: () => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => PacketJourneyScreen(arabic: arabic)),
    ),
  );
}

class PacketJourneyScreen extends StatefulWidget {
  const PacketJourneyScreen({super.key, this.arabic = false});
  final bool arabic;
  @override
  State<PacketJourneyScreen> createState() => _PacketJourneyScreenState();
}

class _PacketJourneyScreenState extends State<PacketJourneyScreen> {
  final _lab = PacketJourney();
  JourneyHost _target = PacketJourney.hosts[1];
  JourneyRun? _run;
  int _cursor = 0;
  bool _predict = false;
  final _predictions = <int, Set<String>>{};
  String t(String en, String ar) => widget.arabic ? ar : en;

  String frame(JourneyFrame f) => switch (f) {
    JourneyFrame.arpRequest => t('ARP request', 'طلب ARP'),
    JourneyFrame.arpReply => t('ARP reply', 'رد ARP'),
    JourneyFrame.echoRequest => t('ICMP echo request', 'طلب الصدى ICMP'),
    JourneyFrame.echoReply => t('ICMP echo reply', 'رد الصدى ICMP'),
  };

  String action(JourneyStep step) => switch (step.frame) {
    JourneyFrame.arpRequest => t(
      'The switch learns the sender’s MAC and floods the broadcast. Only the owner of the requested IP answers.',
      'يتعلّم المحوّل عنوان MAC للمرسل ويعمّم رسالة البثّ. يجيب فقط صاحب عنوان IP المطلوب.',
    ),
    JourneyFrame.arpReply => t(
      'The switch learns the replying host’s MAC. The requester can now address its ping to that MAC.',
      'يتعلّم المحوّل عنوان MAC للمضيف المجيب. يمكن الآن إرسال طلب الصدى إلى ذلك العنوان.',
    ),
    _ => t(
      'The switch forwards to the learned port. The other host does not receive this unicast.',
      'يمرّر المحوّل الإطار إلى المنفذ الذي تعلّمه. لا يستقبل المضيف الآخر هذه الرسالة الأحادية.',
    ),
  };

  Widget tables(String heading, JourneyState state) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AccessibleReadout(
            label: heading,
            heading: true,
            child: Text(
              heading,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: 8),
          Text(t('Host ARP: IP → MAC', 'جدول ARP للمضيف: عنوان IP إلى MAC')),
          if (state.arp.isEmpty)
            Text(t('No ARP entries', 'لا توجد إدخالات ARP'))
          else
            for (final e in state.arp)
              Text(
                '${e.host}: ${e.ip} → ${e.mac}',
                textDirection: TextDirection.ltr,
              ),
          const SizedBox(height: 8),
          Text(
            t(
              'Switch MAC: MAC → port',
              'جدول MAC للمحوّل: عنوان MAC إلى المنفذ',
            ),
          ),
          if (state.mac.isEmpty)
            Text(t('No MAC entries', 'لا توجد إدخالات MAC'))
          else
            for (final e in state.mac)
              Text('${e.mac} → ${e.port}', textDirection: TextDirection.ltr),
        ],
      ),
    ),
  );

  Widget _prediction(JourneyStep next) {
    final candidates = PacketJourney.hosts
        .where((h) => h != next.from)
        .toList();
    final options = [
      for (final host in candidates) <String>{host.name},
      {for (final host in candidates) host.name},
    ];
    return Card(
      key: ValueKey('journey-prompt-$_cursor'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t(
                '${frame(next.frame)} from ${next.from.name}: Which hosts will SW1 forward to?',
                '${frame(next.frame)} من ${next.from.name}: إلى أي أجهزة سيمرّر SW1 الإطار؟',
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final recipients in options)
                  OutlinedButton(
                    onPressed: () => setState(() {
                      _cursor++;
                      _predictions[_cursor] = recipients;
                    }),
                    child: Text(
                      recipients.join(' + '),
                      textDirection: TextDirection.ltr,
                    ),
                  ),
                TextButton(
                  onPressed: () => setState(() {
                    _cursor++;
                    _predictions.remove(_cursor);
                  }),
                  child: Text(
                    t('Reveal without predicting', 'اعرض الإطار دون توقّع'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _predictionResult(JourneyStep step) {
    final choice = _predictions[_cursor]!;
    final actual = {for (final host in step.deliveredTo) host.name};
    final correct =
        actual.length == choice.length && actual.containsAll(choice);
    final message = correct
        ? t('Correct prediction', 'توقّع صحيح')
        : t(
            'Not quite. The trace shows the actual recipients below.',
            'ليس تماماً. يعرض التتبّع أدناه الأجهزة التي استلمت الإطار.',
          );
    return AccessibleReadout(
      label: message,
      live: true,
      child: Text(message, key: const ValueKey('journey-prediction-result')),
    );
  }

  String _spokenStep(JourneyStep step, int count) {
    final recipients = step.deliveredTo.map((host) => host.name).join(', ');
    final finish = _cursor != count
        ? ''
        : t(' Echo reply received by PC-A.', ' تلقّى PC-A رد الصدى.');
    return t(
      'Step $_cursor of $count: ${frame(step.frame)}. From ${step.from.name}, through SW1, to $recipients. ${action(step)}$finish',
      'الخطوة $_cursor من $count: ${frame(step.frame)}. من ${step.from.name} عبر SW1 إلى $recipients. ${action(step)}$finish',
    );
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    final step = run == null || _cursor == 0 ? null : run.steps[_cursor - 1];
    final stepSpoken = step == null ? '' : _spokenStep(step, run!.steps.length);
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(t('Packet Journey', 'رحلة الحزمة'))),
        body: FocusTraversalGroup(
          policy: WidgetOrderTraversalPolicy(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t(
                  'Offline lesson: three hosts, one switch, one IPv4 subnet. No packets leave NetBuilder. Routing, loss, and table aging are not modeled.',
                  'درس محلي دون اتصال: ثلاثة مضيفين ومحوّل واحد وشبكة IPv4 فرعية واحدة. لا تغادر الحزم التطبيق. لا يشمل الدرس التوجيه أو الفقد أو انتهاء صلاحية الجداول.',
                ),
              ),
              const SizedBox(height: 12),
              for (final h in PacketJourney.hosts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${h.name}   ${h.ip}/24   ↔   SW1 ${h.port}',
                    textDirection: TextDirection.ltr,
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(t('Ping from PC-A to:', 'إرسال طلب صدى من PC-A إلى:')),
                  DropdownButton<JourneyHost>(
                    value: _target,
                    items: [
                      for (final h in PacketJourney.hosts.skip(1))
                        DropdownMenuItem(value: h, child: Text(h.name)),
                    ],
                    onChanged: (h) {
                      if (h != null) setState(() => _target = h);
                    },
                  ),
                  FilledButton(
                    onPressed: () => setState(() {
                      _run = _lab.ping(PacketJourney.hosts.first, _target);
                      _cursor = 0;
                      _predictions.clear();
                    }),
                    child: Text(t('Simulate ping', 'محاكاة طلب الصدى')),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _lab.reset();
                      _run = null;
                      _cursor = 0;
                      _predictions.clear();
                    }),
                    child: Text(t('Reset tables', 'مسح الجداول')),
                  ),
                ],
              ),
              tables(
                t('Before ping', 'قبل طلب الصدى'),
                run?.before ?? _lab.state,
              ),
              if (run != null) ...[
                if (!_predict &&
                    run.steps.first.frame == JourneyFrame.echoRequest)
                  Text(
                    t(
                      'Warm cache: the request starts with ICMP because the destination MAC is already known.',
                      'جدول ARP موجود: يبدأ طلب الصدى مباشرةً عبر ICMP لأن عنوان MAC للوجهة معروف.',
                    ),
                  ),
                SwitchListTile(
                  key: const ValueKey('journey-predict'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t('Predict the next hop', 'توقّع الوجهة التالية'),
                  ),
                  value: _predict,
                  onChanged: (value) => setState(() => _predict = value),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: _cursor == 0
                          ? null
                          : () => setState(() => _cursor--),
                      child: Text(t('Previous', 'السابق')),
                    ),
                    if (!_predict)
                      TextButton(
                        onPressed: _cursor == run.steps.length
                            ? null
                            : () => setState(() => _cursor++),
                        child: Text(t('Next frame', 'الإطار التالي')),
                      ),
                    TextButton(
                      onPressed: _cursor == run.steps.length
                          ? null
                          : () => setState(() => _cursor = run.steps.length),
                      child: Text(t('Show result', 'عرض النتيجة')),
                    ),
                  ],
                ),
                if (_predict &&
                    step != null &&
                    _predictions.containsKey(_cursor))
                  _predictionResult(step),
                if (_predict && _cursor < run.steps.length)
                  _prediction(run.steps[_cursor]),
                if (step != null) ...[
                  AccessibleReadout(
                    key: const ValueKey('packet-journey-live-step'),
                    label: stepSpoken,
                    heading: true,
                    live: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$_cursor/${run.steps.length}  ${frame(step.frame)}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${step.from.name} → SW1 → ${step.deliveredTo.map((h) => h.name).join(', ')}',
                          textDirection: TextDirection.ltr,
                        ),
                        Text(action(step)),
                        if (_cursor == run.steps.length)
                          Text(
                            t(
                              'Echo reply received by PC-A.',
                              'استقبل PC-A رد الصدى.',
                            ),
                          ),
                      ],
                    ),
                  ),
                  tables(
                    _cursor == run.steps.length
                        ? t('After ping', 'بعد طلب الصدى')
                        : t('After this frame', 'بعد هذا الإطار'),
                    step.state,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
