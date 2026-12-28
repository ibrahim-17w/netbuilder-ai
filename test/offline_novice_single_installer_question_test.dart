import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  for (final (p, fragments, excludes, questions) in [
    (
      'I am starting a company in three rooms. I do not know what boxes to buy or how many. What is the one question I should ask the person who set it up, before buying anything?',
      ['Ask the installer', 'working network socket'],
      ['How many people'],
      1,
    ),
    (
      'I am starting a compny in three rooms. I do not know what boxes to buy or how many. What is the one question I should ask the person who set it up, befor buying anything?',
      ['Ask the installer', 'working network socket'],
      ['How many people'],
      1,
    ),
    (
      'عم افتح شركة بتلات غرف وما بعرف شو العلب اللي لازم اشتريها ولا قديش. شو السؤال اللي اسأله للي ركبها قبل ما اشتري شي؟',
      ['اسأل اللي ركّبها', 'مأخذ كبل شغّال'],
      ['قديش شخص'],
      1,
    ),
    (
      'عم افتح شركة بتلات غرف وما بعرف شوو العلب الي لازم اشتريها ولا قديش. شو السؤال اللي اسأله للي ركبها قبل ما اشتري شي؟',
      ['اسأل اللي ركّبها', 'مأخذ كبل شغّال'],
      ['قديش شخص'],
      1,
    ),
    (
      'عم افتح استديو تصوير ومننقل الملفات الكبيرة لجهاز تخزين جوات الاستديو. إذا جبنا نت أسرع رح يسرع النسخ؟ ما فيني وقف الكاش بالشغل. شو بقدر شوف بالأول بدون تعديل إعدادات؟',
      ['راجع وقت آخر نسخ خلص', 'الواي فاي أو الكبل', 'بدون ما تبدأ نسخ جديد'],
      ['نفس الملف التجريبي'],
      0,
    ),
    (
      'عم افتح استديو تصوير ومننقل الملفات الكبيرة لجهاز تخزين جوات الاستديو. إذا جبنا نت أسرع رح يسرع النسح؟ ما فيني وقف الكاش بالشغل. شو بقدر شوف بالأول بدون تعديل اعدادات؟',
      ['راجع وقت آخر نسخ خلص', 'الواي فاي أو الكبل', 'بدون ما تبدأ نسخ جديد'],
      ['نفس الملف التجريبي'],
      0,
    ),
    (
      'واي فاي المكتب عم يقطع وما حدا عم يقدر يطبع. شو السؤال اللي اسأله للي ركبها قبل ما اشتري شي؟',
      ['اسأل اللي ركّبها', 'صفحة اختبار', 'بكبل'],
      ['فصل الراوتر'],
      1,
    ),
    (
      'واي فاي المكتب عم يقطع وما حده عم يقدر يطبع. شوو السؤال اللي اسأله للي ركبها قبل ما اشتري شي؟',
      ['اسأل اللي ركّبها', 'صفحة اختبار', 'بكبل'],
      ['فصل الراوتر'],
      1,
    ),
  ]) {
    test(p, () {
      final a = OfflineAssistantService.reply(
        rawText: p,
        normalized: CasualEnglish.normalize(p),
        target: 'packet-tracer',
      );
      expect(a.repairedPlan, isNull);
      for (final x in fragments) {
        expect(a.text, contains(x));
      }
      for (final x in excludes) {
        expect(a.text, isNot(contains(x)));
      }
      expect(RegExp(r'[?؟]').allMatches(a.text).length, questions);
    });
  }
}
