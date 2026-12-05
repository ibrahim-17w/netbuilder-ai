import 'dart:convert';

/// One command already read in a troubleshooting case, with what it proved
/// and what the reader suggested next.
class DiagnosisCheck {
  final String command;
  final List<String> findings;
  final List<String> nextCommands;
  final String at;

  const DiagnosisCheck({
    required this.command,
    required this.findings,
    required this.nextCommands,
    this.at = '',
  });

  Map<String, dynamic> toJson() => {
    'command': command,
    'findings': findings,
    'nextCommands': nextCommands,
    'at': at,
  };

  factory DiagnosisCheck.fromJson(Map<String, dynamic> json) => DiagnosisCheck(
    command: (json['command'] ?? '').toString(),
    findings: _strings(json['findings']),
    nextCommands: _strings(json['nextCommands']),
    at: (json['at'] ?? '').toString(),
  );

  static List<String> _strings(Object? value) =>
      value is List ? [for (final item in value) '$item'] : const <String>[];
}

/// A persisted troubleshooting case: the evidence already read, so "I already
/// did that" advances to the next check instead of restarting at step one.
///
/// Only commands and findings are stored - no credentials, no configuration
/// bodies. The cap keeps a long case readable; the newest checks survive.
class DiagnosisCase {
  static const int maxChecks = 20;

  final List<DiagnosisCheck> checks;

  const DiagnosisCase({this.checks = const []});

  bool get isEmpty => checks.isEmpty;

  /// Commands already run in this case, newest last.
  List<String> get checkedCommands => [
    for (final check in checks)
      if (check.command.isNotEmpty) check.command,
  ];

  /// The first read-only command the last check proposed, or null when the
  /// case has no next step yet.
  String? get nextCommand {
    for (final check in checks.reversed) {
      for (final command in check.nextCommands) {
        if (command.trim().isNotEmpty) return command.trim();
      }
    }
    return null;
  }

  DiagnosisCase add(DiagnosisCheck check) {
    final next = [...checks, check];
    if (next.length > maxChecks) next.removeRange(0, next.length - maxChecks);
    return DiagnosisCase(checks: next);
  }

  Map<String, dynamic> toJson() => {
    'checks': [for (final check in checks) check.toJson()],
  };

  String encode() => jsonEncode(toJson());

  factory DiagnosisCase.fromJson(Map<String, dynamic> json) {
    final rows = json['checks'];
    if (rows is! List) return const DiagnosisCase();
    return DiagnosisCase(
      checks: [
        for (final row in rows)
          if (row is Map)
            DiagnosisCheck.fromJson(Map<String, dynamic>.from(row)),
      ],
    );
  }

  static DiagnosisCase decode(String raw) {
    if (raw.trim().isEmpty) return const DiagnosisCase();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const DiagnosisCase();
      return DiagnosisCase.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return const DiagnosisCase();
    }
  }
}
