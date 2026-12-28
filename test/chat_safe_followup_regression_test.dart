import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/chat_turn_continuity.dart';
import 'package:net_builder/services/request_understanding/request_coordinator.dart';

void main() {
  test('compound PC and server edits preview atomically', () {
    final raw = ChatTurnContinuity.canonicalGroup('add 2 PCs and 1 server');
    expect(raw, 'add 2 pc and add 1 server');
    final b = NetworkIntent.parseSimple('lab', '1 router, 1 switch and 2 PCs');
    final r = RequestCoordinator.coordinate(
      text: raw!,
      turnId: 'test',
      conversationId: 'lab',
      projectId: 'lab',
      target: 'packet-tracer',
      base: b,
      legacyCandidate: NetworkIntent.followUp(
        previous: b,
        previousBrief: '1 router, 1 switch and 2 PCs',
        brief: raw,
        parsed: NetworkIntent.parseSimple('lab', raw),
        project: 'lab',
      ).plan,
      legacyBrief: raw,
    );
    expect(
      r.isBlocked,
      false,
      reason: r.interpretation.issues.map((i) => i.message).join('; '),
    );
    expect(r.candidate?.nodes.where((e) => e.type == 'pc'), hasLength(4));
    expect(r.candidate?.nodes.where((e) => e.type == 'server'), hasLength(1));
    expect(
      r.candidate?.nodes.map((e) => e.name),
      containsAll(b.nodes.map((e) => e.name)),
    );
    expect(
      ChatTurnContinuity.canonicalGroup('add 2 PCs to SW2 and 1 server'),
      isNull,
    );
    expect(
      ChatTurnContinuity.canonicalGroup('add 2 PCs and enable OSPF'),
      isNull,
    );
  });

  test('a turn that also edits something is not a grouped addition', () {
    // Pure additions keep the grouped-addition review.
    expect(
      ChatTurnContinuity.isGroupedAddition('add 2 PCs and 1 server'),
      isTrue,
    );
    expect(
      ChatTurnContinuity.isGroupedAddition('please add a printer and 2 PCs'),
      isTrue,
    );
    // A clause that changes, renames or removes a named device is a mixed
    // edit: it belongs to the general edit flow, which names the device that
    // does not exist and holds the rest of the request untouched.
    for (final mixed in const [
      'add a printer and change only SRV9 to DNS',
      'add 2 switches and remove SW3',
      'add a printer and rename R1 to Edge1',
      'add 2 PCs and change SRV1 to DNS',
      'أضف طابعة وغيّر SRV9 إلى DNS',
      'أضف جهازين واحذف SW3',
    ]) {
      expect(
        ChatTurnContinuity.isGroupedAddition(mixed),
        isFalse,
        reason: mixed,
      );
      expect(ChatTurnContinuity.canonicalGroup(mixed), isNull, reason: mixed);
    }
    // Every other edit stays on the grouped review, which refuses the whole
    // turn. The general flow would drop or garble these clauses: "enable
    // OSPF" is plan-wide, "connect it to SW1" is a placement, and a rename to
    // a name without a number cannot be checked against the plan.
    for (final held in const [
      'add 2 PCs and enable OSPF',
      'add a PC and connect it to SW1',
      'add 1 laptop; set the SSID to Lab',
      'add a printer\nmove R1 to the top',
    ]) {
      expect(
        ChatTurnContinuity.isGroupedAddition(held),
        isTrue,
        reason: held,
      );
      expect(ChatTurnContinuity.canonicalGroup(held), isNull, reason: held);
    }
  });

  test(
    'editable planning requirements separate people, clients, and equipment',
    () {
      expect(
        ChatTurnContinuity.wifiRequirementsEdit(
          'set requirements: users=40, wired PCs=8, wireless clients=12, APs=2',
        ),
        {
          'wifiUsers': 40,
          'wifiWired': 8,
          'wifiClients': 12,
          'wifiAccessPoints': 2,
        },
      );
      expect(
        ChatTurnContinuity.wifiRequirementsEdit(
          'تعديل متطلبات الشبكة: مستخدمون=٤٠، أجهزة سلكية=٨، أجهزة لاسلكية=١٢، نقاط وصول=٢',
        ),
        {
          'wifiUsers': 40,
          'wifiWired': 8,
          'wifiClients': 12,
          'wifiAccessPoints': 2,
        },
      );
      expect(
        ChatTurnContinuity.wifiRequirementsEdit(
          'set requirements: users=40, something else=2',
        ),
        isEmpty,
      );
    },
  );

  test('Arabic repeat retains exact previous device, value and CLI text', () {
    const previous =
        'For R3 use `192.168.40.28/28`. Verify with `show ip route`.';
    final a = ChatTurnContinuity.reply(
      'repeat in Arabic',
      previousQuestion: 'what gateway?',
      previousAnswer: previous,
      routers: 3,
      hasPlan: true,
    );
    expect(a, contains(previous));
    expect(a, contains('لم أغيّر مخطط الشبكة'));
  });
}
