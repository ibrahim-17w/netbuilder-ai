import 'package:flutter/material.dart';
import '../services/labs/first_routed_lab.dart';
import '../services/labs/first_lab_artifact_proof.dart';
import 'topology_preview_screen.dart';
import '../services/memory_service.dart';

class FirstRoutedLabScreen extends StatefulWidget {
  final bool arabic;
  final MemoryService? memory;
  final ValueChanged<Future<void>>? onSaveQueued;
  const FirstRoutedLabScreen({
    super.key,
    required this.arabic,
    this.memory,
    this.onSaveQueued,
  });

  @override
  State<FirstRoutedLabScreen> createState() => _FirstRoutedLabScreenState();
}

class _FirstRoutedLabScreenState extends State<FirstRoutedLabScreen> {
  FirstRoutedLab _lab = FirstRoutedLab();
  int _stage = 0;
  int _hints = 0;
  bool? _passed;
  bool _loading = true;
  bool _saveFailed = false;
  int _resetGeneration = 0;
  bool _verifyingPractice = false;
  bool _verificationFailed = false;
  FirstLabArtifactProof? _practiceProof;

  Future<void> _verifyPracticeCopy() async {
    if (_verifyingPractice || _stage != FirstRoutedLab.stageCount) return;
    final generation = _resetGeneration;
    setState(() {
      _verifyingPractice = true;
      _verificationFailed = false;
      _practiceProof = null;
    });
    FirstLabArtifactProof? proof;
    try {
      proof = await verifyFirstLabPracticeCopy(_lab);
    } catch (_) {
      // An incomplete file or unavailable local template is not verification.
    }
    if (!mounted || generation != _resetGeneration) return;
    setState(() {
      _verifyingPractice = false;
      _verificationFailed = proof == null;
      _practiceProof = proof;
    });
  }

  void _openPracticeTopology() {
    final stage = _stage.clamp(0, FirstRoutedLab.stageCount - 1);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TopologyPreviewScreen(intent: _lab.plan(stage)),
      ),
    );
  }

  Future<void> _pendingSave = Future.value();

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final raw = await widget.memory?.readPref(FirstRoutedLab.draftKey);
      final saved = FirstRoutedLab.loadDraft(raw);
      if (!mounted) return;
      setState(() {
        if (saved != null) {
          _lab = saved.lab;
          _stage = saved.stage;
          _hints = saved.hints;
        }
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _saveFailed = true;
        });
      }
    }
  }

  void _save({bool clear = false}) {
    final memory = widget.memory;
    if (memory == null) return;
    final data = clear ? '' : _lab.saveDraft(_stage, _hints);
    _pendingSave = _pendingSave.then((_) async {
      try {
        await memory.setPref(FirstRoutedLab.draftKey, data);
        if (mounted && _saveFailed) setState(() => _saveFailed = false);
      } catch (_) {
        if (mounted && !_saveFailed) setState(() => _saveFailed = true);
      }
    });
    widget.onSaveQueued?.call(_pendingSave);
  }

  Future<void> _confirmReset() async {
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          title: Text(_t('Reset this lab?', 'إعادة ضبط المختبر؟')),
          content: Text(
            _t(
              'This clears the saved attempt on this device.',
              'سيؤدي هذا إلى مسح المحاولة المحفوظة على هذا الجهاز.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(_t('Cancel', 'إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(_t('Reset lab', 'إعادة الضبط')),
            ),
          ],
        ),
      ),
    );
    if (clear != true || !mounted) return;
    setState(() {
      _lab = FirstRoutedLab();
      _stage = _hints = 0;
      _verificationFailed = false;
      _practiceProof = null;
      _passed = null;
      _resetGeneration++;
    });
    _save(clear: true);
  }

  void _resetStep() {
    setState(() {
      _lab.resetStep(_stage);
      _hints = 0;
      _passed = null;
      _resetGeneration++;
    });
    _save();
  }

  String _t(String en, String ar) => widget.arabic ? ar : en;

  static const _titles = [
    ('Connect one LAN', 'وصّل شبكة محلية'),
    ('Build two LANs around a router', 'اربط شبكتين محليتين بموجّه'),
    (
      'Set gateways and test both ways',
      'اضبط البوابات واختبر الاتصال بالاتجاهين',
    ),
  ];
  static const _instructions = [
    (
      'Cable both PCs to S1. Give each a different IPv4 host address on 192.168.10.0/24.',
      'صِل الجهازين بالمبدّل S1 وأعطِ كلّاً منهما عنوان مضيف مختلفاً ضمن شبكة 192.168.10.0/24.',
    ),
    (
      'PC2 now belongs on S2 in 192.168.20.0/24. Reconnect it and cable each switch to its own R1 port. Assign one unused address in each LAN to the corresponding router port.',
      'انقل PC2 إلى المبدّل S2 ضمن شبكة 192.168.20.0/24. صِل كل مبدّل بمنفذ مستقل على R1 وامنح كل منفذ عنواناً غير مستخدم ضمن الشبكة المحلية المقابلة.',
    ),
    (
      'The router has both connected routes. Enter each PC’s default gateway, then test modeled reachability in both directions.',
      'لدى الموجّه مسار مباشر لكل شبكة. أدخل البوابة الافتراضية لكل جهاز ثم اختبر الاتصال المحاكى بالاتجاهين.',
    ),
  ];
  static const _hintText = [
    [
      (
        'A switch connects devices on the same LAN. Both PCs need a cable.',
        'يربط المبدّل الأجهزة ضمن الشبكة نفسها. يحتاج كل جهاز إلى كابل.',
      ),
      (
        'Try 192.168.10.10/24 and 192.168.10.20/24. Neither host needs a gateway yet.',
        'جرّب 192.168.10.10/24 و192.168.10.20/24. لا يحتاج أي منهما إلى بوابة في هذه المرحلة.',
      ),
    ],
    [
      (
        'Each router port serves only its own subnet. Keep PC1’s settings.',
        'يخدم كل منفذ على الموجّه شبكته فقط. أبقِ إعدادات PC1 كما هي.',
      ),
      (
        'Try PC2 = 192.168.20.20/24, Gi0/0 = 192.168.10.1/24, Gi0/1 = 192.168.20.1/24.',
        'جرّب 192.168.20.20/24 للجهاز PC2، و192.168.10.1/24 للمنفذ Gi0/0، و192.168.20.1/24 للمنفذ Gi0/1.',
      ),
    ],
    [
      (
        'A gateway must live on the same LAN as the PC using it.',
        'يجب أن تقع البوابة ضمن الشبكة المحلية للجهاز الذي يستخدمها.',
      ),
      (
        'Use the IP of Gi0/0 for PC1 and the IP of Gi0/1 for PC2. Omit /24.',
        'استخدم عنوان Gi0/0 للجهاز PC1 وعنوان Gi0/1 للجهاز PC2، دون كتابة ‎/24.',
      ),
    ],
  ];
  static const _failed = [
    (
      'Check both cables and use two different usable /24 addresses on the same LAN.',
      'تحقّق من الكابلين واستخدم عنواني مضيف مختلفين ضمن الشبكة المحلية نفسها.',
    ),
    (
      'Check the four cables, PC2’s subnet and that both router addresses are unused on their own LAN.',
      'تحقّق من الكابلات الأربعة وشبكة PC2، وتأكّد أن عنوان كل منفذ غير مستخدم في شبكته.',
    ),
    (
      'Traffic cannot pass both ways. Check that each gateway matches the router port on its own LAN.',
      'لا يمكن تمرير البيانات بالاتجاهين. تأكّد أن بوابة كل جهاز تطابق عنوان منفذ الموجّه في شبكته.',
    ),
  ];

  void _next() {
    setState(() {
      if (_stage == 0) _lab.startRoutedStage();
      _stage++;
      _hints = 0;
      _passed = null;
    });
    _save();
  }

  Widget _address(int i) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextFormField(
      key: ValueKey('routed-address-$_stage-$i'),
      initialValue: _lab.addresses[i],
      textDirection: TextDirection.ltr,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: i < 4
            ? FirstRoutedLab.ids[i]
            : i == 4
            ? _t('PC1 gateway', 'بوابة PC1')
            : _t('PC2 gateway', 'بوابة PC2'),
        border: const OutlineInputBorder(),
      ),
      onChanged: (value) {
        setState(() {
          _lab.addresses[i] = value;
          _passed = null;
        });
        _save();
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final complete = _stage == FirstRoutedLab.stageCount;
    final labels = [
      'PC1 → S1',
      _stage == 0 ? 'PC2 → S1' : 'PC2 → S2',
      'S1 → R1 Gi0/0',
      'S2 → R1 Gi0/1',
    ];
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('Your first routed network', 'شبكتك الموجّهة الأولى')),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                key: ValueKey('routed-stage-$_stage-$_resetGeneration'),
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    _t(
                      'Offline practice • nothing is sent to a simulator',
                      'تدريب دون اتصال • لا تُرسل أي أوامر إلى محاكي',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      key: const ValueKey('routed-open-practice-topology'),
                      onPressed: _openPracticeTopology,
                      icon: const Icon(Icons.account_tree_outlined),
                      label: Text(
                        _t('View practice topology', 'عرض مخطط التدريب'),
                      ),
                    ),
                  ),
                  if (_saveFailed)
                    Text(
                      _t(
                        'Progress could not be saved on this device.',
                        'تعذّر حفظ التقدّم على هذا الجهاز.',
                      ),
                    ),
                  if (!complete)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: _confirmReset,
                        child: Text(
                          _t('Reset attempt', 'ابدأ المحاولة من جديد'),
                        ),
                      ),
                    ),
                  if (complete) ...[
                    Text(
                      _t(
                        'Lab complete: PC1 and PC2 can reach each other through R1.',
                        'اكتمل المختبر: يتصل PC1 وPC2 ببعضهما عبر R1.',
                      ),
                      key: const ValueKey('routed-complete'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _t(
                        'NetBuilder modeled a reply in both directions. Open the practice topology, then verify a temporary .pkt copy. No saved projects change.',
                        'تحققت المحاكاة داخل NetBuilder من الرد في الاتجاهين. افتح مخطط التدريب ثم افحص نسخة .pkt مؤقتة. لن تتغير مشاريعك المحفوظة.',
                      ),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('routed-verify-practice-copy'),
                      onPressed: _verifyingPractice
                          ? null
                          : _verifyPracticeCopy,
                      icon: const Icon(Icons.fact_check_outlined),
                      label: Text(
                        _verifyingPractice
                            ? _t('Checking the copy…', 'يجري فحص النسخة…')
                            : _t(
                                'Verify a temporary .pkt copy',
                                'فحص نسخة .pkt مؤقتة',
                              ),
                      ),
                    ),
                    if (_practiceProof case final proof?)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _t(
                            'Reopened on this device: ${proof.devices} named devices and ${proof.cables} cable connections match. Native Packet Tracer and live traffic were not tested.',
                            'أعيد فتح الملف على هذا الجهاز: تطابقت أسماء ${proof.devices} أجهزة ووصلات ${proof.cables} كابلات. لم يُختبر داخل Packet Tracer ولم تُختبر حركة مرور فعلية.',
                          ),
                        ),
                      ),
                    if (_verificationFailed)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _t(
                            'The local copy could not be verified. This does not change your completed practice.',
                            'تعذر التحقق من النسخة المحلية. لا يغيّر ذلك حالة اكتمال التدريب.',
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _verifyingPractice ? null : _confirmReset,
                      child: Text(_t('Start again', 'أعد التجربة')),
                    ),
                  ] else ...[
                    Text(
                      '${_stage + 1} / ${FirstRoutedLab.stageCount}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Text(
                      _t(_titles[_stage].$1, _titles[_stage].$2),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _t(_instructions[_stage].$1, _instructions[_stage].$2),
                    ),
                    if (_lab.canResetStep(_stage))
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          onPressed: _resetStep,
                          child: Text(
                            _t('Reset this step', 'إعادة ضبط هذه الخطوة'),
                          ),
                        ),
                      ),
                    if (_stage < 2)
                      for (var i = 0; i < (_stage == 0 ? 2 : 4); i++)
                        CheckboxListTile(
                          title: Text(
                            labels[i],
                            textDirection: TextDirection.ltr,
                          ),
                          value: _lab.cables[i],
                          onChanged: (value) {
                            setState(() {
                              _lab.cables[i] = value ?? false;
                              _passed = null;
                            });
                            _save();
                          },
                        ),
                    const SizedBox(height: 8),
                    for (
                      var i = _stage < 2 ? 0 : 4;
                      i <
                          (_stage == 0
                              ? 2
                              : _stage == 1
                              ? 4
                              : 6);
                      i++
                    )
                      _address(i),
                    for (var i = 0; i < _hints; i++)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${i + 1}. ${_t(_hintText[_stage][i].$1, _hintText[_stage][i].$2)}',
                        ),
                      ),
                    if (_passed != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          _passed!
                              ? _t(
                                  _stage == 1
                                      ? 'Both router ports and their connected LANs verified.'
                                      : 'Reachability verified in both directions.',
                                  _stage == 1
                                      ? 'تم التحقّق من المنفذين والشبكتين المتصلتين بهما.'
                                      : 'تم التحقّق من الاتصال بالاتجاهين.',
                                )
                              : _t(_failed[_stage].$1, _failed[_stage].$2),
                          key: const ValueKey('routed-feedback'),
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _hints < 2
                              ? () {
                                  setState(() => _hints++);
                                  _save();
                                }
                              : null,
                          child: Text(
                            _t(
                              'Show hint ($_hints/2)',
                              'أظهر تلميحاً ($_hints/2)',
                            ),
                          ),
                        ),
                        FilledButton(
                          onPressed: () =>
                              setState(() => _passed = _lab.check(_stage)),
                          child: Text(_t('Test network', 'اختبر الشبكة')),
                        ),
                        if (_passed == true)
                          FilledButton.tonal(
                            onPressed: _next,
                            child: Text(
                              _stage == 2
                                  ? _t('Finish lab', 'أنهِ المختبر')
                                  : _t('Continue', 'تابع'),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
