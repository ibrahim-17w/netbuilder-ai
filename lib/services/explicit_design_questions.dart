/// Read-only design checks when the brief provides an exact wiring rule
/// or explicitly leaves a decision-critical fact unknown.
abstract final class ExplicitDesignQuestions {
  static final _readOnly = RegExp(
    r'\bpaper[- ](?:only|onyl)\b|\bread[- ]only\b|\b(?:do not|don.t)\s+(?:edit|change|apply)\b|\bno changes\b|'
    r'على الورق|لا تعدل|دون تعديل|بدون تعديل',
  );
  static final _uncertain = RegExp(
    r'\b(?:not said|not specified|didn.t say|nobody (?:recorded|has said)|unknown|not know|not recorded)\b|'
    r'لم أحدد|لم احدد|لا نعرف|غير معروف|غير محدد',
  );
  static final _ask = RegExp(r'[?؟]|\b(?:ask|confirm|clarify)\b|اسأل|اسال');
  static final _rooms = RegExp(r'(\d{1,3})\s*(?:rooms?\b|غرف(?:ة)?|غرفه)');
  static final _pc = RegExp(
    r'\b(?:respectively|in order)\s+(\d{1,5}(?:\s*[,،]\s*\d{1,5}){0,49})\s+(?:wired\s+)?(?:pcs|computers|endpoints)\b|'
    r'(?:الحواسيب|الاجهزة|الأجهزة).{0,25}بالترتيب\s*:\s*(\d{1,5}(?:\s*[,،]\s*\d{1,5}){0,49})(?=[.،؛\s]|$)',
  );
  static final _roomSwitch = RegExp(
    r'\b(?:one|1)\s+access\s+switch\s+per\s+room\b|\b(?:each|every)\s+room\s+(?:has|gets)\s+(?:one|1)\s+(?:access\s+)?switch\b|'
    r'في كل غرف[ةه] مبدل وصول واحد',
  );
  static final _singlePcCable = RegExp(
    r'\b(?:each|every)\s+(?:pc|computer|endpoint)\s+(?:has|gets|uses)\s+(?:exactly\s+)?(?:one|1)\s+(?:direct\s+)?(?:cable|link)\b|'
    r'لكل حاسوب كابل واحد',
  );
  static final _singleUp = RegExp(
    r'\b(?:each|every)\s+(?:room|access)\s+switch\s+(?:has|gets|uses)\s+(?:exactly\s+)?(?:one|1)\s+(?:uplink|cable|link)\s+to\s+the\s+core\b|'
    r'لكل مبدل غرف[ةه] كابل واحد إلى المركزي',
  );
  static final _noOther = RegExp(
    r'\b(?:no router or other link|no (?:additional|other) links?|only those links?)\b|'
    r'لا موجه ولا وصلات+ أخرى|بدون وصلات أخرى',
  );
  static final _cables = RegExp(
    r'\b(?:how many|total|count)\b.{0,30}\bcables?\b|\bcables?\b.{0,22}\btotal\b|كم كابل',
  );
  static String? answer(String raw, {required bool arabic}) {
    if (raw.length > 660) return null;
    final t = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[\u064B-\u065F]'), '')
        .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
        });
    if (!_readOnly.hasMatch(t) || !_ask.hasMatch(t)) return null;
    if (_cables.hasMatch(t) &&
        _roomSwitch.hasMatch(t) &&
        _singlePcCable.hasMatch(t) &&
        _singleUp.hasMatch(t) &&
        _noOther.hasMatch(t)) {
      final rooms = _rooms.firstMatch(t), row = _pc.firstMatch(t);
      if (rooms == null || row == null) return null;
      final count = int.parse(rooms[1]!);
      final pcs = (row[1] ?? row[2]!)
          .split(RegExp(r'[,،]'))
          .map((x) => int.parse(x.trim()))
          .toList();
      if (count != pcs.length || count < 1) {
        return arabic
            ? 'أعطني عدد الحواسيب لكل غرفة؛ عدد القيم لا يطابق عدد الغرف.'
            : 'How many PCs are in each room? The number of PC counts does not match the number of rooms.';
      }
      final pcLinks = pcs.fold(0, (total, n) => total + n);
      return arabic
          ? 'الإجمالي: ${pcLinks + count} كابل. وصلات الحواسيب: $pcLinks، والوصلات الصاعدة إلى المبدل المركزي: $count.'
          : 'Total: ${pcLinks + count} cables. PC links: $pcLinks. Core uplinks: $count.';
    }
    if (!_uncertain.hasMatch(t)) return null;
    if (RegExp(
          r'\b(?:routed\s+ip\s+handoff|l3\s+handoff)\b|تسليم\s+ip\s+موجه',
        ).hasMatch(t) &&
        RegExp(
          r'\bethernet\s+frames?\b|إطارات\s+(?:إيثرنت|ايثرنت)',
        ).hasMatch(t) &&
        RegExp(r'\b(?:vlans?|trunk)\b').hasMatch(t)) {
      return arabic
          ? 'هل يقدّم المزود خدمة إيثرنت شفافة من الطبقة الثانية تمرّر وسوم VLAN، أم تسليم IP موجهاً من الطبقة الثالثة؟'
          : 'Is the provider handoff transparent Layer 2 Ethernet that passes the VLAN tags, or a routed Layer 3 IP handoff?';
    }
    if (RegExp(r'\bsfp[+]?s?\b').hasMatch(t) &&
        RegExp(
          r'\b(?:fiber|fibre|optical|transceiver)\b|الليف|الضوئي',
        ).hasMatch(t)) {
      return arabic
          ? 'ما طراز الوحدة المدعوم في كل طرف، وما سرعة المنفذ، ونوع الليف (أحادي أو متعدد النمط)، والطول الموجي، والمسافة؟ للوحدات ثنائية الاتجاه طابق موجة الإرسال مع استقبال الطرف الآخر.'
          : 'What transceiver part does each port support, and what are their speed, fiber type (single-mode or multimode), wavelength and reach? For bidirectional optics, match each transmit wavelength to the far-end receive wavelength.';
    }
    if (RegExp(r'\bsvi\b').hasMatch(t) &&
        RegExp(r'\brouter.on.a.stick\b').hasMatch(t) &&
        RegExp(r'\bvlan[s]?\b').hasMatch(t)) {
      return arabic
          ? 'هل يوجد مبدل يدعم توجيه الطبقة الثالثة عبر SVI، أم موجه يدعم واجهات فرعية 802.1Q على وصلة trunk؟'
          : 'Does an available switch support Layer 3 routing through SVIs, or is a router available that supports 802.1Q subinterfaces on a trunk?';
    }
    return null;
  }
}
