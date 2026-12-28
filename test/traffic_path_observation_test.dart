import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/traffic_path_observation.dart';

void main() {
  for (final (q, ar, requiredWords) in [
    (
      'Our desk can download the reports quickly, but uploading invoices takes a long time from a wired PC. No purchases, what can we do?',
      false,
      [
        'same speed-test server',
        'subscribed rate',
        'Nothing has been measured',
      ],
    ),
    (
      'Downloading is fast but uploading the invoices is slow from a wired computer. Nobody gave permission to log into equipment and work can’t be interrupted.',
      false,
      ['existing measured upload and download', 'idle', 'Don’t log into'],
    ),
    (
      'تنزيل التقارير سريع بس رفع الفاتورة بياخد وقت كتير من كمبوتر بكيبل. ما فينا نوقف الشغل.',
      true,
      ['نتائج قياس الرفع والتنزيل', 'اشتراك الإنترنت', 'الخط هادي', 'لا تغيّر'],
    ),
    (
      'Download is fine but uploading records is slow from a cabled workstation. Give me one specific question to ask the owner.',
      false,
      ['Ask the person in charge', 'idle', 'plan’s published'],
    ),
    (
      'Files are fine unless someone copies footage to the NAS while editing clips from the same server. Nobody gave permission to log into equipment.',
      false,
      [
        'equivalent completed copies',
        'naturally idle',
        'don’t log into settings',
      ],
    ),
    (
      'Someone copies footage to storage while editing straight from the same box. Give me one specific question, not commands.',
      false,
      ['Ask the storage owner', 'same test file', 'naturally idle'],
    ),
    (
      'الملفات كويسة بس المونتير ينسخ فيديو عالتخزين ويشتغل بالمونتاج من نفس الجهااز بنفس الوقت. شو نفحص بالموجود؟',
      true,
      ['مو مجلد عم يزامن', 'نفس الملف', 'ترقية الإنترنت'],
    ),
  ]) {
    test(q, () {
      final a = TrafficPathObservation.answer(q, arabic: ar);
      expect(a, isNotNull);
      for (final token in requiredWords) {
        if (token.isNotEmpty) expect(a, contains(token));
      }
      if (q.contains('one specific question')) {
        expect('?'.allMatches(a!).length, 1);
      }
    });
  }
  for (final q in [
    'Both downloads and uploads stall from a Wi-Fi-only phone. Can you improve it?',
    'Download is fast but uploads are slow from a wired computer. Build a new router configuration.',
    'The editor copies footage to cloud storage while editing from the same box. What should we verify?',
    'Everyone opens files from a local NAS. What hardware should I buy?',
  ]) {
    test('No unsupported substitution: $q', () {
      expect(TrafficPathObservation.answer(q, arabic: false), isNull);
    });
  }
}
