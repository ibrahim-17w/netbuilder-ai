import 'dart:async';

import 'package:flutter/material.dart';
import '../services/labs/prediction_checkpoint_store.dart';

class PredictNetworkScreen extends StatefulWidget {
  const PredictNetworkScreen({super.key, required this.arabic});
  final bool arabic;
  @override
  State<PredictNetworkScreen> createState() => _PredictNetworkScreenState();
}

class _PredictNetworkScreenState extends State<PredictNetworkScreen> {
  var lesson = 0;
  var variant = false;
  bool? prediction;
  var revealed = false;
  String t(String en, String ar) => widget.arabic ? ar : en;

  PredictionCheckpoint? _offeredCheckpoint;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCheckpoint());
  }

  Future<void> _loadCheckpoint() async {
    final saved = await PredictionCheckpointStore.read();
    if (mounted && !_changed && saved != null) {
      setState(() => _offeredCheckpoint = saved);
    }
  }

  void _change(VoidCallback update) {
    setState(() {
      _changed = true;
      _offeredCheckpoint = null;
      update();
    });
    unawaited(
      PredictionCheckpointStore.write((
        lesson: lesson,
        variant: variant,
        prediction: prediction,
        revealed: revealed,
      )),
    );
  }

  void _resetCheckpoint() {
    setState(() {
      _changed = true;
      _offeredCheckpoint = null;
      lesson = 0;
      variant = false;
      prediction = null;
      revealed = false;
    });
    unawaited(PredictionCheckpointStore.write(null));
  }

  @override
  Widget build(BuildContext context) {
    final expected = lesson == 1 ? variant : !variant;
    final scenario = switch (lesson) {
      0 =>
        variant
            ? t(
                'The destination changed to 10.8.2.30.',
                'تغيّرت الوجهة إلى 10.8.2.30.',
              )
            : t('The destination is 10.8.1.30.', 'الوجهة هي 10.8.1.30.'),
      1 =>
        variant
            ? t(
                'Only VLAN 30 is allowed across the trunk; both PCs use VLAN 30.',
                'يسمح الوصل الجذعي فقط بـ VLAN 30، ويستخدم الجهازان VLAN 30.',
              )
            : t(
                'Only VLAN 20 is allowed across the trunk; both PCs use VLAN 30.',
                'يسمح الوصل الجذعي فقط بـ VLAN 20، ويستخدم الجهازان VLAN 30.',
              ),
      3 =>
        variant
            ? t(
                'Two new DHCP clients are on one switch. The router pool excludes 192.168.50.2 through .254; .1 is the gateway and also excluded.',
                'يوجد حاسوبان على مبدّل واحد. يستثني الـ DHCP كل العناوين من .2 إلى .254 والبوابة .1.',
              )
            : t(
                'Two new DHCP clients are on one switch. The router pool has free addresses in 192.168.50.0/24 and the gateway is 192.168.50.1.',
                'يوجد حاسوبان على مبدّل واحد. يملك الـ DHCP عناوين متاحة في 192.168.50.0/24 والبوابة 192.168.50.1.',
              ),
      _ =>
        variant
            ? t('The PC has no default gateway.', 'ليس للحاسوب بوابة افتراضية.')
            : t(
                'The PC has a reachable default gateway with a route to the remote subnet.',
                'للحاسوب بوابة افتراضية يمكن الوصول إليها ولديها مسار إلى الشبكة البعيدة.',
              ),
    };
    final question = switch (lesson) {
      0 => t(
        'Does the router choose 10.8.1.0/24 over 10.8.0.0/16?',
        'هل يختار الموجّه 10.8.1.0/24 بدلاً من 10.8.0.0/16؟',
      ),
      1 => t(
        'Can these PCs exchange ARP across just this link?',
        'هل يستطيع الجهازان تبادل ARP عبر هذه الوصلة وحدها؟',
      ),
      3 => t(
        'Can both new clients obtain an IPv4 lease?',
        'هل يمكن للحاسوبين الحصول على عنوان IPv4 تلقائياً؟',
      ),
      _ => t(
        'Can the PC send its packet to the remote subnet?',
        'هل يستطيع الحاسوب إرسال الحزمة إلى الشبكة البعيدة؟',
      ),
    };
    final explanation = switch (lesson) {
      0 => t(
        'The router takes the longest matching prefix. A more specific route that does not match is not a candidate.',
        'يختار الموجّه أطول بادئة مطابقة. المسار الأكثر تحديداً لا يُستخدم إن لم يطابق الوجهة.',
      ),
      1 => t(
        'The trunk must allow the VLAN used by the PCs. A broadcast remains within its own VLAN.',
        'يجب أن تسمح الوصلة الجذعية بشبكة الجهازين الافتراضية. ويبقى البث داخل شبكته الافتراضية.',
      ),
      3 => t(
        'Clients need assignable addresses in the pool. In Packet Tracer, use DHCP on both PCs, check ipconfig, then compare with show ip dhcp binding on the router.',
        'يحتاج الحاسوبان إلى عناوين قابلة للتخصيص. اختر DHCP ثم افحص ipconfig وقارنه بأمر show ip dhcp binding على الراوتر.',
      ),
      _ => t(
        'The destination is off-link. With no more specific route, the host needs a usable default gateway.',
        'الوجهة خارج الشبكة المحلية. ومن دون مسار أكثر تحديداً يحتاج الجهاز إلى بوابة افتراضية قابلة للوصول.',
      ),
    };
    final contrast = switch ((lesson, variant)) {
      (0, false) => t(
        'Why choosing /16 looks plausible: it covers 10.8.1.30 too. Both routes match this address, but /24 matches 24 prefix bits, so the /16 loses.',
        'لماذا قد يبدو اختيار ‎/16‎ صحيحًا؟ لأنه يشمل العنوان ‎10.8.1.30‎ أيضًا. كلا المسارين يطابقه، لكن ‎/24‎ يطابق بادئة أطول.',
      ),
      (0, true) => t(
        'Why choosing /24 looks plausible: it is the more specific route, but only for 10.8.1.x. The destination is 10.8.2.30, so /24 is not in the running.',
        'لماذا قد يبدو اختيار ‎/24‎ صحيحًا؟ لأنه أكثر تحديدًا، لكن لعناوين ‎10.8.1.x‎ فقط. الوجهة ‎10.8.2.30‎ لا تقع ضمنه.',
      ),
      (1, false) => t(
        'Why yes looks plausible: the PCs agree on VLAN 30 and the trunk exists. But the trunk allows VLAN 20 only, so the VLAN 30 ARP broadcast cannot cross.',
        'لماذا تبدو الإجابة نعم معقولة؟ الجهازان على الشبكة ‎VLAN 30‎ والوصلة موجودة. لكنها تمرّر ‎VLAN 20‎ فقط، فلا يعبر بث ‎ARP‎ الخاص بـ ‎VLAN 30‎.',
      ),
      (1, true) => t(
        'Why no looks plausible: broadcasts cannot cross VLAN boundaries. Here there is no boundary between the PCs; both use VLAN 30 and the trunk carries exactly that VLAN.',
        'لماذا تبدو الإجابة لا معقولة؟ البث لا يعبر حدود الشبكات الافتراضية. لكن الجهازين هنا في ‎VLAN 30‎ نفسها والوصلة تمرّرها.',
      ),
      (2, false) => t(
        'Why no looks plausible: the PC cannot send directly to a distant host. It does not need to; it hands the packet to the reachable gateway, which has the route.',
        'لماذا تبدو الإجابة لا معقولة؟ الحاسوب لا يستطيع الإرسال مباشرة إلى مضيف بعيد. لكن يكفي أن يسلّم الحزمة إلى البوابة المتاحة التي تعرف المسار.',
      ),
      (3, _) => t(
        'A reachable DHCP server is not enough: it must have an eligible address available for each client.',
        'الوصول إلى خادم DHCP لا يكفي. يجب أن يتوفر عنوان صالح لكل حاسوب.',
      ),
      _ => t(
        'Why yes looks plausible: the PC knows the destination IP. That does not identify a next hop; without a gateway or another matching route, it cannot send this off-link packet.',
        'لماذا تبدو الإجابة نعم معقولة؟ الحاسوب يعرف عنوان الوجهة. لكن العنوان لا يحدّد القفزة التالية؛ من دون بوابة أو مسار مطابق لا يمكن إرسال الحزمة خارج الوصلة.',
      ),
    };
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('Predict before reveal', 'توقّع قبل الكشف')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_offeredCheckpoint case final saved?) ...[
              Text(
                t(
                  'This device has a saved practice checkpoint.',
                  'توجد نقطة متابعة محفوظة على هذا الجهاز.',
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  onPressed: () => _change(() {
                    lesson = saved.lesson;
                    variant = saved.variant;
                    prediction = saved.prediction;
                    revealed = saved.revealed;
                  }),
                  child: Text(t('Resume checkpoint', 'استئناف المتابعة')),
                ),
              ),
            ],
            if (_offeredCheckpoint != null || _changed)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _resetCheckpoint,
                  child: Text(t('Reset checkpoint', 'مسح نقطة المتابعة')),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (index, label) in [
                  (0, t('Route', 'المسار')),
                  (1, 'VLAN'),
                  (2, t('Gateway', 'البوابة')),
                  (3, t('Branch DHCP', 'DHCP للفرع')),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: lesson == index,
                    onSelected: (_) => _change(() {
                      lesson = index;
                      variant = false;
                      prediction = null;
                      revealed = false;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(scenario),
            Text(question, style: Theme.of(context).textTheme.titleMedium),
            Wrap(
              spacing: 8,
              children: [
                for (final value in [true, false])
                  ChoiceChip(
                    label: Text(value ? t('Yes', 'نعم') : t('No', 'لا')),
                    selected: prediction == value,
                    onSelected: revealed
                        ? null
                        : (_) => _change(() => prediction = value),
                  ),
              ],
            ),
            if (!revealed)
              FilledButton(
                onPressed: prediction == null
                    ? null
                    : () => _change(() => revealed = true),
                child: Text(t('Reveal answer', 'اكشف الإجابة')),
              ),
            if (revealed) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  prediction == expected
                      ? t('Correct', 'صحيح')
                      : t('Not quite', 'ليست الإجابة الصحيحة'),
                ),
              ),
              Text(
                expected
                    ? t('Answer: Yes', 'الإجابة: نعم')
                    : t('Answer: No', 'الإجابة: لا'),
              ),
              Text(explanation),
              if (prediction != expected)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      contrast,
                      key: const Key('prediction-contrast'),
                    ),
                  ),
                ),
              OutlinedButton(
                onPressed: () => _change(() {
                  variant = !variant;
                  prediction = null;
                  revealed = false;
                }),
                child: Text(t('Change one condition', 'غيّر شرطاً واحداً')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
