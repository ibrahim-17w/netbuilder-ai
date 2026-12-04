import 'dart:convert';

import '../pkt_analysis_chat.dart';
import 'pkt_edit_request_parser.dart';
import 'pkt_goal_recipes.dart';

/// Splits multi-intent `.pkt` requests (`;`, newlines, `, and `, or
/// `and`/`then` followed by an edit, goal, or question verb) into individual
/// clauses and combines their fixes and inline diagnostics into one atomic
/// [PktAnalysisReply].
class PktCompoundRequest {
  const PktCompoundRequest._();

  static final RegExp _splitRe = RegExp(
    r'\s*;\s*|\r?\n+|\s*,\s*and\s+(?=[a-z])|'
    r'\s+(?:and|then)\s+(?=(?:set|change|modify|update|add|remove|delete|'
    r'rename|connect|disconnect|enable|disable|configure|fix|make|give|put|'
    r'switch|turn|no\s+shut(?:down)?|shut(?:down)?|show|list|what|why|can|'
    r'explain|check|verify|compare|tell\s+me)\b)',
    caseSensitive: false,
  );

  static bool looksCompound(String raw) => _splitClauses(raw).length >= 2;

  static List<String> _splitClauses(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];
    final parts = trimmed
        .split(_splitRe)
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    return parts;
  }

  static PktAnalysisReply? tryHandle(
    String rawQuestion,
    Map<String, dynamic> analysis, {
    List<String> planIssueLines = const [],
    Map<String, dynamic>? previousAnalysis,
  }) {
    final clauses = _splitClauses(rawQuestion);
    if (clauses.length < 2) return null;

    final mergedFixes = <Map<String, dynamic>>[];
    final seenFixJson = <String>{};
    final fixPreviews = <String>[];
    final fixSummaries = <String>[];
    final qaSections = <String>[];
    final clarifications = <String>[];
    var handledClauses = 0;

    void addFixes(List<Map<String, dynamic>> items) {
      for (final f in items) {
        final key = jsonEncode(f);
        if (seenFixJson.add(key)) {
          mergedFixes.add(f);
        }
      }
    }

    for (final clause in clauses) {
      final goal = PktGoalRecipes.plan(clause, analysis);
      if (goal != null) {
        if (goal.fixes.isNotEmpty) {
          handledClauses++;
          addFixes(goal.fixes);
          if (goal.preview.trim().isNotEmpty) {
            fixPreviews.add(goal.preview.trim());
          }
          if (goal.summary.trim().isNotEmpty) {
            fixSummaries.add(goal.summary.trim());
          }
          continue;
        }
        if ((goal.clarificationQuestion ?? '').trim().isNotEmpty) {
          handledClauses++;
          clarifications.add(goal.clarificationQuestion!.trim());
          continue;
        }
      }

      final edit = PktEditRequestParser.parse(clause, analysis);
      if (edit != null && edit.fixes.isNotEmpty) {
        handledClauses++;
        addFixes(edit.fixes);
        if (edit.preview.trim().isNotEmpty) {
          fixPreviews.add(edit.preview.trim());
        }
        if (edit.summary.trim().isNotEmpty) {
          fixSummaries.add(edit.summary.trim());
        }
        continue;
      }

      final sub = PktAnalysisChat.answer(
        clause,
        analysis,
        planIssueLines: planIssueLines,
        previousAnalysis: previousAnalysis,
        allowCompound: false,
      );
      if (sub != null) {
        handledClauses++;
        if (sub.fixes.isNotEmpty) {
          addFixes(sub.fixes);
          if (sub.actionSummary.trim().isNotEmpty) {
            fixSummaries.add(sub.actionSummary.trim());
          }
          fixPreviews.add(
            '- ${sub.actionSummary.isNotEmpty ? sub.actionSummary : clause}',
          );
        } else if (sub.text.trim().isNotEmpty) {
          qaSections.add(sub.text.trim());
        }
      }
    }

    if (handledClauses < 2) return null;

    final fileName = '${analysis['name'] ?? 'capture.pkt'}';
    final b = StringBuffer();

    if (mergedFixes.isNotEmpty) {
      b
        ..writeln(
          'I combined ${mergedFixes.length} change(s) into a single update '
          'plan for a new copy of `$fileName`:',
        )
        ..writeln()
        ..writeln(fixPreviews.join('\n'))
        ..writeln()
        ..writeln(
          'Review the combined changes and approve **Create fixed copy** '
          'below. The original save stays untouched.',
        );
    }

    if (clarifications.isNotEmpty) {
      if (b.isNotEmpty) b.writeln();
      b.writeln(clarifications.join('\n\n'));
    }

    if (qaSections.isNotEmpty) {
      if (b.isNotEmpty) {
        b
          ..writeln()
          ..writeln('---')
          ..writeln();
      }
      b.writeln(qaSections.join('\n\n'));
    }

    final summary = fixSummaries.isEmpty
        ? ''
        : fixSummaries.length == 1
        ? fixSummaries.first
        : 'Apply ${mergedFixes.length} combined edit(s) to $fileName';

    return PktAnalysisReply(
      b.toString().trimRight(),
      actionSummary: summary,
      fixes: mergedFixes,
      path: mergedFixes.isEmpty ? '' : '${analysis['path'] ?? ''}',
      name: mergedFixes.isEmpty ? '' : fileName,
    );
  }
}
