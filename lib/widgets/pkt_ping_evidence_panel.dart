import 'dart:io';
import 'pkt_acceptance_pack.dart';
import 'package:path_provider/path_provider.dart';
import '../services/labs/lab_submission_service.dart';
import '../services/pkt/pkt_native_trial.dart';
import '../services/pkt/pkt_native_facts.dart';
import 'package:flutter/material.dart';
import 'pkt_guided_ping_fix.dart';
import 'pkt_native_import_dialog.dart';
import '../services/pkt/pkt_route_evidence.dart';
import '../services/pkt_analysis_chat.dart';

class PktPingEvidencePanel extends StatefulWidget {
  const PktPingEvidencePanel({
    super.key,
    required this.hash,
    required this.snapshot,
    required this.source,
    required this.destination,
    this.file,
    this.sourceIp,
    this.destinationIp,
    required this.forward,
  });
  final LabFileInspection? file;
  final String hash, source, destination;
  final String? sourceIp, destinationIp;
  final Map<String, dynamic> snapshot;
  final PktAnalysisReply forward;
  @override
  State<PktPingEvidencePanel> createState() => _EvidenceState();
}

class _EvidenceState extends State<PktPingEvidencePanel> {
  final hops = TextEditingController();
  PingObservation? saved;
  Map<String, dynamic> facts = {};
  bool both = false, busy = true;
  String? error;
  late final String? keyId = PingObservationStore.keyFor(
    widget.hash,
    widget.source,
    widget.sourceIp,
    widget.destination,
    widget.destinationIp,
  );
  late final reverse = PktAnalysisChat.checkPing(
    widget.snapshot,
    source: widget.destination,
    sourceIp: widget.destinationIp,
    destination: widget.source,
    destinationIp: widget.sourceIp,
  );
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = keyId == null
          ? null
          : await PingObservationStore.read(keyId!);
      final native = keyId == null
          ? <String, dynamic>{}
          : await NativeFacts.read(keyId!);
      if (!mounted) return;
      setState(() {
        saved = value;
        facts = native;
        both = value?.gatewaysVerified ?? false;
        hops.text =
            (native['hops'] as List?)?.join(', ') ??
            value?.hops.join(', ') ??
            '';
        busy = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'read';
          busy = false;
        });
      }
    }
  }

  @override
  void dispose() {
    hops.dispose();
    super.dispose();
  }

  Future<void> _record(bool? passed) async {
    final parsed = PingObservation.parseHops(hops.text);
    if (passed != null && parsed == null) {
      setState(() => error = 'hops');
      return;
    }
    if (keyId == null || busy) return;
    setState(() => busy = true);
    final value = passed == null
        ? null
        : PingObservation(passed, both, parsed!, DateTime.now());
    try {
      await PingObservationStore.save(keyId!, value);
      if (mounted) {
        setState(() {
          saved = value;
          error = null;
          busy = false;
          if (value == null) {
            both = false;
            hops.clear();
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'write';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String en, String a) => ar ? a : en;
    String status(PktPingStatus s) => switch (s) {
      PktPingStatus.blocked => t('Blocked', 'محجوب'),
      PktPingStatus.likelyReachable => t('Likely reachable', 'مرجّح الوصول'),
      _ => t('Inconclusive', 'غير حاسم'),
    };
    final f = widget.forward.pingStatus;
    final conflict =
        saved != null &&
        (saved!.passed && f == PktPingStatus.blocked ||
            !saved!.passed && f == PktPingStatus.likelyReachable);
    final observed = saved?.hops ?? const <String>[];
    final last = observed.where((e) => e != '*').lastOrNull;
    final gw1 = PktRouteEvidence.gateway(
      widget.snapshot,
      widget.source,
      widget.sourceIp,
    );
    final gw2 = PktRouteEvidence.gateway(
      widget.snapshot,
      widget.destination,
      widget.destinationIp,
    );
    final sideA = PktRouteEvidence.ownersFor(
      widget.snapshot,
      widget.destinationIp,
    );
    final sideB = PktRouteEvidence.ownersFor(widget.snapshot, widget.sourceIp);
    final noIp = t('not established', 'غير مثبت');
    final hint = saved?.passed == true
        ? t(
            'This pair replied in your test. A reply does not prove other services work.',
            'وصل الرد في اختبارك. هذا لا يثبت أن الخدمات الأخرى تعمل.',
          )
        : (saved?.gatewaysVerified != true)
        ? t(
            'On each PC run ipconfig, then ping its own listed gateway. This separates local access from routing.',
            'على كل حاسوب نفّذ ipconfig ثم اختبر بوابته بأمر ping لتمييز الاتصال المحلي عن التوجيه.',
          )
        : last == null
        ? t(
            'On ${widget.source}, run tracert ${widget.destinationIp ?? widget.destination}. Record responding hops; timeouts alone do not locate the fault.',
            'نفّذ tracert ${widget.destinationIp ?? widget.destination} من ${widget.source} وسجّل العناوين التي ردّت. غياب الرد لا يحدد مكان العطل.',
          )
        : last == widget.destinationIp
        ? t(
            'The traceroute reached the destination address. Compare the ping direction and timing; a completed trace alone does not prove ping succeeded.',
            'وصل التتبّع إلى عنوان الوجهة. قارن اتجاه اختبار ping وتوقيته؛ وصول التتبّع لا يثبت نجاح اختبار ping.',
          )
        : t(
            'If $last belongs to a router, check show ip route for the destination and return subnet. If directly connected, ping the destination gateway (${gw2 ?? noIp}) and check show ip arp. Do not change addresses on this evidence alone.',
            'إذا كان $last عنوان موجّه، فافحص show ip route للوجهة وشبكة العودة. إذا كانت الوجهة متصلة مباشرة فافحص show ip arp وبوابة الوجهة قبل تعديل أي عنوان.',
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PktAcceptancePackButton(
          nativeAcceptancePack(
            widget.hash,
            widget.source,
            widget.sourceIp,
            gw1,
            widget.destination,
            widget.destinationIp,
            gw2,
          ),
        ),
        OutlinedButton.icon(
          key: const ValueKey('native-import-button'),
          onPressed: busy || keyId == null || widget.destinationIp == null
              ? null
              : () async {
                  final result = await showNativeImport(
                    context,
                    widget.hash,
                    widget.source,
                    widget.sourceIp,
                    widget.destination,
                    widget.destinationIp!,
                  );
                  if (!mounted || result == null) return;
                  try {
                    await NativeFacts.save(keyId!, result);
                    final updated = await NativeFacts.read(keyId!);
                    if (!mounted) return;
                    setState(() => facts = updated);
                  } catch (_) {
                    if (mounted) setState(() => error = "write");
                    return;
                  }
                  if (result.sent != null) {
                    await _record(result.received! > 0);
                  } else {
                    setState(() => hops.text = result.hops.join(', '));
                    // A trace alone cannot be turned into an echo-ping verdict.
                    if (saved != null) await _record(saved!.passed);
                  }
                },
          icon: const Icon(Icons.content_paste),
          label: Text(
            t('Import Packet Tracer output', 'استيراد نتيجة Packet Tracer'),
          ),
        ),
        OutlinedButton.icon(
          key: const ValueKey('pkt-guided-fix'),
          onPressed: busy
              ? null
              : () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => PktGuidedPingFix(
                    observation: saved,
                    onTrial: widget.file == null || saved?.passed != false
                        ? null
                        : (id, a, b) async {
                            final root =
                                await getApplicationDocumentsDirectory();
                            final dir = Directory(
                              '${root.path}/NetBuilder trials',
                            );
                            await dir.create(recursive: true);
                            final trial = await NativeTrial.create(
                              original: widget.file!,
                              hash: widget.hash,
                              destination: widget.destination,
                              switchPort: id,
                              observed: a,
                              intended: b,
                              folder: dir,
                            );
                            final reopen =
                                await LabSubmissionService.inspectFile(
                                  path: trial.path,
                                );
                            if (!mounted) {
                              return (
                                path: trial.path,
                                comparison:
                                    'Open the copy to compare the same pair.',
                              );
                            }
                            final prediction = PktAnalysisChat.checkPing(
                              PktAnalysisChat.snapshot(
                                reopen.audit,
                                path: '',
                                name: reopen.name,
                                forPing: true,
                              ),
                              source: widget.source,
                              sourceIp: widget.sourceIp,
                              destination: widget.destination,
                              destinationIp: widget.destinationIp,
                            );
                            return (
                              path: trial.path,
                              comparison:
                                  'Same pair: ${widget.source} → ${widget.destination}. Saved-file prediction: ${status(f)} → ${status(prediction.pingStatus)}. Original simulator ping: failed. Trial simulator ping: not yet tested.',
                            );
                          },
                    snapshot: widget.snapshot,
                    source: widget.source,
                    destination: widget.destination,
                    sourceIp: widget.sourceIp,
                    destinationIp: widget.destinationIp,
                    predicted: status(f),
                  ),
                ),
          icon: const Icon(Icons.troubleshoot),
          label: Text(t('Fix with AI', 'تشخيص المشكلة')),
        ),
        if (facts['sent'] != null)
          Text(
            "Native ping: ${facts['received']}/${facts['sent']} echo replies",
          ),
        if (facts['hops'] is List)
          Text("Native trace: ${(facts['hops'] as List).join(' → ')}"),
        ExpansionTile(
          key: const ValueKey('ping-evidence-expander'),
          title: Text(
            t('Compare with Packet Tracer', 'مقارنة مع Packet Tracer'),
          ),
          childrenPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 8,
          ),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t('Offline forward check', 'فحص الذهاب دون اتصال')}: ${widget.source} → ${widget.destination}: ${status(f)}',
                ),
                Text(
                  '${t('Offline reverse check', 'فحص العودة دون اتصال')}: ${widget.destination} → ${widget.source}: ${status(reverse.pingStatus)}',
                ),
                Text(
                  '${t('Inferred forward route', 'مسار الذهاب المستنتج')}: ${PktRouteEvidence.direction(widget.snapshot, widget.source, widget.sourceIp, widget.destination, widget.destinationIp, arabic: ar)}',
                ),
                Text(
                  '${t('Inferred return route', 'مسار العودة المستنتج')}: ${PktRouteEvidence.direction(widget.snapshot, widget.destination, widget.destinationIp, widget.source, widget.sourceIp, arabic: ar)}',
                ),
                Text(
                  '${t('Saved gateway: source / destination', 'البوابات المحفوظة: المصدر / الوجهة')}: ${gw1 ?? noIp} / ${gw2 ?? noIp}',
                ),
                if (sideA.isNotEmpty)
                  Text(
                    '${t('Possible destination VLAN attachment', 'ارتباط VLAN محتمل للوجهة')}: $sideA',
                  ),
                if (sideB.isNotEmpty)
                  Text(
                    '${t('Possible source VLAN attachment', 'ارتباط VLAN محتمل للمصدر')}: $sideB',
                  ),
                ...PktRouteEvidence.warnings(
                  widget.snapshot,
                  arabic: ar,
                ).map((e) => Text(e)),
                Text(
                  t(
                    'Cable layout and candidate VLAN interfaces are not a verified forwarding or return path. The reverse check models a separate ping, not the actual reply packet.',
                    'الرسم الفيزيائي وواجهات VLAN المحتملة لا يثبتان مسار الذهاب أو الإياب. الفحص العكسي يحاكي اختباراً مستقلاً لا حزمة الرد الفعلية.',
                  ),
                ),
                const Divider(),
                Text(
                  '${t('User-reported simulator result', 'نتيجة المحاكي المدخلة يدوياً')}: ${saved == null
                      ? t('Not recorded', 'لم تسجل')
                      : saved!.passed
                      ? t('Passed', 'نجح')
                      : t('Failed', 'فشل')}',
                ),
                if (saved != null) Text('${saved!.at.toLocal()}'),
                if (conflict)
                  Text(
                    t(
                      'Needs investigation: runtime and saved prediction disagree.',
                      'يحتاج إلى تحقق: نتيجة المحاكي تختلف عن توقع الملف.',
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                Text(
                  '${t('Reported forward traceroute (not a return trace)', 'تتبّع الذهاب المبلّغ عنه (ليس تتبّع العودة)')}: ${observed.isEmpty ? t('None', 'لا يوجد') : observed.join(' → ')}',
                ),
                Text(
                  '${t('Next read-only check', 'الفحص التالي للقراءة فقط')}: $hint',
                ),
                if (keyId == null)
                  Text(
                    t(
                      'Open the exported file revision to record a simulator result.',
                      'افتح نسخة الملف المصدّرة لتسجيل نتيجة المحاكي.',
                    ),
                  )
                else ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: both,
                    onChanged: busy
                        ? null
                        : (v) => setState(() => both = v ?? false),
                    title: Text(
                      t(
                        'Each PC received a reply from its own default gateway',
                        'ردّت بوابة كل حاسوب على اختباره',
                      ),
                    ),
                  ),
                  TextField(
                    controller: hops,
                    maxLength: 520,
                    decoration: InputDecoration(
                      labelText: t(
                        'Traceroute hops (optional)',
                        'قفزات التتبع (اختياري)',
                      ),
                      helperText: t(
                        'IPv4 in order; use * for a timeout',
                        'عناوين IPv4 بالترتيب؛ استخدم * عند غياب الرد',
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      OutlinedButton(
                        onPressed: busy ? null : () => _record(true),
                        child: Text(t('Record passed ping', 'سجّل نجاح ping')),
                      ),
                      OutlinedButton(
                        onPressed: busy ? null : () => _record(false),
                        child: Text(t('Record failed ping', 'سجّل فشل ping')),
                      ),
                      if (saved != null)
                        TextButton(
                          onPressed: busy ? null : () => _record(null),
                          child: Text(t('Clear record', 'امسح النتيجة')),
                        ),
                    ],
                  ),
                  Text(
                    t(
                      'Local only, bound to these file bytes and endpoints. Saving replaces the previous manual result, never the offline prediction.',
                      'محلي فقط ومرتبط بهذه النسخة ونقطتي الاتصال. يستبدل الحفظ النتيجة اليدوية السابقة ولا يغيّر توقع الملف.',
                    ),
                  ),
                  if (error != null)
                    Text(
                      error == 'hops'
                          ? t(
                              'Use up to 30 IPv4 addresses or * entries.',
                              'أدخل حتى 30 عنوان IPv4 أو * فقط.',
                            )
                          : t(
                              'Could not read or save local evidence.',
                              'تعذرت قراءة الدليل المحلي أو حفظه.',
                            ),
                    ),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}
