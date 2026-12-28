import 'package:flutter/material.dart';
import 'pkt_verified_vlan_proposal.dart';
import '../services/pkt/pkt_route_evidence.dart';

/// Local decision support. No network client, configuration writer or saved
/// policy override is available to this sheet.
class PktGuidedPingFix extends StatefulWidget {
  const PktGuidedPingFix({
    super.key,
    this.onTrial,
    required this.observation,
    required this.snapshot,
    required this.source,
    required this.destination,
    required this.destinationIp,
    required this.sourceIp,
    required this.predicted,
  });
  final Future<({String path, String comparison})> Function(String, int, int)?
  onTrial;
  final PingObservation? observation;
  final Map<String, dynamic> snapshot;
  final String source, destination, predicted;
  final String? sourceIp, destinationIp;
  @override
  State<PktGuidedPingFix> createState() => _Guide();
}

class _Guide extends State<PktGuidedPingFix> {
  bool? shouldReply;
  bool? directlyConnected;
  bool? arpResolved;
  List<String> owners(String address) {
    final names = <String>{};
    for (final x
        in (widget.snapshot['interfaces'] as List? ?? const [])
            .whereType<Map>()) {
      if (x['ip'] == address && x['device'] is String) names.add(x['device']);
    }
    for (final d
        in (widget.snapshot['devices'] as List? ?? const []).whereType<Map>()) {
      for (final x
          in (d['routerVlanInterfaces'] as List? ?? const [])
              .whereType<Map>()) {
        if (x['ip'] == address && d['name'] is String) names.add(d['name']);
      }
    }
    return names.where((n) => n.isNotEmpty).toList()..sort();
  }

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String e, String a) => ar ? a : e;
    final obs = widget.observation;
    final last = obs?.hops.where((h) => h != '*').lastOrNull;
    final from = widget.sourceIp, to = widget.destinationIp;
    final names = last == null ? <String>[] : owners(last);
    final gateway = PktRouteEvidence.gateway(
      widget.snapshot,
      widget.destination,
      to,
    );
    final actor = names.length == 1 ? names.single : (last ?? '?');
    Widget choice(String en, String ara, bool selected, VoidCallback set) =>
        ChoiceChip(
          label: Text(t(en, ara)),
          selected: selected,
          onSelected: (_) => set(),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t(
                      'Fix with AI: ping investigation',
                      'مساعد تشخيص فشل الاتصال',
                    ),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const CloseButton(),
              ],
            ),
            Text('${widget.source} → ${widget.destination}'),
            Text(
              t('Offline prediction: ', 'التوقع المحلي: ') + widget.predicted,
            ),
            Text(
              t(
                    'User-reported simulator result: ',
                    'نتيجة المحاكي المسجّلة يدوياً: ',
                  ) +
                  (obs == null
                      ? t('Not recorded', 'غير مسجلة')
                      : obs.passed
                      ? t('Passed', 'نجح')
                      : t('Failed', 'فشل')),
            ),
            const Divider(),
            if (obs == null)
              Text(
                t(
                  'Ping this exact destination from the source in Packet Tracer. Under Compare with Packet Tracer, record the result for this direction. No failure has been established.',
                  'اختبر الوجهة من المصدر في المحاكي وسجّل النتيجة لهذا الاتجاه في قسم المقارنة. لا يوجد فشل مثبت بعد.',
                ),
              )
            else if (obs.passed)
              Text(
                t(
                  'This ping replied. No connectivity repair is justified from this observation.',
                  'نجح اختبار الاتصال. لا يبرر هذا الدليل تعديل الإعدادات.',
                ),
              )
            else ...[
              Text(
                t(
                  'Should these endpoints be allowed to ping each other?',
                  'هل يُفترض السماح بالاتصال بين هذين الجهازين؟',
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  choice(
                    'Yes, allow ping',
                    'نعم، الاتصال مسموح',
                    shouldReply == true,
                    () => setState(() => shouldReply = true),
                  ),
                  choice(
                    'Keep isolated',
                    'أبقِ العزل',
                    shouldReply == false,
                    () => setState(() => shouldReply = false),
                  ),
                ],
              ),
              if (shouldReply == false)
                Text(
                  t(
                    'Keep the isolation policy. This timeout is consistent with the goal; it does not prove which rule enforced it.',
                    'أبقِ سياسة العزل. تتوافق المهلة مع الهدف لكنها لا تحدد القاعدة التي سببتها.',
                  ),
                )
              else if (shouldReply == true) ...[
                if (!obs.gatewaysVerified)
                  Text(
                    t(
                      'On each endpoint, check ipconfig and ping its own default gateway. Record whether both replied before investigating transit.',
                      'افحص ipconfig على كل جهاز واختبر بوابته المحلية. سجّل إن ردّت البوابتان قبل تتبع المسار.',
                    ),
                  )
                else if (last == null)
                  SelectableText(
                    t(
                          'Both local gateways replied. On the source PC run tracert ',
                          'ردّت البوابتان المحليتان. نفّذ على المصدر tracert ',
                        ) +
                        (to ?? widget.destination) +
                        t(
                          ' and record the responding hops.',
                          ' وسجّل العناوين التي ردّت.',
                        ),
                  )
                else if (last == to)
                  Text(
                    t(
                      'The trace reached the destination. Compare the ping direction and time before attributing the failure to routing.',
                      'وصل التتبع إلى الوجهة. قارن اتجاه الاختبار وتوقيته قبل نسب الفشل إلى التوجيه.',
                    ),
                  )
                else ...[
                  Text(
                    t(
                          'Both gateways replied. Last responding address: ',
                          'ردّت البوابتان. آخر عنوان استجاب: ',
                        ) +
                        last,
                  ),
                  Text(
                    names.isEmpty
                        ? t(
                            'No exact saved owner. Use show ip interface brief on candidate routers to identify it first.',
                            'لم نجد مالكاً مطابقاً. حدّد الجهاز باستخدام show ip interface brief أولاً.',
                          )
                        : names.length == 1
                        ? t(
                                'Saved interface owner: ',
                                'الجهاز المطابق للعنوان المحفوظ: ',
                              ) +
                              actor
                        : t(
                                'Multiple saved owners; verify the actual device: ',
                                'هناك عدة أجهزة مطابقة، تحقّق من الجهاز الفعلي: ',
                              ) +
                              names.join(', '),
                  ),
                  Text(
                    t(
                      'A timeout after this hop does not identify the failing device. Check forwarding toward the destination and the route back to the source.',
                      'لا تحدد المهلة بعد هذه القفزة الجهاز المسبب للفشل. افحص المسار إلى الوجهة ومسار العودة إلى المصدر.',
                    ),
                  ),
                  SelectableText(
                    {
                      'show ip route${to == null ? '' : ' $to'}',
                      'show ip route${from == null ? '' : ' $from'}',
                    }.join('\n'),
                  ),
                  Text(
                    t(
                      'On the verified router, how is the destination reached?',
                      'على الموجّه الذي تحققت منه، كيف يصل إلى الوجهة؟',
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      choice(
                        'Directly connected',
                        'متصلة مباشرة',
                        directlyConnected == true,
                        () => setState(() => directlyConnected = true),
                      ),
                      choice(
                        'Via a next hop',
                        'عبر قفزة تالية',
                        directlyConnected == false,
                        () => setState(() => directlyConnected = false),
                      ),
                    ],
                  ),
                  if (directlyConnected == false)
                    Text(
                      t(
                        'Compare the selected next hop with the neighboring interface and check the return route there. Do not add a static route based on a timeout.',
                        'قارن القفزة التالية بواجهة الجار وتحقق من مسار العودة. لا تضف مساراً ثابتاً اعتماداً على المهلة.',
                      ),
                    ),
                  if (directlyConnected == true) ...[
                    SelectableText(
                      [
                        if (gateway != null) 'ping $gateway',
                        if (to != null) 'ping $to',
                        'show ip arp',
                      ].join('\n'),
                    ),
                    Text(
                      t(
                        'After the destination ping, is there a resolved ARP entry for the destination on the expected interface?',
                        'بعد اختبار الوجهة، هل يظهر سجل ARP مكتمل لعنوان الوجهة على الواجهة المتوقعة؟',
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        choice(
                          'Resolved',
                          'مكتمل',
                          arpResolved == true,
                          () => setState(() => arpResolved = true),
                        ),
                        choice(
                          'Missing or incomplete',
                          'غائب أو غير مكتمل',
                          arpResolved == false,
                          () => setState(() => arpResolved = false),
                        ),
                      ],
                    ),
                    if (arpResolved != null)
                      Text(
                        arpResolved!
                            ? t(
                                'Compare the learned MAC with the destination and check the return route and ICMP policy. An ARP reply alone does not prove delivery.',
                                'قارن عنوان MAC المسجّل بالوجهة ثم تحقّق من مسار العودة وسياسة ICMP. استجابة ARP لا تثبت وصول الحزم.',
                              )
                            : t(
                                'Check the destination access VLAN, allowed trunk VLAN and switch MAC table before changing addresses. A missing ARP entry is a clue, not proof of a VLAN fault.',
                                'تحقق من VLAN منفذ الوجهة وشبكات الوصلة المسموحة وجدول MAC قبل تعديل العناوين. غياب ARP قرينة وليس دليلاً على خلل VLAN.',
                              ),
                      ),
                    if (arpResolved == false)
                      VerifiedAccessVlanProposal(onTrial: widget.onTrial),
                  ],
                ],
              ],
            ],
            const Divider(),
            Text(
              t(
                'Local guidance only. No packets sent, no configuration changed.',
                'إرشاد محلي فقط. لم تُرسل حزم ولم تتغير الإعدادات.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
