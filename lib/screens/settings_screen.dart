import '../l10n/ui_copy.dart';
import '../l10n/localized_label.dart';
import 'dart:async';

import '../app/destinations.dart' show l10nOf;
import '../services/file_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/adapters/gns3_adapter.dart';
import '../services/app_version.dart';
import '../widgets/update_notice.dart';
import '../services/assistant_voice.dart';
import '../services/autopilot_service.dart';
import '../services/context_budget.dart';
import '../services/gemini_model_catalog.dart';
import '../services/gemini_service.dart';
import '../services/human_language.dart';
import '../services/engine_configuration_sync.dart';
import '../services/feedback_service.dart';
import '../services/layout_engine.dart' show layoutStyleBlurb, layoutStyleLabel;
import '../services/layout_intent.dart' show LayoutRequest;
import '../services/layout_preference_service.dart';
import '../services/memory_service.dart';
import '../services/provider_chat_service.dart';
import '../services/pkt/pkt_export_service.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/settings_service.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/gemini_model_picker.dart';
import '../widgets/local_model_section.dart';
import '../widgets/local_bug_recap_dialog.dart';
import '../widgets/semantic_encoder_section.dart';
import '../widgets/whats_new.dart';

/// Everything that configures the app, in one place, grouped by the question
/// a person is actually asking:
///
/// * *Can it think?* - the model, the key, the context it may use.
/// * *Where does it build?* - the target and the GNS3 credentials.
/// * *What may it do on its own?* - private mode and the learning switches.
/// * *How does it look?* - the theme.
/// * *Is it working?* - the connection test and the autopilot requirements.
///
/// The screen this replaces was one column of seventeen controls in the order
/// they had been added, with the key field first and the explanation last.
/// Nothing was wrong with the controls; the order was. Every control is still
/// here - it is just findable now.
/// Which settings group is open. Settings used to be seven groups stacked
/// in one scroll; it is now a short list of the questions a person is
/// asking, each opening its own short page. Every panel is still here.
enum _SettingsSection {
  home,
  model,
  assistant,
  targets,
  drawing,
  automation,
  appearance,
  updates,
  about,
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settingsSearch = TextEditingController();
  final _key = TextEditingController();
  final _gns3 = TextEditingController();
  final _gns3User = TextEditingController();
  final _gns3Pass = TextEditingController();
  final _openAiBase = TextEditingController();
  final _openAiModel = TextEditingController();
  final _openAiKey = TextEditingController();
  final _openAiHeaders = TextEditingController();
  final _openAiOrganization = TextEditingController();
  final _engine = TextEditingController();
  final _outputDir = TextEditingController();
  final _pktVersion = TextEditingController();
  bool _obscure = true;
  bool _obscureGns3 = true;
  bool _obscureOpenAi = true;
  bool _testingEngine = false;
  String? _engineTest;
  bool _testingGns3 = false;
  String? _gns3Test;

  /// How [_gns3Test] is colored: a connected server must not read like an
  /// error and a refused one must not read like a save.
  AppTone _gns3TestTone = AppTone.info;
  String _status = '';

  /// What the last status line was: an error is red, a success green and a
  /// neutral note grey. Without this a failed key test looked exactly like a
  /// saved one.
  AppTone _statusTone = AppTone.info;
  bool _busy = false;
  _SettingsSection _section = _SettingsSection.home;

  /// True while what is on screen differs from what is stored. Cleared by a
  /// successful save: the warning is a claim about the stored value, and a
  /// warning that survives a successful save is a lie the user has to learn to
  /// ignore.
  bool _dirty = false;

  /// Models detected for the stored/typed key, or null until detection has
  /// run. Null is distinct from empty: null = not checked yet.
  List<String>? _detected;
  String? _detectedNote;

  /// The stored voice preferences (`AssistantVoice.lengthKey` /
  /// `AssistantVoice.toneKey`), read from the same prefs table the chat's
  /// per-message feedback menu writes. '' means the default is in force.
  String _styleLength = '';
  String _styleTone = '';

  /// Re-run detection silently when the key field settles.
  Timer? _detectDebounce;

  @override
  void dispose() {
    _detectDebounce?.cancel();
    _settingsSearch.dispose();
    _key.dispose();
    _gns3.dispose();
    _gns3User.dispose();
    _gns3Pass.dispose();
    _openAiBase.dispose();
    _openAiModel.dispose();
    _openAiKey.dispose();
    _openAiHeaders.dispose();
    _openAiOrganization.dispose();
    _engine.dispose();
    _outputDir.dispose();
    _pktVersion.dispose();
    super.dispose();
  }

  /// What the model dropdown offers: the live detection when there is one,
  /// the current stable fallback when there is not, and always the model
  /// actually in use so the dropdown can never show an orphan value.
  List<String> modelChoices(String current) {
    final set = <String>{
      if (_detected != null)
        ...(_detected ?? const <String>[])
      else
        ...GeminiModelCatalog.fallbackSuggestions,
      if (current.trim().isNotEmpty) current,
    };
    return set.toList()..sort((a, b) => b.compareTo(a));
  }

  void _say(String message, {AppTone tone = AppTone.info}) {
    if (!mounted) return;
    setState(() {
      _status = message;
      _statusTone = tone;
    });
  }

  /// Hand the queued crash reports to the system share sheet. This is the
  /// only way a queued report can leave the device, and the user drives it:
  /// there is no upload endpoint to fall back to or mistake.
  Future<void> _shareCrashReports() async {
    try {
      final file = await FeedbackService.instance.queueFile();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          fileNameOverrides: const ['netbuilder_crash_reports.jsonl'],
          title: 'NetBuilder crash reports',
          text:
              'Redacted NetBuilder crash reports queued on this device '
              'with crash-report sharing turned on.',
        ),
      );
    } catch (e) {
      _say('Could not share crash reports: $e', tone: AppTone.danger);
    }
  }

  /// Detect what this key can use, then recommend the latest stable model.
  /// Runs on save, on opening the picker, and (debounced) while typing a key.
  Future<void> _detect({bool announce = true}) async {
    final s = context.read<SettingsService>();
    final key = _key.text.trim().isEmpty
        ? (await s.getApiKey() ?? '')
        : _key.text.trim();
    if (!mounted) return;
    setState(() {
      if (announce) {
        _busy = true;
        _status = 'Detecting the models this key can use...';
        _statusTone = AppTone.info;
      }
    });
    try {
      final models = await GeminiModelCatalog().fetchFor(key);
      final best = GeminiModelCatalog.recommend(models);
      if (!mounted) return;
      setState(() {
        _detected = models.map((m) => m.name).toList();
        _detectedNote = models.isEmpty
            ? 'This key listed no chat models.'
            : '${HumanLanguage.count(models.length, 'model')} available'
                  '${best == null ? '' : ' - latest stable: ${best.name}'}';
        if (announce) {
          _status = _detectedNote!;
          _statusTone = models.isEmpty ? AppTone.warning : AppTone.success;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _detected = null;
        _detectedNote = e.toString().replaceFirst('Exception: ', '');
        if (announce) {
          _status = _detectedNote!;
          _statusTone = AppTone.danger;
        }
      });
    } finally {
      if (mounted && announce) setState(() => _busy = false);
    }
  }

  void _onKeyChanged(String value) {
    setState(() => _dirty = true);
    _detectDebounce?.cancel();
    _detectDebounce = Timer(const Duration(milliseconds: 1200), () {
      if (value.trim().length >= 20) _detect(announce: false);
    });
  }

  /// Open the picker, and store the chosen model.
  Future<void> _pickModel() async {
    final s = context.read<SettingsService>();
    final key = _key.text.trim().isEmpty
        ? (await s.getApiKey() ?? '')
        : _key.text.trim();
    if (!mounted) return;
    // Never send the key through detection twice: the picker fetches its own
    // list, so a stale _detected list is not a second round trip.
    final chosen = await showGeminiModelPicker(
      context,
      apiKey: key,
      currentModel: s.model,
    );
    if (chosen == null || chosen.trim().isEmpty || !mounted) return;
    await s.setModel(chosen.trim());
    _say('Model set to ${chosen.trim()}.', tone: AppTone.success);
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final s = context.read<SettingsService>();
    final k = await s.getApiKey();
    final openAiKey = await s.getOpenAiKey();
    _key.text = k ?? '';
    _gns3.text = s.gns3Endpoint;
    _gns3User.text = s.gns3User;
    _gns3Pass.text = s.gns3Pass;
    _openAiBase.text = s.openAiBaseUrl;
    _openAiModel.text = s.openAiModel;
    _openAiKey.text = openAiKey ?? '';
    _openAiHeaders.text = s.openAiHeaders;
    _openAiOrganization.text = s.openAiOrganization;
    _engine.text = s.engineBase;
    _outputDir.text = s.outputDir;
    _pktVersion.text = s.packetTracerVersion;
    await _loadVoicePrefs();
    // The saved drawing lives in the shared preferences store, not in the
    // memory database; read it here so the row shows what is really in force
    // even when Settings opens before the startup preload finishes.
    await LayoutPreferenceService.preload();
    if (mounted) setState(() {});
  }

  /// Read the voice preferences back from the store the chat writes, so the
  /// panel shows what is actually in force rather than what was last set
  /// here. Unreadable prefs leave the default on screen.
  Future<void> _loadVoicePrefs() async {
    try {
      final mem = context.read<MemoryService>();
      if (!mem.ready) return;
      final prefs = await mem.allPrefs();
      _styleLength = (prefs[AssistantVoice.lengthKey] ?? '')
          .trim()
          .toLowerCase();
      _styleTone = (prefs[AssistantVoice.toneKey] ?? '').trim().toLowerCase();
    } catch (_) {
      // The panel keeps its defaults; the chat's own controls still work.
    }
  }

  /// Store one voice preference and keep the panel honest about it: an
  /// optimistic flip followed by a read-back revert on failure, matching
  /// how the chat's feedback menu reports a style it could not save.
  Future<void> _setVoicePref(String key, String value) async {
    final mem = context.read<MemoryService>();
    if (!mem.ready) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: LocalizedLabel(
            'Memory is not available in this session, so the style was not saved.',
            'الذاكرة غير متاحة في هذه الجلسة، لذا لم يُحفظ النمط.',
          ),
        ),
      );
      return;
    }
    setState(() {
      if (key == AssistantVoice.lengthKey) {
        _styleLength = value;
      } else {
        _styleTone = value;
      }
    });
    try {
      await mem.setPref(key, value);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: LocalizedLabel.message(
            'Could not save that style: {0}',
            'تعذّر حفظ النمط — {0}',
            ['$e'],
          ),
        ),
      );
      await _loadVoicePrefs();
      if (mounted) setState(() {});
    }
  }

  Future<void> _saveAndTest() async {
    setState(() {
      _busy = true;
      _status = 'Saving + testing...';
      _statusTone = AppTone.info;
    });
    try {
      final s = context.read<SettingsService>();
      // setApiKey answers whether the value survived the round trip, so the
      // screen never says "saved" about a write that did not stick.
      final stored = await s.setApiKey(_key.text);
      if (!stored) {
        _say(
          'The key could not be read back from secure storage, so it was not '
          'saved. Re-enter it, and check the platform keychain if this '
          'repeats.',
          tone: AppTone.danger,
        );
        return;
      }
      await s.setGns3Endpoint(_gns3.text);
      await s.setGns3Credentials(_gns3User.text, _gns3Pass.text);
      await s.setOpenAiBaseUrl(_openAiBase.text);
      await s.setOpenAiModel(_openAiModel.text);
      await s.setOpenAiOrganization(_openAiOrganization.text);
      final headersSaved = await s.setOpenAiHeaders(_openAiHeaders.text);
      final openAiSaved = await s.setOpenAiKey(_openAiKey.text);
      if (!headersSaved || !openAiSaved) {
        _say(
          'Provider credentials could not be read back from secure storage. Check the device keychain and try again.',
          tone: AppTone.danger,
        );
        return;
      }
      final key = _key.text.trim();
      String? err;
      String? providerResult;
      if (s.usesOpenAi) {
        final result = await ProviderChatService(
          config: s.providerConfig,
          geminiKey: await s.getApiKey() ?? '',
          openaiKey: await s.getOpenAiKey() ?? '',
          contextTokens: s.contextBudget,
        ).testConnection();
        providerResult = '${result['message'] ?? 'No response from provider.'}';
        if (result['ok'] != true) err = providerResult;
      } else if (key.isNotEmpty) {
        // Detect first: the saved model may be one this key cannot use, and
        // the recommendation is only trustworthy once the list is real.
        await _detect(announce: false);
        final detected = _detected;
        if (detected != null && !detected.contains(s.model)) {
          final best = GeminiModelCatalog.recommend([
            for (final n in detected) GeminiModelInfo(name: n),
          ]);
          if (best != null) await s.setModel(best.name);
        }
        err = await GeminiService().testKey(apiKey: key, model: s.model);
      }
      if (!mounted) return;
      // Push the credential AND the auto-learning switches now, so a toggle
      // takes effect without waiting for the next build to re-push it.
      try {
        if (!SettingsService.isMobile) {
          await EngineConfigurationSync.push(s, AutopilotService.of(context));
        }
      } catch (_) {
        // The sidecar may be offline; the setting is saved regardless and
        // will ride along on the next build's push.
      }
      _dirty = false;
      _say(
        s.usesOpenAi
            ? err == null
                  ? 'Provider settings saved and the connection answered.'
                  : 'Provider test failed: $err'
            : key.isEmpty
            ? 'Settings saved. The chat answers from the offline assistant.'
            : err == null
            ? 'Key valid for ${s.model}. ${_detectedNote ?? ''}'.trim()
            : 'Key test failed: $err',
        tone: err == null ? AppTone.success : AppTone.danger,
      );
    } catch (e) {
      _say('Error: $e', tone: AppTone.danger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _listModels() async {
    final s = context.read<SettingsService>();
    await _detect(announce: true);
    if (!mounted || _detected == null) return;
    final key = _key.text.trim().isEmpty
        ? (await s.getApiKey() ?? '')
        : _key.text.trim();
    if (!mounted) return;
    final chosen = await showGeminiModelPicker(
      context,
      apiKey: key,
      currentModel: s.model,
    );
    // Browse used to discard the choice the picker returned, unlike the
    // detect-and-choose icon beside the model dropdown. Both apply it now.
    if (chosen == null || chosen.trim().isEmpty || !mounted) return;
    await s.setModel(chosen.trim());
    _say('Model set to ${chosen.trim()}.', tone: AppTone.success);
  }

  Future<void> _showChangelog() async {
    final s = context.read<SettingsService>();
    if (kChangelogEntries.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("What's new"),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in kChangelogEntries) ...[
                  Text(
                    '${entry.version}  -  ${entry.date}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppTheme.s6),
                  for (final change in entry.changes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '•  ',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Expanded(
                            child: Text(
                              change,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppTheme.s12),
                ],
                LocalizedLabel.message(
                  'App version: {0}',
                  'إصدار التطبيق {0}',
                  ['${AppVersion.full}'],
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                LocalizedLabel.message(
                  'Seen version: {0}',
                  'الإصدار الذي تمت مشاهدته {0}',
                  ['${s.seenChangelog.isEmpty ? 'none' : s.seenChangelog}'],
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await s.markChangelogSeen(kChangelogEntries.first.version);
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const LocalizedLabel('Mark as seen', 'تحديد كمقروء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const LocalizedLabel('Done', 'تم'),
          ),
        ],
      ),
    );
  }

  /// The settings landing: the questions, in order, one row each. Tapping a
  /// row opens that group's page; nothing was removed, the seven groups are
  /// just no longer one long scroll.
  bool get _arabicSettings =>
      Localizations.localeOf(context).languageCode == 'ar';

  String _settingsText(String english, String arabic) =>
      _arabicSettings ? arabic : english;

  String _privacyLabel(PrivacyMode mode) => switch (mode) {
    PrivacyMode.cloudAllowed => _settingsText(
      'Cloud allowed',
      'السحابة مسموحة',
    ),
    PrivacyMode.localOnly => _settingsText(
      'Local AI only',
      'الذكاء الاصطناعي المحلي فقط',
    ),
    PrivacyMode.offlineOnly => _settingsText('Offline only', 'دون اتصال فقط'),
  };

  String _updateTitle() => _settingsText('App updates', 'تحديثات التطبيق');

  void _openSettings(_SettingsSection section) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _section = section);
  }

  static String _settingsSearchKey(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Widget _sectionList(SettingsService s) {
    final l = l10nOf(context);
    final entries = [
      (
        Icons.smart_toy_outlined,
        l.settingsSectionModelTitle,
        l.settingsSectionModelSubtitle,
        _SettingsSection.model,
        'provider connection network Gemini Ollama LM Studio API key model '
            'اتصال الشبكة مزود نموذج مفتاح جيميني',
      ),
      (
        Icons.format_align_left_outlined,
        l.settingsSectionAssistantTitle,
        l.settingsSectionAssistantSubtitle,
        _SettingsSection.assistant,
        'voice tone replies assistant answers أسلوب نبرة صوت الإجابات المساعد',
      ),
      (
        Icons.place_outlined,
        l.settingsSectionTargetsTitle,
        l.settingsSectionTargetsSubtitle,
        _SettingsSection.targets,
        'GNS3 network connection Packet Tracer build engine output server '
            'اتصال الشبكة خادم محرك ملفات الحفظ',
      ),
      (
        Icons.dashboard_customize_outlined,
        l.settingsSectionDrawingTitle,
        l.settingsSectionDrawingSubtitle,
        _SettingsSection.drawing,
        'drawing layout canvas topology رسم مخطط تخطيط',
      ),
      (
        Icons.shield_outlined,
        l.settingsSectionAutomationTitle,
        l.settingsSectionAutomationSubtitle,
        _SettingsSection.automation,
        'privacy offline cloud lookup web permission recap data automation search '
            'خصوصية بيانات أذونات ويب بحث إنترنت وضع دون اتصال سجل',
      ),
      (
        Icons.palette_outlined,
        l.settingsSectionAppearanceTitle,
        l.settingsSectionAppearanceSubtitle,
        _SettingsSection.appearance,
        'appearance language theme color dark font مظهر لغة لون خط داكن',
      ),
      (
        Icons.system_update_outlined,
        _updateTitle(),
        _settingsText(
          'Installed version and manual update check.',
          'الإصدار المثبّت والتحقق اليدوي من التحديثات.',
        ),
        _SettingsSection.updates,
        'app update updates version release download تحديث الإصدار تحميل',
      ),
      (
        Icons.info_outline,
        l.settingsSectionAboutTitle,
        l.settingsSectionAboutSubtitle,
        _SettingsSection.about,
        'about help support requirements feedback حول مساعدة دعم متطلبات',
      ),
    ];
    final query = _settingsSearchKey(_settingsSearch.text);
    final visible = entries.where((row) {
      final search = _settingsSearchKey('${row.$2} ${row.$3} ${row.$5}');
      return query.isEmpty || query.split(' ').every(search.contains);
    }).toList();
    return AppPanel(
      icon: Icons.tune,
      title: l.settingsConfigure,
      children: [
        TextField(
          key: const ValueKey('settings-search'),
          controller: _settingsSearch,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: _settingsText('Find a setting', 'ابحث عن إعداد'),
            hintText: _settingsText(
              'Privacy, GNS3 or updates',
              'الخصوصية أو GNS3 أو التحديثات',
            ),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _settingsSearch.text.isEmpty
                ? null
                : IconButton(
                    tooltip: _settingsText(
                      'Clear settings search',
                      'مسح البحث في الإعدادات',
                    ),
                    onPressed: () => setState(_settingsSearch.clear),
                    icon: const Icon(Icons.clear),
                  ),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (visible.length == 1) _openSettings(visible.single.$4);
          },
        ),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              _settingsText(
                'No matching settings. Try a shorter search.',
                'لا توجد إعدادات مطابقة. جرّب كلمة أقصر.',
              ),
              key: const ValueKey('settings-no-results'),
            ),
          ),
        for (final (icon, title, subtitle, section, _) in visible)
          AppRowTile(
            key: ValueKey('settings-section-${section.name}'),
            icon: icon,
            title: title,
            subtitle: section == _SettingsSection.automation && s.loaded
                ? '${_privacyLabel(s.privacyMode)} · $subtitle'
                : subtitle,
            dense: true,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openSettings(section),
          ),
      ],
    );
  }

  Widget _settingsBack() => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      onPressed: () => _openSettings(_SettingsSection.home),
      icon: const Icon(Icons.arrow_back),
      label: Text(l10nOf(context).settingsAll),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsService>();
    final l = l10nOf(context);
    return AppPage(
      key: ValueKey(_section),
      maxWidth: 900,
      header: AppPageHeader(
        hideHeadingInAppBar: true,
        eyebrow: l.settingsConfigure,
        title: l.destSettingsTitle,
        description: l.settingsDescription,
      ),
      children: [
        if (_status.trim().isNotEmpty)
          AppBanner(
            tone: _statusTone,
            icon: _statusTone == AppTone.info ? Icons.sync : null,
            message: _status,
          ),
        if (_section == _SettingsSection.home) _sectionList(s),
        if (_section != _SettingsSection.home) _settingsBack(),
        if (_section == _SettingsSection.model) _modelPanel(s),
        if (_section == _SettingsSection.assistant) _assistantStylePanel(s),
        if (_section == _SettingsSection.targets) _targetsPanel(s),
        if (_section == _SettingsSection.drawing) _drawingStylePanel(),
        if (_section == _SettingsSection.automation) _automationPanel(s),
        if (_section == _SettingsSection.appearance) _appearancePanel(s),
        if (_section == _SettingsSection.updates) _updatesPanel(s),
        if (_section == _SettingsSection.about) _aboutPanel(s),
      ],
    );
  }

  // --- assistant style -------------------------------------------------------

  /// The same two voice preferences the chat's per-message feedback menu
  /// sets ("Shorter answers", "Less formal"), surfaced here so they are
  /// discoverable outside a conversation. Both write through
  /// [AssistantVoice]'s keys, so the model prompt, the offline answers and
  /// this panel always read one stored value.
  Widget _assistantStylePanel(SettingsService s) {
    return AppSection(
      title: l10nOf(context).settingsSectionAssistantTitle,
      subtitle: l10nOf(context).settingsPanelAssistantSubtitle,
      children: [
        AppPanel(
          icon: Icons.format_align_left_outlined,
          title: 'Answer length and tone',
          children: [
            LocalizedLabel(
              'Answer length',
              'طول الإجابة',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppTheme.s8),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: '',
                  label: LocalizedLabel('Default', 'افتراضي'),
                ),
                ButtonSegment(
                  value: AssistantVoice.concise,
                  icon: Icon(Icons.compress, size: 16),
                  label: LocalizedLabel('Shorter', 'أقصر'),
                ),
                ButtonSegment(
                  value: AssistantVoice.detailed,
                  icon: Icon(Icons.notes, size: 16),
                  label: LocalizedLabel('More detail', 'تفاصيل إضافية'),
                ),
              ],
              selected: {
                const [
                      '',
                      AssistantVoice.concise,
                      AssistantVoice.detailed,
                    ].contains(_styleLength)
                    ? _styleLength
                    : '',
              },
              onSelectionChanged: (values) =>
                  _setVoicePref(AssistantVoice.lengthKey, values.first),
            ),
            const SizedBox(height: AppTheme.s16),
            LocalizedLabel(
              'Tone',
              'النبرة',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppTheme.s8),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: '',
                  label: LocalizedLabel('Default', 'افتراضي'),
                ),
                ButtonSegment(
                  value: AssistantVoice.casual,
                  icon: Icon(Icons.chat_bubble_outline, size: 16),
                  label: LocalizedLabel('Casual', 'غير رسمي'),
                ),
                ButtonSegment(
                  value: AssistantVoice.formal,
                  icon: Icon(Icons.work_outline, size: 16),
                  label: LocalizedLabel('Formal', 'رسمي'),
                ),
              ],
              selected: {
                const [
                      '',
                      AssistantVoice.casual,
                      AssistantVoice.formal,
                    ].contains(_styleTone)
                    ? _styleTone
                    : '',
              },
              onSelectionChanged: (values) =>
                  _setVoicePref(AssistantVoice.toneKey, values.first),
            ),
          ],
        ),
        AppPanel(
          icon: Icons.record_voice_over_outlined,
          title: 'Voice',
          subtitle: 'Free device voice and microphone. No API key is needed.',
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const LocalizedLabel(
                'Read new answers aloud',
                'قراءة الإجابات الجديدة بصوت عالٍ',
              ),
              subtitle: const LocalizedLabel(
                'After each new answer, the device speaks it. Tap Listen on any answer to hear it once.',
                'يقرأ الجهاز كل إجابة جديدة بصوت عالٍ. اضغط على «استماع» لسماع إجابة مرة واحدة.',
              ),
              value: s.readRepliesAloud,
              onChanged: (value) => s.setReadRepliesAloud(value),
            ),
          ],
        ),
      ],
    );
  }

  // --- drawing style -------------------------------------------------------

  /// The drawing every new network starts with, made visible instead of
  /// hidden in the preferences store.
  ///
  /// The style is a default, never an override: a plan that already carries a
  /// `layout:` note keeps it, and picking one here only changes what a network
  /// with no drawing of its own gets. "grouped" is offered nowhere, because it
  /// parks named devices to one side and depends on the plan that asked for
  /// it.
  Widget _drawingStylePanel() {
    final saved = LayoutPreferenceService.preferredStyle;
    final hasSaved = saved.isNotEmpty;
    return AppSection(
      title: l10nOf(context).settingsSectionDrawingTitle,
      subtitle: l10nOf(context).settingsPanelDrawingSubtitle,
      children: [
        AppPanel(
          icon: Icons.hub_outlined,
          title: 'Saved drawing style',
          subtitle: hasSaved
              ? 'New networks use ${layoutStyleLabel(saved)} unless they '
                    'state another drawing.'
              : 'No saved style. New networks use site trees until you pick '
                    'one.',
          children: [
            DropdownButtonFormField<String>(
              // The field owns its value after the first build, so a change
              // made outside it (or the Clear button) needs a new key to show.
              key: ValueKey<String>('drawing-style-$saved'),
              initialValue: hasSaved ? saved : '',
              isExpanded: true,
              decoration: const InputDecoration(
                label: LocalizedLabel('Default drawing', 'الرسم الافتراضي'),
                isDense: true,
              ),
              items: <DropdownMenuItem<String>>[
                const DropdownMenuItem(
                  value: '',
                  child: LocalizedLabel(
                    'No saved style (site trees)',
                    'لا يوجد نمط محفوظ لأشجار المواقع',
                  ),
                ),
                for (final style in LayoutRequest.allStyles)
                  if (style != 'grouped')
                    DropdownMenuItem(
                      value: style,
                      child: Text(layoutStyleLabel(style)),
                    ),
              ],
              onChanged: (value) => _setDrawingStyle(value ?? ''),
            ),
            if (hasSaved)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  layoutStyleBlurb(saved),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: hasSaved ? () => _setDrawingStyle('') : null,
                icon: const Icon(Icons.clear, size: 18),
                label: const LocalizedLabel(
                  'Clear saved style',
                  'مسح النمط المحفوظ',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Save or clear the drawing style and show the result in the row itself.
  Future<void> _setDrawingStyle(String style) async {
    await LayoutPreferenceService.rememberStyle(style);
    if (!mounted) return;
    setState(() {});
    _say(
      style.isEmpty
          ? 'Saved drawing style cleared. New networks use site trees.'
          : 'Saved drawing style: ${layoutStyleLabel(style)}. New networks '
                'use it.',
      tone: AppTone.success,
    );
  }

  // --- model access --------------------------------------------------------

  Widget _modelPanel(SettingsService s) {
    final scheme = Theme.of(context).colorScheme;
    final hasKey =
        _key.text.trim().isNotEmpty || _openAiKey.text.trim().isNotEmpty;
    return AppSection(
      title: l10nOf(context).settingsSectionModelTitle,
      subtitle: l10nOf(context).settingsPanelModelSubtitle,
      children: [
        AppPanel(
          icon: Icons.smart_toy_outlined,
          title: 'Active assistant',
          subtitle:
              'Choose the service used for model-written answers. Planning and local .pkt tools still work without a key.',
          children: [
            DropdownButtonFormField<String>(
              initialValue: s.providerName,
              isExpanded: true,
              decoration: const InputDecoration(
                label: LocalizedLabel('AI provider', 'مزود الذكاء الاصطناعي'),
              ),
              items: const [
                DropdownMenuItem(value: 'gemini', child: Text('Google Gemini')),
                DropdownMenuItem(
                  value: 'openai',
                  child: LocalizedLabel(
                    'OpenAI-compatible provider',
                    'مزود متوافق مع OpenAI',
                  ),
                ),
              ],
              onChanged: (value) {
                if (value != null) s.setProviderName(value);
              },
            ),
          ],
        ),
        AppPanel(
          icon: Icons.key_outlined,
          title: 'API key',
          subtitle: 'Gemini key · Free keys: aistudio.google.com',
          trailing: AppTag(
            label: !hasKey
                ? 'offline'
                : s.privacyMode == PrivacyMode.localOnly
                ? 'key saved (local AI)'
                : s.privateMode
                ? 'key saved (paused)'
                : 'key set',
            tone: !hasKey
                ? AppTone.neutral
                : !s.allowsCloud
                ? AppTone.warning
                : AppTone.success,
          ),
          children: [
            TextField(
              controller: _key,
              obscureText: _obscure,
              decoration: InputDecoration(
                label: LocalizedLabel('Gemini API key', 'مفتاح Gemini API'),
                hintText: 'AIza...',
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: localizedCopy(
                        context,
                        'show/hide',
                        'إظهار أو إخفاء',
                      ),
                      icon: Icon(
                        _obscure ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                    IconButton(
                      tooltip: localizedCopy(context, 'clear', 'مسح'),
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() {
                        _key.clear();
                        _dirty = true;
                      }),
                    ),
                  ],
                ),
              ),
              onChanged: _onKeyChanged,
            ),
          ],
        ),
        AppPanel(
          icon: Icons.cloud_outlined,
          title: 'OpenAI-compatible provider',
          subtitle:
              'Optional. Supports hosted gateways and local runtimes such as Ollama.',
          children: [
            TextField(
              controller: _openAiBase,
              decoration: const InputDecoration(
                label: LocalizedLabel('Base URL', 'عنوان URL الأساسي'),
                hintText: 'https://api.groq.com/openai/v1',
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: AppTheme.s8),
            TextField(
              controller: _openAiModel,
              decoration: const InputDecoration(
                label: LocalizedLabel('Model id', 'معرّف النموذج'),
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: AppTheme.s8),
            TextField(
              controller: _openAiOrganization,
              decoration: const InputDecoration(
                label: LocalizedLabel(
                  'Organization (optional)',
                  'المؤسسة (اختياري)',
                ),
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: AppTheme.s8),
            TextField(
              controller: _openAiKey,
              obscureText: _obscureOpenAi,
              decoration: InputDecoration(
                label: LocalizedLabel('Provider API key', 'مفتاح API للمزود'),
                helper: LocalizedLabel(
                  'Leave empty to clear the saved key.',
                  'اتركه فارغًا لمسح المفتاح المحفوظ.',
                ),
                suffixIcon: IconButton(
                  tooltip: _obscureOpenAi ? 'Show key' : 'Hide key',
                  onPressed: () =>
                      setState(() => _obscureOpenAi = !_obscureOpenAi),
                  icon: Icon(
                    _obscureOpenAi ? Icons.visibility : Icons.visibility_off,
                  ),
                ),
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: AppTheme.s8),
            TextField(
              controller: _openAiHeaders,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                label: LocalizedLabel(
                  'Extra headers (optional)',
                  'ترويسات إضافية (اختياري)',
                ),
                helper: LocalizedLabel(
                  'One Header: value pair per line.',
                  'أدخل اسم الترويسة وقيمتها في سطر مستقل يفصل بينهما الرمز «:».',
                ),
              ),
              onChanged: (_) => setState(() => _dirty = true),
            ),
            const SizedBox(height: AppTheme.s8),
            LocalModelSection(
              settings: s,
              baseUrl: _openAiBase,
              modelId: _openAiModel,
              onNote: (message) => _say(message, tone: AppTone.info),
            ),
          ],
        ),
        AppPanel(
          icon: Icons.auto_awesome_outlined,
          title: 'Model and context',
          subtitle:
              _detectedNote ??
              'Press Save + Test Key to detect the models this key can use.',
          children: [
            if (!s.usesOpenAi)
              AppField(
                label: 'Model',
                help:
                    'The dropdown lists what this key can actually use once '
                    'detection has run.',
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(
                          'model-${(_detected ?? const <String>[]).length}-${s.model}',
                        ),
                        initialValue: s.model,
                        items: modelChoices(s.model)
                            .map(
                              (m) => DropdownMenuItem(value: m, child: Text(m)),
                            )
                            .toList(),
                        onChanged: (v) => v == null ? null : s.setModel(v),
                        decoration: const InputDecoration(isDense: true),
                      ),
                    ),
                    const SizedBox(width: AppTheme.s8),
                    IconButton.filledTonal(
                      tooltip: localizedCopy(
                        context,
                        'Detect models for this key and choose one',
                        'اكتشاف النماذج المتاحة لهذا المفتاح واختيار أحدها',
                      ),
                      onPressed: _busy ? null : _pickModel,
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                    ),
                  ],
                ),
              ),
            AppField(
              label: 'Chat context budget',
              help:
                  'How much conversation the chat holds before older turns '
                  'are summarized into memory. Default 256k.',
              child: DropdownButtonFormField<int>(
                initialValue: s.contextBudget,
                isExpanded: true,
                items:
                    (<int>{
                          32768,
                          131072,
                          ContextBudget.defaultContextTokens,
                          1048576,
                          s.contextBudget,
                        }.toList()..sort())
                        .map(
                          (b) => DropdownMenuItem<int>(
                            value: b,
                            child: Text(
                              '${b ~/ 1024}k tokens'
                              '${b == ContextBudget.defaultContextTokens ? ' (default)' : ''}',
                            ),
                          ),
                        )
                        .toList(),
                onChanged: (v) => s.setContextBudget(v ?? s.contextBudget),
                decoration: const InputDecoration(isDense: true),
              ),
            ),
            if (!SettingsService.isMobile)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const LocalizedLabel(
                  'Include live run context in chat',
                  'تضمين سياق التشغيل المباشر في المحادثة',
                ),
                subtitle: const LocalizedLabel(
                  'Adds the current Packet Tracer run summary to relevant prompts.',
                  'يضيف ملخص تشغيل Packet Tracer الحالي إلى الطلبات ذات الصلة.',
                ),
                value: s.liveContext,
                onChanged: s.setLiveContext,
              ),
            AppField(
              label: 'Runtime context window',
              help:
                  'The real limit on how much chat the model can hold. It is '
                  'detected automatically when the runtime reports it. If '
                  'Ollama runs with its default 4k window, raise it with '
                  'OLLAMA_CONTEXT_LENGTH (or a Modelfile num_ctx) and the app '
                  'picks it up; set it here when your runtime cannot be '
                  'probed.',
              child: DropdownButtonFormField<int>(
                initialValue: s.runtimeWindow,
                isExpanded: true,
                items:
                    (<int>{
                          0,
                          2048,
                          4096,
                          8192,
                          16384,
                          32768,
                          131072,
                          s.runtimeWindow,
                        }.toList()..sort())
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(
                              value == 0
                                  ? 'Detect automatically'
                                  : '${value ~/ 1024}k tokens',
                            ),
                          ),
                        )
                        .toList(),
                onChanged: (value) => s.setRuntimeWindow(value ?? 0),
                decoration: const InputDecoration(isDense: true),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const LocalizedLabel(
                'Show context diagnostics in the debug console',
                'عرض تشخيص السياق في وحدة التصحيح',
              ),
              value: s.contextDebug,
              onChanged: s.setContextDebug,
            ),
            if (!s.usesOpenAi)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _listModels,
                      icon: const Icon(Icons.list_alt_outlined, size: 18),
                      label: const LocalizedLabel(
                        'Browse available models',
                        'استعراض النماذج المتاحة',
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: AppTheme.s6),
            LocalizedLabel(
              'With no key the chat answers from the offline assistant and the planner stays deterministic - the app never needs a key to work.',
              'دون مفتاح يجيب المساعد المحلي ويظل التخطيط قائمًا على القواعد. يعمل التطبيق دون مفتاح.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if (_dirty) ...[
              const SizedBox(height: AppTheme.s10),
              const AppBanner(
                tone: AppTone.warning,
                message:
                    'Unsaved provider changes — press Save + test provider to store them.',
              ),
            ],
            const SizedBox(height: AppTheme.s12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: _busy ? null : _saveAndTest,
                icon: _busy
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_busy ? 'Testing...' : 'Save + test provider'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // --- targets -------------------------------------------------------------

  Widget _targetsPanel(SettingsService s) {
    final scheme = Theme.of(context).colorScheme;
    return AppSection(
      title: l10nOf(context).settingsSectionTargetsTitle,
      subtitle: l10nOf(context).settingsPanelTargetsSubtitle,
      children: [
        AppPanel(
          icon: Icons.memory_outlined,
          title: 'Packet Tracer compatibility',
          subtitle:
              'The bundled device templates are sourced from Packet Tracer ${PacketTracerCatalog.instance.version}. Set the version installed on your PC to see compatibility warnings in the catalog.',
          children: [
            TextField(
              controller: _pktVersion,
              decoration: const InputDecoration(
                label: LocalizedLabel(
                  'Installed Packet Tracer version',
                  'نسخة Packet Tracer المثبتة',
                ),
                hint: LocalizedLabel(
                  'For example, 9.0.0.0810',
                  'مثلاً ‎9.0.0.0810',
                ),
                helper: LocalizedLabel(
                  'Leave blank when unknown.',
                  'اتركه فارغًا إن لم تعرفه.',
                ),
              ),
              onSubmitted: (value) => s.setPacketTracerVersion(value),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  await s.setPacketTracerVersion(_pktVersion.text);
                  if (mounted) {
                    _say('Packet Tracer version saved.', tone: AppTone.success);
                  }
                },
                icon: const Icon(Icons.save_outlined, size: 17),
                label: const LocalizedLabel('Save version', 'حفظ النسخة'),
              ),
            ),
          ],
        ),
        AppPanel(
          icon: Icons.device_hub_outlined,
          title: 'Packet Tracer build engine',
          subtitle: SettingsService.isMobile
              ? 'On-device .pkt building; no PC engine is used.'
              : SettingsService.engineHint(_engine.text),
          children: [
            if (SettingsService.isMobile) ...[
              const AppBanner(
                tone: AppTone.info,
                message:
                    'This phone builds .pkt files on-device with its bundled '
                    'templates. Live Packet Tracer control needs the desktop '
                    'app. Connecting to a PC engine is not supported.',
              ),
            ] else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const LocalizedLabel(
                  'Prefer on-device .pkt building',
                  'تفضيل إنشاء ملفات ‎.pkt على الجهاز',
                ),
                subtitle: const LocalizedLabel(
                  'Uses bundled templates first; the local PC engine is still available for live Packet Tracer runs.',
                  'تُستخدم القوالب المدمجة أولًا. يظل محرك الحاسوب المحلي متاحًا لتشغيل Packet Tracer مباشرة.',
                ),
                value: s.preferOnDevicePkt,
                onChanged: s.setPreferOnDevicePkt,
              ),
              TextField(
                controller: _engine,
                decoration: InputDecoration(
                  label: LocalizedLabel(
                    'Engine address (local only)',
                    'عنوان المحرك (محلي فقط)',
                  ),
                  helperText: SettingsService.engineHint(_engine.text),
                  helperMaxLines: 4,
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (!SettingsService.isLoopbackEngineBase(_engine.text))
                const Padding(
                  padding: EdgeInsets.only(top: AppTheme.s8),
                  child: AppBanner(
                    tone: AppTone.warning,
                    message:
                        'Remote engine addresses are unsupported. The app will '
                        'not send provider keys to another host; run the engine '
                        'on this PC.',
                  ),
                ),
              const SizedBox(height: AppTheme.s8),
              Wrap(
                spacing: AppTheme.s8,
                runSpacing: AppTheme.s8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      await s.setEngineBase(_engine.text);
                      if (!mounted) return;
                      if (s.engineBaseError.isNotEmpty) {
                        _say(s.engineBaseError, tone: AppTone.danger);
                      } else {
                        _engine.text = s.engineBase;
                        _say('Engine address saved.', tone: AppTone.success);
                      }
                    },
                    icon: const Icon(Icons.save_outlined, size: 17),
                    label: const LocalizedLabel('Save address', 'حفظ العنوان'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _testingEngine ? null : _testEngine,
                    icon: _testingEngine
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering_outlined, size: 17),
                    label: const LocalizedLabel(
                      'Test connection',
                      'اختبار الاتصال',
                    ),
                  ),
                ],
              ),
              if (_engineTest != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppTheme.s8),
                  child: Text(_engineTest!),
                ),
            ],
          ],
        ),
        AppPanel(
          icon: Icons.folder_outlined,
          title: 'Generated .pkt files',
          subtitle: SettingsService.isMobile
              ? 'Android asks where each generated file should be saved.'
              : 'Choose the default folder for generated and repaired files.',
          children: [
            if (!SettingsService.isMobile) ...[
              TextField(
                controller: _outputDir,
                decoration: const InputDecoration(
                  label: LocalizedLabel('Output folder', 'مجلد المخرجات'),
                  helper: LocalizedLabel(
                    'Leave empty to use the engine default folder.',
                    'اتركه فارغًا لاستخدام مجلد المحرك الافتراضي.',
                  ),
                ),
              ),
              Wrap(
                spacing: AppTheme.s8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _chooseOutputFolder(s),
                    icon: const Icon(Icons.folder_open_outlined, size: 17),
                    label: const LocalizedLabel('Choose folder', 'اختيار مجلد'),
                  ),
                  FilledButton.tonal(
                    onPressed: () async {
                      await s.setOutputDir(_outputDir.text);
                      if (mounted) {
                        _say('Output folder saved.', tone: AppTone.success);
                      }
                    },
                    child: const LocalizedLabel('Save folder', 'حفظ المجلد'),
                  ),
                ],
              ),
            ] else
              const LocalizedLabel(
                'After a file is ready, use Save to choose a destination through Android.',
                'عندما يجهز الملف اختر «حفظ» لتحديد وجهته عبر Android.',
              ),
          ],
        ),
        AppPanel(
          icon: Icons.device_hub_outlined,
          title: 'Default target',
          children: [
            Wrap(
              spacing: AppTheme.s8,
              runSpacing: AppTheme.s8,
              children: [
                for (final target in SettingsService.supportedTargets)
                  ChoiceChip(
                    label: Text(target),
                    avatar: Icon(_targetIcon(target), size: 15),
                    selected: s.defaultTarget == target,
                    onSelected: (_) => s.setDefaultTarget(target),
                  ),
              ],
            ),
          ],
        ),
        if (!SettingsService.isMobile)
          AppPanel(
            icon: Icons.hub_outlined,
            title: 'GNS3 server',
            subtitle:
                'GNS3 2.2+ requires HTTP auth by default (user admin). '
                'Credentials are sent as Basic auth on every call.',
            children: [
              AppField(
                label: 'Endpoint',
                child: TextField(
                  controller: _gns3,
                  decoration: const InputDecoration(
                    hintText: 'http://127.0.0.1:3080',
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AppField(
                      label: 'User',
                      child: TextField(
                        controller: _gns3User,
                        decoration: const InputDecoration(hintText: 'admin'),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppTheme.s10),
                  Expanded(
                    child: AppField(
                      label: 'Password',
                      child: TextField(
                        controller: _gns3Pass,
                        obscureText: _obscureGns3,
                        decoration: InputDecoration(
                          suffixIcon: IconButton(
                            tooltip: localizedCopy(
                              context,
                              'show/hide',
                              'إظهار أو إخفاء',
                            ),
                            icon: Icon(
                              _obscureGns3
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                            onPressed: () =>
                                setState(() => _obscureGns3 = !_obscureGns3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.s8),
              Wrap(
                spacing: AppTheme.s8,
                runSpacing: AppTheme.s8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _testingGns3 ? null : () => _saveAndTestGns3(s),
                    icon: _testingGns3
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined, size: 17),
                    label: const LocalizedLabel(
                      'Save and test GNS3',
                      'حفظ GNS3 واختباره',
                    ),
                  ),
                ],
              ),
              if (_gns3Test != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppTheme.s8),
                  child: Text(
                    _gns3Test!,
                    style: TextStyle(
                      color: switch (_gns3TestTone) {
                        AppTone.success => AppPalette.success(scheme),
                        AppTone.danger => AppPalette.danger(scheme),
                        _ => scheme.onSurfaceVariant,
                      },
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _testEngine() async {
    final address = _engine.text.trim();
    setState(() {
      _testingEngine = true;
      _engineTest = 'Checking $address…';
    });
    String result;
    try {
      final healthy = await AutopilotService(base: address).healthy;
      result = healthy
          ? 'Connected to $address.'
          : 'No response from $address. Check that the PC sidecar is running and both devices can reach it.';
    } catch (error) {
      result =
          'Could not reach $address: ${error.toString().replaceFirst('Exception: ', '')}';
    }
    if (!mounted) return;
    setState(() {
      _testingEngine = false;
      _engineTest = result;
    });
  }

  /// Persist the GNS3 fields, then prove they work against the server.
  ///
  /// These fields used to be saved only as a side effect of the provider
  /// save below, so configuring GNS3 alone (no model key) silently kept the
  /// old credentials and every push answered 401.
  Future<void> _saveAndTestGns3(SettingsService s) async {
    setState(() {
      _testingGns3 = true;
      _gns3Test = 'Saving and testing ${_gns3.text.trim()}…';
    });
    String result;
    var success = false;
    try {
      await s.setGns3Endpoint(_gns3.text);
      await s.setGns3Credentials(_gns3User.text, _gns3Pass.text);
      final version = await Gns3Adapter.testConnection(
        s.gns3Endpoint,
        user: s.gns3User,
        pass: s.gns3Pass,
      );
      result = 'Connected to ${s.gns3Endpoint} (GNS3 $version).';
      success = true;
    } catch (error) {
      result =
          'Could not reach the GNS3 server: '
          '${error.toString().replaceFirst('Exception: ', '')}';
    }
    if (!mounted) return;
    setState(() {
      _testingGns3 = false;
      _gns3Test = result;
      _gns3TestTone = success ? AppTone.success : AppTone.danger;
    });
  }

  Future<void> _chooseOutputFolder(SettingsService settings) async {
    String? selected;
    try {
      selected = await FileDialogs.instance.pickDirectoryPath(
        dialogTitle: 'Choose a folder for Packet Tracer files',
      );
    } catch (error) {
      _say('Could not open the folder picker: $error', tone: AppTone.warning);
      return;
    }
    if (selected == null || selected.trim().isEmpty) return;
    final resolved = await PktExportService.resolveFolder(selected);
    if (resolved.dir == null) {
      _say('That folder cannot be used: ${resolved.why}', tone: AppTone.danger);
      return;
    }
    _outputDir.text = resolved.dir!.path;
    await settings.setOutputDir(resolved.dir!.path);
    if (mounted) _say('Output folder saved.', tone: AppTone.success);
  }

  static IconData _targetIcon(String target) => switch (target) {
    'packet-tracer' => Icons.wifi_tethering,
    'cisco' => Icons.terminal_outlined,
    'aws' => Icons.cloud_outlined,
    _ => Icons.hub_outlined,
  };

  // --- automation ----------------------------------------------------------

  Widget _automationPanel(SettingsService s) {
    return AppSection(
      title: l10nOf(context).settingsSectionAutomationTitle,
      subtitle: l10nOf(context).settingsPanelAutomationSubtitle,
      children: [
        AppPanel(
          icon: Icons.lock_outline,
          title: _settingsText('Privacy mode', 'وضع الخصوصية'),
          subtitle: switch (s.privacyMode) {
            PrivacyMode.cloudAllowed => _settingsText(
              'Cloud: cloud models, local servers, and scoped networking lookup allowed.',
              'السحابة: يُسمح بالنماذج السحابية والخوادم المحلية والبحث المخصص للشبكات.',
            ),
            PrivacyMode.localOnly => _settingsText(
              'Local AI: localhost models (Ollama / LM Studio) allowed; zero cloud calls or web lookups.',
              'الذكاء الاصطناعي المحلي: يُسمح بنماذج Ollama أو LM Studio على الجهاز، دون اتصال سحابي أو بحث عبر الويب.',
            ),
            PrivacyMode.offlineOnly => _settingsText(
              'Offline: rule-based offline engine only; zero model or network calls.',
              'دون اتصال: يُستخدم المحرك المحلي القائم على القواعد فقط، دون استدعاء نماذج أو اتصال بالشبكة.',
            ),
          },
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (mode, icon, label) in [
                  (
                    PrivacyMode.cloudAllowed,
                    Icons.cloud_outlined,
                    _settingsText('Cloud', 'السحابة'),
                  ),
                  (
                    PrivacyMode.localOnly,
                    Icons.computer_outlined,
                    _settingsText('Local AI', 'ذكاء محلي'),
                  ),
                  (
                    PrivacyMode.offlineOnly,
                    Icons.lock_outline,
                    _settingsText('Offline', 'دون اتصال'),
                  ),
                ])
                  ChoiceChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(uiCopy(context, label)),
                    selected: s.privacyMode == mode,
                    onSelected: (selected) {
                      if (selected) s.setPrivacyMode(mode);
                    },
                  ),
              ],
            ),
            const AppDivider(),
            _SwitchRow(
              title: 'Seamless networking lookup when online',
              subtitle:
                  'Automatically look up unanswered networking questions in Cloud mode. For a manual lookup, type /lookup in chat and approve the redacted query.',
              value: s.allowsCloud && s.autoOnlineLookup,
              onChanged: s.allowsCloud ? (v) => s.setAutoOnlineLookup(v) : null,
            ),
            if (context.watch<EngineConfigurationSync?>()?.error.isNotEmpty ??
                false) ...[
              const SizedBox(height: AppTheme.s8),
              Text(context.watch<EngineConfigurationSync?>()!.error),
            ],
          ],
        ),
        AppPanel(
          icon: Icons.bug_report_outlined,
          title: 'Manual bug recap',
          subtitle:
              'Save a previewed JSON summary without private logs or identifiers. Nothing is uploaded.',
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.save_outlined),
              onPressed: () => showLocalBugRecap(context),
              label: Text(
                Localizations.maybeLocaleOf(context)?.languageCode == 'ar'
                    ? 'احفظ ملخّص مشكلة محلياً'
                    : 'Save a local bug recap',
              ),
            ),
          ],
        ),
        AppPanel(
          icon: Icons.feedback_outlined,
          title: 'Crash reports (opt-in)',
          subtitle:
              'Off by default. When on, a redacted copy of each crash is '
              'kept on this device so you can share it yourself. Nothing is '
              'sent automatically - NetBuilder has no server to send to, '
              'and the always-local app log is unchanged either way.',
          children: [
            _SwitchRow(
              title: 'Keep shareable crash reports on this device',
              subtitle:
                  'Redacted through the same credential filter as the app '
                  'log. Review the queued count below, share the file from '
                  'here, or clear it unread.',
              value: s.shareDiagnostics,
              onChanged: (v) => s.setShareDiagnostics(v),
            ),
            const AppDivider(),
            FutureBuilder<int>(
              key: ValueKey(s.shareDiagnostics),
              future: FeedbackService.instance.pendingCount(),
              builder: (context, snapshot) {
                final queued = snapshot.data ?? 0;
                return Wrap(
                  spacing: AppTheme.s8,
                  runSpacing: AppTheme.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      queued == 0
                          ? 'No crash reports queued.'
                          : '$queued crash report${queued == 1 ? '' : 's'} queued on this device.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    OutlinedButton.icon(
                      onPressed: queued == 0 ? null : _shareCrashReports,
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: const LocalizedLabel(
                        'Share queued reports',
                        'مشاركة التقارير المعلّقة',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: queued == 0
                          ? null
                          : () async {
                              await FeedbackService.instance.clear();
                              if (mounted) setState(() {});
                              _say(
                                'Queued crash reports cleared.',
                                tone: AppTone.success,
                              );
                            },
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const LocalizedLabel(
                        'Clear queue',
                        'مسح قائمة الانتظار',
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        SemanticEncoderSection(
          settings: s,
          onNote: (msg) => _say(msg, tone: AppTone.info),
        ),
        if (!SettingsService.isMobile)
          AppPanel(
            icon: Icons.psychology_outlined,
            title: 'Learning',
            subtitle: 'Improvements are only ever trusted after they verify.',
            children: [
              _SwitchRow(
                title: 'Let the engine ask the selected model when stuck',
                subtitle:
                    'On a rejected command the engine asks your selected model for a '
                    'replacement, tries it, and remembers it only if the '
                    'terminal proves it worked. Off in Private Mode.',
                value: s.llmFix,
                onChanged: (v) => s.setLlmFix(v),
              ),
              const AppDivider(),
              _SwitchRow(
                title: 'Learn automatically',
                subtitle:
                    'After a run that keeps failing the same way, the engine '
                    'looks for a fix on its own - no button press. A fix is '
                    'still only trusted after it verifies on screen.',
                value: s.autoLearn,
                onChanged: (v) => s.setAutoLearn(v),
              ),
              _SwitchRow(
                indent: true,
                title: 'Propose fixes after a failing run',
                subtitle:
                    'When a run ends with recurring failures, ask the model '
                    'for a hypothesis without waiting for you to press '
                    'Suggest.',
                value: s.autoSuggest,
                onChanged: s.autoLearn ? (v) => s.setAutoSuggest(v) : null,
              ),
              _SwitchRow(
                indent: true,
                title: 'Verify fixes on screen automatically',
                subtitle:
                    'Run one bounded teach pass to prove a proposed fix on '
                    'the real Packet Tracer window, and promote it only if the '
                    'screen agrees.',
                value: s.autoTeach,
                onChanged: s.autoLearn ? (v) => s.setAutoTeach(v) : null,
              ),
            ],
          ),
      ],
    );
  }

  // --- appearance ----------------------------------------------------------

  Widget _appearancePanel(SettingsService s) {
    final l = l10nOf(context);
    return AppSection(
      title: l.settingsSectionAppearanceTitle,
      subtitle: l.settingsPanelAppearanceSubtitle,
      children: [
        AppPanel(
          icon: Icons.palette_outlined,
          title: l.settingsTheme,
          children: [
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'system',
                  icon: const Icon(Icons.brightness_auto_outlined, size: 16),
                  label: Text(l.commonSystem),
                ),
                ButtonSegment(
                  value: 'light',
                  icon: const Icon(Icons.light_mode_outlined, size: 16),
                  label: Text(l.commonLight),
                ),
                ButtonSegment(
                  value: 'dark',
                  icon: const Icon(Icons.dark_mode_outlined, size: 16),
                  label: Text(l.commonDark),
                ),
              ],
              selected: {
                const ['system', 'light', 'dark'].contains(s.themeMode)
                    ? s.themeMode
                    : 'system',
              },
              onSelectionChanged: (values) => s.setThemeMode(values.first),
            ),
          ],
        ),
        AppPanel(
          icon: Icons.language_outlined,
          title: l.settingsLanguage,
          children: [
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'system',
                  icon: const Icon(Icons.phone_android_outlined, size: 16),
                  label: Text(l.commonSystem),
                ),
                const ButtonSegment(value: 'en', label: Text('English')),
                const ButtonSegment(value: 'ar', label: Text('العربية')),
              ],
              selected: {
                const ['system', 'en', 'ar'].contains(s.localeCode)
                    ? s.localeCode
                    : 'system',
              },
              onSelectionChanged: (values) => s.setLocaleCode(values.first),
            ),
          ],
        ),
      ],
    );
  }

  // --- about ---------------------------------------------------------------

  Widget _updatesLink() => AppRowTile(
    icon: Icons.system_update_outlined,
    title: _updateTitle(),
    subtitle: _settingsText(
      'Installed version and manual update check.',
      'الإصدار المثبّت والتحقق اليدوي من التحديثات.',
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => _openSettings(_SettingsSection.updates),
  );

  Widget _updatesPanel(SettingsService s) => AppSection(
    title: _updateTitle(),
    subtitle: _settingsText(
      'Installed version: ${AppVersion.full}',
      'الإصدار المثبّت: ${AppVersion.full}',
    ),
    children: [
      if (!s.loaded)
        Text(
          _settingsText(
            'Loading saved privacy settings…',
            'جارٍ تحميل إعدادات الخصوصية المحفوظة…',
          ),
        )
      else if (s.allowsCloud)
        const UpdateNotice(manual: true)
      else ...[
        AppBanner(
          tone: AppTone.info,
          icon: Icons.lock_outline,
          message: _settingsText(
            'Online update checks are disabled in ${_privacyLabel(s.privacyMode)} mode. Opening this page makes no network request.',
            'التحقق من التحديثات عبر الإنترنت متوقف في وضع ${_privacyLabel(s.privacyMode)}. فتح هذه الصفحة لا يرسل أي طلب عبر الشبكة.',
          ),
        ),
        TextButton.icon(
          onPressed: () => _openSettings(_SettingsSection.automation),
          icon: const Icon(Icons.shield_outlined),
          label: Text(
            _settingsText('Review privacy settings', 'راجع إعدادات الخصوصية'),
          ),
        ),
      ],
    ],
  );

  Widget _aboutPanel(SettingsService s) {
    final scheme = Theme.of(context).colorScheme;
    if (SettingsService.isMobile) {
      return AppSection(
        title: l10nOf(context).settingsSectionAboutTitle,
        subtitle: l10nOf(context).settingsPanelAboutMobileSubtitle,
        children: [
          _updatesLink(),
          AppPanel(
            icon: Icons.phone_android_outlined,
            tone: AppTone.success,
            title: 'Available on this phone',
            children: const [
              _Requirement(
                icon: Icons.hub_outlined,
                text: 'Plan and preview network designs.',
              ),
              _Requirement(
                icon: Icons.category_outlined,
                text: 'Browse Packet Tracer device and cable models.',
              ),
              _Requirement(
                icon: Icons.save_outlined,
                text: 'Build .pkt files locally and save them through Android.',
              ),
              _Requirement(
                icon: Icons.calculate_outlined,
                text: 'Use network calculations and plan checks offline.',
              ),
            ],
          ),
          AppPanel(
            icon: Icons.desktop_windows_outlined,
            title: 'Needs a computer',
            children: const [
              _Requirement(
                icon: Icons.mouse_outlined,
                text:
                    'Controlling a live Packet Tracer window and reading its CLI.',
              ),
              _Requirement(
                icon: Icons.pause_circle_outline,
                text: 'Starting, pausing, or stopping a live desktop run.',
              ),
            ],
          ),
          AppPanel(
            icon: Icons.folder_outlined,
            title: 'Saving files',
            children: const [
              _Requirement(
                icon: Icons.save_alt_outlined,
                text:
                    'Android asks where each finished .pkt file should be saved.',
              ),
            ],
          ),
        ],
      );
    }
    return AppSection(
      title: l10nOf(context).settingsSectionAboutTitle,
      subtitle: l10nOf(context).settingsPanelAboutDesktopSubtitle,
      children: [
        _updatesLink(),
        AppPanel(
          title: 'NetBuilder AI',
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.s8),
                  child: const Image(
                    image: AssetImage('assets/app_icon.png'),
                    width: 56,
                    height: 56,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
                const SizedBox(width: AppTheme.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LocalizedLabel.message(
                        'Version {0}',
                        'الإصدار {0}',
                        ['${AppVersion.full}'],
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppTheme.s4),
                      LocalizedLabel(
                        'Local-first network builder for Packet Tracer and GNS3.',
                        'أداة محلية لبناء شبكات Packet Tracer وGNS3.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        AppPanel(
          icon: Icons.sports_esports_outlined,
          title: 'PT Autopilot requirements',
          tone: AppTone.info,
          children: [
            _Requirement(
              icon: Icons.open_in_full,
              text: 'Packet Tracer open, maximized and focused',
            ),
            _Requirement(
              icon: Icons.desktop_windows_outlined,
              text: 'Display at 100% scaling, no overlays',
            ),
            _Requirement(
              icon: Icons.mouse_outlined,
              text: 'Do not touch mouse or keyboard during a run',
            ),
            _Requirement(
              icon: Icons.terminal_outlined,
              text: 'Sidecar: python sidecar/pt_autopilot.py',
            ),
            const SizedBox(height: AppTheme.s8),
            Wrap(
              spacing: AppTheme.s8,
              runSpacing: AppTheme.s8,
              children: [
                OutlinedButton.icon(
                  onPressed: _showChangelog,
                  icon: const Icon(Icons.new_releases_outlined, size: 18),
                  label: const Text("What's new"),
                ),
                OutlinedButton.icon(
                  onPressed: () => FirstRunTour(settings: s).show(context),
                  icon: const Icon(Icons.tour_outlined, size: 18),
                  label: const LocalizedLabel(
                    'Replay the tour',
                    'إعادة الجولة',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: s.showReadiness,
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const LocalizedLabel(
                    'Show setup checklist',
                    'عرض قائمة الإعداد',
                  ),
                ),
              ],
            ),
          ],
        ),
        AppPanel(
          icon: Icons.folder_outlined,
          title: 'Where your data lives',
          children: [
            AppKeyValue(
              label: 'Memory database',
              value: '%USERPROFILE%\\Documents\\netbuilder\\memory.db',
              mono: true,
            ),
            const AppKeyValue(
              label: 'API keys',
              value: 'OS secure storage (Windows Credential Manager)',
            ),
            const AppKeyValue(
              label: 'Built .pkt files',
              value: "The engine's pkt_output folder, with a manifest",
            ),
            const SizedBox(height: AppTheme.s8),
            LocalizedLabel(
              'Nothing leaves this machine unless a model call is made, and Private Mode stops those entirely.',
              'لا تغادر البيانات هذا الجهاز إلا عند استدعاء نموذج. يمنع الوضع الخاص جميع هذه الاستدعاءات.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }
}

/// A switch with a title and an explanation, laid out like a settings row
/// rather than a `ListTile` with its own padding rules.
class _SwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool indent;

  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.indent = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: indent ? AppTheme.s16 : 0,
        top: AppTheme.s4,
        bottom: AppTheme.s4,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  uiCopy(context, title),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: onChanged == null
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  uiCopy(context, subtitle),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppTheme.s12),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _Requirement extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Requirement({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.s6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppTheme.s8),
          Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}
