import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/labs/custom_assignment.dart';
import '../services/labs/custom_rubric_preflight.dart';
import '../services/bidi_text.dart';
import '../services/labs/graded_lab_catalog.dart';
import '../services/labs/lab_grading.dart';
import '../services/memory_service.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_kit.dart';
import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../widgets/author_accessibility.dart';

/// Draft, review, edit and approve a custom rubric before it grades anything.
///
/// The draft is built only from objective types the file grader supports. Any
/// requirement it cannot assess is shown for review instead of being dropped
/// into a rubric that would silently ignore it.
class LabCustomScreen extends StatefulWidget {
  final bool arabic;
  final GradedLab? sourceLab;

  const LabCustomScreen({super.key, this.arabic = false, this.sourceLab});

  @override
  State<LabCustomScreen> createState() => _LabCustomScreenState();
}

class _LabCustomScreenState extends State<LabCustomScreen> {
  final _brief = TextEditingController();
  final _title = TextEditingController();
  final _practiceCheckpoints = TextEditingController();
  CustomLabDraft? _draft;
  List<_EditableObjective> _rows = const [];
  String? _error;
  bool _saving = false;
  bool _inputRtl = false;
  bool _acknowledgedOmissions = false;
  int _removed = 0;

  bool get _ar => widget.arabic;

  String _t(String en, String ar) => _ar ? ar : en;

  @override
  void initState() {
    super.initState();
    final saved = widget.sourceLab;
    if (saved == null) return;
    _brief.text = _t(saved.briefEn, saved.briefAr);
    _title.text = _t(saved.title, saved.titleAr);
    _practiceCheckpoints.text = saved.practiceCheckpoints.join('\n');
    _inputRtl = widget.arabic;
    _rows = [
      for (final objective in saved.objectives) _EditableObjective(objective),
    ];
    _draft = CustomLabDraft(
      sourceText: _brief.text,
      arabic: widget.arabic,
      title: _title.text,
      titleAr: _title.text,
      objectives: saved.objectives,
      notes: const [
        'Rubric copy: assessed failures and missing decoded evidence are distinct. Prior grades are not regraded.',
      ],
    );
  }

  @override
  void dispose() {
    _brief.dispose();
    _title.dispose();
    _practiceCheckpoints.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  void _makeDraft() {
    final text = _brief.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error = _t(
          'Write the assignment first, in English or Arabic.',
          'اكتب التمرين أولاً، بالإنجليزية أو العربية.',
        ),
      );
      return;
    }
    final draft = CustomAssignmentBuilder.draft(text);
    for (final row in _rows) {
      row.dispose();
    }
    setState(() {
      _draft = draft;
      _removed = 0;
      _acknowledgedOmissions = false;
      _inputRtl = draft.arabic;
      _title.text = draft.title;
      _rows = [
        for (final objective in draft.objectives) _EditableObjective(objective),
      ];
      _error = null;
    });
  }

  bool get _needsAcknowledgment =>
      _removed > 0 || (_draft?.omissions.isNotEmpty ?? false);
  List<RubricIssue?> get _issues =>
      CustomRubricPreflight.inspect([for (final row in _rows) row.unwrap()]);

  List<String>? get _checkpoints => GradedLab.validatedPracticeCheckpoints(
    _practiceCheckpoints.text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(),
  );

  int get _points => _rows.fold(0, (sum, row) => sum + row.points);

  Future<void> _approve() async {
    final draft = _draft;
    if (draft == null) return;
    if (_rows.isEmpty) {
      setState(
        () => _error = _t(
          'A rubric needs at least one objective.',
          'يحتاج المعيار إلى هدف واحد على الأقل.',
        ),
      );
      return;
    }
    if (_checkpoints == null ||
        _issues.any((issue) => issue != null) ||
        _needsAcknowledgment && !_acknowledgedOmissions) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final lab = draft.toLab(
        title: _title.text,
        rubrics: [for (final row in _rows) row.snapshot()],
        practiceCheckpoints: _checkpoints!,
      );
      await CustomLabStore(context.read<MemoryService>()).save(lab);
      if (!mounted) return;
      Navigator.of(context).pop<GradedLab>(lab);
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = _t(
          'The rubric could not be saved: $error',
          'تعذّر حفظ المعايير: $error',
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final issues = _issues;
    return Directionality(
      textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('Custom assignment', 'تمرين مخصص')),
          leading: const BackButton(),
        ),
        body: AppPage(
          maxWidth: 880,
          header: AppPageHeader(
            eyebrow: _t('Your rubric', 'معاييرك'),
            title: _t(
              'Write it, review it, approve it',
              'اكتبه، راجعه، اعتمده',
            ),
            description: _t(
              'Enter the assignment in English or Arabic. NetBuilder drafts a '
                  'rubric from the requirement types it can check in a saved '
                  '.pkt, and you edit it before it grades anything.',
              'أدخل التمرين بالإنجليزية أو العربية. يصوغ NetBuilder معايير من '
                  'أنواع المتطلبات التي يمكنه فحصها في ملف .pkt محفوظ، وتعدّلها '
                  'قبل أن تُقيّم أي شيء.',
            ),
          ),
          children: [
            if (_error != null) ...[
              AppBanner(tone: AppTone.danger, message: _error!),
              const SizedBox(height: AppTheme.s10),
            ],
            AppPanel(
              icon: Icons.edit_note,
              title: _t('The assignment', 'التمرين'),
              subtitle: _t(
                'Example: two switches, VLAN 10 for staff and VLAN 20 for '
                    'guests, both carried on the trunk, plus a DHCP pool for '
                    '192.168.50.0/24.',
                'مثال: سويتشان، VLAN 10 للموظفين و VLAN 20 للضيوف، يحملهما '
                    'الـ Trunk، مع DHCP pool للشبكة 192.168.50.0/24.',
              ),
              children: [
                TextField(
                  controller: _brief,
                  minLines: 5,
                  maxLines: 12,
                  // Follow the script being typed: an Arabic brief stays
                  // right-to-left even when the app chrome is in English.
                  textDirection: _inputRtl
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  onChanged: (value) {
                    final rtl = BidiText.isRtl(value);
                    setState(() => _inputRtl = rtl);
                  },
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: _t(
                      'Describe the outcomes the saved file must show…',
                      'صف النتائج التي يجب أن يظهرها الملف المحفوظ…',
                    ),
                  ),
                ),
                AuthorAccessibility(text: _brief.text, arabic: _ar),
                const SizedBox(height: AppTheme.s10),
                Wrap(
                  spacing: AppTheme.s8,
                  runSpacing: AppTheme.s8,
                  children: [
                    FilledButton.icon(
                      onPressed: _makeDraft,
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: Text(_t('Draft the rubric', 'صِغ المعايير')),
                    ),
                    if (_draft != null)
                      OutlinedButton(
                        onPressed: () => setState(() {
                          _draft = null;
                          _rows = const [];
                        }),
                        child: Text(_t('Clear draft', 'مسح المسودة')),
                      ),
                  ],
                ),
                const SizedBox(height: AppTheme.s8),
                Text(
                  _t(
                    'Supported now: VLANs, access ports, trunk allow-lists, '
                        'OSPF areas, IPv4 interface addresses, DHCP pools, '
                        'SSH, port security and device counts.',
                    'المدعوم حالياً: الـ VLANs ومنافذ Access وقوائم allow على '
                        'الـ Trunk ومناطق OSPF وعناوين IPv4 وDHCP pools وSSH '
                        'وأمن المنفذ وعدد الأجهزة.',
                  ),
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            if (_draft != null) ...[
              const SizedBox(height: AppTheme.s12),
              for (final note in _draft!.notes)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.s6),
                  child: AppBanner(
                    tone: AppTone.warning,
                    dense: true,
                    message: note,
                  ),
                ),
              if (_draft!.supported)
                AppPanel(
                  title: _t('Review the draft rubric', 'راجع مسودة المعايير'),
                  subtitle: _t(
                    '$_points points total. Edit a title or weight, correct a '
                        'criterion\'s parameters, or remove an objective you do '
                        'not want to grade.',
                    'مجموع $_points نقطة. عدّل العنوان أو الوزن، أو صحّح معاملات '
                        'المعيار، أو احذف هدفاً لا تريد تقييمه.',
                  ),
                  children: [
                    TextField(
                      controller: _title,
                      decoration: InputDecoration(
                        labelText: _t('Assignment title', 'عنوان التمرين'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: AppTheme.s10),
                    for (var index = 0; index < _rows.length; index++)
                      _rowEditor(theme, index, issues[index]),
                    const SizedBox(height: AppTheme.s10),
                    TextField(
                      key: const Key('author-practice-checkpoints'),
                      controller: _practiceCheckpoints,
                      enabled: !_saving,
                      minLines: 2,
                      maxLines: 5,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _t(
                          'Optional ungraded checkpoints',
                          'نقاط مراجعة اختيارية بلا درجات',
                        ),
                        helperText: _t(
                          'One per line. Visible in Study only; never changes a grade.',
                          'نقطة لكل سطر. تظهر في وضع الدراسة فقط ولا تغيّر الدرجة.',
                        ),
                        helperMaxLines: 2,
                        errorText: _checkpoints == null
                            ? _t(
                                'Use at most 8 lines of 160 characters each.',
                                'استخدم ٨ أسطر كحد أقصى، و١٦٠ حرفًا لكل سطر.',
                              )
                            : null,
                        errorMaxLines: 2,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (_rows.isEmpty)
                      Text(
                        _t(
                          'A rubric needs at least one objective.',
                          'يحتاج المعيار إلى هدف واحد على الأقل.',
                        ),
                      ),
                    if (_needsAcknowledgment)
                      CheckboxListTile(
                        value: _acknowledgedOmissions,
                        onChanged: (checked) => setState(
                          () => _acknowledgedOmissions = checked == true,
                        ),
                        title: Text(
                          _t(
                            'I understand the removed or uncovered requirements will not be graded.',
                            'أفهم أن المتطلبات المحذوفة أو غير المغطاة لن تُقيّم.',
                          ),
                        ),
                        subtitle: _removed > 0
                            ? Text(
                                _t(
                                  '$_removed removed from the draft.',
                                  'أُزيل $_removed من المسوّدة.',
                                ),
                              )
                            : null,
                      ),
                    const SizedBox(height: AppTheme.s8),
                    Text(
                      _t('Total: $_points points', 'المجموع: $_points نقطة'),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppTheme.s10),
                    Wrap(
                      spacing: AppTheme.s8,
                      runSpacing: AppTheme.s8,
                      children: [
                        FilledButton.icon(
                          onPressed:
                              _saving ||
                                  _rows.isEmpty ||
                                  _checkpoints == null ||
                                  issues.any((issue) => issue != null) ||
                                  _needsAcknowledgment &&
                                      !_acknowledgedOmissions
                              ? null
                              : _approve,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check, size: 18),
                          label: Text(_t('Approve and open', 'اعتمد وافتح')),
                        ),
                        Text(
                          _t(
                            'Nothing is graded until you approve.',
                            'لا يُقيَّم أي شيء حتى تعتمد.',
                          ),
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _rowEditor(ThemeData theme, int index, RubricIssue? issue) {
    final row = _rows[index];
    return Container(
      margin: const EdgeInsets.only(bottom: AppTheme.s8),
      padding: const EdgeInsets.all(AppTheme.s10),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(AppTheme.rMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: row.titleController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: _t('Objective', 'الهدف'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.s8),
              SizedBox(
                width: 90,
                child: TextField(
                  controller: row.pointsController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: _t('Points', 'النقاط'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                tooltip: _t('Remove', 'حذف'),
                onPressed: () {
                  setState(() {
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => row.dispose(),
                    );
                    _removed++;
                    _acknowledgedOmissions = false;
                    _rows = [
                      for (var i = 0; i < _rows.length; i++)
                        if (i != index) _rows[i],
                    ];
                  });
                },
                icon: const Icon(Icons.delete_outline, size: 18),
              ),
            ],
          ),
          if (issue != null)
            Text(
              issue.label(_ar),
              key: ValueKey('rubric-issue-${row.objective.id}'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          const SizedBox(height: 4),
          Text(
            _ar ? row.objective.expectedAr : row.objective.expected,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          if (_EditableObjective.parameterKeys(
            row.objective.type,
          ).isNotEmpty) ...[
            const SizedBox(height: AppTheme.s6),
            Text(
              _t(
                'What the grader checks (correct it if the brief needs a '
                    'different scope):',
                'ما يفحصه المقيّم (صحّحه إذا احتاج الموجز نطاقاً مختلفاً):',
              ),
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: AppTheme.s8,
              runSpacing: AppTheme.s6,
              children: [
                for (final key in row.visibleParameters)
                  SizedBox(
                    width: 150,
                    child: TextField(
                      controller: row.paramControllers[key],
                      keyboardType: _EditableObjective.isNumeric(key)
                          ? TextInputType.number
                          : TextInputType.text,
                      decoration: InputDecoration(
                        labelText: LabCustomLabels.labelFor(key, _ar),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) =>
                          setState(() => row.restate(arabic: _ar)),
                    ),
                  ),
              ],
            ),
          ],
          if (row.objective.type == LabRequirementType.interfaceAddress)
            TextButton(
              onPressed: () => setState(() {
                row.showAlternative = !row.showAlternative;
                if (!row.showAlternative) {
                  for (final key in _EditableObjective.alternativeKeys) {
                    row.paramControllers[key]?.clear();
                  }
                }
                row.restate(arabic: _ar);
              }),
              child: Text(
                row.showAlternative
                    ? _t(
                        'Remove accepted alternative',
                        'أزل الخيار المقبول البديل',
                      )
                    : _t(
                        'Add an accepted alternative',
                        'أضف خياراً مقبولاً بديلاً',
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rubric parameter labels, from the gen-l10n ARB files (lib/l10n) rather
/// than hand-twinned ternaries. The screen's existing `arabic` flag picks
/// the locale; unknown keys show themselves, as they did when these were
/// literals.
class LabCustomLabels {
  const LabCustomLabels._();

  static String labelFor(String key, bool arabic) {
    final l10n = lookupAppLocalizations(Locale(arabic ? 'ar' : 'en'));
    return switch (key) {
      'vlan' => l10n.customLabVlan,
      'minimum' => l10n.customLabMinimum,
      'vlans' => l10n.customLabVlans,
      'area' => l10n.customLabArea,
      'subnet' => l10n.customLabSubnet,
      'gateway' => l10n.customLabGateway,
      'address' => l10n.customLabAddress,
      'node' => arabic ? 'الجهاز المحدّد (اختياري)' : 'Exact device (optional)',
      'iface' => arabic ? 'المنفذ المحدّد (اختياري)' : 'Exact port (optional)',
      'type' => l10n.customLabType,
      'alternateAddress' =>
        arabic ? 'عنوان IPv4 البديل' : 'Alternative IPv4 address',
      'alternateNode' =>
        arabic ? 'الجهاز البديل (اختياري)' : 'Alternative device (optional)',
      'alternateIface' =>
        arabic ? 'المنفذ البديل (اختياري)' : 'Alternative port (optional)',
      _ => key,
    };
  }
}

class _EditableObjective {
  LabObjective objective;
  final TextEditingController titleController;
  final TextEditingController pointsController;
  final Map<String, TextEditingController> paramControllers;
  bool showAlternative = false;
  static const alternativeKeys = [
    'alternateAddress',
    'alternateNode',
    'alternateIface',
  ];
  List<String> get visibleParameters => [
    for (final key in parameterKeys(objective.type))
      if (showAlternative || !alternativeKeys.contains(key)) key,
  ];

  _EditableObjective(this.objective)
    : titleController = TextEditingController(text: objective.title),
      pointsController = TextEditingController(text: '${objective.points}'),
      paramControllers = {
        for (final key in parameterKeys(objective.type))
          key: TextEditingController(text: _paramText(objective.params[key])),
      } {
    showAlternative = alternativeKeys.any(objective.params.containsKey);
  }

  static const _numericKeys = {'vlan', 'minimum', 'area'};

  /// The parameters this criterion is actually graded on.
  ///
  /// They are shown and editable in review, because a brief may ask for a
  /// scope the draft guessed differently and changing only the title would
  /// leave the grader checking something else.
  static List<String> parameterKeys(LabRequirementType type) => switch (type) {
    LabRequirementType.vlanDefined ||
    LabRequirementType.accessVlan => const ['vlan', 'minimum'],
    LabRequirementType.trunkCarries => const ['vlans'],
    LabRequirementType.ospfAllInArea => const ['area'],
    LabRequirementType.dhcpPool => const ['subnet', 'gateway'],
    LabRequirementType.interfaceAddress => const [
      'address',
      'node',
      'iface',
      ...alternativeKeys,
    ],
    LabRequirementType.devicesOfType => const ['type', 'minimum'],
    _ => const [],
  };

  static bool isNumeric(String key) => _numericKeys.contains(key);

  static String _paramText(Object? value) {
    if (value == null) return '';
    if (value is List) return value.join(', ');
    return '$value';
  }

  String get title => titleController.text.trim();

  int get points => int.tryParse(pointsController.text.trim()) ?? 0;

  Map<String, dynamic> get params {
    final out = <String, dynamic>{
      for (final entry in objective.params.entries)
        if (showAlternative || !alternativeKeys.contains(entry.key))
          entry.key: entry.value,
      if (showAlternative) 'alternateRequested': true,
    };
    for (final entry in paramControllers.entries) {
      if (!showAlternative && alternativeKeys.contains(entry.key)) continue;
      final text = entry.value.text.trim();
      if (entry.key == 'vlans') {
        out[entry.key] = [
          for (final token in text.split(RegExp(r'[,،\s]+')))
            if (token.isNotEmpty) int.tryParse(token) ?? token,
        ];
      } else if (_numericKeys.contains(entry.key)) {
        final parsed = int.tryParse(text);
        out[entry.key] = parsed ?? text;
      } else {
        out[entry.key] = text;
      }
    }
    return out;
  }

  /// Keep the displayed objective in step with a corrected criterion.
  void restate({required bool arabic}) {
    objective = CustomAssignmentBuilder.restate(
      objective.copyWith(params: params),
    );
    final text = arabic ? objective.titleAr : objective.title;
    if (titleController.text != text) titleController.text = text;
  }

  LabObjective unwrap() =>
      objective.copyWith(title: title, params: params, points: points);
  LabObjective snapshot() => CustomAssignmentBuilder.restate(
    unwrap(),
  ).copyWith(title: title, titleAr: title, points: points);

  void dispose() {
    titleController.dispose();
    pointsController.dispose();
    for (final controller in paramControllers.values) {
      controller.dispose();
    }
  }
}
