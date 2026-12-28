/// Weekly data headroom from a stated decimal quota and non-overlapping usage.
/// Does not infer what the provider counts or when the account renews.
abstract final class WeeklyDataBudget {
  static const _amount = r'(\d{1,6}(?:\.\d{1,3})?)';
  static const _leadEn = r'^(?:(?:hey quick thing|im a bit lost here) )?';
  static const _leadAr = r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?';
  static const _label =
      r'(?:archives|backups|calls|video calls|updates|streaming|downloads)';
  static final _en = RegExp(
    _leadEn +
        r'(?:(?:our|my) (?:line|internet plan) has an? |(?:our |my )?weekly data cap is )' +
        _amount +
        r' decimal gb(?: (?:weekly|wekly) (?:quota|cap))?[.;] ' +
        '($_label) (?:use|used) $_amount gb and ($_label) (?:use|used) $_amount gb' +
        r',? (?:with no overlap in accounting|counted separately|with no double counting)[.;] ' +
        r'(?:how many gb remain|how much is left in gb)[?.]?$',
  );
  static final _ar = RegExp(
    _leadAr +
        r'(?:اشتراكنا حده |سقف اشتراكنا )' +
        _amount +
        r' غيغابايت عشري (?:بالأسبوع|بالاسبوع|أسبوعيا)[.;] ' +
        r'(ال[أا]رشيف|النسخ الاحتياطي|التحديثات) (?:استهلك )?' +
        _amount +
        r'(?: غيغابايت)? و(المكالمات|البث|التنزيل) (?:استهلك )?' +
        _amount +
        r'(?: غيغابايت)?[،,]? (?:ما في عد مزدوج|بدون عد مزدوج|بدون تداخل)[.;] ' +
        r'(?:قديش غيغابايت بيضل|كم غيغابايت يبقى)[.؟?]?$',
  );

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 400 || raw.contains('\n')) return null;
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F]'), '')
        .replaceAll('٫', '.')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
        });
    if (!arabic && !RegExp(r'\b(?:weekly|wekly)\b').hasMatch(t)) return null;
    final m = (arabic ? _ar : _en).firstMatch(t);
    if (m == null || m[2] == m[4]) return null;
    final cap = _milli(m[1]!);
    final used = _milli(m[3]!) + _milli(m[5]!);
    final result = _gb(cap > used ? cap - used : 0);
    final over = used > cap
        ? (arabic
              ? ' الاستهلاك تجاوز السقف بـ ${_gb(used - cap)} غيغابايت.'
              : ' Usage is ${_gb(used - cap)} GB over the cap.')
        : '';
    return arabic
        ? 'المتبقي: $result غيغابايت. من سقف ${_gb(cap)} غيغابايت، تم استخدام ${_gb(used)} غيغابايت من الفئتين بدون عد مزدوج.$over'
        : '$result GB remaining. The two non-overlapping totals use ${_gb(used)} GB out of the ${_gb(cap)} GB weekly cap.$over';
  }

  static int _milli(String value) {
    final parts = value.split('.');
    return int.parse(parts.first) * 1000 +
        (parts.length == 2 ? int.parse(parts.last.padRight(3, '0')) : 0);
  }

  static String _gb(int milli) {
    final part = (milli % 1000)
        .toString()
        .padLeft(3, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '${milli ~/ 1000}${part.isEmpty ? '' : '.$part'}';
  }
}
