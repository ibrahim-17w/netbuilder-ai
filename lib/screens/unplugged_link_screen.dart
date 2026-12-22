import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/labs/unplugged_link_exercise.dart';

class UnpluggedLinkScreen extends StatefulWidget {
  final NetworkIntent plan;
  final bool arabic;
  const UnpluggedLinkScreen({
    super.key,
    required this.plan,
    required this.arabic,
  });

  @override
  State<UnpluggedLinkScreen> createState() => _UnpluggedLinkScreenState();
}

class _UnpluggedLinkScreenState extends State<UnpluggedLinkScreen> {
  late final UnpluggedLinkExercise _graph = UnpluggedLinkExercise(widget.plan);
  String? _from;
  String? _to;
  int? _edge;
  bool _revealed = false;
  String t(String en, String ar) => widget.arabic ? ar : en;

  void _change(VoidCallback change) => setState(() {
    change();
    _revealed = false;
  });

  Widget _endpoint(bool source) => DropdownButtonFormField<String>(
    key: Key(source ? 'what-if-source' : 'what-if-destination'),
    isExpanded: true,
    initialValue: source ? _from : _to,
    decoration: InputDecoration(
      labelText: source
          ? t('Start device', 'جهاز البداية')
          : t('End device', 'جهاز الوصول'),
    ),
    items: [
      for (final name in _graph.devices)
        DropdownMenuItem(
          value: name,
          child: Text(
            name,
            textDirection: TextDirection.ltr,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (value) => _change(() {
      if (source) {
        _from = value;
      } else {
        _to = value;
      }
    }),
  );

  String _cableLabel(int i) {
    final link = _graph.cables[i];
    return '${link.a} ${link.aIf} ↔ ${link.b} ${link.bIf}';
  }

  Widget _outcome(String heading, List<String> path, Key key) => Card(
    key: key,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: Theme.of(context).textTheme.titleMedium),
          Text(
            path.isEmpty
                ? t('No wired path', 'لا يوجد مسار سلكي')
                : t('Wired path found', 'يوجد مسار سلكي'),
          ),
          if (path.isNotEmpty)
            Text(path.join(' → '), textDirection: TextDirection.ltr),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final before = !_revealed ? const <String>[] : _graph.path(_from!, _to!);
    final after = !_revealed
        ? const <String>[]
        : _graph.path(_from!, _to!, omittedCable: _edge);
    return Directionality(
      textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            t('What if one cable is unplugged?', 'ماذا لو فُصل كابل واحد؟'),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t(
                  'This temporary exercise never changes or saves your plan. It checks physical wired paths only—not IP, VLANs, STP, or live devices.',
                  'هذا تمرين مؤقت لا يغيّر مخططك ولا يحفظه. يفحص المسارات السلكية فقط، لا عناوين IP أو VLAN أو STP أو الأجهزة الحيّة.',
                ),
              ),
              const SizedBox(height: 12),
              if (!_graph.supported)
                Text(
                  t(
                    'This topology exceeds the local exercise limit.',
                    'يتجاوز هذا المخطط الحد الأقصى للتمرين المحلي.',
                  ),
                )
              else if (_graph.devices.length < 2 || _graph.cables.isEmpty)
                Text(
                  t(
                    'Add a wired link between two devices first.',
                    'أضف وصلة سلكية بين جهازين أولاً.',
                  ),
                )
              else ...[
                _endpoint(true),
                const SizedBox(height: 10),
                _endpoint(false),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  key: const Key('what-if-link'),
                  initialValue: _edge,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: t(
                      'Cable to unplug temporarily',
                      'الكابل المراد فصله مؤقتاً',
                    ),
                  ),
                  items: [
                    for (var i = 0; i < _graph.cables.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          _cableLabel(i),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                  ],
                  onChanged: (value) => _change(() => _edge = value),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('what-if-compare'),
                  onPressed:
                      _from != null &&
                          _to != null &&
                          _from != _to &&
                          _edge != null
                      ? () => setState(() => _revealed = true)
                      : null,
                  child: Text(
                    t('Compare wired paths', 'قارن المسارين السلكيين'),
                  ),
                ),
                if (_revealed) ...[
                  _outcome(
                    t('Original plan', 'المخطط الأصلي'),
                    before,
                    const Key('what-if-before'),
                  ),
                  _outcome(
                    t(
                      'With that one cable unplugged',
                      'بعد فصل هذا الكابل فقط',
                    ),
                    after,
                    const Key('what-if-after'),
                  ),
                  TextButton(
                    onPressed: () => _change(() {}),
                    child: Text(t('Clear comparison', 'امسح المقارنة')),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
