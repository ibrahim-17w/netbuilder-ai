import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/chat_turn_continuity.dart';
import 'package:net_builder/services/counted_addition.dart';

void main() {
  String norm(String x, {String q = '', String a = '', bool hasPlan = true}) =>
      ChatTurnContinuity.editText(
        x,
        hasPlan: hasPlan,
        previousQuestion: q,
        previousAnswer: a,
      );
  String? reply(
    String x, {
    bool hasPlan = true,
    String q = '',
    String a = '',
  }) => ChatTurnContinuity.reply(
    x,
    previousQuestion: q,
    previousAnswer: a,
    routers: 3,
    hasPlan: hasPlan,
  );
  test('preview carries only grounded single-add fields', () {
    expect(CountedAddition.previewDraft('add two more'), (
      count: 2,
      kind: null,
    ));
    expect(CountedAddition.previewDraft('add more PCs'), (
      count: null,
      kind: 'pc',
    ));
    expect(CountedAddition.previewDraft('ضيف ٣ كمبيوترات'), (
      count: 3,
      kind: 'pc',
    ));
    expect(CountedAddition.previewDraft('add 2 PCs and 1 switch'), isNull);
    expect(CountedAddition.previewDraft('remove 2 PCs'), isNull);
    expect(CountedAddition.previewDraft('set total PCs to 2'), isNull);
    final pending = CountedAddition.clarification('add more PCs')!;
    expect(CountedAddition.pendingDraft('add more PCs', pending), (
      count: null,
      kind: 'pc',
    ));
    expect(
      CountedAddition.pendingDraft('add more PCs', 'Addition canceled.'),
      isNull,
    );
    expect(CountedAddition.pendingDraft('add more routers', pending), isNull);
    expect(CountedAddition.reviewRequested('راجع الإضافة'), isTrue);
    expect(CountedAddition.cancelRequested('إلغاء الإضافة'), isTrue);
  });

  test('explicit additive phrasing in English, Arabic and mixed text', () {
    for (final e in {
      'please add two more switches': 'add 2 switch',
      'ضيف ٣ كمبيوترات': 'add 3 pc',
      'أضف ۴ servers': 'add 4 server',
      'لو سمحت زيد تنين راوترات': 'add 2 router',
      'add 3 PCs please': 'add 3 pc',
    }.entries) {
      expect(norm(e.key), e.value);
    }
  });
  test('missing quantity asks once and accepts a number only in context', () {
    for (final q in ['add more switches', 'زيد سويتشات كمان']) {
      final a = reply(q)!;
      expect(norm('٢', q: q, a: a), 'add 2 switch');
      expect(norm('two', q: q, a: a), 'add 2 switch');
      for (final x in ['0', '-2', '2.5', '2 or 3', 'switches and routers']) {
        expect(norm(x, q: q, a: a), x);
      }
      expect(norm('2', q: q, a: 'unrelated answer'), '2');
      expect(norm('2', q: q, a: a, hasPlan: false), '2');
    }
    expect(reply('add a router'), isNull);
  });
  test('single missing slot survives with no guessed device', () {
    for (final q in ['add two more', 'زيد ٢ كمان']) {
      final a = reply(q)!;
      expect(a, contains('2'));
      expect(norm('سويتشات', q: q, a: a), 'add 2 switch');
      expect(norm('servers', q: q, a: a), 'add 2 server');
      expect(norm('servers', q: q, a: 'some unrelated answer'), 'servers');
      expect(norm('servers', q: 'how many devices?', a: a), 'servers');
      expect(norm('servers', q: q, a: a, hasPlan: false), 'servers');
    }
  });
  test(
    'guardrails: no edits inferred from totals, quotes, questions or interruptions',
    () {
      for (final x in [
        'make it 2 switches',
        'would adding two switches help?',
        'لا تضيف ٢ راوترات',
        'remove 2 switches',
        'add two switches or routers',
        'switches?',
        'add 2.5 switches',
        'a note: add 2 routers',
      ]) {
        expect(norm(x), x);
        expect(reply(x), isNull);
      }
      expect(norm('ضيف ٣ كمبيوترات', hasPlan: false), 'ضيف ٣ كمبيوترات');
      expect(reply('زيد ٢ كمان', hasPlan: false), isNull);
    },
  );
  test('Arabic-language followup requests are not topology changes', () {
    for (final x in [
      'بالعربي',
      'عيد الشرح بالعربي لو سمحت',
      'أعد الجواب بالعربية؟',
    ]) {
      expect(
        reply(
          x,
          q: 'what is an IP address',
          a: 'An IP address identifies an interface.',
        ),
        contains('IPv6'),
      );
    }
    expect(reply('بالعربي كيف أضيف ٣ سويتشات؟'), isNull);
  });
}
