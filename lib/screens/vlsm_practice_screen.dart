import 'package:flutter/material.dart';

import '../services/network_tools.dart';

enum VlsmError { syntax, alignment, outside, capacity, overlap, range }

typedef VlsmAnswer = ({String cidr, String first, String last, int hosts});

class GuidedVlsm {
  static const parent = '192.0.2.0/24';
  static const prefixIp = '192.0.2.';
  static const nextDemand = 126;

  /// Accept every aligned, disjoint, tight fit; not just the example ordering.
  static List<Set<VlsmError>> check(List<VlsmAnswer> answers) {
    final base = NetworkTools.parseCidr(parent)!.$1;
    final blocks = <(int, int, int)>[];
    final errors = [for (final _ in answers) <VlsmError>{}];
    for (var i = 0; i < answers.length; i++) {
      final a = answers[i];
      final pair = NetworkTools.parseCidr(_numbers(a.cidr));
      if (pair == null || pair.$2 < 24 || pair.$2 > 30) {
        errors[i].add(VlsmError.syntax);
        continue;
      }
      final size = 1 << (32 - pair.$2);
      final start = pair.$1;
      if (start % size != 0) errors[i].add(VlsmError.alignment);
      if (start < base || start + size > base + 256) {
        errors[i].add(VlsmError.outside);
      }
      if (size - 2 < a.hosts || size ~/ 2 - 2 >= a.hosts) {
        errors[i].add(VlsmError.capacity);
      }
      if (NetworkTools.ipToInt(_numbers(a.first)) != start + 1 ||
          NetworkTools.ipToInt(_numbers(a.last)) != start + size - 2) {
        errors[i].add(VlsmError.range);
      }
      if (!errors[i].contains(VlsmError.alignment) &&
          !errors[i].contains(VlsmError.outside)) {
        blocks.add((i, start, start + size));
      }
    }
    for (var i = 0; i < blocks.length; i++) {
      final a = blocks[i];
      for (final b in blocks.skip(i + 1)) {
        if (a.$2 < b.$3 && b.$2 < a.$3) {
          errors[a.$1].add(VlsmError.overlap);
          errors[b.$1].add(VlsmError.overlap);
        }
      }
    }
    return errors;
  }

  static List<String> freeBlocks(List<VlsmAnswer> answers) {
    if (check(answers).any((row) => row.isNotEmpty)) return const [];
    final used = answers.map((a) => NetworkTools.parseCidr(_numbers(a.cidr))!);
    final base = NetworkTools.parseCidr(parent)!.$1;
    return [
      for (final offset in [0, 128])
        if (used.every(
          (p) =>
              p.$1 >= base + offset + 128 ||
              p.$1 + (1 << (32 - p.$2)) <= base + offset,
        ))
          '$prefixIp$offset/25',
    ];
  }

  static String _numbers(String value) {
    const glyphs = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    var text = value.trim();
    for (var i = 0; i < glyphs.length; i++) {
      text = text.replaceAll(glyphs[i], '${i % 10}');
    }
    return text;
  }
}

class VlsmPracticeScreen extends StatefulWidget {
  const VlsmPracticeScreen({super.key, this.arabic = false});
  final bool arabic;
  @override
  State<VlsmPracticeScreen> createState() => _VlsmPracticeState();
}

class _VlsmPracticeState extends State<VlsmPracticeScreen> {
  static const hosts = [60, 28, 28];
  final _rows = List.generate(
    3,
    (_) => List.generate(3, (_) => TextEditingController()),
  );
  final _next = TextEditingController();
  List<Set<VlsmError>>? _errors;
  String? _feedback;
  bool _hint = false;

  String _t(String en, String ar) => widget.arabic ? ar : en;

  List<VlsmAnswer> get _answers => [
    for (var i = 0; i < hosts.length; i++)
      (
        cidr: _rows[i][0].text,
        first: _rows[i][1].text,
        last: _rows[i][2].text,
        hosts: hosts[i],
      ),
  ];

  @override
  void dispose() {
    for (final row in _rows) {
      for (final value in row) {
        value.dispose();
      }
    }
    _next.dispose();
    super.dispose();
  }

  String _message(VlsmError error) => switch (error) {
    VlsmError.syntax => _t(
      'Enter a valid network address and prefix (/24–/30).',
      'أدخل عنوان شبكة وطول بادئة صالحين بين ‎/24 و‎/30.',
    ),
    VlsmError.alignment => _t(
      'Network start is not on its prefix boundary.',
      'بداية الشبكة لا تقع على حدّ البادئة.',
    ),
    VlsmError.outside => _t(
      'Block falls outside the given parent network.',
      'تقع الكتلة خارج الشبكة الأم المحددة.',
    ),
    VlsmError.capacity => _t(
      'Choose the smallest block with enough usable host addresses.',
      'اختر أصغر كتلة تكفي لعدد عناوين المضيفين القابلة للاستخدام.',
    ),
    VlsmError.overlap => _t(
      'This block overlaps another requested LAN.',
      'تتداخل هذه الكتلة مع شبكة محلية أخرى.',
    ),
    VlsmError.range => _t(
      'Recheck the first and last usable host. Exclude network and broadcast.',
      'راجع أول وآخر عنوان صالح للمضيفين. استبعد عنوانَي الشبكة والبث.',
    ),
  };

  String _capacity(int row) {
    final subnet = NetworkTools.subnet(
      GuidedVlsm._numbers(_rows[row][0].text),
    )!;
    final spare = subnet.usableHosts - hosts[row];
    return _t(
      'Correct allocation: ${subnet.totalAddresses} total, '
          '${subnet.usableHosts} usable, $spare spare.',
      'تخصيص صحيح: ${subnet.totalAddresses} عنواناً إجمالاً، '
          '${subnet.usableHosts} صالحاً للمضيفين، و$spare متبقياً.',
    );
  }

  Widget _field(
    TextEditingController c,
    String label,
    String key, {
    bool next = false,
  }) => TextField(
    key: ValueKey(key),
    controller: c,
    textDirection: TextDirection.ltr,
    keyboardType: TextInputType.text,
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => setState(() {
      if (!next) _errors = null;
      _feedback = null;
    }),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(
        title: Text(_t('Guided VLSM worksheet', 'تمرين تقسيم الشبكات VLSM')),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _t(
                'Allocate three LANs inside the parent block. Use the smallest fitting block for each LAN. Any valid ordering is accepted; no plan is changed.',
                'قسّم الشبكة الأم إلى ثلاث شبكات محلية، مستخدماً أصغر كتلة تكفي لكل شبكة. يُقبل أي ترتيب صالح، ولن تُعدّل أي خطة.',
              ),
            ),
            const Text(GuidedVlsm.parent, textDirection: TextDirection.ltr),
            TextButton(
              onPressed: () => setState(() => _hint = !_hint),
              child: Text(_t('Capacity hint', 'تلميح السعة')),
            ),
            if (_hint)
              Text(
                _t(
                  'Usable hosts = 2^(32 − prefix) − 2. Block starts are multiples of block size.',
                  'عدد عناوين المضيفين = ‎2^(32 − البادئة) − 2. تبدأ كل كتلة عند أحد مضاعفات حجمها.',
                ),
              ),
            for (var i = 0; i < hosts.length; i++)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _t(
                          'LAN ${i + 1}: ${hosts[i]} hosts',
                          'الشبكة ${i + 1}: ${hosts[i]} مضيفاً',
                        ),
                      ),
                      _field(
                        _rows[i][0],
                        _t('Network and prefix', 'الشبكة والبادئة'),
                        'vlsm-cidr-$i',
                      ),
                      _field(
                        _rows[i][1],
                        _t('First usable host', 'أول عنوان صالح للمضيفين'),
                        'vlsm-first-$i',
                      ),
                      _field(
                        _rows[i][2],
                        _t('Last usable host', 'آخر عنوان صالح للمضيفين'),
                        'vlsm-last-$i',
                      ),
                      if (_errors != null)
                        if (_errors![i].isEmpty)
                          Text(_capacity(i))
                        else
                          for (final issue in _errors![i])
                            Text(_message(issue)),
                    ],
                  ),
                ),
              ),
            FilledButton(
              onPressed: () => setState(() {
                _errors = GuidedVlsm.check(_answers);
                _feedback = null;
              }),
              child: Text(_t('Check allocations', 'تحقق من التخصيصات')),
            ),
            if (_errors?.every((e) => e.isEmpty) ?? false) ...[
              const Divider(),
              Text(
                _t(
                  'Next: find the first free block for 126 hosts. Enter its network and prefix, or mark No fitting block.',
                  'الخطوة التالية: ابحث عن أول كتلة حرة تكفي لـ126 مضيفاً. أدخل الشبكة والبادئة أو اختر لا توجد كتلة مناسبة.',
                ),
              ),
              _field(
                _next,
                _t('Next network and prefix', 'الشبكة والبادئة التاليتان'),
                'vlsm-next',
                next: true,
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => setState(() {
                      final free = GuidedVlsm.freeBlocks(_answers);
                      _feedback = free.isEmpty
                          ? _t(
                              'No aligned /25 remains. The free addresses are fragmented.',
                              'لم تبقَ كتلة ‎/25 مصطفّة. العناوين الحرة متفرقة.',
                            )
                          : GuidedVlsm._numbers(_next.text) == free.first
                          ? _t(
                              'Correct next block: ${free.first}',
                              'الكتلة التالية صحيحة: ${free.first}',
                            )
                          : _t(
                              'Try the lowest unused aligned /25.',
                              'جرّب كتلة ‎/25 غير المستخدمة ذات العنوان الأدنى وعلى حدّ البادئة.',
                            );
                    }),
                    child: Text(
                      _t('Check next block', 'تحقق من الكتلة التالية'),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _feedback = GuidedVlsm.freeBlocks(_answers).isEmpty
                          ? _t(
                              'Correct. There are free addresses but no contiguous aligned /25.',
                              'صحيح. هناك عناوين حرة لكن لا توجد كتلة ‎/25 متصلة وعلى حدّ البادئة.',
                            )
                          : _t(
                              'An aligned /25 still fits. Check both halves of the parent.',
                              'ما زالت هناك كتلة ‎/25 مناسبة. افحص نصفَي الشبكة الأم.',
                            );
                    }),
                    child: Text(_t('No fitting block', 'لا توجد كتلة مناسبة')),
                  ),
                ],
              ),
              if (_feedback != null) Text(_feedback!),
            ],
          ],
        ),
      ),
    ),
  );
}
