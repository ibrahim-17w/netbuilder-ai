class CampusScopeClarifier {
  static const exactCampusBlock =
      'The campus requirements are kept, but this plan was not created.';

  /// The generic planner cannot establish ownership for this richer campus
  /// shape. Do not send the draft to repair or let generated defaults replace
  /// explicit mask, membership, or device-allocation constraints.
  static String? unsupportedExactCampus(String raw) {
    final text = normalize(raw).toLowerCase();
    if (!_build.hasMatch(text) ||
        !RegExp(r'\b(?:one|1) physical site\b').hasMatch(text) ||
        !text.contains('department') ||
        !text.contains('vlan') ||
        !text.contains('dhcp')) {
      return null;
    }
    final repeated = RegExp(
      r'\b(\d+|two|three|four|five|six) departments\b',
    ).firstMatch(text);
    final per = RegExp(
      r'\beach department has (\d+) (?:end )?(?:devices?|pcs?)\b',
    ).firstMatch(text);
    if (repeated != null && per != null && text.contains('.pkt')) {
      final groups =
          int.tryParse(repeated[1]!) ??
          const {
            'two': 2,
            'three': 3,
            'four': 4,
            'five': 5,
            'six': 6,
          }[repeated[1]!];
      final clients = int.tryParse(per[1]!);
      if (groups != null && clients != null && groups > 1 && clients > 0) {
        return '$exactCampusBlock At least $groups x $clients end devices are required, before infrastructure. The planner cannot yet prove this department-to-device and access-port allocation together with the requested VLANs and DHCP. No counts were reduced and the previous topology is unchanged.';
      }
    }
    final explicitVlans = RegExp(
      r'\bvlan\s+(\d+)[^\n]{0,85}\b(\d{1,3}(?:\.\d{1,3}){3}/\d{1,2})\b',
    ).allMatches(text).toList();
    final total = RegExp(r'\bexactly (\d+) devices\b').firstMatch(text);
    if (total == null ||
        explicitVlans.length < 2 ||
        !text.contains('per department') ||
        !text.contains('not separate sites') ||
        !text.contains('dhcp relay')) {
      return null;
    }
    final subnets = explicitVlans
        .map((m) => 'VLAN ${m[1]}: ${m[2]}')
        .join(', ');
    return '$exactCampusBlock I read ${total[1]} devices at one physical site, with logical departments and $subnets. The planner cannot yet prove the requested department-to-device/access-port mapping, exact subnet and transit allocation, and centralized DHCP relay together. It will not substitute subnet masks, turn quantity phrases into device names, or overwrite an existing plan.';
  }

  static bool genericRepair(String text) => RegExp(
    r'^(?:(?:please\s+)?fix(?:\s+(?:the\s+)?plan|\s+it)|repair(?:\s+(?:the\s+)?plan|\s+it))[.!?]*$',
    caseSensitive: false,
  ).hasMatch(text.trim());
  static const marker = 'Campus scope needs a choice.';
  static const markerAr = 'حدّد نطاق تصميم الحرم.';
  static final _build = RegExp(
    r'\b(build|design|create|make|plan)\b|صمّم|صمم|أنشئ|ابنِ|ابني|اعمل',
    caseSensitive: false,
  );
  static final _groups = RegExp(
    r'\b(departments?|sites?|branches)\b|أقسام|اقسام|مواقع|فروع',
    caseSensitive: false,
  );
  static final _devices = RegExp(
    r'(\d+)\s*(devices?|hosts?|pcs?|أجهزة|اجهزة|حاسوب)',
    caseSensitive: false,
  );
  static final _explicit = RegExp(
    r'\b(per|each|every|total|overall|across all)\b|لكل|إجمالي|اجمالي|المجموع|بالمجموع',
    caseSensitive: false,
  );
  static String normalize(String s) {
    const one = '٠١٢٣٤٥٦٧٨٩';
    const two = '۰۱۲۳۴۵۶۷۸۹';
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(one[i], '$i').replaceAll(two[i], '$i');
    }
    return s;
  }

  static String? count(String original) {
    final text = normalize(original);
    if (!_build.hasMatch(text) ||
        !_groups.hasMatch(text) ||
        _explicit.hasMatch(text)) {
      return null;
    }
    final matches = _devices.allMatches(text).toList();
    return matches.length == 1 ? matches.single.group(1) : null;
  }

  static bool vlanAmbiguous(String raw) {
    final value = normalize(raw);
    return _build.hasMatch(value) &&
        _groups.hasMatch(value) &&
        RegExp(r'\bvlans\b', caseSensitive: false).hasMatch(value) &&
        !RegExp(
          r'\b(separate|shared|dedicated|one vlan|same vlan|vlans?\s*\d+)\b|منفصلة|مشتركة|مخصصة',
          caseSensitive: false,
        ).hasMatch(value);
  }

  static String? chooseVlan(String original, String answer) {
    if (!vlanAmbiguous(original)) return null;
    final a = answer.trim();
    final per =
        a == 'Separate VLANs per group' || a == 'شبكة VLAN منفصلة لكل مجموعة';
    final shared = a == 'One shared VLAN' || a == 'شبكة VLAN واحدة مشتركة';
    if (!per && !shared) return null;
    final ar = RegExp(r'[\u0600-\u06ff]').hasMatch(original);
    return original.replaceFirst(
      RegExp(r'\bvlans\b', caseSensitive: false),
      per
          ? (ar ? 'شبكة VLAN منفصلة لكل مجموعة' : 'separate VLANs per group')
          : (ar ? 'شبكة VLAN واحدة مشتركة' : 'one shared VLAN'),
    );
  }

  static String? choose(String original, String answer) {
    final n = count(original);
    if (n == null) return null;
    final a = normalize(answer).toLowerCase().trim();
    final per = a == '$n per group' || a == '$n لكل مجموعة';
    final total = a == '$n total' || a == '$n بالمجموع';
    if (!per && !total) return null;
    final value = normalize(original);
    final m = _devices.firstMatch(value)!;
    final group = _groups.firstMatch(value)!.group(0)!;
    var singular = group.toLowerCase();
    if (singular == 'branches') {
      singular = 'branch';
    } else if (singular.endsWith('s')) {
      singular = singular.substring(0, singular.length - 1);
    }
    final arabic = RegExp(r'[\u0600-\u06ff]').hasMatch(original);
    final addition = arabic
        ? (per
              ? ' لكل ${switch (group) {
                  'مواقع' => 'موقع',
                  'فروع' => 'فرع',
                  _ => 'قسم',
                }}'
              : ' بالمجموع')
        : (per ? ' per $singular' : ' total');
    return value.replaceRange(m.end, m.end, addition);
  }
}
