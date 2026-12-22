import 'package:flutter/material.dart';

import '../models/network_intent.dart';
import '../services/classroom_capacity.dart';
import '../services/site_capacity_budget.dart';

class ClassroomCapacityScreen extends StatefulWidget {
  const ClassroomCapacityScreen({
    super.key,
    required this.plan,
    required this.arabic,
  });
  final NetworkIntent plan;
  final bool arabic;

  @override
  State<ClassroomCapacityScreen> createState() =>
      _ClassroomCapacityScreenState();
}

class _ClassroomCapacityScreenState extends State<ClassroomCapacityScreen> {
  late final List<ClassroomPool> _pools = ClassroomCapacity.of(widget.plan);
  final _amounts = List<int?>.filled(5, null);
  int _selected = 0;
  String _text(String en, String ar) => widget.arabic ? ar : en;

  int? _number(String raw) {
    final value = int.tryParse(
      String.fromCharCodes(
        raw.trim().runes.map((r) {
          if (r >= 0x660 && r <= 0x669) return r - 0x660 + 48;
          if (r >= 0x6f0 && r <= 0x6f9) return r - 0x6f0 + 48;
          return r;
        }),
      ),
    );
    return value != null && value >= 0 && value <= SiteCapacityBudget.maxUnits
        ? value
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final pool = _pools.isEmpty ? null : _pools[_selected];
    final summary = pool?.project(
      active: _amounts[0],
      extraReserved: _amounts[1],
      arrivals: _amounts[2],
      growth: _amounts[3],
      headroom: _amounts[4],
    );
    final capacity = pool?.capacity;
    final current = capacity != null && _amounts.take(3).every((a) => a != null)
        ? capacity - _amounts[0]! - _amounts[1]! - _amounts[2]!
        : null;
    final range = pool?.range;
    final fields = [
      _text('Active leases before arrival', 'العناوين المؤجّرة قبل الوصول'),
      _text(
        'Other reserved addresses (not listed above)',
        'عناوين محجوزة أخرى (غير مدرجة أعلاه)',
      ),
      _text('Devices arriving together', 'أجهزة تصل معًا'),
      _text('Additional devices after growth', 'أجهزة إضافية بعد التوسّع'),
      _text('Desired spare addresses', 'العناوين الاحتياطية المطلوبة'),
    ];
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _text('DHCP arrival & growth', 'سعة DHCP عند الوصول والتوسّع'),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _text(
                'Offline estimate for one planned IPv4 pool. No leases are read, renewed, or changed. Do not add pools together; scopes can overlap.',
                'تقدير دون اتصال لنطاق IPv4 واحد من الخطة. لا تُقرأ عقود التأجير ولا تتجدّد ولا تتغيّر. لا تجمع النطاقات فقد تتداخل.',
              ),
            ),
            if (pool == null) ...[
              const SizedBox(height: 12),
              Text(
                _text(
                  'No DHCP pool is identifiable in this plan.',
                  'لا يوجد نطاق DHCP يمكن تحديده في هذه الخطة.',
                ),
              ),
            ] else ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _selected,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _text('Planned pool', 'النطاق في الخطة'),
                ),
                items: [
                  for (var i = 0; i < _pools.length; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${_pools[i].server} / ${_pools[i].name}',
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                      ),
                    ),
                ],
                onChanged: (i) => setState(() {
                  _selected = i!;
                  _amounts.fillRange(0, _amounts.length, null);
                }),
              ),
              const SizedBox(height: 12),
              if (range != null)
                Text(
                  ClassroomPool.label(range),
                  textDirection: TextDirection.ltr,
                ),
              Text(_text('Generated exclusions', 'الاستثناءات في الخطة')),
              Text(
                pool.exclusions.isEmpty
                    ? _text('None listed', 'لا شيء مدرج')
                    : pool.exclusions.map(ClassroomPool.label).join(', '),
                textDirection: TextDirection.ltr,
              ),
              Text(
                _text(
                  'Known fixed infrastructure addresses',
                  'العناوين الثابتة المعروفة للبنية التحتية',
                ),
              ),
              Text(
                pool.fixed.isEmpty
                    ? _text('None listed', 'لا شيء مدرج')
                    : pool.fixed
                          .map(
                            (a) => ClassroomPool.label((
                              first: a,
                              last: a,
                            )).split(' – ').first,
                          )
                          .join(', '),
                textDirection: TextDirection.ltr,
              ),
              Text(
                capacity == null
                    ? _text(
                        'Pool capacity unknown: invalid or incomplete bounds.',
                        'سعة النطاق غير معروفة: الحدود ناقصة أو غير صالحة.',
                      )
                    : _text(
                        'Modeled addresses before leases: $capacity',
                        'العناوين المقدّرة قبل التأجير: $capacity',
                      ),
              ),
              const SizedBox(height: 12),
              Text(
                _text(
                  'Assume one address per device; active leases do not expire during arrival. Enter 0 only if you know there are none; blank means unknown. Count each address once.',
                  'يفترض عنوانًا واحدًا لكل جهاز، دون انتهاء التأجير أثناء الوصول. أدخل ٠ فقط إن كنت متأكدًا؛ الحقل الفارغ يعني غير معروف. لا تحسب العنوان مرتين.',
                ),
              ),
              for (var i = 0; i < fields.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: TextField(
                    key: ValueKey('capacity-$_selected-$i'),
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: fields[i]),
                    onChanged: (v) => setState(() => _amounts[i] = _number(v)),
                  ),
                ),
              Text(
                current == null
                    ? _text(
                        'Arrival budget: unknown',
                        'السعة عند الوصول: غير معروفة',
                      )
                    : current >= 0
                    ? _text(
                        'Spare after arrival: $current',
                        'المتبقّي بعد الوصول: $current',
                      )
                    : _text(
                        'Address shortage at arrival: ${-current}',
                        'نقص العناوين عند الوصول: ${-current}',
                      ),
              ),
              Text(
                summary == null
                    ? _text('Growth margin: unknown', 'هامش التوسّع: غير معروف')
                    : _text(
                        'After growth: ${summary.afterGrowth} • Margin vs spare goal: ${summary.margin}',
                        'بعد التوسّع: ${summary.afterGrowth} • الهامش مقابل الاحتياط المطلوب: ${summary.margin}',
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
