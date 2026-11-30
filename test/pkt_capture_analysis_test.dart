// The phone's own reader for a picked capture: no engine, no Python.
//
// The reported failure was a phone refusing a file it could decrypt, with an
// error about live Packet Tracer control. These tests pin the two answers the
// chat needs before it says anything - what is this file, and what is in it -
// to the codec that is on the device.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/pkt/pkt_capture_analysis.dart';
import 'package:net_builder/services/pkt/pkt_codec.dart';
import 'package:net_builder/services/pkt_analysis_chat.dart';

const seedPath = 'sidecar/demo-lab.pkt';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('nb_capture'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  File write(String name, List<int> bytes) {
    final file = File('${tmp.path}/$name')..writeAsBytesSync(bytes);
    return file;
  }

  group('identify', () {
    test('a real save is recognised by decoding it', () async {
      final ident = await PktCaptureAnalysis.identify(seedPath);
      expect(ident['isPkt'], isTrue);
      expect(ident['kind'], 'pkt');
      expect(ident['message'], isEmpty);
    });

    test('a text file is refused in plain words, not a decode error', () async {
      final file = write('notes.txt', 'this is not a save'.codeUnits);
      final ident = await PktCaptureAnalysis.identify(
        file.path,
        name: 'notes.txt',
      );
      expect(ident['isPkt'], isFalse);
      expect(ident['kind'], 'unknown');
      expect('${ident['message']}', contains('notes.txt'));
      expect('${ident['message']}', contains('not a Packet Tracer save'));
    });

    test('a pcap gets an explanation naming the format', () async {
      final file = write('capture.pcap', [
        0xD4,
        0xC3,
        0xB2,
        0xA1,
        2,
        0,
        4,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        0,
        0,
        0,
        ...List<int>.filled(64, 0),
      ]);
      final ident = await PktCaptureAnalysis.identify(file.path);
      expect(ident['isPkt'], isFalse);
      expect(ident['kind'], 'pcap');
      expect('${ident['message']}', contains('.pcap'));
      expect('${ident['message']}', contains('not a Packet Tracer save'));
    });

    test('plain XML is named as XML, not read as a save', () async {
      final file = write(
        'decoded.xml',
        '<PACKETTRACER5><NETWORK/></PACKETTRACER5>'.codeUnits,
      );
      final ident = await PktCaptureAnalysis.identify(file.path);
      expect(ident['isPkt'], isFalse);
      expect(ident['kind'], 'xml');
      expect('${ident['message']}', contains('plain XML'));
    });

    test('an empty file says it is empty', () async {
      final file = write('empty.pkt', const []);
      final ident = await PktCaptureAnalysis.identify(file.path);
      expect(ident['isPkt'], isFalse);
      expect(ident['kind'], 'empty');
    });

    test('a missing file is reported, not thrown', () async {
      final ident = await PktCaptureAnalysis.identify('${tmp.path}/gone.pkt');
      expect(ident['isPkt'], isFalse);
      expect(ident['kind'], 'missing');
    });
  });

  group('audit', () {
    test('reads the devices and links out of a real save', () async {
      final report = await PktCaptureAnalysis.audit(seedPath, project: 'p1');
      expect(report['mode'], 'on-device');
      expect((report['devices'] as List), isNotEmpty);
      expect((report['links'] as List), isNotEmpty);
      expect(report['summary'] is Map, isTrue);
    });

    test(
      'a duplicate address becomes a finding with a device and severity',
      () async {
        String device(String name, String ref) =>
            '<DEVICE><ENGINE><TYPE customModel="" model="2811">Router</TYPE>'
            '<NAME translate="true">$name</NAME>'
            '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
            '<RUNNINGCONFIG><LINE>hostname $name</LINE>'
            '<LINE>interface g0/0</LINE>'
            '<LINE> ip address 10.5.5.5 255.255.255.0</LINE>'
            '</RUNNINGCONFIG></ENGINE></DEVICE>';
        const link =
            '<LINK><FROM>save-ref-id:1</FROM><PORT>g0/0</PORT>'
            '<TO>save-ref-id:2</TO><PORT>g0/0</PORT>'
            '<TYPE>eCrossOver</TYPE></LINK>';
        final xml =
            '<PACKETTRACER5><NETWORK><DEVICES>'
            '${device('R1', '1')}${device('R2', '2')}'
            '</DEVICES><LINKS>$link</LINKS></NETWORK></PACKETTRACER5>';
        final report = await PktCaptureAnalysis.audit(
          write('dup.pkt', encryptPkt(xml)).path,
        );
        final rows = (report['findingRows'] as List).cast<Map>();
        final dup = rows.firstWhere(
          (r) => r['kind'] == 'duplicate_interface_address',
        );
        expect(dup['severity'], 'high');
        expect('${dup['device']}', isNotEmpty);
        expect('${dup['text']}', contains('10.5.5.5'));
        expect(
          (report['findings'] as List),
          contains('${dup['kind']}: ${dup['text']}'),
        );
      },
    );

    test('the chat snapshot keeps report-level findings', () async {
      String device(String name, String ref) =>
          '<DEVICE><ENGINE><TYPE customModel="" model="2811">Router</TYPE>'
          '<NAME translate="true">$name</NAME>'
          '<SAVE_REF_ID>save-ref-id:$ref</SAVE_REF_ID>'
          '<RUNNINGCONFIG><LINE>hostname $name</LINE>'
          '<LINE>interface g0/0</LINE>'
          '<LINE> ip address 10.6.6.6 255.255.255.0</LINE>'
          '</RUNNINGCONFIG></ENGINE></DEVICE>';
      const link =
          '<LINK><FROM>save-ref-id:1</FROM><PORT>g0/0</PORT>'
          '<TO>save-ref-id:2</TO><PORT>g0/0</PORT>'
          '<TYPE>eCrossOver</TYPE></LINK>';
      final xml =
          '<PACKETTRACER5><NETWORK><DEVICES>'
          '${device('R1', '1')}${device('R2', '2')}'
          '</DEVICES><LINKS>$link</LINKS></NETWORK></PACKETTRACER5>';
      final report = await PktCaptureAnalysis.audit(
        write('dup2.pkt', encryptPkt(xml)).path,
      );
      final snapshot = PktAnalysisChat.snapshot(
        report,
        path: 'dup2.pkt',
        name: 'dup2.pkt',
      );
      final findings = (snapshot['findings'] as List).cast<Map>();
      expect(findings, isNotEmpty);
      expect('${findings.first['device']}', isNotEmpty);
      expect('${findings.first['severity']}', isNotEmpty);
      final text = PktAnalysisChat.reportText(snapshot);
      expect(text, contains('10.6.6.6'));
    });
  });
}
