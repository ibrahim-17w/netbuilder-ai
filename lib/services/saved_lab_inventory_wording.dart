/// Resolves read-only beginner wording against the open capture. Returns only
/// existing report intents; never emits an edit or starts a network operation.
class SavedLabInventoryWording {
  static final _diacritics = RegExp(r'[\u064b-\u065f\u0670\u0640]');
  static final _aleph = RegExp(r'[أإآ]');
  static final _writeOrCompound = RegExp(
    r'\b(?:add|set|remove|delete|rename|move|replace|change|modify|configure|enable|disable|connect|disconnect|build|assign|repair|fix|create|export|save\s+as)\b|(?:^|\s)(?:اضف|ضيف|احذف|عدل|فعّل|فعل(?:\s|$)|عطل|بدل|غيرلي|وصللي|انقل|انشئ|اعمللي|سميلي|صلح)|[;\n]',
  );
  static String? missingDevice(String raw, Iterable<String> names) {
    final s = raw
        .toLowerCase()
        .replaceAll(_diacritics, '')
        .replaceAll(_aleph, 'ا');
    if (_writeOrCompound.hasMatch(s) ||
        !RegExp(
          r'^\s*(?:(?:please\s+)?(?:show|list|what|which|can you show|can i see)\b|(?:اعرض|فرجيني|شو|وين))',
        ).hasMatch(s) ||
        !RegExp(
          r'\b(?:switchports?|ports?|cables?|routes?|services?|ips?|vlans?|addresses|interfaces?)\b|(?:التوصيلات|عناوين|الخدمات)',
        ).hasMatch(s)) {
      return null;
    }
    final known = names.map((n) => n.toLowerCase().trim()).toSet();
    for (final m in RegExp(
      r'\b(?:pc|sw|srv|router|switch|server|r)[-_]?\d+\b',
      caseSensitive: false,
    ).allMatches(raw)) {
      final reference = m[0]!;
      if (!known.contains(reference.toLowerCase())) return reference;
    }
    return null;
  }

  static (String, String)? pair(String raw, Iterable<String> names) {
    if (raw.length > 220) return null;
    final q = raw
        .toLowerCase()
        .replaceAll(_diacritics, '')
        .replaceAll(_aleph, 'ا');
    if (_writeOrCompound.hasMatch(q) ||
        RegExp(
          r'^\s*(?:how to|how do i|what if|كيف بدي|شو يعني)',
        ).hasMatch(q) ||
        !RegExp(
          r'\b(?:ping|reach(?:able)?|talk to|see.*on (?:the|this) (?:saved )?network)\b|(?:يوصل|بيوصل|متصل)',
        ).hasMatch(q)) {
      return null;
    }
    final matches = <(int, String)>[];
    for (final label in names) {
      if (matches.any((x) => x.$2.toLowerCase() == label.toLowerCase()) ||
          label.trim().isEmpty) {
        continue;
      }
      final found = RegExp(
        '(?<![a-z0-9_.-])${RegExp.escape(label.toLowerCase())}(?![a-z0-9_.-])',
      ).firstMatch(q);
      if (found != null) matches.add((found.start, label));
    }
    if (matches.length != 2) return null;
    matches.sort((a, b) => a.$1.compareTo(b.$1));
    return (matches[0].$2, matches[1].$2);
  }

  static String? resolve(String raw, Iterable<String> deviceNames) {
    if (raw.length > 220) return null;
    var s = raw
        .toLowerCase()
        .replaceAll(_diacritics, '')
        .replaceAll(_aleph, 'ا')
        .replaceAll('’', "'")
        .trim();
    // Strip only unambiguous past/passive uses before testing for edit verbs.
    final actionText = s.replaceAll(
      RegExp(
        r"\b(?:manually set ip|(?:are|is|did you) set to automatic|(?:server|it) set up to provide|(?:did we|have we) set up|did my exported copy change|uplink port on [a-z0-9_-]+ set to|which services did we enable)\b",
      ),
      ' ',
    );
    if (s.isEmpty ||
        _writeOrCompound.hasMatch(actionText) ||
        RegExp(
          r'\b(?:how (?:do|can|would) i|how to|what if|should i)\b|(?:كيف بدي|كيف فيني|شلون بدي)',
        ).hasMatch(s)) {
      return null;
    }
    const typo = {
      'devcies': 'devices',
      'cabls': 'cables',
      'adress': 'address',
      'detials': 'details',
      'pign': 'ping',
      'chagned': 'changed',
      'trnuk': 'trunk',
      'automtic': 'automatic',
      'vlnas': 'vlans',
    };
    s = s.replaceAllMapped(RegExp(r'[a-z]+'), (m) => typo[m[0]!] ?? m[0]!);
    bool has(String pattern) => RegExp(pattern).hasMatch(s);
    final mentioned = deviceNames
        .where(
          (name) =>
              name.isNotEmpty &&
              RegExp(
                '(?<![a-z0-9_-])${RegExp.escape(name.toLowerCase())}(?![a-z0-9_-])',
              ).hasMatch(s),
        )
        .toList();
    final missing = RegExp(
      r'\b(?:pc|sw|srv|router|switch|server|r)\s*[-_]?\d+\b',
    ).allMatches(s).any((m) => !mentioned.any((n) => n.toLowerCase() == m[0]));
    if (missing || mentioned.length > 1) return null;
    final suffix = mentioned.isEmpty ? '' : ' ${mentioned.single}';
    if (has(
      r'what changed|what did we change|what.s changed|different from|difference from|this copy different|compare.*(?:versions|copies|last save)|(?:exported copy|the copy).*change.*since|(?:تغير|فرق|قارن).*(?:نسخ|save)',
    )) {
      return 'what changed';
    }
    if (has(
      r'(?:actually|really|real|live).*(?:send|sent|ping|packet|repli|tested|run)|(?:send|sent|ping|packets?|tested|tracer).*(?:actually|real|guess|live)|بعتت باكيت|من الملف ولا|(?:ping|الفحص).*(?:حقيقي|تقدير)',
    )) {
      return 'what can this scan prove';
    }
    if (has(
      r'^(?:what (?:is|are)|explain|define|شو يعني|ما هو)\s+(?:(?:an?|the)\s+)?(?:a trunk|trunks?\b|vlans?\b|dhcp\b|dns\b)',
    )) {
      return null;
    }
    if (has(
      r'\btrunk\s+ports?\b|(?:ports?|holes|plugs?).*(?:trunks?\b|more than one vlan)|uplink port.*set to|منافذ?.*ترنك|(?:trunk|ترنك).*(?:sw\d|switch|سويتش)',
    )) {
      return 'show trunk ports$suffix';
    }
    if (has(
      r'(?:which|who|what|\bis\b).*?(?:dhcp|automatic|fixed addresses|manually set|without typing)|(?:عنوان|عناوين).*?(?:تلقائي|ثابت)|(?:ip|عنوان).*لحاله',
    )) {
      return 'which pcs use dhcp$suffix';
    }
    if (has(
      r'(?:(?:server.{0,25})?(?:services?|الخدمات).*(?:enable|\bon\b|مفعل|المفعل)|server.{0,25}(?:offer|set up to provide)|turned on on the server|list the server.{0,4} services|شو شغال.*سيرفر)',
    )) {
      return 'show services$suffix';
    }
    if (has(
      r'\bvlans\b|\bvlan (?:ids?|numbers?)\b|groups.*already defined.*switch|شبكات افتراضي|ارقام الفيلان',
    )) {
      if (!has(
        r'how many|which|list|what|number|show|اعرض|اي شبكات|ارقام|موجود',
      )) {
        return null;
      }
      return 'show vlans$suffix';
    }
    if (has(
          r'\b(?:addresses|address|numbers assigned|ips)\b|عناوين|عنوان|الاي بي',
        ) &&
        (mentioned.isNotEmpty ||
            has(
              r'\b(?:ips|ip|computer|computers|box|device|devices|each pc|lab|file)\b|(?:عناوين|فرجيني)',
            ))) {
      return 'show ips$suffix';
    }
    if (mentioned.isNotEmpty &&
        has(
          r'details|what.*(?:know about|on |written down)|settings|احكيلي عن|اعدادات',
        )) {
      return 'describe$suffix';
    }
    if (has(
      r'plugged into|wired together|plugs into|list of cables|wires go|(?:show|list|where).*cables|(?:which boxes|what.s).*connected|list the wires|موصول بشو|التوصيلات|توصيلات|وين ال cables',
    )) {
      return 'show links$suffix';
    }
    if (mentioned.isEmpty &&
        has(
          r'\bequipment\b|\blist the boxes\b|\bdevices\b.*(?:file|here|altogether)|machines.*(?:put|lab)|كم (?:جهاز|device)|(?:الاجهزه|الاجهزة).*الملف',
        )) {
      return 'list devices';
    }
    return null;
  }
}
