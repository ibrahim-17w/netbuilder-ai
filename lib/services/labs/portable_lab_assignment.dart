import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';

import 'graded_lab_catalog.dart';
import 'lab_grading.dart';

/// Student-facing material only. Do not serialize a GradedLab or read an
/// attempt, user's local starter, answer key, or private objective parameters.
class PortableLabAssignment {
  final Uint8List bytes;
  final bool includedStarter;

  PortableLabAssignment._(this.bytes, this.includedStarter);

  static const _publicStarters = <String>{
    GradedLabCatalog.trunkRepairStarter,
    GradedLabCatalog.ospfRepairStarter,
  };
  static final _privateLine = RegExp(
    r'(?:\b(?:password|passphrase|secret|token|credential|api[ _-]?key|private[ _-]?key|solution|answer[ _-]?key)\b|\b(?:running|startup)[- ]config\b|(?:https?|file)://|[a-z]:[\\/]|(?:^|\s)(?:/|\\\\)\S|كلمة (?:المرور|السر)|مفتاح (?:خاص|سري)|الإجابة النموذجية)',
    caseSensitive: false,
    multiLine: true,
  );

  static Future<PortableLabAssignment> create(
    GradedLab lab, {
    String publicInstructions = '',
    AssetBundle? bundle,
  }) async {
    final published = lab.custom ? null : GradedLabCatalog.byId(lab.id);
    final instruction = publicInstructions.trim();
    if (instruction.length > 4000 || _privateLine.hasMatch(instruction)) {
      throw const FormatException(
        'Remove private information from the public instructions.',
      );
    }
    Uint8List? starter;
    final asset = published?.starterAsset;
    if (_publicStarters.contains(asset)) {
      try {
        final data = await (bundle ?? rootBundle).load(asset!);
        if (data.lengthInBytes > 0 && data.lengthInBytes <= 1024 * 1024) {
          starter = data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
        }
      } on FlutterError {
        // A missing local asset must not make the ZIP claim it shipped.
      }
    }
    String section(String title, List<String> elements) => elements.isEmpty
        ? ''
        : '\n$title\n${elements.map((value) => '- $value').join('\n')}\n';
    String brief(bool ar) {
      final title = published == null
          ? (ar ? 'تمرين مخصص' : 'Custom assignment')
          : (ar ? published.titleAr : published.title);
      final text = published == null
          ? instruction
          : (ar ? published.briefAr : published.briefEn);
      final starterText = starter != null
          ? (ar
                ? 'يتضمن هذا الأرشيف ملف starter.pkt.'
                : 'This ZIP includes starter.pkt.')
          : (ar
                ? 'لا يوجد ملف ابتدائي داخل هذا الأرشيف.'
                : 'No starter file is included in this ZIP.');
      final rows = published?.objectives ?? lab.objectives;
      final paragraphs = [
        title,
        if (text.isNotEmpty) text,
        if (published != null) ...[
          section(
            ar ? 'النتائج المطلوبة' : 'Required outcomes',
            ar ? published.outcomesAr : published.outcomesEn,
          ),
          section(
            ar ? 'خيارات مرنة' : 'Flexible choices',
            ar ? published.flexibleAr : published.flexibleEn,
          ),
          section(
            ar ? 'تحقق داخل المحاكي' : 'Simulator verification',
            ar ? published.notGradedAr : published.notGradedEn,
          ),
        ],
        section(ar ? 'معايير التقييم وأوزانها' : 'Rubric criteria and weights', [
          for (final row in rows)
            '${published == null ? _publicType(row.type, ar) : (ar ? row.titleAr : row.title)}: ${row.points} ${ar ? 'نقطة' : (row.points == 1 ? 'point' : 'points')}',
        ]),
        starterText,
      ].join('\n\n');
      return '$paragraphs\n';
    }

    return PortableLabAssignment._(
      _zip({
        'instructions-en.txt': Uint8List.fromList(utf8.encode(brief(false))),
        'instructions-ar.txt': Uint8List.fromList(utf8.encode(brief(true))),
        'starter.pkt': ?starter,
      }),
      starter != null,
    );
  }

  static String _publicType(LabRequirementType type, bool ar) {
    final (en, arabic) = switch (type) {
      LabRequirementType.vlanDefined => ('VLAN definitions', 'تعريفات VLAN'),
      LabRequirementType.accessVlan => (
        'Access port assignment',
        'تعيين منافذ الوصول',
      ),
      LabRequirementType.trunkCarries => (
        'VLANs carried over trunk',
        'شبكات VLAN المارة عبر الوصلة',
      ),
      LabRequirementType.ospfAllInArea ||
      LabRequirementType.ospfProcesses ||
      LabRequirementType.ospfNetworkArea => (
        'Saved OSPF setup',
        'إعداد OSPF المحفوظ',
      ),
      LabRequirementType.transitAddressed ||
      LabRequirementType.lanAddressed ||
      LabRequirementType.interfaceAddress => ('Addressing', 'العنونة'),
      LabRequirementType.dhcpPool => ('DHCP scope', 'نطاق DHCP'),
      LabRequirementType.dhcpRelay => ('DHCP relay', 'ترحيل DHCP'),
      LabRequirementType.hostsDhcp => (
        'Host DHCP settings',
        'إعدادات DHCP على الأجهزة',
      ),
      LabRequirementType.hostPathToRouter => (
        'Host-to-router path',
        'مسار الجهاز نحو الموجّه',
      ),
      LabRequirementType.sshConfigured => (
        'Saved SSH settings',
        'إعدادات SSH المحفوظة',
      ),
      LabRequirementType.portSecurity => ('Port security', 'أمان المنافذ'),
      LabRequirementType.devicesOfType => (
        'Required devices',
        'الأجهزة المطلوبة',
      ),
      LabRequirementType.savedCommands => (
        'Saved configuration criterion',
        'معيار الإعداد المحفوظ',
      ),
    };
    return ar ? arabic : en;
  }

  /// Tiny stored ZIP: fixed safe file names, capped sizes, no filesystem
  /// reads/writes or extra dependency. The two text files remain plain UTF-8.
  static Uint8List _zip(Map<String, Uint8List> entries) {
    final out = BytesBuilder(copy: false), central = BytesBuilder(copy: false);
    void u16(BytesBuilder target, int n) =>
        target.add([n & 255, (n >> 8) & 255]);
    void u32(BytesBuilder target, int n) {
      u16(target, n);
      u16(target, n >> 16);
    }

    for (final entry in entries.entries) {
      final name = ascii.encode(entry.key), size = entry.value.length;
      final offset = out.length, crc = _crc32(entry.value);
      void header(BytesBuilder target) {
        u16(target, 20); // version needed
        u16(target, 0); // flags: fixed ASCII names
        u16(target, 0); // stored
        u16(target, 0); // DOS time
        u16(target, 33); // 1980-01-01
        u32(target, crc);
        u32(target, size);
        u32(target, size);
        u16(target, name.length);
        u16(target, 0); // extra length
      }

      u32(out, 0x04034b50);
      header(out);
      out.add(name);
      out.add(entry.value);
      u32(central, 0x02014b50);
      u16(central, 20);
      header(central);
      for (var i = 0; i < 3; i++) {
        u16(central, 0); // comment length, disk number, internal attributes
      }
      u32(central, 0); // external attributes
      u32(central, offset);
      central.add(name);
    }
    final size = central.length, offset = out.length;
    out.add(central.takeBytes());
    u32(out, 0x06054b50);
    u16(out, 0);
    u16(out, 0);
    u16(out, entries.length);
    u16(out, entries.length);
    u32(out, size);
    u32(out, offset);
    u16(out, 0);
    return out.takeBytes();
  }

  static int _crc32(Uint8List data) {
    var crc = 0xffffffff;
    for (final byte in data) {
      crc ^= byte;
      for (var i = 0; i < 8; i++) {
        crc = (crc >>> 1) ^ ((crc & 1) == 0 ? 0 : 0xedb88320);
      }
    }
    return (crc ^ 0xffffffff) & 0xffffffff;
  }
}
