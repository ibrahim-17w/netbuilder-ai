import '../l10n/ui_copy.dart';
import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_version.dart';
import '../services/engine_status.dart';
import '../services/settings_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// Everything about the local .pkt engine, in one place.
///
/// The engine is optional by design: planning, subnet math, live diagnostics,
/// .pkt generation and .pkt auditing all run on this device without it. The
/// engine is what *drives the Packet Tracer window* (and reads its CLI by
/// OCR), so this screen says what is available, starts the engine when it is
/// not, and shows its own log when a start fails.
class EngineScreen extends StatefulWidget {
  final SettingsService? settings;

  const EngineScreen({super.key, this.settings});

  @override
  State<EngineScreen> createState() => _EngineScreenState();
}

class _EngineScreenState extends State<EngineScreen> {
  final _address = TextEditingController();
  String _log = '';
  bool _busy = false;

  EngineStatus get _engine => EngineStatus.instance;

  @override
  void initState() {
    super.initState();
    _address.text = widget.settings?.engineBase ?? _engine.base;
    _engine.addListener(_onEngine);
    if (!SettingsService.isMobile) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _engine.probe(force: true);
        await _loadLog();
      });
    }
  }

  @override
  void dispose() {
    _engine.removeListener(_onEngine);
    _address.dispose();
    super.dispose();
  }

  void _onEngine() {
    if (mounted) setState(() {});
  }

  Future<void> _loadLog() async {
    final text = await _engine.readLogTail(lines: 80);
    if (mounted) setState(() => _log = text);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _loadLog();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyAddress() async {
    final value = _address.text.trim();
    if (value.isEmpty) return;
    await widget.settings?.setEngineBase(value);
    _engine.setBase(value);
    await _run(() => _engine.probe(force: true));
  }

  @override
  Widget build(BuildContext context) {
    final phone = SettingsService.isMobile;
    return Scaffold(
      appBar: AppBar(
        title: Text(phone ? 'On this phone' : 'Local engine'),
        actions: [
          if (!phone)
            IconButton(
              tooltip: localizedCopy(context, 'Check now', 'افحص الآن'),
              icon: const Icon(Icons.refresh),
              onPressed: _busy
                  ? null
                  : () => _run(() => _engine.probe(force: true)),
            ),
        ],
      ),
      body: AppPage(
        maxWidth: 1000,
        children: phone
            ? _phoneSections()
            : [
                _statusHero(),
                _actionsPanel(),
                _addressPanel(),
                _capabilityPanel(),
                _logPanel(),
              ],
      ),
    );
  }

  List<Widget> _phoneSections() => [
    AppPanel(
      icon: Icons.phone_android_outlined,
      tone: AppTone.success,
      title: 'Ready on this phone',
      subtitle:
          'The everyday network tools and Packet Tracer file builder run here.',
      children: const [
        _Tier(
          icon: Icons.hub_outlined,
          tone: AppTone.success,
          title: 'Plan and preview',
          body:
              'Create a network, review the device and cable choices, and '
              'arrange the topology before building.',
        ),
        _Tier(
          icon: Icons.save_outlined,
          tone: AppTone.success,
          title: 'Build and save .pkt files',
          body:
              'The phone uses its bundled Packet Tracer library and Android’s '
              'save screen. A PC engine is not needed for this path.',
        ),
        _Tier(
          icon: Icons.calculate_outlined,
          tone: AppTone.success,
          title: 'Use local network tools',
          body:
              'Subnet math, plan checks, configuration exports, and the '
              'offline assistant are available here.',
        ),
      ],
    ),
    AppPanel(
      icon: Icons.desktop_windows_outlined,
      title: 'Live Packet Tracer control',
      subtitle:
          'Typing into a Packet Tracer window, reading its CLI, and controlling '
          'a live run require the desktop app. This phone does not connect to '
          'a PC engine.',
    ),
  ];

  // -------------------------------------------------------------------------
  // Status
  // -------------------------------------------------------------------------

  _EnginePhase _phase() => switch (_engine.phase) {
    EngineState.up => _EnginePhase(
      tone: AppTone.success,
      label: 'Running',
      icon: Icons.check_circle_outline,
    ),
    EngineState.down => _EnginePhase(
      tone: AppTone.danger,
      label: 'Not running',
      icon: Icons.cloud_off_outlined,
    ),
    EngineState.checking => _EnginePhase(
      tone: AppTone.info,
      label: 'Checking...',
      icon: Icons.hourglass_empty,
    ),
    EngineState.starting => _EnginePhase(
      tone: AppTone.accent,
      label: 'Starting...',
      icon: Icons.hourglass_top,
    ),
    EngineState.unknown => _EnginePhase(
      tone: AppTone.neutral,
      label: 'Unknown',
      icon: Icons.help_outline,
    ),
  };

  Widget _statusHero() {
    final phase = _phase();
    final theme = Theme.of(context);
    return AppPanel(
      tone: phase.tone,
      filled: true,
      leading: AppIconBubble(icon: phase.icon, tone: phase.tone, size: 40),
      title: phase.label,
      subtitle: _engine.summary,
      trailing: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : AppTag(
              label: _engine.base,
              tone: AppTone.neutral,
              icon: Icons.dns_outlined,
              mono: true,
            ),
      children: [
        const SizedBox(height: AppTheme.s4),
        Wrap(
          spacing: AppTheme.s8,
          runSpacing: AppTheme.s8,
          children: [
            _factChip('App version', AppVersion.full, Icons.info_outline),
            _factChip(
              'Engine version',
              _engine.version.isEmpty ? 'unknown' : _engine.version,
              Icons.info_outline,
            ),
            _factChip(
              'Engine launched by',
              _engine.appVersion.isEmpty ? 'unknown' : _engine.appVersion,
              Icons.link_outlined,
              tone:
                  _engine.appVersion.isNotEmpty &&
                      _engine.appVersion != AppVersion.full
                  ? AppTone.warning
                  : AppTone.neutral,
            ),
            _factChip(
              'Drives Packet Tracer',
              _engine.isUp
                  ? (_engine.hasRpa ? 'Yes' : 'No - RPA packages missing')
                  : 'Not yet',
              Icons.mouse_outlined,
              tone: _engine.isUp && !_engine.hasRpa
                  ? AppTone.warning
                  : AppTone.neutral,
            ),
            _factChip(
              'Reads the CLI by OCR',
              _engine.isUp ? (_engine.hasOcr ? 'Yes' : 'No') : 'Not yet',
              Icons.text_fields_outlined,
              tone: _engine.isUp && !_engine.hasOcr
                  ? AppTone.warning
                  : AppTone.neutral,
            ),
            _factChip(
              'Started by this app',
              _engine.logPath == null ? 'No' : 'Yes',
              Icons.play_circle_outline,
            ),
          ],
        ),
        if (_engine.isUp) ...[
          const SizedBox(height: AppTheme.s10),
          LocalizedLabel(
            'The engine is a helper, not a dependency: every other screen keeps working when it is down.',
            'المحرك أداة مساعدة. تظل بقية الشاشات متاحة عند توقفه.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _factChip(
    String label,
    String value,
    IconData icon, {
    AppTone tone = AppTone.neutral,
  }) {
    final theme = Theme.of(context);
    final colors = AppPalette.tone(theme.colorScheme, tone);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.s10,
        vertical: AppTheme.s8,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.fg),
          const SizedBox(width: AppTheme.s6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                uiCopy(context, label),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                value,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  Widget _actionsPanel() {
    // A phone has no engine process to start, so the buttons that start one
    // are not shown there: an offer that cannot work is worse than no offer.
    // "Copy a report" stays - it is how the phone tells someone what its
    // address is set to.
    final local = _engine.canStartLocally;
    return AppPanel(
      icon: Icons.tune,
      title: 'Controls',
      subtitle: local
          ? 'Start, restart or stop the helper that drives Packet Tracer.'
          : 'This phone builds .pkt files on-device; no PC engine is used.',
      children: [
        if (!local)
          const AppBanner(
            tone: AppTone.info,
            message:
                'This device builds .pkt files on-device with its bundled '
                'templates. Live Packet Tracer control needs the desktop app; '
                'a phone cannot connect to a PC engine.',
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.s12),
            child: Wrap(
              spacing: AppTheme.s8,
              runSpacing: AppTheme.s8,
              children: [
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _run(() => _engine.ensure(force: true)),
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const LocalizedLabel(
                    'Start the engine',
                    'تشغيل المحرك',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(() => _engine.restart()),
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: const LocalizedLabel('Restart', 'إعادة التشغيل'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(() => _engine.stop()),
                  icon: const Icon(Icons.stop, size: 18),
                  label: const LocalizedLabel('Stop', 'إيقاف'),
                ),
              ],
            ),
          ),
        if (!local && widget.settings != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const LocalizedLabel(
              'Build .pkt files on this device',
              'إنشاء ملفات ‎.pkt على هذا الجهاز',
            ),
            subtitle: const LocalizedLabel(
              'Use the bundled template library when the engine is down - no PC needed. Turn off to always build with the engine.',
              'استخدم القوالب المدمجة عند توقف المحرك دون الحاجة إلى حاسوب. عطّل هذا الخيار للبناء بالمحرك دائمًا.',
            ),
            value: widget.settings!.preferOnDevicePkt,
            onChanged: (value) {
              setState(() {});
              widget.settings!.setPreferOnDevicePkt(value);
            },
          ),
        Row(
          children: [
            TextButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.maybeOf(context);
                final report = await _engine.diagnose();
                await Clipboard.setData(ClipboardData(text: report));
                messenger?.showSnackBar(
                  const SnackBar(
                    content: LocalizedLabel(
                      'Engine report copied',
                      'تم نسخ تقرير المحرك',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              label: const LocalizedLabel('Copy a report', 'نسخ تقرير'),
            ),
          ],
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Address
  // -------------------------------------------------------------------------

  Widget _addressPanel() {
    final theme = Theme.of(context);
    return AppPanel(
      icon: Icons.dns_outlined,
      title: 'Address',
      subtitle: 'Where this app looks for the engine.',
      children: [
        AppField(
          label: 'Engine base URL',
          help:
              'On this PC that is 127.0.0.1. Remote engine addresses are '
              'unsupported: the engine API is unauthenticated, so provider '
              'keys are never sent off this machine.',
          child: LayoutBuilder(
            builder: (context, constraints) {
              final field = TextField(
                controller: _address,
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'http://127.0.0.1:5005',
                  prefixIcon: Icon(Icons.link, size: 18),
                ),
                onSubmitted: (_) => _applyAddress(),
              );
              final button = FilledButton(
                onPressed: _busy ? null : _applyAddress,
                child: const LocalizedLabel('Use this', 'استخدام هذا'),
              );
              if (constraints.maxWidth < 420) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    field,
                    const SizedBox(height: AppTheme.s8),
                    button,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: field),
                  const SizedBox(width: AppTheme.s8),
                  button,
                ],
              );
            },
          ),
        ),
        if (_engine.isUp)
          LocalizedLabel.message(
            'Currently answering at {0}.',
            'يستجيب حاليًا على {0}.',
            ['${_engine.base}'],
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // What needs what
  // -------------------------------------------------------------------------

  Widget _capabilityPanel() {
    return AppPanel(
      icon: Icons.layers_outlined,
      title: 'What needs what',
      subtitle: 'The engine is optional: most of the app never needs it.',
      children: const [
        _Tier(
          icon: Icons.offline_bolt_outlined,
          tone: AppTone.success,
          title: 'With no engine at all',
          body:
              'Planning a network from plain English, IPv4/IPv6 subnet and '
              'VLSM math, live DNS/ping/port diagnostics, the topology '
              'preview, and every toolkit calculator.',
        ),
        _Tier(
          icon: Icons.description_outlined,
          tone: AppTone.info,
          title: 'With the engine (no Packet Tracer needed)',
          body:
              'Generating a .pkt file from a plan, and opening, auditing, '
              'diffing or grading an existing .pkt.',
        ),
        _Tier(
          icon: Icons.smart_toy_outlined,
          tone: AppTone.accent,
          title: 'With the engine and Packet Tracer open',
          body:
              'Building the network in the app itself - clicking, typing '
              'config, reading the CLI back and pinging to prove it works.',
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Log
  // -------------------------------------------------------------------------

  Widget _logPanel() {
    final theme = Theme.of(context);
    return AppPanel(
      icon: Icons.terminal_outlined,
      title: 'Engine log',
      subtitle:
          _engine.logPath ?? 'Nothing has been started from this app yet.',
      actions: [
        IconButton(
          tooltip: localizedCopy(
            context,
            'Reload the log',
            'إعادة تحميل السجل',
          ),
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.refresh, size: 18),
          onPressed: _loadLog,
        ),
      ],
      children: [
        AppCodeBlock(
          text: _log,
          title: 'Log tail (80 lines)',
          maxHeight: 260,
          emptyText: 'Nothing logged yet.',
          copyable: false,
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppTheme.s10),
          child: LocalizedLabel(
            'A failed start writes its reason here - read the last few lines first.',
            'يظهر سبب تعذر التشغيل هنا. اقرأ الأسطر الأخيرة أولًا.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _EnginePhase {
  final AppTone tone;
  final String label;
  final IconData icon;

  const _EnginePhase({
    required this.tone,
    required this.label,
    required this.icon,
  });
}

/// One rung of the "what needs what" ladder: a coloured bullet, a bold rung
/// name and the features it unlocks.
class _Tier extends StatelessWidget {
  final IconData icon;
  final AppTone tone;
  final String title;
  final String body;

  const _Tier({
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconBubble(icon: icon, tone: tone, size: 30),
          const SizedBox(width: AppTheme.s10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(uiCopy(context, title), style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
