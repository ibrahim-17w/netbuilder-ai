import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/screens/chat_screen.dart';
import 'package:net_builder/services/memory_service.dart';
import 'package:net_builder/services/settings_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _OfflineSettings extends SettingsService {
  @override
  Future<String?> getApiKey() async => '';
  @override
  Future<String?> getOpenAiKey() async => '';
}

class _TrackingMemory extends MemoryService {
  _TrackingMemory(Database db) : super(injected: db);

  int completedStateWrites = 0;
  int pendingStateWrites = 0;

  @override
  Future<void> setSessionState(String conversation, String stateJson) async {
    pendingStateWrites++;
    try {
      await super.setSessionState(conversation, stateJson);
      completedStateWrites++;
    } finally {
      pendingStateWrites--;
    }
  }
}

void main() {
  sqfliteFfiInit();
  testWidgets(
    'Arabic DHCP and EtherChannel evidence preserves the saved plan',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final memory = (await tester.runAsync(() async {
        final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
        addTearDown(db.close);
        await MemoryService.createSchema(db);
        return _TrackingMemory(db);
      }))!;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsService>(
              create: (_) => _OfflineSettings(),
            ),
            ChangeNotifierProvider<MemoryService>.value(value: memory),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ChatScreen(initialProject: 'default')),
          ),
        ),
      );

      Future<void> tick() async {
        await tester.pump(const Duration(milliseconds: 200));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 12)),
        );
      }

      Future<List<ChatMessage>> history() async => (await tester.runAsync(
        () => memory.recentChat(conversation: 'default'),
      ))!;

      Future<String> send(String text, {int stateWrites = 1}) async {
        final count = (await history()).where((row) => !row.isUser).length;
        final originalWrites = memory.completedStateWrites;
        final composer = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Message',
        );
        await tester.enterText(composer, text);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        final deadline = Stopwatch()..start();
        while (deadline.elapsed < const Duration(seconds: 15)) {
          await tick();
          final replies = (await history())
              .where((row) => !row.isUser)
              .toList();
          if (replies.length > count &&
              memory.pendingStateWrites == 0 &&
              memory.completedStateWrites >= originalWrites + stateWrites) {
            expect(replies, hasLength(count + 1));
            return replies.last.text;
          }
        }
        fail('Could not find the saved assistant reply.');
      }

      Future<String?> planJson() async => tester.runAsync<String?>(() async {
        final meta = await memory.conversationMeta('default');
        final raw = meta?['stateJson'];
        if (raw is! String || raw.isEmpty) return null;
        return (jsonDecode(raw) as Map)['intentJson'] as String?;
      });

      for (var i = 0; i < 20; i++) {
        await tick();
      }
      await send('Build a network with 1 router, 1 switch and 2 PCs');
      final before = await planJson();
      expect(before, isNotEmpty);

      final result = await send('''
حلّل نتيجة DHCP
R1#show ip dhcp pool
Pool STAFF :
 Total addresses : 62
 Leased addresses : 58
 Excluded addresses : 4
Pool GUEST :
 Total addresses : 126
 Leased addresses : 20
 Excluded addresses : 6
R1#
''', stateWrites: 2);
      expect(result, contains('نفدت عناوين نطاق DHCP'));
      expect(result, contains('58 مؤجرة و4 مستثناة من أصل 62'));
      expect(result, contains('GUEST'));
      expect(result, contains('100 عنواناً غير مؤجر'));
      expect(result, contains('show ip dhcp conflict'));
      expect(result, isNot(contains('is exhausted')));
      expect(await planJson(), before);

      final etherChannel = await send('''
شو وضع الوصلات هون؟
SW1#show etherchannel summary
Group Port-channel Protocol Ports
1 Po1(SU) LACP Gi0/1(P) Gi0/2(H) Gi0/3(s)
SW1#
''', stateWrites: 2);
      expect(etherChannel, contains('قيد الاستخدام'));
      expect(etherChannel, contains('Gi0/2: في وضع الاستعداد'));
      expect(etherChannel, contains('Gi0/3: معلّق'));
      expect(etherChannel, contains('show lacp 1 neighbor'));
      expect(await planJson(), before);

      final bgp = await send('''
ليش جلسة BGP هون متوقفة؟
R1#show bgp ipv6 unicast summary
Neighbor V AS MsgRcvd MsgSent TblVer InQ OutQ Up/Down State/PfxRcd
2001:db8::7 4 65007 0 0 1 0 0 never Idle (Admin)
''', stateWrites: 2);
      expect(bgp, contains('متوقفة إدارياً'));
      expect(bgp, contains('show bgp ipv6 unicast neighbors 2001:db8::7'));
      expect(await planJson(), before);

      final ospf = await send('''
شو وضع جيرة OSPF هون؟
R1#show ip ospf neighbor
Neighbor ID Pri State Dead Time Address Interface
2.2.2.2 1 EXSTART/DR 00:00:38 192.0.2.2 Gi0/1
''', stateWrites: 2);
      expect(ospf, contains('لا تثبت السبب'));
      expect(ospf, contains('show ip ospf interface Gi0/1'));
      expect(await planJson(), before);

      final nat = await send('''
هل هالترجمة بتثبت مرور الاتصال؟
R1#show ip nat translations
Pro Inside global Inside local Outside local Outside global
--- 203.0.113.11 10.1.0.11 --- ---
''', stateWrites: 2);
      expect(nat, contains('لا تثبت مرور الحزم'));
      expect(nat, contains('show ip nat statistics'));
      expect(await planJson(), before);

      final nd = await send('''
شو يعني حالة الجار هون؟
R1#show ipv6 neighbors
IPv6 Address Age Link-layer Addr State Interface
FE80::1 12 aaaa.bbbb.cccc STALE Gi0/0
FE80::2 0 - INCMP Gi0/1
''', stateWrites: 2);
      expect(nd, contains('لا يعني وجود عطل'));
      expect(nd, contains('لم يكتمل اكتشاف عنوان الجار'));
      expect(nd, contains('show ipv6 interface Gi0/1'));
      expect(await planJson(), before);

      final linux = await send('''
هل المسار هون واحد لكل المصادر؟
host# ip route show table all
default via 192.0.2.1 dev eth0 table 100
blackhole default table 200
''', stateWrites: 2);
      expect(linux, contains('عدة جداول'));
      expect(linux, contains('ip route get <destination> from <source>'));
      expect(await planJson(), before);

      final policy = await send('''
ليش في أكثر من قاعدة هون؟
host# ip -6 rule show
32766: from all lookup main
120: from all fwmark 0x20/0xff lookup 220
0: from all lookup local
''', stateWrites: 2);
      expect(policy, contains('الأولوية الرقمية الأصغر'));
      expect(policy, contains('mark <fwmark>'));
      expect(await planJson(), before);

      final trace = await send('''
هل وصلت المسابر لهالعنوان؟
traceroute to example.test (2001:0db8::3), 30 hops max
1 fe80::1 1.3 ms 1.2 ms 1.1 ms
2 * * *
3 2001:db8::3 3.7 ms 3.9 ms 4.0 ms
''', stateWrites: 2);
      expect(trace, contains('استجابت الوجهة'));
      expect(trace, contains('لم تستجب القفزات الوسيطة 2'));
      expect(await planJson(), before);

      final ping = await send('''
هالرد جاي من الوجهة نفسها؟
Pinging example.test [2001:db8::3] with 32 bytes of data:
Reply from fe80::1%12: Destination host unreachable.
Packets: Sent = 1, Received = 1, Lost = 0 (0% loss)
''', stateWrites: 2);
      expect(ping, contains('fe80::1%12'));
      expect(ping, contains('لا يثبت أن الوجهة استجابت'));
      expect(await planJson(), before);

      final discovery = await send('''
هاد جار المبدل ولا عنوانه؟
SW1#show lldp neighbors detail
Local Intf: Gi0/1
Chassis id: aaaa.bbbb.cccc
Port id: Ethernet1/5
System Name: ACCESS-A
''', stateWrites: 2);
      expect(discovery, contains('Gi0/1'));
      expect(discovery, contains('ACCESS-A'));
      expect(discovery, contains('لا تثبت إمكانية الوصول'));
      expect(await planJson(), before);

      final span = await send('''
مين الجذر هون؟
SW1#show spanning-tree vlan 10
VLAN0010
 Spanning tree enabled protocol rstp
 Root ID    Priority    32778
             Address     aaaa.bbbb.cccc
             This bridge is the root
 Bridge ID  Priority    32778
             Address     aaaa.bbbb.cccc
 Interface        Role Sts Cost      Prio.Nbr Type
 Gi0/1            Desg FWD 4         128.1    P2p
''', stateWrites: 2);
      expect(span, contains('هذا المبدّل هو الجسر الجذري'));
      expect(span, contains('show spanning-tree vlan 10'));
      expect(await planJson(), before);

      final arp = await send('''
هل تأكد عنوان طبقة الوصلة هون؟
R1#show ip arp
Protocol  Address  Age (min)  Hardware Addr   Type   Interface
Internet  192.0.2.2  0       Incomplete       ARPA   Vlan10
''', stateWrites: 2);
      expect(arp, contains('لم يكتمل اكتشاف عنوان طبقة الوصلة'));
      expect(arp, contains('Vlan10'));
      expect(await planJson(), before);

      final mac = await send('''
يعني هالجهاز موصول مباشرة؟
SW#show mac address-table
Vlan Mac Address Type Ports
10 aaaa.bbbb.cccc DYNAMIC Po1
20 aaaa.bbbb.cccc DYNAMIC Gi0/2
''', stateWrites: 2);
      expect(mac, contains('Po1'));
      expect(mac, contains('لا يثبت أن الجهاز متصل مباشرة'));
      expect(await planJson(), before);

      final adapters = await send('''
هل بوابة IPv4 اختفت؟
Windows IP Configuration
Ethernet adapter Office:
   IPv4 Address. . . . . . . . . . . : 192.0.2.10
   Subnet Mask . . . . . . . . . . . : 255.255.255.0
   Default Gateway . . . . . . . . . : fe80::1%6
                                       192.0.2.1
''', stateWrites: 2);
      expect(adapters, contains('بوابة IPv4 الافتراضية هي 192.0.2.1'));
      expect(adapters, contains('بوابة IPv6 الافتراضية هي fe80::1%6'));
      expect(await planJson(), before);

      final linuxAddr = await send('''
شو يعني الحالة هون؟
2: enp1s0: <NO-CARRIER,BROADCAST,MULTICAST,UP> mtu 1500 state DOWN
    link/ether 02:aa:bb:cc:dd:01 brd ff:ff:ff:ff:ff:ff
    inet 169.254.12.4/16 scope link enp1s0
''', stateWrites: 2);
      expect(linuxAddr, contains('الحالة التشغيلية DOWN'));
      expect(linuxAddr, contains('لا يظهر حامل للوصلة'));
      expect(await planJson(), before);

      final paired = await send(r'''
ليش ما عم يرجع الترافيك؟
alice@edge-a:~$ ip route get 198.51.100.8 from 192.0.2.4
198.51.100.8 from 192.0.2.4 via 192.0.2.1 dev eth0
bob@edge-b:~$ ip route get 192.0.2.4 from 198.51.100.8
RTNETLINK answers: Network is unreachable
''');
      expect(paired, contains('edge-a'));
      expect(paired, contains('edge-b'));
      expect(paired, contains('192.0.2.1'));
      expect(await planJson(), before);

      final linked = await send('''
Check VLAN 20 on this link
Link: SW1 Gi0/1 <-> SW2 Gi0/2
SW1#show interfaces trunk
Port Mode Encapsulation Status Native vlan
Gi0/1 on 802.1q trunking 1
Port Vlans allowed on trunk
Gi0/1 1,20
Port Vlans allowed and active in management domain
Gi0/1 1,20
Port Vlans in spanning tree forwarding state and not pruned
Gi0/1 1,20
SW2#show interfaces trunk
Port Mode Encapsulation Status Native vlan
Gi0/2 on 802.1q trunking 1
Port Vlans allowed on trunk
Gi0/2 1
Port Vlans allowed and active in management domain
Gi0/2 1
Port Vlans in spanning tree forwarding state and not pruned
Gi0/2 1
''');
      expect(linked, contains('SW1'));
      expect(linked, contains('SW2'));
      expect(linked, contains('VLAN 20'));
      expect(linked, contains('SW2 Gi0/2: not allowed'));
      expect(await planJson(), before);

      final relay = await send('''
DHCPv4 client-link desk-lan:
DISCOVER xid=0xab12 chaddr=02:07:01:00:00:29 giaddr=0.0.0.0
DHCPv4 server-link core-uplink:
DISCOVER xid=0xab12 chaddr=02:07:01:00:00:29 giaddr=203.0.113.17
OFFER xid=0xab12 chaddr=02:07:01:00:00:29 giaddr=203.0.113.17 server-id=198.51.100.81 yiaddr=203.0.113.22
''');
      expect(relay, contains('no matching OFFER in the client-side snippet'));
      expect(relay, contains('203.0.113.17'));
      expect(relay, contains('does not establish packet loss'));
      expect(await planJson(), before);

      final scoped = await send(r'''
edge-z# ip route get 203.0.113.22 from 198.51.100.8
203.0.113.22 from 198.51.100.8 via 198.51.100.1 dev eno1
edge-y# ip route get 198.51.100.8 from 203.0.113.22
198.51.100.8 from 203.0.113.22 via 203.0.113.17 dev eno2 linkdown
''');
      expect(scoped, contains('eno2, but the route is flagged linkdown'));
      expect(scoped, isNot(contains('return lookup failed')));
      expect(await planJson(), before);

      final initial = await send(
        'Both PCs can ping their own gateways, but PC49 cannot ping PC92.',
      );
      expect(initial, contains('route back to the source host'));
      expect(initial, contains('which direction failed'));
      expect(await planJson(), before);

      String routePair(String next) =>
          '''
Flow: R-A 192.0.2.49 -> R-B 198.51.100.92
R-A#show ip route 198.51.100.92
Routing entry for 198.51.100.0/24
  Known via "static", distance 1, metric 0
  Routing Descriptor Blocks:
    * 203.0.113.2
      Route metric is 0, traffic share count is 1
R-B#show ip route 192.0.2.49
Routing entry for 192.0.2.49/32
  Known via "static", distance 1, metric 0
  Routing Descriptor Blocks:
    * $next
      Route metric is 0, traffic share count is 1
''';
      final brokenReturn = await send(
        routePair('directly connected, via Null0'),
      );
      expect(brokenReturn, contains('return lookup selects a discard'));
      expect(brokenReturn, isNot(contains('forward lookup selects a discard')));
      expect(await planJson(), before);

      // New fictional route evidence contradicts the preceding drop; it
      // should not inherit the old finding or edit the lab.
      final fresh = await send(routePair('203.0.113.1'));
      expect(fresh, contains('forwarding is not proved'));
      expect(fresh, isNot(contains('return lookup selects a discard')));
      expect(await planJson(), before);

      final hsrp = await send('''
Why did the default gateway not fail over?
HSRP snapshot group=90 vlan=72 vip=198.51.100.65
Dist-A role=active base=124 effective=104 preempt=off track=down decrement=20
Dist-B role=standby base=101 effective=101 preempt=on track=up decrement=0
''');
      expect(hsrp, contains('124 - 20 = 104'));
      expect(hsrp, contains('at least 24'));
      expect(hsrp, contains('does not prove traffic delivery'));
      expect(await planJson(), before);

      final rawHsrp = await send('''
R-A#show standby
Vlan72 - Group 90 State is Active
  Virtual IP address is 198.51.100.65
  Active router is local
  Standby router is 198.51.100.67, priority 101
  Priority 104 (configured 124)
  Track object 17 state Down decrement 20
R-B#show standby
Vlan72 - Group 90 State is Standby
  Virtual IP address is 198.51.100.65
  Active router is 198.51.100.66, priority 104
  Standby router is local
  Priority 101 (configured 101)
''');
      expect(rawHsrp, contains('R-A Vlan72 is Active at 104'));
      expect(rawHsrp, contains('124 - 20 = 104'));
      expect(await planJson(), before);

      final routing = await send('''
Routing candidates:
203.0.113.0/24 via 192.0.2.2 AD 15 ready
203.0.113.160/27 via 192.0.2.6 AD 110 ready
203.0.113.160/27 via 192.0.2.8 AD 150 ready
Destinations: 203.0.113.173
If 192.0.2.6 fails
''');
      expect(
        routing,
        contains('203.0.113.173: 203.0.113.160/27 via 192.0.2.6'),
      );
      expect(
        routing,
        contains('203.0.113.173: 203.0.113.160/27 via 192.0.2.8'),
      );
      expect(await planJson(), before);
      final timeline = await send('''
DHCP timeline
Lease start: 05:10
Lease: 5h
Observed: 09:01
T1: 1h45m
T2: 3h40m
Latest ACK: unknown
Renewal: failed
''');
      expect(timeline, contains('Expiry: 10:10:00'));
      expect(timeline, contains('if no newer valid ACK'));
      expect(await planJson(), before);

      final revised = await send('For that lease: Observed: 09:15');
      expect(revised, contains('Recomputed from this chat'));
      expect(revised, contains('Expiry: 10:10:00'));
      final contradiction = await send('For that lease: T2: 9h');
      expect(contradiction, contains('could not safely apply'));
      expect(contradiction, isNot(contains('Expiry:')));
      expect(await planJson(), before);
      expect(await tester.runAsync(memory.allLearnedAnswers), isEmpty);
    },
  );
}
