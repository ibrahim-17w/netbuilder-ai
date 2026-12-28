import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/request_requirement.dart';
import 'package:net_builder/services/net_design_knowledge.dart';
import 'package:net_builder/services/offline_assistant_service.dart';
import 'package:net_builder/services/request_understanding/target_capability_service.dart';

void main() {
  test('knowledge of a technology does not qualify it for export', () {
    final reply = OfflineAssistantService.reply(
      rawText: 'Explain learn nat64 prefix through router advertisement?',
      normalized: 'Explain learn nat64 prefix through router advertisement?',
      target: 'packet-tracer',
    );
    final lesson = NetDesignKnowledge.byId('study-pref64-announcement')!;
    expect(reply.text, contains(lesson.advice));
    expect(reply.text, contains('design-only'));

    final cap = TargetCapabilityService.forRequirement(
      Requirement(
        id: 'pref64',
        subject: 'routing',
        property: 'routingProtocol',
        value: 'nat64',
        scope: RequirementScope.project('test'),
      ),
      target: 'packet-tracer',
    );
    expect(cap.generate.isSupported, isFalse);
    expect(cap.liveCheck.isSupported, isFalse);
  });

  test('a supported DHCP phase is not a live verification result', () {
    final cap = TargetCapabilityService.forRequirement(
      Requirement(
        id: 'dhcp',
        subject: 'SRV1',
        property: 'service',
        value: 'dhcp',
        scope: RequirementScope.project('test'),
      ),
      target: 'packet-tracer',
    );
    expect(cap.generate.status, TargetSupportStatus.supported);
    expect(cap.readBack.status, TargetSupportStatus.supported);
    expect(cap.liveCheck.status, TargetSupportStatus.unknown);
    const prompt = 'لماذا المجموعة المحفوظة لا تثبت أن العميل حصل على العقد؟';
    final reply = OfflineAssistantService.reply(
      rawText: prompt,
      normalized: prompt,
      target: 'packet-tracer',
    );
    expect(
      reply.text,
      contains(
        NetDesignKnowledge.byId('qualify-pkt-dhcp-server-vs-client')!.adviceAr,
      ),
    );
  });

  test('unsupported area stays unsupported even though OSPF is known', () {
    TargetFeatureCapability area(int n) =>
        TargetCapabilityService.forRequirement(
          Requirement(
            id: 'ospf',
            subject: 'routing',
            property: 'ospfArea',
            value: n,
            scope: RequirementScope.project('test'),
          ),
          target: 'packet-tracer',
        );
    expect(
      NetDesignKnowledge.byId('qualify-pkt-router-neighbor-vs-lan'),
      isNotNull,
    );
    expect(area(0).generate.status, TargetSupportStatus.supported);
    expect(area(10).generate.status, TargetSupportStatus.unsupported);
    expect(area(10).liveCheck.isSupported, isFalse);
  });
}
