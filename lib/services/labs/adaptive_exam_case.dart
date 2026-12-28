/// Generated, ungraded practice. These templates do not read any exam question,
/// answer key, stored grade, personal project, or real network.
typedef DrillText = ({String en, String ar});
DrillText _t(String en, String ar) => (en: en, ar: ar);

class AdaptiveExamCase {
  final String skill;
  final DrillText prompt, evidence, hint, solution;
  final List<String> choices;
  final int answer;
  const AdaptiveExamCase._(
    this.skill,
    this.prompt,
    this.evidence,
    this.hint,
    this.solution,
    this.choices,
    this.answer,
  );

  static const supported = {
    'ospf',
    'dhcp',
    'trunk',
    'Subnetting',
    'Switching',
    'Routing',
    'IP Services',
    'Operations',
  };
  static AdaptiveExamCase? generate(String skill, int variant) {
    if (!supported.contains(skill)) return null;
    final n = variant % 251, site = 1 + n % 180, vlan = 20 + n % 160;
    late DrillText q, e, h, s;
    late List<String> opts;
    switch (skill) {
      case 'ospf':
        // Equal-cost comparison is explicitly excluded: all paths end at the same prefix.
        final x = 2 + n % 11, y = 5 + n % 13, extra = 1 + n % 6;
        final west = n.isEven ? x + y : x + y + extra,
            east = n.isEven ? x + y + extra : x + y;
        final path1 = 'R$site → W$site → D$site',
            path2 = 'R$site → E$site → D$site';
        q = _t(
          'Which path will R$site prefer for the same destination?',
          'أي مسار سيفضّل R$site للوصول إلى الوجهة نفسها؟',
        );
        final lines = '$path1: $x + ${west - x}\n$path2: $y + ${east - y}';
        e = _t(
          'All links are up. Both routes are intra-area OSPF. Only the indicated outgoing link costs differ.\n$lines',
          'كل الوصلات تعمل. المساران من نوع OSPF داخل المنطقة نفسها. الاختلاف الوحيد هو تكلفة وصلات الخروج المبينة أدناه.\n$lines',
        );
        h = _t(
          'Add the outgoing costs along each whole path.',
          'اجمع تكاليف الخروج على طول كل مسار.',
        );
        s = _t(
          'West totals $west; east totals $east. The lower total wins.',
          'مجموع تكلفة المسار الغربي $west والشرقي $east. يُختار المجموع الأقل.',
        );
        opts = [
          west < east ? path1 : path2,
          west < east ? path2 : path1,
          'ECMP',
        ];
      case 'dhcp':
        final client = 'Gi0/${n % 6 + 1}',
            uplink = 'Gi0/${n % 6 + 9}',
            server = '192.0.2.${20 + n % 120}';
        q = _t(
          'Choose the interface and helper address for the client LAN.',
          'اختر الواجهة وعنوان مُرحِّل DHCP المناسبَيْن لشبكة العملاء.',
        );
        final facts =
            'LAN 10.$site.0.0/24 → $client (10.$site.0.1)\nWAN → $uplink\nDHCP server: $server';
        e = _t(
          'New clients broadcast locally. Their only DHCP server is on a routed network. IP reachability and the server scope already work.\n$facts',
          'يبث العملاء الجدد طلباتهم محلياً، وخادم DHCP الوحيد في شبكة أخرى. التوجيه ونطاق الخادم يعملان بالفعل.\n$facts',
        );
        h = _t(
          'Identify the interface receiving the client broadcast and the address of the actual server.',
          'حدّد الواجهة التي تستقبل بث العميل، ثم عنوان الخادم الفعلي.',
        );
        s = _t(
          'Place ip helper-address $server on $client, where the original broadcast arrives.',
          'ضع الأمر ip helper-address $server على الواجهة $client التي تستقبل البث الأصلي.',
        );
        opts = [
          '$client → $server',
          '$uplink → $server',
          '$client → 10.$site.0.1',
        ];
      case 'trunk':
        final a = vlan, b = vlan + 3, c = vlan + 7, d = vlan + 9;
        q = _t(
          'Which tagged VLAN can cross both links end to end?',
          'أي شبكة VLAN موسومة يمكنها عبور الوصلتين من طرف إلى طرف؟',
        );
        final facts = 'A ↔ B: $a, $b, $c\nB ↔ C: $d, $b';
        e = _t(
          'Both trunks are forwarding. All VLANs exist and are active; the lists are identical at both ends of each link.\n$facts',
          'الوصلتان في حالة تمرير. كل شبكات VLAN موجودة ونشطة، والقائمة متطابقة عند طرفي كل وصلة.\n$facts',
        );
        h = _t(
          'A tagged frame must be allowed on every trunk on its path.',
          'يجب أن يُسمح بالإطار الموسوم على كل وصلة Trunk في مساره.',
        );
        s = _t(
          'Only VLAN $b appears in both allowed lists.',
          'شبكة VLAN $b وحدها مدرجة في القائمتين.',
        );
        opts = ['VLAN $b', 'VLAN $a', 'VLAN $c', 'VLAN $d'];
      case 'Subnetting':
        final p = 24 + n % 5,
            capacity = (1 << (32 - p)) - 2,
            smaller = (1 << (31 - p)) - 2;
        final need = smaller + 1 + (n % (capacity - smaller));
        q = _t(
          'What is the smallest ordinary IPv4 LAN subnet that fits?',
          'ما أصغر شبكة IPv4 محلية اعتيادية تتسع لهذا العدد؟',
        );
        e = _t(
          'Site $site needs exactly $need usable host addresses, gateway included. The network and broadcast addresses are reserved. No growth margin.',
          'يحتاج الموقع $site إلى $need عنوان مضيف صالحاً، بما فيها عنوان البوابة. عنوانا الشبكة والبث محجوزان. لا يوجد هامش توسّع.',
        );
        h = _t(
          'Compare the usable addresses in two adjacent prefix sizes.',
          'قارن عدد العناوين الصالحة في بادئتين متتاليتين.',
        );
        s = _t(
          '/$p provides $capacity usable addresses; /${p + 1} provides only $smaller.',
          'تتيح البادئة /$p عدد $capacity من العناوين الصالحة، بينما تتيح /${p + 1} عدد $smaller فقط.',
        );
        opts = ['/$p', '/${p + 1}', '/${p - 1}', '/${p - 2}'];
      case 'Switching':
        final p = 2 + n % 17, next = p + 1;
        q = _t(
          'Which single egress port carries this known unicast frame?',
          'من أي منفذ خروج سيُرسل إطار أحادي الوجهة المعروف هذا؟',
        );
        final facts =
            'Ingress: Gi1/0/1 | VLAN $vlan | dst 02:00:00:00:01:24\nVLAN $vlan     02:00:00:00:01:24 → Gi1/0/$p\nVLAN ${vlan + 1}     02:00:00:00:01:24 → Gi1/0/$next';
        e = _t(
          'This is one Layer 2 switch. All relevant ports are forwarding and the entries are current.\n$facts',
          'هذا مبدّل واحد من الطبقة الثانية. كل المنافذ المعنية تمرّر الإطارات، والمدخلات سارية.\n$facts',
        );
        h = _t(
          'Look up the destination MAC in the ingress VLAN, not in another VLAN.',
          'ابحث عن عنوان MAC للوجهة في شبكة VLAN التي دخل منها الإطار.',
        );
        s = _t(
          'The matching entry for VLAN $vlan selects Gi1/0/$p. The same MAC in VLAN ${vlan + 1} is irrelevant.',
          'المدخل المطابق لشبكة VLAN $vlan يحدّد Gi1/0/$p؛ والمدخل في VLAN ${vlan + 1} لا يخص هذا الإطار.',
        );
        opts = ['Gi1/0/$p', 'Gi1/0/$next', 'Gi1/0/1'];
      case 'Routing':
        final subnet = 64 * (n % 4),
            host = (n.isEven ? subnet : (subnet + 64) % 256) + 1 + n % 60;
        q = _t(
          'Which next hop is selected for 10.$site.4.$host?',
          'ما القفزة التالية المختارة للوصول إلى 10.$site.4.$host؟',
        );
        final h1 = '192.0.2.$site',
            h2 = '192.0.2.${site + 1}',
            h3 = '192.0.2.${site + 2}';
        final lines =
            '10.$site.0.0/16     → $h1\n10.$site.4.0/24     → $h2\n10.$site.4.$subnet/26 → $h3';
        e = _t(
          'All three routes are installed. This is an ordinary destination lookup; no policy routing.\n$lines',
          'المسارات الثلاثة مثبتة. البحث اعتيادي حسب عنوان الوجهة، ولا توجد سياسة توجيه خاصة.\n$lines',
        );
        h = _t(
          'Of the prefixes that actually contain the destination, choose the longest.',
          'من البادئات التي تحتوي عنوان الوجهة فعلاً، اختر الأطول.',
        );
        s = n.isEven
            ? _t(
                'The /26 covers last octets $subnet–${subnet + 63} and includes $host. Its next hop is $h3.',
                'تغطي البادئة /26 القيم من $subnet إلى ${subnet + 63} في الجزء الأخير، ومنها $host. القفزة التالية $h3.',
              )
            : _t(
                'The /26 ends at ${subnet + 63} and does not include $host. The /24 is the longest match, via $h2.',
                'لا تشمل البادئة /26 العدد $host. البادئة /24 هي أطول تطابق، عبر $h2.',
              );
        opts = [n.isEven ? h3 : h2, h1, n.isEven ? h2 : h3];
      case 'IP Services':
        final ttl = 90 + n % 70, elapsed = 10 + n % 50;
        q = _t(
          'How many seconds of DNS cache lifetime remain?',
          'كم ثانية تبقّت من مدة صلاحية سجل DNS في الذاكرة المؤقتة؟',
        );
        e = _t(
          'The resolver cached a positive answer with TTL $ttl seconds. It is now $elapsed seconds later; there were no refreshes or TTL overrides.',
          'خزّن المحلّل إجابة موجبة بقيمة TTL مقدارها $ttl ثانية. مرّت $elapsed ثانية دون تحديث أو تعديل لقيمة TTL.',
        );
        h = _t(
          'TTL is a countdown beginning when the record is cached.',
          'تبدأ مهلة TTL بالتناقص منذ تخزين السجل.',
        );
        s = _t(
          '$ttl − $elapsed = ${ttl - elapsed} seconds remain.',
          '$ttl − $elapsed = ${ttl - elapsed} ثانية متبقية.',
        );
        opts = ['${ttl - elapsed}', '${ttl + elapsed}', '$ttl', '0'];
      case 'Operations':
        final p = 1 + n % 16,
            q1 = 'Gi0/$p',
            q2 = 'Gi0/${p + 1}',
            q3 = 'Gi0/${p + 2}';
        q = _t(
          'Which interface has an unapproved change to its configured access VLAN?',
          'أي واجهة تغيّرت شبكة VLAN المضبوطة عليها دون موافقة؟',
        );
        final lines =
            '$q1: $vlan → ${vlan + 1}\n$q2: $vlan → ${vlan + 2}\n$q3: $vlan → $vlan';
        e = _t(
          'The approved change is only $q1 from VLAN $vlan to ${vlan + 1}. The audit below shows configured access VLAN before → after (not link state).\n$lines',
          'التغيير المصرّح به يخص الواجهة $q1 فقط، من VLAN $vlan إلى ${vlan + 1}. يبيّن التدقيق شبكة VLAN المضبوطة قبل التغيير وبعده، وليس حالة الوصلة.\n$lines',
        );
        h = _t(
          'Separate changed values from changes explicitly authorized by the ticket.',
          'ميّز بين كل القيم المتغيّرة والتغييرات المصرّح بها صراحةً.',
        );
        s = _t(
          '$q1 matches the change request and $q3 is unchanged; only $q2 changed outside the approved scope.',
          'تطابق $q1 الطلب، وبقيت $q3 على حالها؛ وحدها $q2 تغيّرت خارج النطاق المصرّح به.',
        );
        opts = [q2, q1, q3];
      default:
        return null;
    }
    final shift = n % opts.length;
    return AdaptiveExamCase._(
      skill,
      q,
      e,
      h,
      s,
      List.unmodifiable([...opts.skip(shift), ...opts.take(shift)]),
      (opts.length - shift) % opts.length,
    );
  }
}
