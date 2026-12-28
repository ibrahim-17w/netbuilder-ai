/// Reads BIND dig output as observations, not evidence tied to an open lab.
abstract final class DnsOutputDiagnosis {
  static final _header = RegExp(
    r'^;;\s*->>HEADER<<-\s*opcode:\s*QUERY,\s*status:\s*([A-Z]+),',
    multiLine: true,
  );
  static final _sections = RegExp(
    r'^;; flags:\s*([a-z ]+);\s*QUERY:\s*1,\s*ANSWER:\s*(\d+),',
    multiLine: true,
  );
  static final _question = RegExp(
    r'^;; QUESTION SECTION:\s*\n;([a-zA-Z0-9_.-]+)\s+IN\s+([A-Z0-9]+)\s*$',
    multiLine: true,
  );
  static final _server = RegExp(
    r'^;; SERVER:\s*([a-fA-F0-9:.]+)#(\d{1,5})(?:\s|\(|$)',
    multiLine: true,
  );
  static final _edit = RegExp(
    r'\b(?:apply|edit|change|configure|replace|remove|fix|add)\s+(?:the|my|this|it|dns|resolver|record|in)\b'
    r'|(?:عدّل|عدل|غيّر|غير|احذف|أضف|اضف)\s+(?:في|الملف|المشروع|الخادم|السجل|الإعدادات)',
    caseSensitive: false,
  );
  static final _supportedStatuses = {
    'NXDOMAIN',
    'SERVFAIL',
    'NOERROR',
    'REFUSED',
    'FORMERR',
    'NOTIMP',
  };

  static String? maybeAnswer(String raw, {required bool arabic}) {
    if (raw.length > 16000) return null;
    final text = raw.replaceAll('\r\n', '\n');
    final headers = _header.allMatches(text).toList();
    if (headers.isEmpty) return null;
    if (_edit.hasMatch(text)) {
      return arabic
          ? 'مخرجات DNS لا تسمح بتعديل الملف أو إعدادات الخادم. لم يُرسل أي أمر ولم يتغير المشروع.'
          : 'Pasted DNS output does not authorize a file or resolver change. No command was sent and no lab was changed.';
    }
    final results =
        <
          ({
            String name,
            String type,
            String resolver,
            String status,
            int count,
            bool authoritative,
          })
        >[];
    String incomplete() => arabic
        ? 'مخرجات dig غير مكتملة أو خارج نطاق المقارنة. أرسل مخرجاً كاملاً من كل محلل لاسم ونوع سجل واحدين.'
        : 'The dig output is incomplete or outside this comparison. Paste one complete capture per resolver for the same name and record type.';
    if (headers.length > 2) return incomplete();
    for (var i = 0; i < headers.length; ++i) {
      final h = headers[i];
      final block = text.substring(
        h.start,
        i + 1 < headers.length ? headers[i + 1].start : text.length,
      );
      final q = _question.allMatches(block).toList();
      final s = _server.allMatches(block).toList();
      final a = _sections.allMatches(block).toList();
      final status = h[1]!;
      if (q.length != 1 ||
          s.length != 1 ||
          a.length != 1 ||
          !_supportedStatuses.contains(status)) {
        return incomplete();
      }
      final flags = a.single[1]!.trim().split(RegExp(r'\s+'));
      if (!flags.contains('qr')) return incomplete();
      if (flags.contains('tc')) {
        return arabic
            ? 'يظهر علم TC أن رد DNS مقتطع. أعد الاستعلام نفسه باستخدام dig مع +tcp إذا كان مسموحاً ثم أرسل الرد الكامل.'
            : 'The TC flag marks a truncated response. Repeat the same dig query with +tcp if permitted and paste the complete response before drawing a conclusion.';
      }
      final port = int.parse(s.single[2]!);
      if (port < 1 || port > 65535) return incomplete();
      results.add((
        name: q.single[1]!.toLowerCase().replaceFirst(RegExp(r'\.$'), ''),
        type: q.single[2]!,
        resolver: '${s.single[1]}#$port',
        status: status,
        count: int.parse(a.single[2]!),
        authoritative: flags.contains('aa'),
      ));
    }
    final first = results.first;
    if (results.any((e) => e.name != first.name || e.type != first.type)) {
      return arabic
          ? 'لا تقارن هذين الردين مباشرة: يختلف الاسم المطلوب أو نوع السجل. أعد الاستعلام عن الاسم والنوع نفسيهما لدى المحللين.'
          : 'These captures query different names or record types. Repeat the exact same name and type at both resolvers before comparing.';
    }
    String explain(String status, int count) => switch (status) {
      'NXDOMAIN' =>
        arabic
            ? 'يفيد هذا الرد بعدم وجود الاسم في منظور هذا المحلل، وليس في جميع المناظير.'
            : 'This response reports a nonexistent name in this resolver’s view, not necessarily in every DNS view.',
      'SERVFAIL' =>
        arabic
            ? 'لم يتمكن هذا المحلل من إتمام الحل. لا يثبت الرد غياب الاسم أو سبب الفشل.'
            : 'This resolver could not complete resolution. This does not prove the name is absent or identify the cause.',
      'NOERROR' when count == 0 =>
        arabic
            ? 'الرد دون خطأ، لكن قسم الإجابة فارغ. افحص قسم السلطة لتمييز NODATA عن الإحالة.'
            : 'The response has no error, but its answer section is empty. Check the authority section to distinguish NODATA from a referral.',
      'NOERROR' =>
        arabic
            ? 'توجد سجلات في قسم الإجابة؛ افحص النوع المطلوب وسلسلة الأسماء المستعارة.'
            : 'The answer section has records; confirm the requested type and any alias chain.',
      'REFUSED' =>
        arabic
            ? 'رفض الخادم تنفيذ الاستعلام؛ لا يثبت ذلك غياب الاسم.'
            : 'The server declined the query; this does not establish whether the name exists.',
      _ =>
        arabic
            ? 'أبلغ الخادم عن خطأ في معالجة الاستعلام؛ لا يعني أن الاسم غير موجود.'
            : 'The server reported a query-processing error; absence of the name is not established.',
    };
    return [
      arabic
          ? 'مخرجات dig للاستعلام ${first.name} (${first.type})'
          : 'Pasted dig results for ${first.name} (${first.type})',
      for (final e in results)
        '${e.resolver}: ${e.status}. ${explain(e.status, e.count)}',
      if (results.length == 2 && first.status != results.last.status)
        arabic
            ? 'الردان مختلفان. تحقق أولاً من المحلل ومنظور DNS المفترض أن يستخدمهما العميل.'
            : 'These replies differ. First confirm which resolver and DNS view the affected client is supposed to use.',
      if (results.length == 2 &&
          results.any(
            (e) => e.authoritative && e.status == 'NOERROR' && e.count > 0,
          ) &&
          results.any((e) => !e.authoritative && e.status == 'NXDOMAIN'))
        arabic
            ? 'ردٌ موثوق يحتوي على سجلات بينما يظهر NXDOMAIN في الرد غير الموثوق. افحص منظور DNS وسجل SOA وTTL المتبقي؛ قد يكون الرد سلبياً مخزناً، لكن هذين الردين لا يثبتان ذلك.'
            : 'One authoritative reply has answer records while the non-authoritative reply reports NXDOMAIN. Check the DNS view and SOA TTL; a cached negative reply is possible but not proved.',
      arabic
          ? 'هذا تفسير للمخرجات الملصقة فقط. لم تتغير إعدادات المشروع.'
          : 'This interprets the pasted output only. No lab settings were changed.',
    ].join('\n\n');
  }
}
