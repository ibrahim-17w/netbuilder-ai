/// Selects one read-only DHCP observation for a defined client transaction.
abstract final class TargetedEvidenceCheck {
  static String? reply(String raw, {required bool arabic}) {
    String say(String en, String ar) => arabic ? ar : en;
    final lines = raw
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final start = lines.indexWhere(
      (s) => s.toLowerCase() == 'dhcp next evidence:',
    );
    if (start < 0 ||
        start > 1 ||
        (start == 1 && !RegExp(r'^.{1,160}[?؟]$').hasMatch(lines.first))) {
      return null;
    }
    final help = say(
      'For one current client transaction, supply Transaction, Evidence transaction, Trunk, Selected pool, and Server view. Use the same capture identity only after matching the client and transaction across observations.',
      'لمعاملة عميل واحدة أدخل Transaction وEvidence transaction وTrunk وSelected pool وServer view. لا تستخدم معرّف الالتقاط نفسه إلا بعد التحقق من العميل والمعاملة عبر المشاهدات.',
    );
    const allowed = {
      'transaction',
      'evidence transaction',
      'trunk',
      'selected pool',
      'server view',
    };
    final fields = <String, String>{};
    for (final line in lines.skip(start + 1)) {
      final m = RegExp(
        r'^([a-zA-Z ]{1,30}):\s*([a-zA-Z0-9_.-]{1,48})$',
      ).firstMatch(line);
      final key = m?[1]?.toLowerCase();
      if (key == null || !allowed.contains(key) || fields.containsKey(key)) {
        return help;
      }
      fields[key] = m![2]!;
    }
    final transaction = fields['transaction'];
    final captured = fields['evidence transaction'];
    final trunk = fields['trunk']?.toLowerCase();
    final pool = fields['selected pool']?.toLowerCase();
    final server = fields['server view']?.toLowerCase();
    if (transaction == null ||
        captured == null ||
        !const {'forwarding', 'blocked', 'unknown'}.contains(trunk) ||
        !const {'has-room', 'exhausted', 'unknown'}.contains(pool) ||
        !const {
          'unknown',
          'no-matching-discover',
          'matched-discover',
          'matched-offer',
        }.contains(server)) {
      return help;
    }
    if (captured != transaction || transaction.toLowerCase() == 'unknown') {
      return say(
        'Next check: match the evidence to the current client and transaction ID. Observations from a different capture cannot rule anything out here.',
        'الفحص التالي: طابق الدليل مع العميل الحالي ومعرّف المعاملة. لا تستبعد أي احتمال بالاعتماد على التقاط مختلف.',
      );
    }
    if (server == 'matched-offer') {
      return say(
        'Next check: look for this same OFFER at the client-facing relay or client capture. If it is absent there, trace its return path; if it arrives, check whether the client sends the matching REQUEST. A server OFFER alone does not prove a lease.',
        'الفحص التالي: ابحث عن OFFER للمعاملة نفسها عند المرحّل المواجه للعميل أو في التقاط العميل. إذا غاب، راجع مسار العودة؛ وإذا وصل، تحقق من إرسال REQUEST المطابق. إرسال OFFER لا يثبت اكتمال الإيجار.',
      );
    }
    if (server == 'matched-discover') {
      return say(
        'Next check: check the server log for an OFFER or an explicit refusal for that same DISCOVER. The request reached the server, so do not start by rechecking the trunk.',
        'الفحص التالي: راجع سجل الخادم بحثاً عن OFFER أو رفض صريح لنفس DISCOVER. وصل الطلب إلى الخادم، فلا تبدأ بإعادة فحص الوصلة.',
      );
    }
    if (server == 'no-matching-discover') {
      return say(
        'Next check: look for the matching DISCOVER entering the relay on the client VLAN. If it enters, check whether the relay forwards it; if absent, first verify capture coverage and the client-to-relay path.',
        'الفحص التالي: ابحث عن DISCOVER المطابق عند مدخل المرحّل في VLAN العميل. إذا وصل، تحقق من تمريره؛ وإذا غاب، تحقق أولاً من تغطية الالتقاط ومسار العميل إلى المرحّل.',
      );
    }
    if (trunk == 'blocked') {
      return say(
        'Next check: look for the matching DISCOVER at ingress and egress of the identified trunk, on that client VLAN. Presence before but not after supports a forwarding problem at that boundary; absence at ingress does not.',
        'الفحص التالي: ابحث عن DISCOVER المطابق عند مدخل الوصلة المحددة ومخرجها ضمن VLAN العميل. وجوده قبل الوصلة وغيابه بعدها يدعم وجود مشكلة تمرير عند هذه النقطة؛ غيابه عند المدخل لا يثبت ذلك.',
      );
    }
    if (trunk == 'forwarding' && pool == 'exhausted') {
      return say(
        'Next check: verify whether the server refused this matching DISCOVER for lack of an address in the selected scope. A low pool count alone is not proof the request arrived or was refused.',
        'الفحص التالي: تحقق مما إذا كان الخادم قد رفض DISCOVER المطابق لعدم توفر عنوان في النطاق المختار. انخفاض عدد العناوين وحده لا يثبت وصول الطلب أو رفضه.',
      );
    }
    if (trunk == 'forwarding' && pool == 'has-room') {
      return say(
        'Next check: does the DHCP server capture contain the matching DISCOVER? If yes, inspect its OFFER or refusal. If no, verify the capture covered the attempt, then trace the relay path. The supplied trunk and selected-pool evidence do not need repeating yet.',
        'الفحص التالي: هل يتضمن التقاط خادم DHCP رسالة DISCOVER المطابقة؟ إذا ظهرت، افحص OFFER أو الرفض؛ وإن غابت، تحقق من تغطية الالتقاط ثم تتبّع مسار المرحّل. لا حاجة الآن لتكرار دليل الوصلة والنطاق المختار.',
      );
    }
    return say(
      'Next check: capture the client’s DISCOVER at the client-facing relay and match it to this transaction. With the supplied evidence, neither transport nor allocation can be ruled out.',
      'الفحص التالي: التقط DISCOVER عند المرحّل المواجه للعميل وطابقه مع هذه المعاملة. الأدلة الحالية لا تستبعد مشكلة في النقل أو التخصيص.',
    );
  }
}
