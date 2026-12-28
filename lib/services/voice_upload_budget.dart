/// Concurrent voice demand in one direction. The input must explicitly say
/// the per-call upstream rate already includes overhead; no codec guesses.
abstract final class VoiceUploadBudget {
  static const _rate = r'(\d{1,5}(?:\.\d{1,3})?)';
  static const _count = r'(\d{1,4})';
  static const _en = r'^(?:(?:hey quick thing|im a bit lost here) )?';
  static const _ar = r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?';

  static final _enRateFirst = RegExp(
    _en +
        r'each (?:voice |voip )?call (?:uses|needs) ' +
        _rate +
        r' (?:kbps|kbit/s) (?:of upload|upstream) including overhead[.,;] ' +
        r'if ' +
        _count +
        r' calls? (?:overlap|ovrlap|run at once),? ' +
        r'(?:what upload rate should be reserved|how much upload do we need)' +
        r'(?:,? without summing the download direction)?[?.]?$',
  );
  static final _enCallsFirst = RegExp(
    _en +
        _count +
        r' (?:concurrent|simultaneous) (?:voice |voip )?calls? (?:at|each use) ' +
        _rate +
        r' (?:kbps|kbit/s) (?:upstream|upload)(?: each)?(?:,|\s)*' +
        r'(?:including overhead|overhead included)[.;,]? (?:what upload rate do we need|how much upstream bandwidth do we need)[?.]?$',
  );
  static final _arRateFirst = RegExp(
    _ar +
        r'كل مكالم[ةه] (?:بتستهلك|تستهلك|تحتاج) ' +
        _rate +
        r' كيلوبت (?:بالثانية|في الثانية) رفع (?:مع الترويسات|شامل الترويسات)[.،,] ' +
        r'(?:إذا|اذا) ' +
        _count +
        r' مكالمات (?:سوا|متزامنة)[،,]? ' +
        r'(?:قديش منخصص رفع|كم نحتاج للرفع)(?: بلا ما نضيف التنزيل)?[؟?.]?$',
  );
  static final _arCallsFirst = RegExp(
    _ar +
        _count +
        r' مكالمات (?:متزامنة|سوا)[،,]? كل (?:واحدة|مكالمة) (?:تستهلك|بتستهلك) ' +
        _rate +
        r' كيلوبت (?:بالثانية|في الثانية) رفع (?:مع الترويسات|شامل الترويسات)[.،,] ' +
        r'(?:كم نحتاج للرفع|قديش منخصص رفع)[؟?.]?$',
  );

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 400 ||
        raw.contains('\n') ||
        RegExp(r'(?:kBps|KBps|[kK]B/s)').hasMatch(raw)) {
      return null;
    }
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
        })
        .replaceAll('٫', '.')
        .replaceAll(RegExp(r'\s+'), ' ');
    final rateFirst = (arabic ? _arRateFirst : _enRateFirst).firstMatch(t);
    final m =
        rateFirst ?? (arabic ? _arCallsFirst : _enCallsFirst).firstMatch(t);
    if (m == null) return null;
    final rate = m[rateFirst != null ? 1 : 2]!;
    final count = int.parse(m[rateFirst != null ? 2 : 1]!);
    final parts = rate.split('.');
    final scaledRate =
        int.parse(parts.first) * 1000 +
        (parts.length == 2 ? int.parse(parts.last.padRight(3, '0')) : 0);
    if (scaledRate == 0) return null;
    final total = scaledRate * count;
    final fraction = (total % 1000)
        .toString()
        .padLeft(3, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    final result = '${total ~/ 1000}${fraction.isEmpty ? '' : '.$fraction'}';
    return arabic
        ? 'الرفع المطلوب: $result كيلوبت بالثانية. $count × $rate كيلوبت بالثانية لكل مكالمة. الترويسات محسوبة، ولا نضيف حركة التنزيل.'
        : 'Reserve $result kbps upstream. $count × $rate kbps per call. Overhead is already included; downstream traffic is not added.';
  }
}
