import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/network_studio.dart';
import '../services/device_cli_simulator.dart';
import '../services/cli_script.dart';
import '../services/network_report.dart';
import '../services/file_dialogs.dart';
import '../services/topology_reasoner.dart';
import '../services/adapters/cisco_adapter.dart';
import '../services/network_tools.dart';
import 'expand_department.dart';
import '../services/offline_service_checks.dart';
import '../services/config_explainer.dart';
import '../services/plan_device_explainer.dart';
import '../services/dhcp_pool_plan.dart';

class NetworkStudioScreen extends StatefulWidget {
  const NetworkStudioScreen({
    super.key,
    required this.original,
    required this.positions,
    required this.history,
  });
  final NetworkIntent original;
  final Map<String, Offset> positions;
  final List<String> history;
  @override
  State<NetworkStudioScreen> createState() => _Studio();
}

class _Studio extends State<NetworkStudioScreen> {
  late NetworkIntent plan = widget.original;
  int page = 0, hint = 0;
  late final env = RadioEnvironment.load(widget.original);
  double materialLoss = 5;
  Offset? wallStart;
  String? surveyAp, walkClient;
  Offset? walkEnd;
  double measurement = -65;
  void saveRadio() => change(env.save(plan));
  String service = 'IP', security = 'wpa2', ssid = '', status = '';
  String? radio,
      device,
      source,
      destination,
      studentDevice,
      client,
      server,
      dnsIp;
  String hostname = '', checkKind = 'dns';
  int? vlan;
  bool append = false, busy = false, fault = false;
  bool? prediction;
  final sessions = <String, DeviceCliSession>{};
  final logs = <String, List<String>>{};
  final history = <String, List<String>>{};
  int historyOffset = 0;
  String pendingCommand = '';
  void recall(int delta) {
    final commands = history[device] ?? const <String>[];
    if (historyOffset == 0) pendingCommand = command.text;
    historyOffset = (historyOffset + delta).clamp(0, commands.length).toInt();
    final value = historyOffset == 0
        ? pendingCommand
        : commands[commands.length - historyOffset];
    command.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  final costs = <String, double>{};
  final command = TextEditingController();
  bool get ar => Localizations.localeOf(context).languageCode == 'ar';
  String t(String en, String arabic) => ar ? arabic : en;
  bool get dirty => plan.buildRevision != widget.original.buildRevision;
  @override
  void dispose() {
    command.dispose();
    super.dispose();
  }

  void change(NetworkIntent next) {
    setState(() {
      plan = next;
      status = '';
      prediction = null;
      hint = 0;
      for (final s in sessions.values) {
        s.intent = plan;
      }
    });
  }

  void guard(VoidCallback action) {
    try {
      action();
    } on FormatException catch (e) {
      const messages = {
        'Invalid RSSI': 'قيمة قوة الإشارة غير صالحة.',
        'Check SSID, security and VLAN.': 'راجع اسم الشبكة والأمان وشبكة VLAN.',
        'A saved wireless rule already overrides this device. Edit the source rule first.':
            'لهذا الجهاز قاعدة لاسلكية محفوظة ذات أولوية. عدّل القاعدة الأصلية أولًا.',
        'Existing credentials must be managed in the original profile.':
            'عدّل بيانات الاعتماد في الملف الأصلي.',
        'Unknown HTTP configuration.': 'إعدادات HTTP غير معروفة.',
        'Select a PC or laptop and a DHCP provider.':
            'اختر حاسوبًا مكتبيًا أو محمولًا ومزود DHCP.',
        'Unknown addressing mode.': 'طريقة تخصيص العناوين غير معروفة.',
        'Configure one explicit DHCP scope first.':
            'أعدّ نطاق DHCP صريحًا واحدًا أولًا.',
        'No matching router LAN.': 'لا توجد شبكة محلية مطابقة على الموجّه.',
        'Could not verify a unique simulated lease from the selected provider.':
            'تعذر تأكيد تأجير عنوان محاكى فريد من المزوّد المحدد.',
        'Enter a valid hostname and a destination IPv4 address from the design.':
            'أدخل اسم مضيف صالحًا وعنوان IPv4 للوجهة من التصميم.',
        'Select a DNS server.': 'اختر خادم DNS.',
        'Unknown DNS record format.': 'صيغة سجل DNS غير معروفة.',
        'Resolve the conflicting records first.': 'عالج تعارض السجلات أولًا.',
        'Choose different networks.': 'اختر شبكتين مختلفتين.',
        'Existing ACL protected. Review the interface configuration.':
            'قائمة التحكم الحالية محمية. راجع إعدادات الواجهة.',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ar ? messages[e.message] ?? e.message : e.message),
        ),
      );
    }
  }

  Widget pick(
    String label,
    Iterable<String> choices,
    String? current,
    ValueChanged<String> on, {
    String Function(String)? display,
  }) {
    final list = choices.toSet();
    return DropdownButtonFormField<String>(
      key: ValueKey((label, current)),
      initialValue: list.contains(current) ? current : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final s in list)
          DropdownMenuItem(
            value: s,
            child: Text(display?.call(s) ?? s, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (s) {
        if (s != null) setState(() => on(s));
      },
    );
  }

  Widget section(String title) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
  Future<void> expand() async {
    final result = await expandDepartment(context, plan);
    if (result != null && mounted) change(result);
  }

  List<Widget> buildPanel() => [
    section(t('Build a department', 'إنشاء قسم')),
    Text(
      t(
        'Allocate a subnet, VLAN, DHCP pool and switch ports. Review the cables and IOS changes first.',
        'خصص شبكة فرعية وVLAN ومجال DHCP ومنافذ، وراجع الكابلات وأوامر IOS قبل الاعتماد.',
      ),
    ),
    FilledButton.icon(
      onPressed: expand,
      icon: const Icon(Icons.add_business),
      label: Text(t('Expand network', 'توسيع الشبكة')),
    ),
    section(t('Reuse a department layout', 'إعادة استخدام مكونات قسم')),
    for (final site
        in plan.nodes.map((n) => n.siteId).whereType<String>().toSet())
      if (plan.nodes.any((n) => n.siteId == site && n.type == 'pc'))
        ListTile(
          title: Text(site),
          subtitle: Text(
            t(
              'Reuse PC and printer counts with new addressing',
              'نسخ أعداد الحواسيب والطابعات بعناوين جديدة',
            ),
          ),
          trailing: const Icon(Icons.copy),
          onTap: () async {
            int total(String kind) => plan.nodes
                .where((n) => n.siteId == site && n.type == kind)
                .length;
            final result = await expandDepartment(
              context,
              plan,
              name: '$site 2',
              count: '${total("pc")}',
              printers: '${total("printer")}',
            );
            if (result != null && mounted) change(result);
          },
        ),
    section(t('Inventory', 'الأجهزة')),
    for (final n in plan.nodes)
      ExpansionTile(
        title: Text(n.name),
        subtitle: Text('${n.model ?? n.type} · ${n.siteId ?? ""}'),
        children: [
          for (final a in plan.addressing.where((a) => a.node == n.name))
            Text('${a.iface} · ${a.ipCidr}'),
          for (final l in plan.links.where(
            (l) => l.a == n.name || l.b == n.name,
          ))
            Text('${l.a} ${l.aIf} ↔ ${l.b} ${l.bIf}'),
        ],
      ),
  ];
  List<Widget> wireless() {
    final positions = {
      ...widget.positions,
      for (final e in plan.layout.entries)
        if (e.value != null) e.key: e.value!,
    };
    final signals = RadioPlan.estimate(plan, positions, environment: env);
    final scale = env.scale, walls = env.walls, capacity = env.capacity;
    Widget adjust(
      String label,
      double value,
      double min,
      double max,
      ValueChanged<double> apply,
    ) => Column(
      children: [
        Text('$label · ${value.toStringAsFixed(1)}'),
        Slider(
          min: min,
          max: max,
          value: value,
          divisions: ((max - min) * (max - min <= 5 ? 10 : 1)).round(),
          onChanged: (v) {
            apply(v);
            saveRadio();
          },
        ),
      ],
    );
    final aps = plan.nodes.where(RadioPlan.ap).map((n) => n.name).toSet();
    final sources = {
      for (final ap in aps)
        if (positions[ap] != null) ap: positions[ap]!,
    };
    final walker =
        signals.containsKey(walkClient) && positions.containsKey(walkClient)
        ? walkClient
        : null;
    final route = walker != null && walkEnd != null
        ? RadioPlan.walk(
            plan,
            env,
            sources,
            walker,
            positions[walker]!,
            walkEnd!,
            signals,
          )
        : const <({Offset point, String? ap, double? dbm})>[];
    final selected = surveyAp;
    final settings = env.radios[selected];
    return [
      section(t('Wireless profiles', 'ملفات الشبكة اللاسلكية')),
      Text(
        t(
          'Plan only. Packet Tracer export uses the first profile. Complete authentication manually.',
          'تخطيط فقط. يعتمد التصدير على الملف الأول. أكمل المصادقة يدوياً.',
        ),
      ),
      pick(
        t('Access point or client', 'نقطة الوصول أو العميل'),
        plan.nodes
            .where((n) => RadioPlan.ap(n) || RadioPlan.client(n))
            .map((n) => n.name),
        radio,
        (s) => radio = s,
      ),
      TextFormField(
        initialValue: ssid,
        decoration: const InputDecoration(labelText: 'SSID'),
        onChanged: (s) => ssid = s,
      ),
      pick(
        t('Authentication', 'المصادقة'),
        ['open', 'wpa2', 'wpa3', 'wpa2-eap'],
        security,
        (s) => security = s,
      ),
      pick(
        'VLAN',
        ['—', ...plan.vlans.map((v) => '$v')],
        vlan?.toString() ?? '—',
        (s) => vlan = int.tryParse(s),
      ),
      SwitchListTile(
        title: Text(t('Keep other SSIDs', 'الاحتفاظ بالشبكات الأخرى')),
        value: append,
        onChanged: (v) => setState(() => append = v),
      ),
      FilledButton(
        onPressed: radio == null
            ? null
            : () => guard(
                () => change(
                  RadioPlan.assign(
                    plan,
                    radio!,
                    ssid,
                    security,
                    vlan,
                    append: append,
                  ),
                ),
              ),
        child: Text(t('Assign profile', 'تعيين الملف')),
      ),
      for (final r in plan.wirelessProfiles)
        ListTile(
          title: Text('${r.device} · ${r.ssid}'),
          subtitle: Text('${r.security} · VLAN ${r.vlan ?? "—"}'),
          leading: aps.contains(r.device)
              ? IconButton(
                  tooltip: r.broadcast
                      ? t('Hide SSID', 'إخفاء اسم الشبكة')
                      : t('Broadcast SSID', 'بث اسم الشبكة'),
                  icon: Icon(
                    r.broadcast ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => change(
                    plan.copyWith(
                      wirelessProfiles: [
                        for (final profile in plan.wirelessProfiles)
                          if (identical(profile, r))
                            profile.copyWith(broadcast: !r.broadcast)
                          else
                            profile,
                      ],
                    ),
                  ),
                )
              : null,
          trailing: IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: r.psk != null
                ? null
                : () => change(
                    plan.copyWith(
                      wirelessProfiles: plan.wirelessProfiles
                          .where((a) => a != r)
                          .toList(),
                    ),
                  ),
          ),
        ),
      section(t('Estimated coverage', 'التغطية التقديرية')),
      Text(
        t(
          'Illustrative indoor model. A matching profile and signal estimate cannot confirm association.',
          'تقدير داخلي تقريبي. لا يثبت تطابق الملف والإشارة أن الجهاز متصل.',
        ),
      ),
      Text(
        '${scale.round()} ${t("drawing units per metre", "وحدة رسم لكل متر")} · $walls ${t("walls", "جدران")}',
      ),
      Slider(
        value: scale,
        min: 1,
        max: 50,
        divisions: 49,
        onChanged: (v) {
          env.scale = v;
          saveRadio();
        },
      ),
      Slider(
        value: walls.toDouble(),
        min: 0,
        max: 8,
        divisions: 8,
        onChanged: (v) {
          env.walls = v.round();
          saveRadio();
        },
      ),
      Text('${t("Clients per AP", "عدد العملاء لكل نقطة")} · $capacity'),
      Slider(
        value: capacity.toDouble(),
        min: 1,
        max: 100,
        divisions: 99,
        onChanged: (v) {
          env.capacity = v.round();
          saveRadio();
        },
      ),
      ExpansionTile(
        title: Text(t('Radio and environment', 'الراديو والبيئة')),
        children: [
          adjust(
            t('Frequency (GHz)', 'التردد (GHz)'),
            env.frequency,
            2.4,
            6,
            (v) => env.frequency = v,
          ),
          adjust(
            t('Transmit power (dBm)', 'قدرة الإرسال (dBm)'),
            env.power,
            0,
            30,
            (v) => env.power = v,
          ),
          adjust(
            t('Combined antenna gain (dB)', 'كسب الهوائيات (dB)'),
            env.gain,
            -10,
            15,
            (v) => env.gain = v,
          ),
          adjust(
            t('Path loss exponent', 'أس فقد المسار'),
            env.exponent,
            2,
            5,
            (v) => env.exponent = v,
          ),
          adjust(
            t('Noise and interference (dBm)', 'الضوضاء والتداخل (dBm)'),
            env.noise,
            -110,
            -60,
            (v) => env.noise = v,
          ),
          adjust(
            t('Reflected power fraction', 'نسبة القدرة المنعكسة'),
            env.reflection,
            0,
            1,
            (v) => env.reflection = v,
          ),
          adjust(
            t('Roaming margin (dB)', 'هامش التجوال (dB)'),
            env.roamMargin,
            0,
            15,
            (v) => env.roamMargin = v,
          ),
          adjust(
            t('Receiver sensitivity (dBm)', 'حساسية الاستقبال (dBm)'),
            env.threshold,
            -95,
            -55,
            (v) => env.threshold = v,
          ),
        ],
      ),
      section(
        t('Channel planning and site survey', 'تخطيط القنوات ومسح الموقع'),
      ),
      Text(
        t(
          'Choose an AP to model channel sharing or record a measured signal at a point on the map. Unassigned radios use the shared settings.',
          'اختر نقطة وصول لمحاكاة مشاركة القناة أو تسجيل قياس فعلي في نقطة على الخريطة. تستخدم النقاط غير المخصصة الإعدادات المشتركة.',
        ),
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final name in sources.keys)
            ChoiceChip(
              label: Text(name),
              selected: selected == name,
              onSelected: (on) => setState(() {
                walkClient = null;
                walkEnd = null;
                surveyAp = on ? name : null;
                wallStart = null;
              }),
            ),
        ],
      ),
      if (sources.length > 1)
        OutlinedButton.icon(
          icon: const Icon(Icons.wifi),
          label: Text(
            t(
              'Distribute channels within each band',
              'توزيع القنوات ضمن كل نطاق',
            ),
          ),
          onPressed: () {
            env.distributeChannels(sources);
            saveRadio();
          },
        ),
      if (env.radios.isNotEmpty)
        Text(
          [
            for (final e in env.radios.entries)
              if (sources.containsKey(e.key)) '${e.key} · ${e.value.mhz} MHz',
          ].join('    '),
          textDirection: TextDirection.ltr,
        ),
      if (selected != null && sources.containsKey(selected)) ...[
        Wrap(
          spacing: 4,
          children: [
            for (final f in RadioEnvironment.channels)
              ChoiceChip(
                label: Text('$f MHz'),
                selected: settings?.mhz == f,
                onSelected: (on) {
                  if (on) {
                    env.radios[selected] = (
                      mhz: f,
                      power: settings?.power ?? env.power,
                      utilization: settings?.utilization ?? .1,
                    );
                  } else {
                    env.radios.remove(selected);
                  }
                  saveRadio();
                },
              ),
          ],
        ),
        adjust(
          t('Client limit on $selected', 'حد العملاء على $selected'),
          env.limit(selected).toDouble(),
          1,
          100,
          (v) => env.limits[selected] = v.round(),
        ),
        if (env.limits.containsKey(selected))
          TextButton(
            onPressed: () {
              env.limits.remove(selected);
              saveRadio();
            },
            child: Text(t('Use shared limit', 'استخدام الحد المشترك')),
          ),
        if (settings != null) ...[
          if (settings.mhz >= 5000)
            Wrap(
              spacing: 6,
              children: [
                for (final width in [20, 40, 80])
                  ChoiceChip(
                    label: Text('$width MHz'),
                    selected: env.width(selected) == width,
                    onSelected: (_) {
                      env.widths[selected] = width;
                      saveRadio();
                    },
                  ),
              ],
            ),
          adjust(
            t('AP transmit power (dBm)', 'قدرة إرسال نقطة الوصول (dBm)'),
            settings.power,
            0,
            30,
            (v) => env.radios[selected] = (
              mhz: settings.mhz,
              power: v,
              utilization: settings.utilization,
            ),
          ),
          adjust(
            t('Channel use (%)', 'إشغال القناة (%)'),
            settings.utilization * 100,
            0,
            100,
            (v) => env.radios[selected] = (
              mhz: settings.mhz,
              power: settings.power,
              utilization: v / 100,
            ),
          ),
        ],
        Text(
          t(
            'Set the measured RSSI, then tap its location. Deselect the AP to draw walls.',
            'حدد قيمة الإشارة المقاسة ثم اضغط على موقع القياس. ألغِ تحديد نقطة الوصول لرسم الجدران.',
          ),
        ),
        Text('RSSI · ${measurement.round()} dBm'),
        Slider(
          value: measurement,
          min: -120,
          max: 0,
          divisions: 120,
          onChanged: (v) => setState(() => measurement = v),
        ),
        for (final r in env.readings.where((s) => s.ap == selected))
          ListTile(
            title: Text('$selected · ${r.dbm.round()} dBm'),
            subtitle: Text(
              'x ${r.position.dx.round()} · y ${r.position.dy.round()}',
            ),
            trailing: IconButton(
              tooltip: t('Remove reading', 'إزالة القياس'),
              onPressed: () {
                env.readings.remove(r);
                saveRadio();
              },
              icon: const Icon(Icons.delete_outline),
            ),
          ),
      ] else if (walker == null)
        Text(
          t(
            'Tap two points on the map to draw a wall. Green meets the signal threshold and 15 dB signal-to-noise margin.',
            'اضغط على نقطتين لرسم جدار. الأخضر يعني أن الإشارة كافية وتتجاوز الضوضاء بمقدار 15 ديسيبل.',
          ),
        ),
      Wrap(
        spacing: 6,
        children: [
          for (final m in {
            3.0: t('Glass', 'زجاج'),
            5.0: t('Drywall', 'جبس'),
            12.0: t('Brick', 'طوب'),
            20.0: t('Concrete', 'خرسانة'),
          }.entries)
            ChoiceChip(
              label: Text('${m.value} ${m.key.round()} dB'),
              selected: materialLoss == m.key,
              onSelected: (_) => setState(() => materialLoss = m.key),
            ),
          IconButton(
            tooltip: t('Undo wall', 'تراجع عن الجدار'),
            icon: const Icon(Icons.undo),
            onPressed: wallStart != null
                ? () => setState(() => wallStart = null)
                : env.partitions.isEmpty
                ? null
                : () {
                    env.partitions.removeLast();
                    saveRadio();
                  },
          ),
        ],
      ),
      if (signals.isNotEmpty) ...[
        section(t('Roaming preview', 'معاينة التجوال')),
        Text(
          t(
            'Select a client and tap the destination on the map. This preview keeps its saved position.',
            'اختر عميلًا واضغط على وجهته على الخريطة. تحتفظ المعاينة بموقعه المحفوظ.',
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final name in signals.keys.where(positions.containsKey))
              ChoiceChip(
                label: Text(name),
                selected: walker == name,
                onSelected: (on) => setState(() {
                  walkClient = on ? name : null;
                  walkEnd = null;
                  surveyAp = null;
                  wallStart = null;
                }),
              ),
          ],
        ),
        if (walker != null) ...[
          Text(t('Supported band', 'النطاق المدعوم')),
          Wrap(
            spacing: 6,
            children: [
              for (final band in [0, 2, 5, 6])
                ChoiceChip(
                  label: Text(
                    band == 0
                        ? t('All', 'الكل')
                        : band == 2
                        ? '2.4 GHz'
                        : '$band GHz',
                  ),
                  selected: (env.bands[walker] ?? 0) == band,
                  onSelected: (_) {
                    if (band == 0) {
                      env.bands.remove(walker);
                    } else {
                      env.bands[walker] = band;
                    }
                    saveRadio();
                  },
                ),
            ],
          ),
        ],
      ],
      SizedBox(
        height: 280,
        child: LayoutBuilder(
          builder: (context, box) {
            final painter = _Coverage(
              positions,
              aps,
              signals,
              env,
              wallStart,
              route,
            );
            return GestureDetector(
              onTapUp: (event) {
                final point = painter.toPlan?.call(event.localPosition);
                if (point == null) return;
                if (walker != null) {
                  setState(() => walkEnd = point);
                  return;
                }
                if (selected != null && sources.containsKey(selected)) {
                  env.record(selected, point, measurement);
                  saveRadio();
                  return;
                }
                if (env.partitions.length >= 100) return;
                if (wallStart == null) {
                  setState(() => wallStart = point);
                  return;
                }
                env.partitions.add((
                  a: wallStart!,
                  b: point,
                  loss: materialLoss,
                ));
                wallStart = null;
                saveRadio();
              },
              child: CustomPaint(size: box.biggest, painter: painter),
            );
          },
        ),
      ),
      for (final (i, step) in route.indexed)
        if (i == 0 || step.ap != route[i - 1].ap || i == route.length - 1)
          ListTile(
            leading: Icon(step.ap == null ? Icons.wifi_off : Icons.wifi),
            title: Text(step.ap ?? t('Coverage gap', 'انقطاع التغطية')),
            subtitle: Text(
              '${((step.point - route.first.point).distance / env.scale).toStringAsFixed(1)} m · ${step.dbm == null ? "—" : "${step.dbm!.round()} dBm"}',
            ),
          ),
      for (final e in signals.entries)
        ListTile(
          title: Text(e.key),
          subtitle: Text(
            e.value == null
                ? t(
                    'No available AP. Check position, capacity, band, signal and profile.',
                    'لا توجد نقطة متاحة. راجع الموقع والسعة والنطاق والإشارة وملف الشبكة.',
                  )
                : '${e.value!.ap} · ${e.value!.dbm.round()} dBm · SINR ${env.sample(sources, positions[e.key]!)[e.value!.ap]!.sinr.round()} dB · ${e.value!.load}/${env.limit(e.value!.ap)}',
          ),
          trailing: Icon(
            e.value == null || e.value!.load >= env.limit(e.value!.ap)
                ? Icons.warning_amber
                : Icons.wifi,
          ),
        ),
    ];
  }

  List<Widget> policy() {
    final gates = ServicePolicy.gateways(plan);
    final owners = {
      for (final n in plan.nodes)
        if (n.siteId != null && n.type != 'router') n.name: n.siteId,
    };
    final labels = <InterfaceAddr, String>{};
    String label(InterfaceAddr a) => labels.putIfAbsent(a, () {
      final sites = {
        for (final ip in plan.addressing)
          if (owners.containsKey(ip.node) &&
              NetworkTools.sameSubnet(ip.ipCidr, a.ipCidr))
            owners[ip.node],
      };
      final title = sites.length == 1 ? sites.single : '${a.node} ${a.iface}';
      return '$title\n${NetworkTools.subnet(a.ipCidr)!.network}/${a.ipCidr.split("/").last}';
    });
    return [
      section(t('Inbound access policies', 'سياسات الوصول الواردة')),
      Text(
        t(
          'Rows initiate traffic to columns. Select a cell to cycle through allow, deny and inherit. Service rules precede IP rules. Unmatched traffic stays permitted. This is a rule preview.',
          'الصف هو المصدر والعمود هو الوجهة. انقر للتبديل بين السماح والمنع والتوريث. قواعد الخدمة تسبق IP ويمر ما لا يطابق قاعدة. هذه معاينة للقواعد.',
        ),
      ),
      pick(
        t('Service', 'الخدمة'),
        ServicePolicy.services.keys,
        service,
        (s) => service = s,
      ),
      if (gates.length < 2)
        Text(
          t(
            'Add two addressed physical router interfaces.',
            'أضف عنوانين لمنفذين فعليين على الموجّه.',
          ),
        )
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [
              const DataColumn(label: Text('↓ →')),
              for (final g in gates) DataColumn(label: Text(label(g))),
            ],
            rows: [
              for (final a in gates)
                DataRow(
                  cells: [
                    DataCell(Text(label(a))),
                    for (final b in gates)
                      ServicePolicy.scope(a) == ServicePolicy.scope(b)
                          ? const DataCell(Text('—'))
                          : DataCell(
                              Builder(
                                builder: (ctx) {
                                  final d = ServicePolicy.decision(
                                    plan,
                                    a,
                                    b,
                                    service,
                                  );
                                  return IconButton(
                                    tooltip: d == null
                                        ? t('Inherit', 'توريث')
                                        : ar
                                        ? (d == 'permit' ? 'سماح' : 'منع')
                                        : d,
                                    icon: Icon(
                                      d == null
                                          ? Icons.remove
                                          : d == 'permit'
                                          ? Icons.check_circle
                                          : Icons.block,
                                      color: d == null
                                          ? null
                                          : d == 'permit'
                                          ? Colors.teal
                                          : Colors.red,
                                    ),
                                    onPressed: () => guard(
                                      () => change(
                                        ServicePolicy.set(
                                          plan,
                                          a,
                                          b,
                                          service,
                                          d == null
                                              ? 'permit'
                                              : d == 'permit'
                                              ? 'deny'
                                              : null,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                  ],
                ),
            ],
          ),
        ),
      for (final g in gates)
        if (ServicePolicy.acl(plan, g) case final acl?)
          SelectableText(
            '${acl.name} · ${g.node} ${g.iface} in\n${acl.rules.map((r) => "${r.action} ${r.protocol} ${r.source} ${r.destination} ${r.eqPort ?? ""}").join("\n")}',
            textDirection: TextDirection.ltr,
          ),
    ];
  }

  Future<void> editScript(String name) async {
    final current = CiscoAdapter.render(plan)[name] ?? '';
    final original = plan;
    final result = await Navigator.of(context).push<ScriptResult>(
      MaterialPageRoute(
        builder: (_) =>
            _ScriptEditor(name, current, original, widget.positions),
      ),
    );
    if (result == null || !mounted || !identical(plan, original)) return;
    sessions[name] = result.session;
    logs.putIfAbsent(name, () => []).add(result.transcript);
    change(result.session.intent);
  }

  void run() {
    final line = command.text.trim();
    if (line.isEmpty || device == null) return;
    final session = sessions.putIfAbsent(
      device!,
      () => DeviceCliSession(
        intent: plan,
        deviceName: device!,
        sharedDraft: true,
      ),
    );
    final output = logs.putIfAbsent(device!, () => []);
    final prompt = session.prompt;
    if (RegExp(
      r'^(reload|hostname|erase)\b',
      caseSensitive: false,
    ).hasMatch(line)) {
      setState(
        () => output.add(
          t(
            'Use the single-device console for this operation.',
            'استخدم طرفية الجهاز المنفرد لهذه العملية.',
          ),
        ),
      );
      return;
    }
    if ({'clear', 'cls', 'clr'}.contains(line.toLowerCase())) {
      setState(() {
        output.clear();
        command.clear();
        historyOffset = 0;
      });
      return;
    }
    final safe = NetworkIntent.redactSecrets(line);
    final hidden =
        safe != line ||
        RegExp(
          r'\b(?:passw\w*|passwd|secret|community|token|psk|key|username|credential)\b',
          caseSensitive: false,
        ).hasMatch(line);
    if (!hidden) {
      final commands = history.putIfAbsent(device!, () => []);
      if (commands.lastOrNull != line) commands.add(line);
      if (commands.length > 100) commands.removeAt(0);
    }
    historyOffset = 0;
    session.drawing = widget.positions;
    session.arabicReports = ar;
    final reply = session.handle(line);
    output.addAll([
      '$prompt ${hidden ? "***" : line}',
      for (final l in reply.lines) NetworkIntent.redactSecrets(l),
      if (reply.updatedIntent != null)
        t('✓ Draft updated', '✓ حُدثت المسودة')
      else if (reply.lines.isEmpty)
        t('Session only', 'لهذه الجلسة فقط'),
    ]);
    command.clear();
    change(reply.updatedIntent ?? plan);
  }

  List<Widget> terminal() => [
    section(t('Device terminals', 'طرفيات الأجهزة')),
    Wrap(
      spacing: 6,
      children: [
        for (final n in plan.nodes.where(
          (n) => ['router', 'switch', 'pc', 'server'].contains(n.type),
        ))
          ChoiceChip(
            label: Text(n.name),
            selected: n.name == device,
            onSelected: (_) => setState(() {
              device = n.name;
              historyOffset = 0;
              command.clear();
            }),
          ),
      ],
    ),
    if (device != null) ...[
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.description_outlined),
          label: Text(
            t('Edit or open a local .cfg file', 'تعديل أو فتح ملف ‎.cfg محلي'),
          ),
          onPressed: () => editScript(device!),
        ),
      ),
      Container(
        height: 300,
        color: const Color(0xff102537),
        padding: const EdgeInsets.all(12),
        child: ListView(
          reverse: true,
          children: [
            SelectableText(
              (logs[device] ?? []).join('\n'),
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'monospace',
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
      Wrap(
        children: [
          IconButton(
            tooltip: t('Previous command', 'الأمر السابق'),
            onPressed: () => recall(1),
            icon: const Icon(Icons.arrow_upward),
          ),
          IconButton(
            tooltip: t('Next command', 'الأمر التالي'),
            onPressed: () => recall(-1),
            icon: const Icon(Icons.arrow_downward),
          ),
          TextButton.icon(
            icon: const Icon(Icons.help_outline),
            label: Text(t('Command help', 'مساعدة الأوامر')),
            onPressed: () {
              final cli = sessions.putIfAbsent(
                device!,
                () => DeviceCliSession(
                  intent: plan,
                  deviceName: device!,
                  sharedDraft: true,
                ),
              );
              final info = cli.assess(command.text);
              final choices = {
                for (final s in info.suggestions) s.command,
                for (final s in cli.beginnerCommands) s.command,
                if (plan.wirelessProfiles.isNotEmpty)
                  cli.isHost
                      ? 'netsh wlan show interfaces'
                      : 'show wireless clients',
              };
              showModalBottomSheet<void>(
                context: context,
                builder: (ctx) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (info.nextWords.isNotEmpty)
                        ListTile(
                          title: Text(
                            info.nextWords.join(' · '),
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                      for (final s in choices)
                        ListTile(
                          title: Text(s, textDirection: TextDirection.ltr),
                          onTap: () {
                            command.value = TextEditingValue(
                              text: s,
                              selection: TextSelection.collapsed(
                                offset: s.length,
                              ),
                            );
                            Navigator.pop(ctx);
                          },
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
      TextField(
        controller: command,
        textDirection: TextDirection.ltr,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: (_) => run(),
        decoration: InputDecoration(
          prefixText: sessions[device]?.prompt ?? '$device> ',
          suffixIcon: IconButton(onPressed: run, icon: const Icon(Icons.send)),
        ),
      ),
    ],
  ];
  List<Widget> diagnose() {
    final service = OfflineService.values.firstWhere(
      (s) => s.name == checkKind,
    );
    final result = client == null || server == null
        ? null
        : checkOfflineService(
            plan: plan,
            source: client!,
            target: server!,
            service: service,
            arabic: ar,
            record: hostname,
            expectedAddress: service == OfflineService.dns ? dnsIp : null,
          );
    final targets = plan.nodes.where(
      (n) =>
          n.name != client &&
          (service == OfflineService.isolation ||
              n.type == 'server' ||
              service == OfflineService.dhcp && n.type == 'router'),
    );
    return [
      section(t('Service diagnosis', 'تشخيص الخدمات')),
      Text(
        t(
          'Compare expected settings with the local design. No packets are sent.',
          'قارن الإعدادات المطلوبة بالمخطط المحلي دون إرسال حزم.',
        ),
      ),
      pick(
        t('Check', 'الفحص'),
        OfflineService.values.map((s) => s.name),
        checkKind,
        (s) {
          checkKind = s;
          server = null;
        },
        display: (value) => ar
            ? (const {
                    'isolation': 'العزل',
                    'dns': 'DNS',
                    'dhcp': 'DHCP',
                    'http': 'HTTP',
                  }[value] ??
                  value)
            : value,
      ),
      pick(t('Client', 'العميل'), plan.nodes.map((n) => n.name), client, (s) {
        client = s;
        server = null;
      }),
      if (client != null)
        SelectableText(
          NetworkIntent.redactSecrets(
            DhcpPoolPlan.endpointIpConfig(
              plan,
              client!,
            ).entries.map((e) => '${e.key} = ${e.value}').join(' · '),
          ),
          textDirection: TextDirection.ltr,
        ),
      pick(
        t('Target', 'الهدف'),
        targets.map((n) => n.name),
        server,
        (s) => server = s,
      ),
      if (service == OfflineService.dns) ...[
        TextFormField(
          initialValue: hostname,
          decoration: InputDecoration(labelText: t('Hostname', 'اسم المضيف')),
          onChanged: (v) => setState(() => hostname = v.trim()),
        ),
        pick(
          t('Expected IPv4', 'عنوان IPv4 المطلوب'),
          plan.addressing
              .where((a) => NetworkTools.parseCidr(a.ipCidr) != null)
              .map((a) => a.ipCidr.split('/').first),
          dnsIp,
          (s) => dnsIp = s,
        ),
      ],
      if (result != null) ...[
        ListTile(
          title: Text(
            ar
                ? switch (result.evidence) {
                    OfflineEvidence.absent => 'غير متوفر',
                    OfflineEvidence.modeled => 'مؤكد في النموذج',
                    OfflineEvidence.unknown => 'غير محسوم',
                  }
                : result.evidence.name,
          ),
          subtitle: Text(result.detail),
        ),
        if (service == OfflineService.dns &&
            dnsIp != null &&
            hostname.isNotEmpty &&
            result.evidence != OfflineEvidence.modeled)
          FilledButton(
            onPressed: () => guard(
              () => change(ServiceEdits.dns(plan, server!, hostname, dnsIp!)),
            ),
            child: Text(
              t(
                'Enable DNS and set A record in draft',
                'تفعيل DNS وتعيين سجل A في المسودة',
              ),
            ),
          ),
        if (service == OfflineService.http &&
            result.evidence == OfflineEvidence.absent)
          FilledButton(
            onPressed: () =>
                guard(() => change(ServiceEdits.http(plan, server!))),
            child: Text(t('Enable HTTP in draft', 'تفعيل HTTP في المسودة')),
          ),
        if (service == OfflineService.dhcp &&
            result.evidence != OfflineEvidence.modeled)
          FilledButton(
            onPressed: () =>
                guard(() => change(ServiceEdits.dhcp(plan, client!, server!))),
            child: Text(
              t(
                'Use DHCP, enable matching LAN scope if needed and simulate renewal',
                'تفعيل DHCP ونطاق الشبكة المطابق عند الحاجة ومحاكاة تجديد العنوان',
              ),
            ),
          ),
        if (service == OfflineService.dhcp)
          for (final pool in DhcpPoolPlan.routerPools(plan, server!))
            Text(
              '${pool.network}/${pool.prefixLength} · ${pool.gateway} · ${pool.exclusionLine()}',
            ),
      ],
    ];
  }

  String arabicStep(String key) =>
      const {
        'ACL': 'قائمة التحكم بالوصول',
        'Addressing': 'العناوين',
        'Cables': 'الكابلات',
        'Devices': 'الأجهزة',
        'Duplicates': 'العناوين المكررة',
        'Gateway': 'البوابة',
        'Interface': 'الواجهة',
        'Link': 'الوصلة',
        'NAT': 'ترجمة عناوين الشبكة',
        'Routing': 'التوجيه',
        'Routing not modeled': 'التوجيه خارج نطاق المحاكاة',
        'Same device': 'الجهاز نفسه',
        'STP': 'الشجرة الممتدة',
        'Subnet': 'الشبكة الفرعية',
        'VLAN': 'الشبكة المحلية الافتراضية',
      }[key] ??
      key;

  String deviceLesson(String selected) {
    final node = plan.nodes.firstWhere((n) => n.name == selected);
    final task = switch (node.type) {
      'router' => t(
        'For a remote subnet, select a route and check that replies have a path back.',
        'للوصول إلى شبكة أخرى، اختر مساراً وتأكد من وجود مسار للرد.',
      ),
      'switch' => t(
        'Follow the access VLAN to its uplink and check which trunks carry it.',
        'تتبّع شبكة VLAN من منفذ الوصول إلى الوصلة الصاعدة وتحقق من مرورها على منافذ trunk.',
      ),
      'server' => t(
        'Compare the requested service with the enabled server roles.',
        'قارن الخدمة المطلوبة بالخدمات المفعلة على الخادم.',
      ),
      'wireless' => t(
        'Compare the SSID, VLAN and authentication method with the client profile.',
        'قارن اسم الشبكة وVLAN وطريقة المصادقة بملف العميل.',
      ),
      _ => t(
        'Compare the destination subnet with the local address to decide whether a gateway is needed.',
        'قارن شبكة الوجهة بعنوان الجهاز لتعرف إن كان يحتاج إلى بوابة.',
      ),
    };
    if (!ar && ['router', 'switch'].contains(node.type)) {
      return '$task\n${PlanDeviceExplainer.explain(plan, selected).replaceAll("**", "").replaceAll("`", "")}';
    }
    return [
      '$selected · ${node.model ?? node.type}',
      task,
      if (node.services.isNotEmpty) node.services.join(' · '),
      for (final a in plan.addressing.where((a) => a.node == selected))
        '${a.iface}  ${a.ipCidr}',
      for (final l in plan.links.where(
        (l) => l.a == selected || l.b == selected,
      ))
        '${l.a} ${l.aIf} ↔ ${l.b} ${l.bIf}',
      if (node.type == 'router') 'show ip route',
      if (node.type == 'switch') 'show vlan brief',
      if (node.type == 'pc') 'ipconfig /all',
    ].join('\n');
  }

  List<Widget> tutor() {
    final choices = plan.nodes.map((n) => n.name);
    final trace = source != null && destination != null
        ? TopologyReasoner.explain(
            plan: plan,
            from: source!,
            to: destination!,
            target: '',
          )
        : null;
    final firstEdge = trace?.hopEdges.firstOrNull;
    final link = firstEdge == null
        ? null
        : plan.links
              .where(
                (l) => {l.a, l.b}.containsAll([firstEdge.from, firstEdge.to]),
              )
              .firstOrNull;
    final exercise = fault && link != null
        ? TopologyReasoner.explain(
            plan: plan.copyWith(
              links: plan.links.where((l) => l != link).toList(),
            ),
            from: source!,
            to: destination!,
            target: '',
          )
        : trace;
    void reset() {
      hint = 0;
      prediction = null;
      fault = false;
    }

    return [
      section(t('Learn with this network', 'تعلّم باستخدام شبكتك')),
      pick(
        t('Explain a device', 'اشرح جهازاً'),
        choices,
        studentDevice,
        (s) => studentDevice = s,
      ),
      if (studentDevice case final selected?) ...[
        SelectableText(deviceLesson(selected)),
        if (CiscoAdapter.render(plan)[selected] case final config?)
          ExpansionTile(
            title: Text(t('Walk through IOS', 'شرح إعدادات IOS')),
            children: [
              for (final s in ConfigExplainer.explain(
                config,
                device: selected,
              ).localized(ar).sections)
                ListTile(title: Text(s.section), subtitle: Text(s.explanation)),
              SelectableText(
                NetworkIntent.redactSecrets(config),
                textDirection: TextDirection.ltr,
              ),
            ],
          ),
      ],
      section(t('Predict a packet path', 'توقّع مسار حزمة')),
      pick(t('Source', 'المصدر'), choices, source, (s) {
        source = s;
        destination = null;
        reset();
      }),
      pick(
        t('Destination', 'الوجهة'),
        choices.where((n) => n != source),
        destination,
        (s) {
          destination = s;
          reset();
        },
      ),
      if (exercise != null) ...[
        if (link != null)
          SwitchListTile(
            title: Text(
              t('Practice without this cable', 'تدرّب دون هذا الكابل'),
            ),
            subtitle: Text('${link.a} ↔ ${link.b}'),
            value: fault,
            onChanged: (v) => setState(() {
              reset();
              fault = v;
            }),
          ),
        Text(
          t('Will a modeled ping succeed?', 'هل سينجح اختبار ping في النموذج؟'),
        ),
        Wrap(
          children: [
            for (final yes in [true, false])
              TextButton(
                onPressed: () => setState(() => prediction = yes),
                child: Text(yes ? t('Yes', 'نعم') : t('No', 'لا')),
              ),
            TextButton(
              onPressed: hint < exercise.ladder.length
                  ? () => setState(() => hint++)
                  : null,
              child: Text(t('Next hint', 'تلميح آخر')),
            ),
          ],
        ),
        if (prediction != null) ...[
          Text(
            exercise.reachable == null
                ? t('Insufficient evidence', 'المعطيات غير كافية')
                : exercise.reachable == prediction
                ? t('Correct', 'صحيح')
                : t('Review the steps below', 'راجع الخطوات أدناه'),
          ),
          Text(exercise.hopNodes.join(' → ')),
        ],
        for (final s in exercise.ladder.take(
          prediction == null ? hint : exercise.ladder.length,
        ))
          ListTile(
            leading: Icon(
              s.blocked
                  ? Icons.block
                  : s.cannotTell
                  ? Icons.help_outline
                  : Icons.check,
            ),
            title: Text(ar ? arabicStep(s.check) : s.check),
            subtitle: ar
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          s.blocked
                              ? 'توقف المسار'
                              : s.cannotTell
                              ? 'المعطيات غير كافية'
                              : 'اجتاز الفحص',
                          ?s.atDevice,
                          ?s.atPort,
                          ?s.linkFrom,
                          ?s.linkTo,
                        ].join(' · '),
                      ),
                      if (s.missingRoute case final route?)
                        Text(
                          'أضف مسارًا إلى ${route.prefix}/${route.prefixLength} عبر ${route.nextHop}',
                        ),
                      if (s.command != null)
                        SelectableText(
                          s.command!,
                          textDirection: TextDirection.ltr,
                        ),
                      ExpansionTile(
                        title: const Text('التفاصيل الفنية الأصلية'),
                        children: [
                          SelectableText(
                            [s.detail, ...s.fixes].join('\n'),
                            textDirection: TextDirection.ltr,
                          ),
                        ],
                      ),
                    ],
                  )
                : Text([s.detail, ?s.command, ...s.fixes].join('\n')),
          ),
      ],
    ];
  }

  Future<void> export() async {
    setState(() => busy = true);
    try {
      final bytes = await NetworkReport.render(
        plan,
        arabic: ar,
        costs: costs,
        history: widget.history,
      );
      if (!mounted) return;
      final saved = await FileDialogs.instance.saveFile(
        fileName: 'NetBuilder.pdf',
        mimeType: 'application/pdf',
        bytes: bytes,
      );
      if (mounted && saved != null) setState(() => status = saved.toString());
    } catch (e) {
      if (mounted) setState(() => status = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Widget> report() => [
    section(t('Network report', 'تقرير الشبكة')),
    Text(
      t(
        'Optional unit costs in one currency',
        'أدخل أسعار الوحدات بعملة واحدة اختيارياً',
      ),
    ),
    for (final model in plan.nodes.map((n) => n.model ?? n.type).toSet())
      TextFormField(
        key: ValueKey(model),
        initialValue: costs[model]?.toString(),
        decoration: InputDecoration(labelText: model),
        keyboardType: TextInputType.number,
        onChanged: (s) {
          final value = double.tryParse(digits(s));
          if (value != null && value.isFinite && value >= 0) {
            costs[model] = value;
          } else {
            costs.remove(model);
          }
        },
      ),
    FilledButton.icon(
      onPressed: busy ? null : export,
      icon: const Icon(Icons.picture_as_pdf),
      label: Text(t('Save PDF', 'حفظ PDF')),
    ),
    Text(status),
  ];
  @override
  Widget build(BuildContext context) {
    final labels = [
      t('Build', 'إنشاء'),
      t('Wireless', 'لاسلكي'),
      t('Policies', 'السياسات'),
      t('Terminals', 'الطرفيات'),
      t('Diagnose', 'تشخيص'),
      t('Learn', 'تعلّم'),
      t('Export', 'تصدير'),
    ];
    final before = dirty
            ? CiscoAdapter.render(widget.original)
            : <String, String>{},
        after = dirty ? CiscoAdapter.render(plan) : <String, String>{};
    return PopScope<NetworkIntent>(
      canPop: !dirty,
      onPopInvokedWithResult: (popped, result) async {
        if (popped || !dirty) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t('Discard studio changes?', 'تجاهل تعديلات المسودة؟')),
            content: Text(
              t(
                'Apply the draft to keep your edits in the topology editor.',
                'اعتمد المسودة للاحتفاظ بالتعديلات في المحرر.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t('Keep editing', 'متابعة التحرير')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t('Discard', 'تجاهل')),
              ),
            ],
          ),
        );
        if (context.mounted && leave == true) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('Network studio', 'أدوات الشبكة')),
          actions: [
            if (dirty)
              TextButton(
                onPressed: () => Navigator.pop(context, plan),
                child: Text(t('Apply draft', 'اعتماد المسودة')),
              ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < labels.length; i++)
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: ChoiceChip(
                            label: Text(labels[i]),
                            selected: page == i,
                            onSelected: (_) => setState(() => page = i),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    key: ValueKey(page),
                    padding: const EdgeInsets.all(16),
                    children: [
                      ...[
                        buildPanel,
                        wireless,
                        policy,
                        terminal,
                        diagnose,
                        tutor,
                        report,
                      ][page](),
                      if (dirty)
                        ExpansionTile(
                          title: Text(
                            t('Review IOS changes', 'مراجعة تغييرات IOS'),
                          ),
                          children: [
                            for (final e in after.entries)
                              if (before[e.key] != e.value)
                                SelectableText(
                                  NetworkIntent.redactSecrets(
                                    '${e.key}\n−\n${before[e.key] ?? ""}\n+\n${e.value}',
                                  ),
                                  textDirection: TextDirection.ltr,
                                ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Coverage extends CustomPainter {
  final Map<String, Offset> points;
  final Set<String> aps;
  final Map<String, SignalEstimate?> clients;
  final RadioEnvironment env;
  final Offset? start;
  Offset Function(Offset)? toPlan;
  final List<({Offset point, String? ap, double? dbm})> route;
  _Coverage(
    this.points,
    this.aps,
    this.clients,
    this.env,
    this.start,
    this.route,
  );
  @override
  void paint(Canvas c, Size size) {
    c.clipRect(Offset.zero & size);
    c.drawColor(const Color(0xff102537), BlendMode.src);
    final visible = {
      for (final k in {...aps, ...clients.keys})
        if (points.containsKey(k)) k: points[k]!,
    };
    if (visible.isEmpty) return;
    final bounds = visible.values
        .map((v) => Rect.fromCircle(center: v, radius: 50))
        .reduce((a, b) => a.expandToInclude(b));
    final factor = (size.width / bounds.width).clamp(
      0.0,
      size.height / bounds.height,
    );
    Offset at(String k) =>
        size.center(Offset.zero) + (visible[k]! - bounds.center) * factor;
    if (factor <= 0) return;
    Offset project(Offset v) =>
        size.center(Offset.zero) + (v - bounds.center) * factor;
    toPlan = (v) => bounds.center + (v - size.center(Offset.zero)) / factor;
    final radios = {
      for (final k in aps)
        if (visible.containsKey(k)) k: visible[k]!,
    };
    final sample = env.sampler(radios);
    final walls = env.partitions.length;
    final effort =
        radios.length * (1 + walls + (env.reflection > 0 ? walls * walls : 0));
    // Coarsen the heatmap as ray count grows. Client and route samples
    // continue to use the exact positions.
    final step = math
        .max(
          (size.width / 85).clamp(5.0, 40.0),
          math
              .sqrt(size.width * size.height * effort / 2000000)
              .clamp(0.0, 48.0),
        )
        .toDouble();
    final fill = Paint();
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        final v = toPlan!(Offset(x + step / 2, y + step / 2));
        var peak = -200.0;
        for (final link in sample(v).values) {
          if (link.margin > peak) peak = link.margin;
        }
        if (peak < 0) continue;
        fill.color = Color.lerp(
          const Color(0xff174945),
          const Color(0xff00946c),
          (peak / 25).clamp(0, 1),
        )!;
        c.drawRect(Rect.fromLTWH(x, y, step + .2, step + .2), fill);
      }
    }
    for (var i = 1; i < route.length; i++) {
      c.drawLine(
        project(route[i - 1].point),
        project(route[i].point),
        Paint()
          ..strokeWidth = 3
          ..color = route[i].ap == null ? Colors.redAccent : Colors.white,
      );
      if (route[i].ap != route[i - 1].ap || i == route.length - 1)
        c.drawCircle(
          project(route[i].point),
          5,
          Paint()..color = Colors.cyanAccent,
        );
    }
    for (final sample in env.readings) {
      c.drawCircle(
        project(sample.position),
        4,
        Paint()..color = Colors.pinkAccent,
      );
    }
    for (final wall in env.partitions) {
      c.drawLine(
        project(wall.a),
        project(wall.b),
        Paint()
          ..color = Colors.amber
          ..strokeWidth = 2 + wall.loss / 6,
      );
    }
    if (start != null) {
      c.drawCircle(project(start!), 5, Paint()..color = Colors.amber);
    }
    for (final k in visible.keys) {
      final s = clients[k];
      if (s != null) {
        c.drawLine(at(k), at(s.ap), Paint()..color = Colors.white54);
      }
      c.drawCircle(
        at(k),
        5,
        Paint()
          ..color = aps.contains(k)
              ? Colors.lightBlue
              : s == null
              ? Colors.orange
              : Colors.greenAccent,
      );
      (TextPainter(
        text: TextSpan(
          text: k,
          style: const TextStyle(color: Colors.white, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout()).paint(c, at(k) + const Offset(6, 0));
    }
  }

  @override
  bool shouldRepaint(_Coverage old) => true;
}

class _ScriptEditor extends StatefulWidget {
  const _ScriptEditor(this.name, this.initial, this.plan, this.drawing);
  final Map<String, Offset> drawing;
  final NetworkIntent plan;
  final String name, initial;
  @override
  State<_ScriptEditor> createState() => _ScriptEditorState();
}

class _ScriptEditorState extends State<_ScriptEditor> {
  late final code = TextEditingController(text: widget.initial);
  late String saved = widget.initial;
  bool busy = false;
  bool get dirty => code.text != saved;
  String t(String en, String ar) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<bool> discard() async =>
      !dirty ||
      await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(
                t(
                  'Discard unsaved script changes?',
                  'تجاهل التغييرات غير المحفوظة؟',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(t('Keep editing', 'متابعة التعديل')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(t('Discard', 'تجاهل')),
                ),
              ],
            ),
          ) ==
          true;
  Future<void> simulate() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final result = await CliScript.simulate(
        widget.plan,
        widget.name,
        code.text,
        drawing: widget.drawing,
        arabic: Localizations.localeOf(context).languageCode == 'ar',
      );
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t('Simulation preview', 'معاينة المحاكاة')),
          content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t(
                      '${result.updates} draft commands · ${result.temporary} session only · ${result.errors} errors',
                      '${result.updates} أوامر للمسودة · ${result.temporary} للجلسة فقط · ${result.errors} أخطاء',
                    ),
                  ),
                  Text(
                    result.errors > 0
                        ? t(
                            'Correct the errors before applying.',
                            'صحح الأخطاء قبل التطبيق.',
                          )
                        : t(
                            'Continue replaces this terminal session. Save a copy first to keep the script text.',
                            'المتابعة تستبدل جلسة هذه الطرفية. احفظ نسخة أولاً للاحتفاظ بنص الأوامر.',
                          ),
                  ),
                  if (result.comparison.isNotEmpty)
                    ExpansionTile(
                      title: Text(t('IOS changes', 'تغييرات IOS')),
                      children: [
                        SelectableText(
                          result.comparison,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  const Divider(),
                  SelectableText(
                    result.transcript,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Back to script', 'العودة للأوامر')),
            ),
            if (result.errors == 0 && result.transcript.isNotEmpty)
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t('Apply and continue', 'تطبيق ومتابعة')),
              ),
          ],
        ),
      );
      if (ok == true && mounted) Navigator.of(context).pop(result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'Simulation failed. The draft is unchanged.',
                'فشلت المحاكاة دون تغيير المسودة.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> file(bool save) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (save) {
        final uri = await FileDialogs.instance.saveFile(
          fileName:
              '${widget.name.replaceAll(RegExp(r"[^a-zA-Z0-9_.-]"), "_")}.cfg',
          bytes: utf8.encode(code.text),
          mimeType: 'text/plain',
        );
        if (uri == null || !mounted) return;
        saved = code.text;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('Script saved', 'حُفظ ملف الأوامر'))),
        );
      } else {
        final picked = await FileDialogs.instance.pickFile(
          dialogTitle: t('Open IOS text', 'فتح نص IOS'),
        );
        if (picked == null || !mounted) return;
        final text = utf8.decode(await picked.readBounded(50 * 1024 * 1024));
        if (!mounted || text.contains('\x00')) throw const FormatException();
        if (!await discard() || !mounted) return;
        saved = text;
        code.text = text;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'File operation failed. Use UTF-8 text up to 50 MB.',
                'تعذرت معالجة الملف. استخدم نص UTF-8 بحجم يصل إلى 50 ميغابايت.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<ScriptResult>(
    canPop: !busy && !dirty,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || busy) return;
      if (await discard() && context.mounted) Navigator.of(context).pop();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text('${widget.name} · IOS'),
        actions: [
          IconButton(
            tooltip: t('Simulate locally', 'محاكاة محلية'),
            onPressed: busy ? null : simulate,
            icon: const Icon(Icons.play_arrow),
          ),
          IconButton(
            tooltip: t('Open', 'فتح'),
            onPressed: busy ? null : () => file(false),
            icon: const Icon(Icons.folder_open),
          ),
          IconButton(
            tooltip: t('Save copy', 'حفظ نسخة'),
            onPressed: busy ? null : () => file(true),
            icon: const Icon(Icons.save_as),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                t(
                  'Play simulates locally. Review before applying changes or saving plain text.',
                  'شغّل المحاكاة محليًا. راجع الأوامر قبل تطبيق التغييرات أو حفظ النص دون تشفير.',
                ),
              ),
              if (busy) const LinearProgressIndicator(),
              Expanded(
                child: TextField(
                  controller: code,
                  readOnly: busy,
                  onChanged: (_) => setState(() {}),
                  textAlignVertical: TextAlignVertical.top,
                  expands: true,
                  maxLines: null,
                  minLines: null,
                  autocorrect: false,
                  enableSuggestions: false,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
