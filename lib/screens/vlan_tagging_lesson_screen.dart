import 'package:flutter/material.dart';
import '../services/labs/vlan_tagging_lesson.dart';

class VlanTaggingTile extends StatelessWidget {
  final bool arabic;
  const VlanTaggingTile({super.key, required this.arabic});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.label_outline),
    title: Text(arabic ? 'تتبّع وسم الشبكة الافتراضية' : 'VLAN tagging lab'),
    subtitle: Text(
      arabic
          ? 'تتبّع إطارًا بين مبدّلين وأصلح إعدادات الوصلة.'
          : 'Follow a frame across two switches and fix the trunk setting.',
    ),
    onTap: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => VlanTaggingLessonScreen(arabic: arabic),
      ),
    ),
  );
}

class VlanTaggingLessonScreen extends StatefulWidget {
  final bool arabic;
  const VlanTaggingLessonScreen({super.key, required this.arabic});
  @override
  State<VlanTaggingLessonScreen> createState() =>
      _VlanTaggingLessonScreenState();
}

class _VlanTaggingLessonScreenState extends State<VlanTaggingLessonScreen> {
  TeachingVlan _source = TeachingVlan.guest;
  TeachingTrunk _preset = TeachingTrunk.guestNotAllowed;
  VlanTeachingTrace? _trace;
  String t(String en, String ar) => widget.arabic ? ar : en;

  String _network(TeachingVlan network) => switch (network) {
    TeachingVlan.staff => t('Staff (VLAN 10)', 'الموظفون (VLAN 10)'),
    TeachingVlan.guest => t('Guest (VLAN 20)', 'الضيوف (VLAN 20)'),
  };

  String _setting(TeachingTrunk setting) => switch (setting) {
    TeachingTrunk.matched => t('Matched trunk', 'إعدادات الوصلة متطابقة'),
    TeachingTrunk.guestNotAllowed => t(
      'Guest VLAN missing from allowed list',
      'شبكة الضيوف غير مسموح بها على الوصلة',
    ),
    TeachingTrunk.mismatchedNative => t(
      'Native VLAN mismatch',
      'عدم تطابق الشبكة الأصلية',
    ),
  };

  Widget _stage(String name, String detail) => ListTile(
    title: Semantics(header: true, child: Text(name)),
    subtitle: Text(detail),
  );

  @override
  Widget build(BuildContext context) {
    final result = _trace;
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('VLAN tagging lab', 'تتبّع وسم الشبكة الافتراضية')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              t(
                'Offline example: two switches connected by one trunk. Check delivery to the selected host, then adjust the setting and try the same frame again.',
                'مثال دون اتصال: مبدّلان بينهما وصلة واحدة. تحقّق من وصول الإطار إلى المضيف المحدد، ثم غيّر الإعداد وجرّب الإطار نفسه من جديد.',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t(
                'This model accepts allowed tagged frames even when their tag matches the receiving native VLAN. Real switch behavior can vary by platform and configuration.',
                'يفترض هذا النموذج قبول الإطارات الموسومة المسموح بها حتى إذا طابق وسمها الشبكة الأصلية عند الاستقبال. قد يختلف سلوك المبدّل الفعلي حسب نوعه وإعداده.',
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<TeachingVlan>(
              key: const Key('vlan-source'),
              initialValue: _source,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: t('Source network', 'شبكة المصدر'),
              ),
              items: [
                for (final source in TeachingVlan.values)
                  DropdownMenuItem(
                    value: source,
                    child: Text(_network(source)),
                  ),
              ],
              onChanged: (value) => setState(() {
                if (value != null) _source = value;
                _trace = null;
              }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TeachingTrunk>(
              key: const Key('vlan-trunk'),
              initialValue: _preset,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: t('Trunk setting', 'إعداد الوصلة'),
              ),
              items: [
                for (final preset in TeachingTrunk.values)
                  DropdownMenuItem(
                    value: preset,
                    child: Text(_setting(preset)),
                  ),
              ],
              onChanged: (value) => setState(() {
                if (value != null) _preset = value;
                _trace = null;
              }),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => setState(
                () => _trace = VlanTaggingLesson.trace(_source, _preset),
              ),
              child: Text(t('Trace the frame', 'تتبّع الإطار')),
            ),
            if (result != null) ...[
              _stage(
                t('1. Access ingress', '١. دخول إطار الوصول'),
                t(
                  'Untagged frame enters and is classified into VLAN ${result.sourceVlan}.',
                  'يدخل إطار غير موسوم ويُصنّف ضمن VLAN ${result.sourceVlan}.',
                ),
              ),
              _stage(t('2. Trunk', '٢. الوصلة بين المبدّلين'), switch ((
                result.trunkSent,
                result.trunkTag,
              )) {
                (false, _) => t(
                  'Not sent: VLAN is not allowed on this trunk.',
                  'لم يُرسل: الشبكة غير مسموح بها على هذه الوصلة.',
                ),
                (true, int tag) => t(
                  'Sent with VLAN tag $tag.',
                  'أُرسل بوسم VLAN $tag.',
                ),
                _ => t(
                  'Sent untagged because the source uses the native VLAN.',
                  'أُرسل بلا وسم لأن المصدر يستخدم الشبكة الأصلية.',
                ),
              }),
              if (result.receiverVlan case final receiving?)
                _stage(
                  t('3. Receiving switch', '٣. المبدّل المستقبِل'),
                  t(
                    'This switch classifies the frame into VLAN $receiving.',
                    'يُصنّف هذا المبدّل الإطار ضمن VLAN $receiving.',
                  ),
                ),
              Semantics(
                liveRegion: true,
                child: _stage(t('Outcome', 'النتيجة'), switch (result.stop) {
                  VlanStop.none => t(
                    'Delivered to the selected host untagged on its access port.',
                    'وصل الإطار بلا وسم إلى منفذ الوصول لدى المضيف المحدد.',
                  ),
                  VlanStop.notAllowed => t(
                    'Selected host did not receive the frame. Allow its VLAN on the trunk and retry.',
                    'لم يتلقّ المضيف الإطار. اسمح بشبكته على الوصلة وأعد المحاولة.',
                  ),
                  VlanStop.classifiedToOtherVlan => t(
                    'Selected host did not receive the frame. Align the native VLANs and retry.',
                    'لم يتلقّ المضيف الإطار. وحّد الشبكتين الأصليتين وأعد المحاولة.',
                  ),
                }),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
