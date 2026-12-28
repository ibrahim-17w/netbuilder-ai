import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

final cases = [
  [
    "address-range-0-ar-typo",
    "الرواتر بيعطي عناوين من ١٩٢.١٦٨.٤.٣٠ لحد ١٩٢.١٦٨.٤.٤٢ مع الطرفين. قدش موبايل بياخد عنوان؟",
    13,
  ],
  [
    "address-range-2-en-typo",
    "My automatic adresses start at 192.168.4.36 and end at 192.168.4.62, both included. How many phons can get one?",
    27,
  ],
  [
    "address-range-3-ar-typo",
    "الرواتر بيعطي عناوين من ١٩٢.١٦٨.٤.٣٩ لحد ١٩٢.١٦٨.٤.٧٢ مع الطرفين. قديش موبايل بياخد عنوان؟",
    34,
  ],
  [
    "address-range-4-ar-typo",
    "الرواتر بيعطي عناوين من 192.168.4.42 لحد 192.168.4.82 مع الطرفين. قدش موبايل بياخد عنوان؟",
    41,
  ],
  [
    "address-range-6-en-typo",
    "My automatic adresses start at 192.168.4.48 and end at 192.168.4.69, both included. How many phons can get one?",
    22,
  ],
  [
    "address-range-7-ar-typo",
    "الرواتر بيعطي عناوين من 192.168.4.51 لحد 192.168.4.79 مع الطرفين. قديش موبايل بياخد عنوان؟",
    29,
  ],
  [
    "address-range-8-ar-typo",
    "الرواتر بيعطي عناوين من 192.168.4.54 لحد 192.168.4.89 مع الطرفين. قدش موبايل بياخد عنوان؟",
    36,
  ],
  [
    "address-range-10-en-typo",
    "My automatic adresses start at 192.168.4.60 and end at 192.168.4.76, both included. How many phons can get one?",
    17,
  ],
  [
    "address-range-11-ar-typo",
    "الرواتر بيعطي عناوين من 192.168.4.63 لحد 192.168.4.86 مع الطرفين. قديش موبايل بياخد عنوان؟",
    24,
  ],
  [
    "address-range-12-ar-typo",
    "الرواتر بيعطي عناوين من ١٩٢.١٦٨.٤.٦٦ لحد ١٩٢.١٦٨.٤.٩٦ مع الطرفين. قدش موبايل بياخد عنوان؟",
    31,
  ],
];
void main() {
  for (final x in cases) {
    final id = x[0] as String;
    final q = x[1] as String;
    final n = x[2] as int;
    test(id, () {
      final a = OfflineAssistantService.reply(
        rawText: q,
        normalized: CasualEnglish.normalize(q),
        target: 'packet-tracer',
      );
      expect(
        a.text,
        contains(
          id.endsWith('ar-typo') ? 'في $n عنوان' : 'There are $n addresses',
        ),
      );
      expect(a.repairedPlan, isNull);
    });
  }
}
