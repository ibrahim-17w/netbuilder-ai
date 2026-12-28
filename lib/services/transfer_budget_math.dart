/// Read-only traffic arithmetic on explicitly stated rates and units.
/// Never infers payload overhead or uses a nominal rate as measured evidence.
abstract final class TransferBudgetMath {
  static const _amount = r'(\d{1,6})';
  static const _enStart = r'^(?:(?:hey quick thing|im a bit lost here) )?';
  static const _arStart = r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?';
  static final _diskEn = RegExp(
    _enStart +
        r'two (?:independent |simultaneous )?(?:copy jobs|transfers) (?:can send|send) ' +
        _amount +
        r' and ' +
        _amount +
        r' (?:decimal )?megabytes per second[;,.] (?:their|the) shared (?:disk|drive) (?:accepts at most|can write) ' +
        _amount +
        r' megabytes per second (?:combined|combinned|total)[.;] ' +
        r'how many megabytes (?:reach disk|are written) in ' +
        _amount +
        r' seconds?[.?!]?$',
  );
  static final _diskAr = RegExp(
    _arStart +
        r'شغل نسخ [أا]ول بيبعت ' +
        _amount +
        r' و(?:التاني|التاتي|الثاني) ' +
        _amount +
        r' ميغابايت بالثانية[.،] القرص المشترك حده ' +
        _amount +
        r'(?: ميغابايت بالثانية)?[.،] ' +
        r'قديش ميغابايت بتوصل للقرص خلال ' +
        _amount +
        r' ثانية[.؟?]?$',
  );
  static final _frameEn = RegExp(
    _enStart +
        r'(?:a|the) link (?:sends|transmits) ' +
        _amount +
        r' frames per second and (?:incurs|adds) ' +
        _amount +
        r' (?:counted )?(?:overhead|overhed) bytes per frame[.;] ' +
        r'(?:(?:with no additional overhead and no payload in the answer, )?' +
        r'how many overhead bytes per second|what is the overhead alone in bytes per second)[.?!]?$',
  );
  static final _frameAr = RegExp(
    _arStart +
        r'الوصلة عم تبعت ' +
        _amount +
        r' [إا]طار بالثاني[ةه] وكل [إا]طار فيه ' +
        _amount +
        r' بايت زيادة محسوبة[.،] قديش بايت بالثاني[ةه] للترويسات لحالها[.؟?]?$',
  );
  static final _queueEn = RegExp(
    _enStart +
        r'(?:a|the) (?:queue|que) (?:measures|holds) ' +
        _amount +
        r' (?:decimal )?megabytes[.;] (?:new traffic continues|traffic arrives) at ' +
        _amount +
        r' megabytes per second while the link (?:can drain|serves) ' +
        _amount +
        r' megabytes per second[.;] ' +
        r'(?:in how many seconds does the existing queue empty with unchanged rates|how long until the queue empties if rates stay constant)[.?!]?$',
  );
  static final _queueAr = RegExp(
    _arStart +
        r'صف انت[ظض]ار فيه ' +
        _amount +
        r' ميغابايت عشري[.،] حركة جديدة داخلة ' +
        _amount +
        r' ميغابايت بالثانية والوصلة بتصرف ' +
        _amount +
        r'(?: ميغابايت بالثانية)?[.،] بعد قديش ثانية بيصير الصف فاضي بهالسرعات[.؟?]?$',
  );

  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 400 || raw.contains('\n')) return null;
    final t = raw
        .trim()
        // Keep the uppercase B meaningful: Mb/s is not an accepted alias.
        .replaceAll(RegExp(r'\bMB/s\b'), '~megabytes per second~')
        .replaceAll(RegExp(r'\bMB\b'), '~megabytes~')
        .toLowerCase()
        .replaceAll('~', '')
        .replaceAll(RegExp(r'[\u064B-\u065F]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
        });
    final disk = (arabic ? _diskAr : _diskEn).firstMatch(t);
    if (disk != null) {
      final first = _read(disk, 1), second = _read(disk, 2);
      final cap = _read(disk, 3), seconds = _read(disk, 4);
      final sum = first + second;
      final rate = sum < cap ? sum : cap;
      final total = rate * seconds;
      return arabic
          ? 'يصل للقرص: $total ميغابايت. مجموع النسخ $sum ميغابايت بالثانية، وحد القرص المشترك $cap. نستخدم الأقل: $rate × $seconds.'
          : '$total MB reach disk. The jobs offer $sum MB/s and the shared disk accepts $cap MB/s. Use the lower rate: $rate MB/s × $seconds seconds.';
    }
    final frame = (arabic ? _frameAr : _frameEn).firstMatch(t);
    if (frame != null) {
      final frames = _read(frame, 1),
          bytes = _read(frame, 2),
          total = frames * bytes;
      return arabic
          ? 'الترويسات: $total بايت بالثانية. $frames إطار بالثانية × $bytes بايت لكل إطار، بدون الحمولة أو أي زيادة غير مذكورة.'
          : '$total overhead bytes per second. $frames frames per second × $bytes overhead bytes per frame; payload is excluded and no unstated overhead is added.';
    }
    final queue = (arabic ? _queueAr : _queueEn).firstMatch(t);
    if (queue == null) return null;
    final initial = _read(queue, 1),
        incoming = _read(queue, 2),
        outgoing = _read(queue, 3);
    final net = outgoing - incoming;
    if (initial == 0) {
      return arabic
          ? 'الصف بيفضى خلال 0 ثانية. هو فاضي أصلاً عند بدء القياس.'
          : 'The queue empties in 0 seconds. It is already empty at the start of the measurement.';
    }
    if (net <= 0) {
      return arabic
          ? 'الصف ما بيفضى بهالسرعات. التصريف $outgoing ميغابايت بالثانية، والوارد $incoming، فما في تصريف صافٍ موجب.'
          : 'The queue does not empty at these rates. Drain $outgoing MB/s minus arrivals $incoming MB/s is not positive.';
    }
    final divisor = initial.gcd(net);
    final numerator = initial ~/ divisor, denominator = net ~/ divisor;
    final seconds = denominator == 1 ? '$numerator' : '$numerator/$denominator';
    return arabic
        ? 'الصف بيفضى خلال $seconds ثانية. التصريف الصافي: $outgoing ناقص $incoming = $net ميغابايت بالثانية؛ منقسم $initial ميغابايت عليه.'
        : 'The queue empties in $seconds seconds. The net drain is $outgoing − $incoming = $net MB/s, so divide the existing $initial MB by that rate.';
  }

  static int _read(RegExpMatch m, int group) => int.parse(m[group]!);
}
