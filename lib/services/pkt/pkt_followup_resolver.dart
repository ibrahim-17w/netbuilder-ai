/// Result of resolving pronouns ("it", "its", "that router") and repeat
/// follow-ups ("do the same on SW2 and SW3", "the rest of the PCs too")
/// against an active `.pkt` capture snapshot and prior turn memory.
class PktFollowupResolution {
  final String resolvedPrompt;
  final String? targetDevice;
  final bool appliedFollowup;

  const PktFollowupResolution({
    required this.resolvedPrompt,
    this.targetDevice,
    this.appliedFollowup = false,
  });
}

/// Resolves multi-turn references in `.pkt` follow-up questions and edits.
class PktFollowupResolver {
  const PktFollowupResolver._();

  static final RegExp _repeatSameRe = RegExp(
    r'^(?:and\s+)?(?:do\s+(?:the\s+)?same|same\s+(?:thing)?|apply\s+(?:that|this|the\s+same)|also(?:\s+do\s+(?:that|this|it))?)\s+(?:on|for|to)\s+(.+?)\s*[.!?]*$',
    caseSensitive: false,
  );

  static final RegExp _restOfRoleSuffixRe = RegExp(
    r'^(?:(?:do\s+(?:the\s+)?same|apply\s+(?:that|this)|also)\s+(?:on|for|to)\s+|for\s+|to\s+|on\s+|and\s+)?(?:the\s+)?rest\s+of\s+(?:the\s+)?(pcs?|hosts?|laptops?|routers?|switches?|servers?)(?:\s+(?:too|as\s+well))?\s*[.!?\s]*$',
    caseSensitive: false,
  );

  static final RegExp _alsoTargetTooRe = RegExp(
    r'^(?:and\s+|also\s+)?([A-Za-z0-9_.\-,\s]+?)\s+(?:too|as\s+well)\s*[.!?]*$',
    caseSensitive: false,
  );

  static PktFollowupResolution resolve(
    String rawPrompt,
    Map<String, dynamic> analysis, {
    String lastDevice = '',
    String lastEditPrompt = '',
  }) {
    final trimmed = rawPrompt.trim();
    if (trimmed.isEmpty) {
      return PktFollowupResolution(resolvedPrompt: rawPrompt);
    }

    final devices = <Map<String, String>>[
      for (final raw in (analysis['devices'] as List?) ?? const [])
        if (raw is Map && '${raw['name'] ?? ''}'.trim().isNotEmpty)
          {
            'name': '${raw['name']}'.trim(),
            'type': '${raw['type'] ?? ''}'.trim().toLowerCase(),
          },
    ];
    if (devices.isEmpty) {
      return PktFollowupResolution(resolvedPrompt: rawPrompt);
    }

    final knownByLower = {
      for (final d in devices) d['name']!.toLowerCase(): d['name']!,
    };
    final explicitInPrompt = _mentionedDevices(trimmed, devices);
    final lastCanonical = knownByLower[lastDevice.trim().toLowerCase()];

    // 1. Repeat/follow-up edits ("do the same on SW2 and SW3", "the rest of the PCs too").
    if (lastEditPrompt.trim().isNotEmpty) {
      final expanded = _resolveRepeatFollowup(
        trimmed,
        devices: devices,
        lastCanonical: lastCanonical,
        lastEditPrompt: lastEditPrompt.trim(),
      );
      if (expanded != null) {
        return expanded;
      }
    }

    // 2. Pronoun & role-noun resolution ("its Gi0/1", "on it", "that switch").
    final anchor = explicitInPrompt.isNotEmpty
        ? explicitInPrompt.first
        : lastCanonical;
    var updated = trimmed;
    var resolvedTarget = anchor;
    var changed = false;

    // Possessive "its" -> "<Device>"
    final itsTarget = anchor;
    if (itsTarget != null &&
        RegExp(r'\bits\b', caseSensitive: false).hasMatch(updated)) {
      updated = updated.replaceAll(
        RegExp(r'\bits\b', caseSensitive: false),
        itsTarget,
      );
      resolvedTarget = itsTarget;
      changed = true;
    }

    // Role demonstratives ("that router", "this switch", "the server", "that device")
    const rolePatterns = <String, List<String>>{
      'router': ['router'],
      'switch': ['switch'],
      'server': ['server'],
      'pc': ['pc', 'laptop', 'host', 'end-device'],
      'device': ['router', 'switch', 'server', 'pc', 'laptop', 'firewall'],
    };

    for (final entry in rolePatterns.entries) {
      final word = entry.key;
      final roles = entry.value;
      final pat = word == 'pc'
          ? RegExp(
              r'\b(?:that|this|the)\s+(?:pc|host|laptop)\b',
              caseSensitive: false,
            )
          : RegExp(
              r'\b(?:that|this|the)\s+' + word + r'\b',
              caseSensitive: false,
            );
      if (!pat.hasMatch(updated)) continue;
      final candidate = _resolveRoleCandidate(
        roles,
        devices: devices,
        anchor: anchor,
      );
      if (candidate != null) {
        updated = updated.replaceAll(pat, candidate);
        resolvedTarget = candidate;
        changed = true;
      }
    }

    // Prepositional / trailing "on it", "to it", "for it", "of it"
    if (anchor != null &&
        RegExp(
          r'\b(?:on|for|to|of|from)\s+it\b',
          caseSensitive: false,
        ).hasMatch(updated)) {
      updated = updated.replaceAllMapped(
        RegExp(r'\b(on|for|to|of|from)\s+it\b', caseSensitive: false),
        (m) => '${m.group(1)} $anchor',
      );
      resolvedTarget = anchor;
      changed = true;
    } else if (anchor != null &&
        RegExp(
          r'^(?:enable|disable|check|show|inspect|fix|reboot|shut(?:\s+down)?|no\s+shut(?:down)?)\s+it\b',
          caseSensitive: false,
        ).hasMatch(updated)) {
      updated = updated.replaceAllMapped(
        RegExp(r'\bit\b', caseSensitive: false),
        (_) => anchor,
      );
      resolvedTarget = anchor;
      changed = true;
    }

    return PktFollowupResolution(
      resolvedPrompt: changed ? updated : rawPrompt,
      targetDevice: resolvedTarget,
      appliedFollowup: changed,
    );
  }

  /// Identifies the primary known capture device explicitly named in [text].
  static String? detectPrimaryDevice(
    String text,
    Map<String, dynamic> analysis,
  ) {
    final devices = <Map<String, String>>[
      for (final raw in (analysis['devices'] as List?) ?? const [])
        if (raw is Map && '${raw['name'] ?? ''}'.trim().isNotEmpty)
          {
            'name': '${raw['name']}'.trim(),
            'type': '${raw['type'] ?? ''}'.trim().toLowerCase(),
          },
    ];
    final found = _mentionedDevices(text, devices);
    return found.isEmpty ? null : found.first;
  }

  static PktFollowupResolution? _resolveRepeatFollowup(
    String prompt, {
    required List<Map<String, String>> devices,
    required String? lastCanonical,
    required String lastEditPrompt,
  }) {
    final prevDevices = _mentionedDevices(lastEditPrompt, devices);
    final sourceDevice = prevDevices.isNotEmpty
        ? prevDevices.first
        : lastCanonical;
    if (sourceDevice == null) return null;

    var targets = <String>[];
    final restMatch = _restOfRoleSuffixRe.firstMatch(prompt);
    if (restMatch != null) {
      final rawRole = restMatch.group(1)!.toLowerCase();
      final roleMatches = _devicesMatchingRoleWord(rawRole, devices);
      final alreadyUsed = {
        for (final d in prevDevices) d.toLowerCase(),
        sourceDevice.toLowerCase(),
      };
      targets = [
        for (final d in roleMatches)
          if (!alreadyUsed.contains(d.toLowerCase())) d,
      ];
    } else {
      final sameMatch = _repeatSameRe.firstMatch(prompt);
      if (sameMatch != null) {
        final tail = sameMatch.group(1)!;
        final tailRest = _restOfRoleSuffixRe.firstMatch(tail);
        if (tailRest != null) {
          final roleMatches = _devicesMatchingRoleWord(
            tailRest.group(1)!.toLowerCase(),
            devices,
          );
          final alreadyUsed = {
            for (final d in prevDevices) d.toLowerCase(),
            sourceDevice.toLowerCase(),
          };
          targets = [
            for (final d in roleMatches)
              if (!alreadyUsed.contains(d.toLowerCase())) d,
          ];
        } else {
          targets = _mentionedDevices(tail, devices);
        }
      } else {
        final tooMatch = _alsoTargetTooRe.firstMatch(prompt);
        if (tooMatch != null) {
          targets = _mentionedDevices(tooMatch.group(1)!, devices);
        }
      }
    }

    if (targets.isEmpty) return null;

    final firstClause = lastEditPrompt.split(';').first.trim();
    final clauseSource = _mentionedDevices(firstClause, devices);
    final replaceToken = clauseSource.isNotEmpty
        ? clauseSource.first
        : sourceDevice;

    final clauses = <String>[];
    final replaceRe = RegExp(
      '\\b${RegExp.escape(replaceToken)}\\b',
      caseSensitive: false,
    );
    for (final target in targets) {
      if (replaceRe.hasMatch(firstClause)) {
        clauses.add(firstClause.replaceAll(replaceRe, target));
      } else {
        clauses.add('$firstClause on $target');
      }
    }
    return PktFollowupResolution(
      resolvedPrompt: clauses.join('; '),
      targetDevice: targets.last,
      appliedFollowup: true,
    );
  }

  static List<String> _devicesMatchingRoleWord(
    String word,
    List<Map<String, String>> devices,
  ) {
    final w = word.toLowerCase();
    final wantTypes =
        w.startsWith('pc') || w.startsWith('host') || w.startsWith('laptop')
        ? const {'pc', 'laptop'}
        : w.startsWith('switch')
        ? const {'switch'}
        : w.startsWith('router')
        ? const {'router'}
        : w.startsWith('server')
        ? const {'server'}
        : const <String>{};
    return [
      for (final d in devices)
        if (wantTypes.contains(d['type'])) d['name']!,
    ];
  }

  static String? _resolveRoleCandidate(
    List<String> roles, {
    required List<Map<String, String>> devices,
    required String? anchor,
  }) {
    if (anchor != null) {
      final anchorRow = devices.cast<Map<String, String>?>().firstWhere(
        (d) => d!['name']!.toLowerCase() == anchor.toLowerCase(),
        orElse: () => null,
      );
      if (anchorRow != null && roles.contains(anchorRow['type'])) {
        return anchorRow['name'];
      }
    }
    final matching = [
      for (final d in devices)
        if (roles.contains(d['type'])) d['name']!,
    ];
    if (matching.length == 1) return matching.single;
    return null;
  }

  static List<String> _mentionedDevices(
    String text,
    List<Map<String, String>> devices,
  ) {
    final hits = <({int start, String name})>[];
    for (final d in devices) {
      final name = d['name']!;
      final m = RegExp(
        '(?<![A-Za-z0-9_-])${RegExp.escape(name)}(?![A-Za-z0-9_-])',
        caseSensitive: false,
      ).firstMatch(text);
      if (m != null) {
        hits.add((start: m.start, name: name));
      }
    }
    hits.sort((a, b) => a.start.compareTo(b.start));
    return [for (final h in hits) h.name];
  }
}
