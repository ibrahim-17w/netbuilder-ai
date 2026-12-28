import '../labs/lab_evidence.dart';

/// Configuration evidence for one candidate cable, not a live hop or a verdict
/// about the whole packet. Never guesses which of several parallel links won.
abstract final class SavedHopDecision {
  static List<String> explain(
    LabEvidence file,
    String from,
    String to, {
    bool arabic = false,
  }) {
    String t(String en, String ar) => arabic ? ar : en;
    bool same(String a, String b) => a.toLowerCase() == b.toLowerCase();
    final candidates = file.links
        .where(
          (l) =>
              (same(l.a, from) && same(l.b, to)) ||
              (same(l.b, from) && same(l.a, to)),
        )
        .toList();
    if (candidates.length != 1) {
      return [
        candidates.isEmpty
            ? t(
                'No saved cable identifies this step.',
                'لا توجد وصلة محفوظة تحدد هذه الخطوة.',
              )
            : t(
                'Parallel links: the save does not identify which cable carried this packet.',
                'توجد وصلات متوازية؛ لا يحدد الملف أي وصلة حملت الحزمة.',
              ),
      ];
    }
    final l = candidates.single;
    final forward = same(l.a, from);
    final tx = forward ? l.aIf : l.bIf;
    final rx = forward ? l.bIf : l.aIf;
    LabInterface? settings(String device, String port) {
      final d = file.device(device);
      if (port.trim().isEmpty || d == null || !d.configObserved) return null;
      return d.parsed.interfaceNamed(port);
    }

    final a = settings(from, tx), b = settings(to, rx);
    final notes = <String>[];
    for (final e in [(a, from, tx), (b, to, rx)]) {
      if (e.$1?.isShutdown == true) {
        final end = '${e.$2} ${e.$3}';
        notes.add(
          t(
            '$end is shut in the saved configuration. This cable cannot forward with that setting.',
            '$end مغلق في الإعداد المحفوظ؛ لا يمكن لهذه الوصلة تمرير البيانات بهذا الإعداد.',
          ),
        );
      }
    }
    if (notes.isNotEmpty) return notes;
    if (a != null &&
        b != null &&
        a.isAccessMode &&
        b.isAccessMode &&
        a.accessVlan != null &&
        b.accessVlan != null) {
      final va = a.accessVlan!, vb = b.accessVlan!;
      notes.add(
        va == vb
            ? t(
                'Untagged frames stay in VLAN $va across these two access ports. This does not prove delivery.',
                'تبقى الإطارات غير الموسومة ضمن VLAN $va بين هذين المنفذين. لا يثبت ذلك وصول الحزمة.',
              )
            : t(
                'VLAN changes at this boundary: $from sends untagged in VLAN $va; $to classifies it as VLAN $vb. Check whether that mapping is intended.',
                'يتغير تصنيف VLAN هنا: يرسل $from إطاراً غير موسوم من VLAN $va ويصنفه $to ضمن VLAN $vb. تأكد أن هذا الربط مقصود.',
              ),
      );
    } else if (a != null && b != null && a.isTrunk && b.isTrunk) {
      // Interpret only explicit, complete lists (including "none"). Do not
      // turn an unsupported "except" or incremental list into a false drop.
      final left = _explicitAllowList(a), right = _explicitAllowList(b);
      if (left != null && right != null) {
        final shared = left.intersection(right).toList()..sort();
        final sample =
            shared.take(6).join(', ') + (shared.length > 6 ? '…' : '');
        notes.add(
          shared.isEmpty
              ? t(
                  'The saved trunk allow-lists share no data VLAN. Check both ends before changing either list.',
                  'لا تشترك قائمتا VLAN المحفوظتان على منفذي الجذع في أي شبكة بيانات. افحص الطرفين قبل التعديل.',
                )
              : t(
                  'VLANs allowed at both ends include $sample. The cable alone does not identify the packet’s VLAN.',
                  'تشمل الشبكات المسموح بها عند الطرفين $sample. لا تحدد الوصلة وحدها VLAN الخاصة بالحزمة.',
                ),
        );
      }
    }
    for (final e in [(a, from, tx, 'out'), (b, to, rx, 'in')]) {
      if (e.$1 == null) continue;
      final binding = RegExp(
        '^ip access-group (\\S+) ${e.$4}\$',
        caseSensitive: false,
      );
      for (final line in e.$1!.lines) {
        final hit = binding.firstMatch(line.trim());
        if (hit == null) continue;
        final id = hit[1], endpoint = '${e.$2} ${e.$3}';
        notes.add(
          t(
            'ACL $id applies ${e.$4} on $endpoint. The binding alone does not say permit or deny.',
            'تطبق قائمة الوصول $id على $endpoint باتجاه ${e.$4}. وجود القائمة وحده لا يحدد السماح أو المنع.',
          ),
        );
      }
    }
    if (notes.isEmpty) {
      notes.add(
        t(
          'Cable recorded. Its forwarding decision is unknown from the saved port settings.',
          'الوصلة محفوظة، لكن إعدادات المنفذ المحفوظة لا تكفي لتحديد قرار تمرير الحزمة.',
        ),
      );
    }
    return notes;
  }

  static Set<int>? _explicitAllowList(LabInterface iface) {
    final lines = iface.lines
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.startsWith('switchport trunk allowed vlan '))
        .toList();
    if (lines.length != 1) return null;
    final value = lines.single
        .substring('switchport trunk allowed vlan '.length)
        .trim();
    if (value == 'none') return {};
    final values = <int>{};
    for (final token in value.split(',')) {
      final m = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(token.trim());
      if (m == null) return null;
      final lo = int.tryParse(m[1]!), hi = int.tryParse(m[2] ?? m[1]!);
      if (lo == null || hi == null || lo < 1 || hi > 4094 || hi < lo) {
        return null;
      }
      for (var n = lo; n <= hi; n++) {
        values.add(n);
      }
    }
    return values;
  }
}
