import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/network_intent.dart';
import '../services/offline_service_checks.dart';
import '../services/topology_reasoner.dart';
import '../services/vlan_stp_model.dart';

class OfflineLabDialog extends StatefulWidget {
  const OfflineLabDialog({
    super.key,
    required this.plan,
    required this.from,
    required this.to,
    required this.linkReplay,
    this.stpOnly = false,
  });
  final NetworkIntent plan;
  final String from;
  final String to;
  final bool linkReplay;
  final bool stpOnly;
  @override
  State<OfflineLabDialog> createState() => _OfflineLabDialogState();
}

class _OfflineLabDialogState extends State<OfflineLabDialog> {
  var _link = 0;
  var _kind = OfflineService.dhcp;
  var _record = '';
  String? _output;
  var _expectedAddress = '';
  var _stpVlan = '';
  var _stpEvidence = '';
  late var _stp = widget.stpOnly;

  String _describe(ReachabilityVerdict verdict) {
    final state = switch (verdict.reachable) {
      true => 'Reachable in this model',
      false => 'Not reachable in this model',
      null => 'Unknown in this model',
    };
    final hops = verdict.hopNodes.join(' → ');
    return hops.isEmpty ? state : '$state: $hops';
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.stpOnly
          ? 'Spanning tree (exact VLAN)'
          : widget.linkReplay
          ? 'Replay link loss'
          : 'Check modeled service',
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.stpOnly) Text('${widget.from} → ${widget.to}'),
          const LocalizedLabel(
            'Offline only. No traffic is sent and the saved plan stays unchanged.',
            'فحص محلي دون إرسال بيانات أو تغيير المخطط المحفوظ.',
          ),
          if (widget.linkReplay)
            DropdownButton<int>(
              isExpanded: true,
              value: _link,
              items: [
                for (final (i, l) in widget.plan.links.indexed)
                  DropdownMenuItem(
                    value: i,
                    child: Text('${l.a} ${l.aIf} ↔ ${l.b} ${l.bIf}'),
                  ),
              ],
              onChanged: (value) => setState(() {
                _link = value ?? 0;
                _output = null;
              }),
            )
          else ...[
            if (!widget.stpOnly)
              const ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: LocalizedLabel(
                  'What these checks can prove',
                  'ما يمكن إثباته بهذه الفحوص',
                ),
                children: [
                  LocalizedLabel(
                    'DHCP checks a current simulated IPv4 lease. DNS compares declared records, not replies. HTTP configuration is not an HTTP response. Isolation requires a demonstrated policy deny, not just a timeout.',
                    'يفحص DHCP تأجير IPv4 المحاكى الحالي. يقارن DNS السجلات المعلنة دون الردود. لا تثبت إعدادات HTTP الاستجابة. يتطلب العزل إثبات قاعدة منع صريحة ولا يكفي انتهاء المهلة.',
                  ),
                  SizedBox(height: 8),
                  LocalizedLabel(
                    'This panel does not execute DHCPv6/RA, NAT return traffic, Wi-Fi roaming, QoS or cloud/overlay forwarding. Check those in the target simulator or through actual captures.',
                    'لا تشغّل اللوحة DHCPv6 أو RA أو حركة عودة NAT أو تجوال Wi-Fi أو QoS أو التوجيه السحابي والافتراضي. تحقّق منها في المحاكي أو عبر التقاط الحزم.',
                  ),
                ],
              ),
            if (!widget.stpOnly)
              DropdownButton<String>(
                value: _stp ? 'stp' : _kind.name,
                isExpanded: true,
                items: [
                  for (final kind in OfflineService.values)
                    DropdownMenuItem(
                      value: kind.name,
                      child: Text(kind.name.toUpperCase()),
                    ),
                  const DropdownMenuItem(
                    value: 'stp',
                    child: LocalizedLabel(
                      'Spanning tree (exact VLAN)',
                      'الشجرة الممتدة لشبكة VLAN المحددة',
                    ),
                  ),
                ],
                onChanged: (kind) => setState(() {
                  _stpVlan = '';
                  _stpEvidence = '';
                  _record = '';
                  _expectedAddress = '';
                  _stp = kind == 'stp';
                  if (!_stp && kind != null) {
                    _kind = OfflineService.values.byName(kind);
                  }
                  _output = null;
                }),
              ),
            if (_stp) ...[
              const LocalizedLabel(
                'Use one VLAN and the current plan port names. Enter the base bridge priority without the VLAN ID. The port ID is priority × 256 + port number. Use the port costs from the same VLAN capture.',
                'استخدم VLAN واحدة وأسماء منافذ المخطط الحالي. أدخل أولوية الجسر الأساسية دون معرّف VLAN. معرّف المنفذ يساوي الأولوية × 256 + رقم المنفذ. استخدم تكاليف المنافذ من التقاط الشبكة نفسها.',
              ),
              TextField(
                key: const ValueKey('offline-stp-vlan'),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(
                  label: LocalizedLabel('Exact VLAN ID', 'معرّف VLAN المحدد'),
                ),
                onChanged: (v) => setState(() {
                  _stpVlan = v;
                  _output = null;
                }),
              ),
              TextField(
                key: const ValueKey('offline-stp-evidence'),
                minLines: 3,
                maxLines: 7,
                inputFormatters: [LengthLimitingTextInputFormatter(32768)],
                decoration: const InputDecoration(
                  label: LocalizedLabel(
                    'Bridge and port evidence',
                    'بيانات الجسر والمنفذ',
                  ),
                  hintText:
                      'SW1 priority=32768 mac=00:00:00:00:00:01\nSW1 Fa0/1 id=32769 cost=19',
                  helper: LocalizedLabel(
                    'One bridge row per switch and one port row for each connected VLAN member.',
                    'صف جسر لكل مبدّل وصف منفذ لكل عضو متصل بشبكة VLAN.',
                  ),
                  helperMaxLines: 3,
                ),
                onChanged: (v) => setState(() {
                  _stpEvidence = v;
                  _output = null;
                }),
              ),
            ] else ...[
              if (_kind == OfflineService.dns)
                TextField(
                  decoration: const InputDecoration(
                    label: LocalizedLabel('DNS hostname', 'اسم مضيف DNS'),
                  ),
                  onChanged: (v) => setState(() {
                    _record = v;
                    _output = null;
                  }),
                ),
              if (_kind == OfflineService.dhcp || _kind == OfflineService.dns)
                TextField(
                  key: const ValueKey('offline-expected-ipv4'),
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    label: LocalizedLabel(
                      'Expected IPv4 address (optional)',
                      'عنوان IPv4 المتوقع (اختياري)',
                    ),
                  ),
                  onChanged: (v) => setState(() {
                    _expectedAddress = v;
                    _output = null;
                  }),
                ),
            ],
          ],
          if (_output != null) SelectableText(_output!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const LocalizedLabel('Close', 'إغلاق'),
      ),
      FilledButton(
        onPressed: () {
          setState(() {
            if (widget.linkReplay) {
              final result = replayOfflineLinkLoss(
                plan: widget.plan,
                from: widget.from,
                to: widget.to,
                linkIndex: _link,
              );
              _output =
                  'Baseline: ${_describe(result.baseline)}\n'
                  'Without selected link: ${_describe(result.replay)}';
            } else if (_stp) {
              final vlan = int.tryParse(_stpVlan.trim()) ?? 0;
              final review = reviewVlanStpEvidence(
                plan: widget.plan,
                vlan: vlan,
                observations: _stpEvidence,
              );
              _output = switch (review.unknownReason) {
                final String why => 'Unknown: $why',
                null when review.roles.isEmpty =>
                  'No participating switch-to-switch links were found for VLAN $vlan.',
                null => [
                  'Modeled election for VLAN $vlan, not live BPDU or forwarding evidence.',
                  for (final row in review.rootBySwitch.entries.take(12))
                    '${row.key}: root ${row.value}',
                  for (final row in review.roles.entries.take(32))
                    '${row.key.$1} ${row.key.$2}: ${row.value.name}',
                  if (review.rootBySwitch.length > 12 ||
                      review.roles.length > 32)
                    'Showing the first 12 switches and 32 ports.',
                ].join('\n'),
              };
            } else {
              final result = checkOfflineService(
                plan: widget.plan,
                source: widget.from,
                target: widget.to,
                service: _kind,
                record: _record,
                expectedAddress:
                    (_kind == OfflineService.dhcp ||
                            _kind == OfflineService.dns) &&
                        _expectedAddress.trim().isNotEmpty
                    ? _expectedAddress.trim()
                    : null,
              );
              final tag = switch (result.evidence) {
                OfflineEvidence.modeled => 'Modeled evidence',
                OfflineEvidence.absent => 'Not present in plan',
                OfflineEvidence.unknown => 'Unknown / not modeled',
              };
              _output = '$tag\n${result.detail}';
            }
          });
        },
        child: Text(widget.linkReplay ? 'Compare paths' : 'Check evidence'),
      ),
    ],
  );
}
