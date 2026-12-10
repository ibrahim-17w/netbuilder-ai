import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/casual_english.dart';
import 'package:net_builder/services/config_auditor_service.dart';
import 'package:net_builder/services/offline_assistant_service.dart';

void main() {
  test(
    'looksLikeRunningConfig strictly distinguishes configs from show outputs',
    () {
      expect(
        ConfigAuditorService.looksLikeRunningConfig(
          '''R1# show ip interface brief
Interface              IP-Address      OK? Method Status                Protocol
GigabitEthernet0/0     192.168.1.1     YES manual up                    up''',
        ),
        isFalse,
      );
      expect(
        ConfigAuditorService.looksLikeRunningConfig('''ipconfig /all
IPv4 Address. . : 192.168.1.25
Subnet Mask . . : 255.255.255.0'''),
        isFalse,
      );
      expect(
        ConfigAuditorService.looksLikeRunningConfig(
          'how do i configure ospf area 0 across two routers?',
        ),
        isFalse,
      );
      expect(
        ConfigAuditorService.looksLikeRunningConfig('''hostname R1
interface GigabitEthernet0/0
 ip address 192.168.1.1 255.255.255.0
line vty 0 4
 transport input telnet'''),
        isTrue,
      );
    },
  );

  test(
    'Cisco IOS vulnerable config audit detects issues, scores low, and avoids secret invention',
    () {
      const cfg = '''hostname Edge-SW1
enable password mysecretpass
ip http server
snmp-server community public RO
snmp-server community private RW
interface FastEthernet0/1
 switchport mode access
line vty 0 4
 transport input telnet''';

      final report = ConfigAuditorService.audit(cfg);
      expect(report.vendor, ConfigVendor.ciscoIos);
      expect(report.devicesAudited, ['Edge-SW1']);
      expect(report.score, lessThan(60));
      final ids = report.findings.map((f) => f.id).toSet();
      expect(
        ids,
        containsAll([
          'cisco-enable-password',
          'cisco-password-encryption',
          'cisco-http-server',
          'cisco-snmp-community',
          'cisco-vlan1-FastEthernet0/1',
          'cisco-l2-hardening-FastEthernet0/1',
          'cisco-dhcp-snooping',
          'cisco-vty-telnet',
          'cisco-vty-acl',
        ]),
      );
      expect(report.remediationScript, contains('<STRONG-SECRET>'));
      expect(report.remediationScript, isNot(contains('mysecretpass')));
    },
  );

  test('MikroTik, FortiGate, and Junos configs are detected and audited', () {
    const mikrotik = '''/system identity
set name=MT-Edge
/ip service
set telnet disabled=no port=23
set www disabled=no port=80
/ip firewall filter
add chain=forward action=accept''';
    final mtReport = ConfigAuditorService.audit(mikrotik);
    expect(mtReport.vendor, ConfigVendor.mikrotik);
    expect(
      mtReport.findings.map((f) => f.id),
      containsAll(['mikrotik-svc-telnet', 'mikrotik-input-drop']),
    );

    const fortigate = '''config system global
 set hostname "FG-Core"
config system interface
 set allowaccess ping https telnet
config firewall policy
 edit 1
  set srcaddr "all"
  set dstaddr "all"
  set service "ALL"
  set action accept
 next
end''';
    final fgReport = ConfigAuditorService.audit(fortigate);
    expect(fgReport.vendor, ConfigVendor.fortigate);
    expect(
      fgReport.findings.map((f) => f.id),
      containsAll(['fg-allowaccess', 'fg-any-any-accept']),
    );

    const junos = '''set system host-name SRX-1
set system services telnet
set system services ssh root-login allow''';
    final jReport = ConfigAuditorService.audit(junos);
    expect(jReport.vendor, ConfigVendor.junos);
    expect(
      jReport.findings.map((f) => f.id),
      containsAll(['junos-plaintext-svc', 'junos-ssh-root']),
    );
  });

  test(
    'Cross-device audit detects duplicate IP, subnet mask mismatch, OSPF area mismatch, and native VLAN mismatch',
    () {
      const multi = '''hostname R1
interface GigabitEthernet0/0
 ip address 10.0.0.1 255.255.255.252
interface GigabitEthernet0/1
 ip address 172.16.1.1 255.255.255.0
router ospf 1
 network 10.0.0.0 0.0.0.3 area 0
interface GigabitEthernet0/2
 switchport mode trunk
 switchport trunk native vlan 10
!
hostname R2
interface GigabitEthernet0/0
 ip address 10.0.0.2 255.255.255.0
interface GigabitEthernet0/1
 ip address 172.16.1.1 255.255.255.0
router ospf 1
 network 10.0.0.0 0.0.0.3 area 1
interface GigabitEthernet0/2
 switchport mode trunk
 switchport trunk native vlan 99''';

      final report = ConfigAuditorService.audit(multi);
      expect(report.devicesAudited, ['R1', 'R2']);
      final ids = report.findings.map((f) => f.id).toSet();
      expect(ids.any((id) => id.startsWith('cross-dup-ip-172.16.1.1')), isTrue);
      expect(ids.any((id) => id.startsWith('cross-mask-')), isTrue);
      expect(ids.any((id) => id.startsWith('cross-ospf-area-')), isTrue);
      expect(ids.contains('cross-native-vlan'), isTrue);
    },
  );

  test('Arabic audit framing keeps every finding and redacts every secret', () {
    const cfg = '''hostname Edge-SW1
enable password mysecretpass
ip http server
snmp-server community public RO
interface FastEthernet0/1
 switchport mode access
line vty 0 4
 transport input telnet''';
    final report = ConfigAuditorService.audit(cfg);
    final ar = report.toMarkdown(arabic: true);
    expect(ar, contains('### تدقيق أمان وتطابق إعدادات الشبكة'));
    expect(ar, contains('**النتيجة:**'));
    expect(ar, contains('**الأجهزة:**'));
    expect(ar, contains('**الملاحظات:**'));
    expect(ar, contains('**الدليل:**'));
    expect(ar, contains('**سكربت الإصلاح القابل للنسخ:**'));
    expect(ar, contains('<STRONG-SECRET>'));
    expect(ar, contains('Edge-SW1'));
    expect(ar, isNot(contains('mysecretpass')));
    // The English report stays exactly what it was before Arabic framing.
    final en = report.toMarkdown();
    expect(
      en,
      startsWith('### Multi-Vendor Configuration Security & Consistency Audit'),
    );
    expect(en, contains('Copyable Remediation Script:'));
  });

  test('Arabic running-config paste is audited and answered in Arabic', () {
    const pasted = '''hostname Core-R1
service password-encryption
enable password cisco123
interface GigabitEthernet0/0
 description وصلة الإنترنت الرئيسية
 ip address 192.168.10.1 255.255.255.0
line vty 0 4
 transport input telnet''';
    final reply = OfflineAssistantService.reply(
      rawText: pasted,
      normalized: CasualEnglish.normalize(pasted),
      target: 'packet-tracer',
    );
    expect(reply.intent, 'howto');
    expect(reply.text, contains('تدقيق أمان وتطابق إعدادات الشبكة'));
    expect(reply.text, contains('<STRONG-SECRET>'));
    expect(reply.text, isNot(contains('cisco123')));
  });

  test(
    'OfflineAssistantService routes pasted running-config directly to ConfigAuditorService',
    () {
      const pasted = '''hostname Core-R1
service password-encryption
enable password cisco123
interface GigabitEthernet0/0
 ip address 192.168.10.1 255.255.255.0
line vty 0 4
 transport input telnet''';
      final reply = OfflineAssistantService.reply(
        rawText: pasted,
        normalized: CasualEnglish.normalize(pasted),
        target: 'packet-tracer',
      );
      expect(reply.intent, 'howto');
      expect(reply.text, contains('Audit'));
      expect(reply.text, contains('Core-R1'));
      expect(reply.text, contains('Telnet'));
      expect(reply.text, contains('<STRONG-SECRET>'));
      expect(reply.text, isNot(contains('cisco123')));
    },
  );
}
