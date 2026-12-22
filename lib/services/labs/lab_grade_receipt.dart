import '../lab_objectives.dart';
import 'lab_grading.dart';
import 'lab_evidence_freshness.dart';

/// An allowlisted summary, not a redacted copy of a submission or answer key.
/// Names, paths, free-form objective text and observed configs never enter it.
class LabGradeReceipt {
  final bool fileEvidence;
  final LabEvidenceBinding? fileBinding;
  final String? revision;
  final String? artifactHash;
  final int? rubricVersion;
  final DateTime? gradedAt;
  final List<({LabObjectiveStatus status, int points})> rows;

  const LabGradeReceipt._({
    required this.fileEvidence,
    this.fileBinding,
    this.revision,
    this.artifactHash,
    this.rubricVersion,
    this.gradedAt,
    required this.rows,
  });

  factory LabGradeReceipt.forFile(LabGrade grade, {String? lastExaminedHash}) =>
      LabGradeReceipt._(
        fileEvidence: true,
        fileBinding: LabEvidenceBinding.forFile(
          grade.fileHash,
          lastExaminedHash,
        ),
        artifactHash: RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(grade.fileHash)
            ? grade.fileHash.toLowerCase()
            : null,
        rubricVersion: grade.rubricVersion,
        gradedAt: DateTime.tryParse(grade.gradedAt)?.toUtc(),
        rows: List.unmodifiable(
          grade.results.map((row) => (status: row.status, points: row.points)),
        ),
      );

  factory LabGradeReceipt.forPlan(
    String revision,
    List<LabCheckResult> results, {
    DateTime? at,
  }) => LabGradeReceipt._(
    fileEvidence: false,
    revision: RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(revision)
        ? revision.toLowerCase()
        : null,
    gradedAt: (at ?? DateTime.now()).toUtc(),
    rows: List.unmodifiable(
      results.map(
        (row) => (
          status: row.passed
              ? LabObjectiveStatus.passed
              : LabObjectiveStatus.failed,
          points: 1,
        ),
      ),
    ),
  );

  int _count(LabObjectiveStatus status) =>
      rows.where((row) => row.status == status).length;

  int _points(LabObjectiveStatus status) => rows
      .where((row) => row.status == status)
      .fold<int>(0, (sum, row) => sum + row.points);

  String toPrintableHtml({bool arabic = false}) {
    String t(String en, String ar) => arabic ? ar : en;
    String status(LabObjectiveStatus value) => switch (value) {
      LabObjectiveStatus.passed => t('Passed', 'ناجح'),
      LabObjectiveStatus.failed => t('Failed', 'غير ناجح'),
      LabObjectiveStatus.notChecked => t('Not observed', 'لم يُرصد'),
    };
    final unknown = t('Not available', 'غير متاح');
    final page = StringBuffer('''<!doctype html>
<html lang="${arabic ? 'ar' : 'en'}" dir="${arabic ? 'rtl' : 'ltr'}">
<meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>${t('NetBuilder grade receipt', 'إيصال تقييم NetBuilder')}</title>
<style>
body {font: 16px system-ui; margin: 2em auto; max-width: 48em; padding: 0 1em}
table {border-collapse: collapse; width: 100%} th,td {padding: .45em;
border-block-end: 1px solid #888; text-align: start}
thead {display: table-header-group} tr {break-inside: avoid} bdi {overflow-wrap: anywhere}
</style>
<h1>${t('NetBuilder grade receipt', 'إيصال تقييم NetBuilder')}</h1>
<p>${t('Evidence source', 'مصدر الأدلة')}: ${fileEvidence ? t('Decoded Packet Tracer save (offline)', 'ملف Packet Tracer محفوظ (دون اتصال)') : t('Saved NetBuilder plan (offline model)', 'خطة NetBuilder محفوظة (نموذج دون اتصال)')}</p>
<p>${t('Plan revision', 'مراجعة الخطة')}: <bdi dir="ltr">${revision ?? (fileEvidence ? t('Not bound to a saved plan', 'غير مرتبط بخطة محفوظة') : unknown)}</bdi></p>
<p>${t('Graded at (UTC)', 'وقت التقييم (UTC)')}: <bdi dir="ltr">${gradedAt?.toIso8601String() ?? unknown}</bdi></p>
''');
    if (fileEvidence) {
      page.write(
        '<p>${t('Native file evidence only; not a live simulator check.', 'دليل من الملف الأصلي فقط، وليس اختباراً مباشراً للمحاكي.')}</p>'
        '<p>${t('Evidence freshness', 'حداثة الدليل')}: ${fileBinding?.label(arabic: arabic) ?? unknown}</p>',
      );
      page.write(
        '<p>${t('Artifact SHA-256', 'بصمة الملف SHA-256')}: '
        '<bdi dir="ltr">${artifactHash ?? unknown}</bdi> · '
        '${t('Rubric version', 'نسخة معايير التقييم')}: ${rubricVersion ?? unknown}</p>',
      );
    }
    page.write(
      '<p>${t('Live simulator behavior: not observed.', 'سلوك المحاكي الفعلي: لم يُرصد.')}</p>',
    );
    for (final value in LabObjectiveStatus.values) {
      page.write(
        '<p>${status(value)}: ${_count(value)} '
        '${t('objectives', 'معايير')}'
        '${fileEvidence ? ' · ${_points(value)} ${t('points', 'نقاط')}' : ''}</p>',
      );
    }
    page.write(
      '<table><thead><tr><th scope="col">${t('Objective', 'المعيار')}</th>'
      '<th scope="col">${t('Evidence result', 'نتيجة الدليل')}</th>'
      '${fileEvidence ? '<th scope="col">${t('Points', 'النقاط')}</th>' : ''}'
      '</tr></thead><tbody>',
    );
    for (final (i, row) in rows.indexed) {
      page.write(
        '<tr><th scope="row">${i + 1}</th><td>${status(row.status)}</td>'
        '${fileEvidence ? '<td>${row.points}</td>' : ''}</tr>',
      );
    }
    return '$page</tbody></table></html>';
  }
}
