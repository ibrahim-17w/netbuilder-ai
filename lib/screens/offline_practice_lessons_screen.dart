import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import '../services/labs/offline_practice_lessons.dart';

enum OfflinePracticeLesson { dhcp, ipv6, faults }

String _title(OfflinePracticeLesson lesson, bool arabic) => switch (lesson) {
  OfflinePracticeLesson.dhcp => arabic ? 'رحلة DHCP' : 'DHCP Lease Walkthrough',
  OfflinePracticeLesson.ipv6 =>
    arabic ? 'اكتشاف الجيران في IPv6' : 'IPv6 Neighbor Discovery',
  OfflinePracticeLesson.faults =>
    arabic ? 'مختبر عطلين قابل للتكرار' : 'Repeatable Two-Fault Lab',
};

class OfflinePracticeLessonTile extends StatelessWidget {
  const OfflinePracticeLessonTile({
    super.key,
    required this.lesson,
    required this.arabic,
  });
  final OfflinePracticeLesson lesson;
  final bool arabic;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(switch (lesson) {
      OfflinePracticeLesson.dhcp => Icons.timer_outlined,
      OfflinePracticeLesson.ipv6 => Icons.lan_outlined,
      OfflinePracticeLesson.faults => Icons.build_circle_outlined,
    }),
    title: Text(_title(lesson, arabic)),
    onTap: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            OfflinePracticeLessonScreen(lesson: lesson, arabic: arabic),
      ),
    ),
  );
}

class OfflinePracticeLessonScreen extends StatefulWidget {
  const OfflinePracticeLessonScreen({
    super.key,
    required this.lesson,
    required this.arabic,
  });
  final OfflinePracticeLesson lesson;
  final bool arabic;
  @override
  State<OfflinePracticeLessonScreen> createState() =>
      _OfflinePracticeLessonScreenState();
}

class _OfflinePracticeLessonScreenState
    extends State<OfflinePracticeLessonScreen> {
  final _dhcp = DhcpWalkthrough(), _nd = NeighborWalkthrough();
  String _client = DhcpWalkthrough.clients.first,
      _target = NeighborWalkthrough.targets.first;
  bool _scope = true, _one = false, _checked = false;
  ({DhcpOutcome outcome, List<DhcpFrame> frames, String? ip})? _dhcpRun;
  ({
    List<NeighborRecord> before,
    List<NeighborRecord> after,
    List<NeighborFrame> frames,
    String group,
  })?
  _ndRun;
  final _seed = TextEditingController(text: '42'),
      _cidr = TextEditingController(),
      _gateway = TextEditingController();
  var _fault = SeededFaultLab(42);
  String? _seedError;
  String t(String en, String ar) => widget.arabic ? ar : en;
  @override
  void initState() {
    super.initState();
    _useFault(42);
  }

  @override
  void dispose() {
    _seed.dispose();
    _cidr.dispose();
    _gateway.dispose();
    super.dispose();
  }

  void _useFault(int seed) {
    _fault = SeededFaultLab(seed);
    _cidr.text = _fault.clientCidr;
    _gateway.text = _fault.gateway;
    _seedError = null;
    _checked = false;
  }

  String _dhcpFrame(DhcpFrame f) => switch (f) {
    DhcpFrame.discover => t(
      'Discover: client broadcasts for a server.',
      'Discover: يبث العميل بحثاً عن الخادم.',
    ),
    DhcpFrame.offer => t(
      'Offer: server proposes an address from the selected scope.',
      'Offer: يقترح الخادم عنواناً من النطاق المحدّد.',
    ),
    DhcpFrame.request => t(
      'Request: client accepts this offer.',
      'Request: يطلب العميل العنوان المعروض.',
    ),
    DhcpFrame.ack => t(
      'ACK: server confirms the lease.',
      'ACK: يؤكّد الخادم التأجير.',
    ),
    DhcpFrame.noOffer => t(
      'No reply from a suitable scope.',
      'لا رد من نطاق مناسب.',
    ),
    DhcpFrame.renew => t(
      'Request: client asks to renew the existing lease.',
      'Request: يطلب العميل تجديد التأجير الحالي.',
    ),
    DhcpFrame.release => t(
      'Release: the client returns its address to the pool.',
      'Release: يعيد العميل العنوان إلى المجموعة.',
    ),
  };
  String _dhcpOutcome(DhcpOutcome o) => switch (o) {
    DhcpOutcome.assigned => t('Lease assigned', 'تم تخصيص التأجير'),
    DhcpOutcome.renewed => t('Lease renewed', 'تم تجديد التأجير'),
    DhcpOutcome.released => t('Lease released', 'تم تحرير التأجير'),
    DhcpOutcome.wrongScope => t(
      'Wrong scope: server has no matching subnet.',
      'نطاق خاطئ: لا يملك الخادم شبكة فرعية مطابقة.',
    ),
    DhcpOutcome.exhausted => t(
      'Pool exhausted: all addresses are leased.',
      'المجموعة ممتلئة: جميع العناوين مؤجّرة.',
    ),
    DhcpOutcome.noLease => t(
      'This client has nothing to release.',
      'لا يوجد تأجير لهذا العميل.',
    ),
  };
  List<Widget> _dhcpBody() => [
    Text(
      t(
        'Client LAN: 192.0.2.0/24. The lesson uses one server, no relay, and a 60-second simulated lease. Scope changes do not revoke existing leases.',
        'شبكة العملاء 192.0.2.0/24. يستخدم الدرس خادماً واحداً دون ترحيل وتأجيراً محاكًى لمدة 60 ثانية. تغيير النطاق لا يلغي التأجير الحالي.',
      ),
    ),
    SwitchListTile(
      value: _scope,
      title: Text(
        t(
          'Use correct scope (192.0.2.0/24)',
          'استخدم النطاق الصحيح (192.0.2.0/24)',
        ),
      ),
      subtitle: Text(
        t(
          'Off uses a non-matching 198.51.100.0/24 scope.',
          'عند الإيقاف يستخدم النطاق غير المطابق 198.51.100.0/24.',
        ),
      ),
      onChanged: (v) => setState(() => _scope = v),
    ),
    SwitchListTile(
      value: _one,
      title: Text(t('Limit pool to one address', 'قيّد المجموعة بعنوان واحد')),
      onChanged: (v) => setState(() => _one = v),
    ),
    Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton(
          value: _client,
          items: [
            for (final name in DhcpWalkthrough.clients)
              DropdownMenuItem(value: name, child: Text(name)),
          ],
          onChanged: (String? v) {
            if (v != null) setState(() => _client = v);
          },
        ),
        FilledButton(
          onPressed: () => setState(
            () => _dhcpRun = _dhcp.request(
              _client,
              matchingScope: _scope,
              oneAddress: _one,
            ),
          ),
          child: Text(t('Request or renew lease', 'اطلب التأجير أو جدّده')),
        ),
        TextButton(
          onPressed: () => setState(() => _dhcpRun = _dhcp.release(_client)),
          child: Text(t('Release lease', 'حرّر التأجير')),
        ),
        TextButton(
          onPressed: () => setState(() {
            _dhcp.advance();
            _dhcpRun = null;
          }),
          child: Text(t('Advance 60 seconds', 'قدّم 60 ثانية')),
        ),
        TextButton(
          onPressed: () => setState(() {
            _dhcp.reset();
            _scope = true;
            _one = false;
            _client = DhcpWalkthrough.clients.first;
            _dhcpRun = null;
          }),
          child: Text(t('Reset lesson', 'إعادة ضبط الدرس')),
        ),
      ],
    ),
    if (_dhcpRun case final run?) ...[
      Text(
        _dhcpOutcome(run.outcome),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (run.ip != null) Text(run.ip!, textDirection: TextDirection.ltr),
      for (final (i, f) in run.frames.indexed)
        Text('${i + 1}. ${_dhcpFrame(f)}'),
    ],
    const Divider(),
    Text(
      t(
        'Lease table · time: ${_dhcp.time}s',
        'جدول التأجير · الوقت: ${_dhcp.time} ثانية',
      ),
    ),
    if (_dhcp.leases.isEmpty)
      Text(t('No active leases', 'لا توجد تأجيرات نشطة'))
    else
      for (final row in _dhcp.leases)
        Text(
          '${row.client}: ${row.address}   (${row.expires - _dhcp.time}s)',
          textDirection: TextDirection.ltr,
        ),
  ];

  String _ndFrame(NeighborFrame f, String group) => switch (f) {
    NeighborFrame.solicit => t(
      'ICMPv6 Neighbor Solicitation to $group (solicited-node multicast).',
      'طلب الجار عبر ICMPv6 إلى $group (بث متعدد مخصّص للجار).',
    ),
    NeighborFrame.advertise => t(
      'ICMPv6 Neighbor Advertisement: the target returns its link-layer address.',
      'إعلان الجار عبر ICMPv6: يعيد الهدف عنوان طبقة الربط.',
    ),
    NeighborFrame.echoRequest => t(
      'ICMPv6 Echo Request sent directly to the destination.',
      'أُرسل طلب الصدى عبر ICMPv6 مباشرة إلى الوجهة.',
    ),
    NeighborFrame.echoReply => t(
      'ICMPv6 Echo Reply received.',
      'تم استلام رد الصدى عبر ICMPv6.',
    ),
  };

  Widget _cache(String heading, List<NeighborRecord> rows) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: Theme.of(context).textTheme.titleMedium),
          if (rows.isEmpty)
            Text(t('No neighbors cached', 'لا توجد إدخالات للجيران'))
          else
            for (final row in rows)
              Text(
                '${row.ipv6} → ${row.mac}',
                textDirection: TextDirection.ltr,
              ),
        ],
      ),
    ),
  );

  List<Widget> _ndBody() => [
    Text(
      t(
        'Same-link IPv6 lesson. Unlike IPv4 ARP broadcasting, IPv6 uses ICMPv6 Neighbor Discovery. Router Discovery, DAD and cache aging are outside this lesson.',
        'درس IPv6 على الوصلة نفسها. بخلاف بث ARP في IPv4، يستخدم IPv6 اكتشاف الجيران عبر ICMPv6. لا يشمل الدرس اكتشاف الموجّه أو فحص العناوين المكرّرة أو انتهاء صلاحية الذاكرة.',
      ),
    ),
    LocalizedLabel.message('Source: {0}/64', 'المصدر — {0}/64', [
      '${NeighborWalkthrough.source}',
    ], textDirection: TextDirection.ltr),
    Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton(
          value: _target,
          items: [
            for (final ip in NeighborWalkthrough.targets)
              DropdownMenuItem(
                value: ip,
                child: Text(ip, textDirection: TextDirection.ltr),
              ),
          ],
          onChanged: (String? v) {
            if (v != null) setState(() => _target = v);
          },
        ),
        FilledButton(
          onPressed: () => setState(() => _ndRun = _nd.ping(_target)),
          child: Text(t('Simulate IPv6 ping', 'حاكِ صدى IPv6')),
        ),
        TextButton(
          onPressed: () => setState(() {
            _nd.reset();
            _ndRun = null;
          }),
          child: Text(t('Clear cache', 'امسح ذاكرة الجيران')),
        ),
      ],
    ),
    _cache(t('Before ping', 'قبل طلب الصدى'), _ndRun?.before ?? _nd.cache),
    if (_ndRun case final run?) ...[
      if (run.frames.first == NeighborFrame.echoRequest)
        Text(
          t(
            'Warm cache: solicitation skipped.',
            'العنوان محفوظ: تم تخطّي طلب الجار.',
          ),
        ),
      for (final (i, f) in run.frames.indexed)
        Text('${i + 1}. ${_ndFrame(f, run.group)}'),
      _cache(t('After ping', 'بعد طلب الصدى'), run.after),
    ],
  ];

  List<Widget> _faultBody() {
    final result = _fault.grade();
    return [
      Text(
        t(
          'A reproducible lab contains one link fault and one IP configuration fault. Check both objectives independently; routing beyond the shown gateway is fixed in this lesson.',
          'يتضمن المختبر القابل للتكرار عطل وصلة وعطل إعداد IP. تحقّق من الهدفين بشكل مستقل؛ التوجيه بعد البوابة ثابت هنا.',
        ),
      ),
      TextField(
        key: const Key('faultSeed'),
        controller: _seed,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: t('Case seed (0–999999)', 'رقم الحالة (0–999999)'),
          errorText: _seedError,
        ),
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: () => setState(() {
            final value = int.tryParse(_seed.text.trim());
            if (value == null || value < 0 || value > 999999) {
              _seedError = t(
                'Enter a number from 0 to 999999.',
                'أدخل رقماً من 0 إلى 999999.',
              );
              return;
            }
            _useFault(value);
          }),
          child: Text(t('Load or reset this seed', 'حمّل الحالة أو أعد ضبطها')),
        ),
      ),
      LocalizedLabel.message(
        'Case {0}  ·  PC-A ↔ SW1 ↔ R1 {1}/24 ↔ {2}',
        'الحالة {0} · PC-A ↔ SW1 ↔ R1 {1}/24 ↔ {2}',
        ['${_fault.seed}', '${_fault.routerIp}', '${_fault.destination}'],
        textDirection: TextDirection.ltr,
      ),
      SwitchListTile(
        value: _fault.plugged,
        title: Text(t('PC-A cable connected', 'سلك PC-A موصول')),
        onChanged: (v) => setState(() {
          _fault.plugged = v;
          _checked = false;
        }),
      ),
      SwitchListTile(
        value: _fault.enabled,
        title: Text(t('SW1 access port enabled', 'منفذ الوصول في SW1 مفعّل')),
        onChanged: (v) => setState(() {
          _fault.enabled = v;
          _checked = false;
        }),
      ),
      TextField(
        key: const Key('faultAddress'),
        controller: _cidr,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(
          labelText: t(
            'PC-A IPv4 address/prefix',
            'عنوان IPv4 والبادئة لـ PC-A',
          ),
        ),
        onChanged: (v) => setState(() {
          _fault.clientCidr = v.trim();
          _checked = false;
        }),
      ),
      TextField(
        key: const Key('faultGateway'),
        controller: _gateway,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(
          labelText: t('PC-A default gateway', 'البوابة الافتراضية لـ PC-A'),
        ),
        onChanged: (v) => setState(() {
          _fault.gateway = v.trim();
          _checked = false;
        }),
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton(
          onPressed: () => setState(() => _checked = true),
          child: Text(t('Check both repairs', 'تحقّق من الإصلاحين')),
        ),
      ),
      if (_checked) ...[
        Text(
          result.link
              ? t('Link: passed', 'الوصلة: اجتازت')
              : t(
                  'Link: cable or port fault remains',
                  'الوصلة: عطل في السلك أو المنفذ',
                ),
        ),
        Text(
          result.address
              ? t('IPv4 setup: passed', 'إعداد IPv4: اجتاز')
              : t(
                  'IPv4 setup: check the client subnet and gateway',
                  'إعداد IPv4: تحقّق من شبكة العميل والبوابة',
                ),
        ),
        Text(
          result.localPing
              ? t(
                  'Both objectives passed; modeled path restored.',
                  'اجتاز الهدفان وعاد المسار المحاكَى.',
                )
              : t(
                  'Modeled path blocked until both objectives pass.',
                  'المسار المحاكَى محجوب حتى اجتياز الهدفين.',
                ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_title(widget.lesson, widget.arabic))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          t(
            'Offline teaching simulation · no network access or real traffic',
            'محاكاة تعليمية محلية · لا اتصال بالشبكة ولا حركة مرور حقيقية',
          ),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 12),
        ...switch (widget.lesson) {
          OfflinePracticeLesson.dhcp => _dhcpBody(),
          OfflinePracticeLesson.ipv6 => _ndBody(),
          OfflinePracticeLesson.faults => _faultBody(),
        },
      ],
    ),
  );
}
