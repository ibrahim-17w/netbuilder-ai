import 'dart:convert';
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:xml/xml.dart';

import '../models/network_intent.dart';
import '../models/request_requirement.dart';
import 'pkt/pkt_config_preservation.dart';
import 'network_math.dart';
import 'network_tools.dart';
import 'packet_tracer/catalog.dart';
import 'pkt/pkt_codec.dart';
import 'pkt/pkt_engine_builder.dart' show iterPortSpans;
import 'pkt/seed_library.dart';

/// A structure-level conversion from a Packet Tracer save to the app's plan.
///
/// The source file is never modified. The converted plan keeps recognized
/// devices, model names, cable endpoints, IOS interface addresses, and the
/// DHCP pools and DNS records saved in device configs or supported server
/// panels. Other GUI settings, scenario state, and unrecognized metadata may
/// not be carried into a regenerated .pkt, so callers must show the fidelity note.
class ImportedPktPlan {
  final NetworkIntent intent;
  final List<String> preservedDetails;
  final List<String> limitations;
  final AttachmentSource? source;
  final List<Requirement> observedRequirements;

  const ImportedPktPlan({
    required this.intent,
    this.preservedDetails = const [],
    required this.limitations,
    this.source,
    this.observedRequirements = const [],
  });

  /// Facts observed in the saved source, never reconstructed plan defaults.
  /// Import intent is supplied by the user; these facts are not user claims or
  /// proof of live verification. Caller commits them atomically with the plan.
  List<Requirement> importedRequirements({
    required String projectId,
    String turnId = '',
  }) => [
    for (final requirement in observedRequirements)
      requirement.copyWith(
        id: '${requirement.id}@${turnId.isEmpty ? projectId : turnId}',
        origin: RequirementOrigin.imported,
        sourceTurnId: turnId,
        scope: requirement.scope.kind == RequirementScopeKind.project
            ? RequirementScope.project(projectId)
            : requirement.scope,
      ),
  ];
}

class PktPlanImportService {
  const PktPlanImportService._();

  static const int backgroundThresholdBytes = 256 * 1024;

  static ImportedPktPlan fromBytes(
    List<int> bytes, {
    String projectName = 'Imported network',
    String attachmentId = '',
    String sourceName = '',
    void Function(String stage, double progress)? onProgress,
  }) {
    onProgress?.call('Reading the Packet Tracer save', 0.04);
    final hash = sha256.convert(bytes).toString();
    final document = utf8.decode(decryptPkt(bytes), allowMalformed: true);
    onProgress?.call('Reading devices and connections', 0.1);
    return _fromXml(
      document,
      projectName: projectName,
      onProgress: onProgress,
      source: AttachmentSource(
        attachmentId: attachmentId.isEmpty ? 'sha256:$hash' : attachmentId,
        contentHash: hash,
        name: sourceName,
        mimeType: 'application/x-packet-tracer',
        uncertainty: 'structural_import; not_live_verified',
        incomplete: true,
      ),
    );
  }

  @visibleForTesting
  static ImportedPktPlan fromXml(
    String document, {
    String projectName = 'Imported network',
    String attachmentId = '',
    String sourceName = '',
    void Function(String stage, double progress)? onProgress,
  }) {
    final hash = sha256.convert(utf8.encode(document)).toString();
    return _fromXml(
      document,
      projectName: projectName,
      onProgress: onProgress,
      source: AttachmentSource(
        attachmentId: attachmentId.isEmpty ? 'sha256:$hash' : attachmentId,
        contentHash: hash,
        name: sourceName,
        mimeType: 'application/xml',
        uncertainty: 'structural_import; not_live_verified',
      ),
    );
  }

  static ImportedPktPlan _fromXml(
    String document, {
    required String projectName,
    required AttachmentSource source,
    void Function(String stage, double progress)? onProgress,
  }) {
    final library = SeedLibrary.fromXml(document);
    if (library.devices.isEmpty) {
      throw const PktFormatError(
        'No supported Packet Tracer devices were found in this file.',
      );
    }

    final nodes = <NetNode>[];
    final refs = <String, String>{};
    final configByName = <String, List<String>>{};
    final portEntriesByName = <String, List<_SavedPortEntry>>{};
    final layout = <String, Offset?>{};
    final blocks = SeedLibrary.deviceBlocksOf(document);
    var index = 0;
    final recognized = library.devices.length;
    for (final block in blocks) {
      final source = SeedLibrary.deviceFromBlock(block);
      if (source == null) continue;
      index++;
      final rawName = _unescape(source.name).trim();
      final name = rawName.isEmpty ? 'Device $index' : rawName;
      final model = source.model.trim().isEmpty
          ? source.customModel.trim()
          : source.model.trim();
      final type = _normalizedType(source.type, model);
      final modules = _installedModules(block);
      final config = _runningConfig(block);
      final savedPorts = _savedPortEntries(block);
      portEntriesByName[name] = savedPorts;
      final rules = {
        ..._configServiceRules(config),
        ..._guiServiceRules(block),
      };
      if (deviceKindOf(type)?.ipConfig ?? false) {
        final hasDhcpPort = savedPorts.any((p) => p.dhcp == 'true');
        final hasStaticPort = savedPorts.any(
          (p) => p.dhcp != 'true' && p.hasValidStaticIpv4,
        );
        if (hasDhcpPort && !hasStaticPort) {
          rules['addressing'] = {'mode': 'dhcp'};
        }
      }
      final services = _enabledServices(block);
      // Routers keep DHCP/DNS in IOS lines instead of a GUI panel, so a
      // parsed pool or record promotes the matching role into services.
      // Intrinsic device rules ('addressing', 'wireless') are not server roles.
      for (final role in rules.keys) {
        if (role == 'addressing' || role == 'wireless') continue;
        if (!services.contains(role)) services.add(role);
      }
      final node = NetNode(
        name: name,
        type: type,
        model: model.isEmpty ? null : model,
        // Preserve the source hardware request. A later compatibility check
        // can explain when the installed build library lacks this exact model.
        exactModel: model.isNotEmpty,
        modules: modules,
        services: services,
        serviceRules: rules,
      );
      nodes.add(node);
      final position = _logicalPosition(block);
      if (position != null) layout[name] = position;
      configByName[name] = config;
      final ref = RegExp(
        r'<SAVE_REF_ID>save-ref-id:([^<]+)</SAVE_REF_ID>',
      ).firstMatch(block)?.group(1);
      if (ref != null && ref.isNotEmpty) refs[ref] = name;
      if (recognized > 0) {
        onProgress?.call(
          'Reading devices ($index of $recognized)',
          0.1 + (index / recognized) * 0.55,
        );
      }
    }

    final links = <NetLink>[];
    final linkMatches = RegExp(
      r'<LINK>.*?</LINK>',
      dotAll: true,
    ).allMatches(document).toList(growable: false);
    var linkIndex = 0;
    for (final match in linkMatches) {
      linkIndex++;
      final block = match.group(0)!;
      final fromRef =
          RegExp(
            r'<FROM>save-ref-id:([^<]+)</FROM>',
          ).firstMatch(block)?.group(1) ??
          '';
      final toRef =
          RegExp(r'<TO>save-ref-id:([^<]+)</TO>').firstMatch(block)?.group(1) ??
          '';
      final a = refs[fromRef];
      final b = refs[toRef];
      if (a == null || b == null) continue;
      final aIf = _portAfter(block, '<FROM>');
      final bIf = _portAfter(block, '<TO>');
      final typeTags = RegExp(r'<TYPE>([^<]*)</TYPE>')
          .allMatches(block)
          .map((item) => _unescape(item.group(1) ?? ''))
          .toList();
      final dce = typeTags.join(' ').toLowerCase().contains('serial')
          ? _dceEnd(a, aIf, b, bIf, configByName)
          : null;
      final cable = _cable(typeTags, dce);
      links.add(
        NetLink(
          a: a,
          aIf: aIf,
          b: b,
          bIf: bIf,
          cable: cable,
          exactPorts: aIf.isNotEmpty && bIf.isNotEmpty,
          dce: dce,
        ),
      );
      if (linkMatches.isNotEmpty) {
        onProgress?.call(
          'Reading cable endpoints ($linkIndex of ${linkMatches.length})',
          0.65 + (linkIndex / linkMatches.length) * 0.25,
        );
      }
    }

    final addressing = <InterfaceAddr>[];
    final vlans = <int>{};
    var routing = 'static';
    for (final entry in configByName.entries) {
      String? iface;
      for (final line in entry.value) {
        final clean = line.trim();
        final interface = RegExp(
          r'^interface\s+(\S+)',
          caseSensitive: false,
        ).firstMatch(clean);
        if (interface != null) {
          iface = interface.group(1);
          final vlan = RegExp(
            r'^Vlan(\d+)$',
            caseSensitive: false,
          ).firstMatch(iface ?? '');
          if (vlan != null) vlans.add(int.parse(vlan.group(1)!));
          continue;
        }
        final vlanLine = RegExp(
          r'^vlan\s+(\d+)',
          caseSensitive: false,
        ).firstMatch(clean);
        if (vlanLine != null) vlans.add(int.parse(vlanLine.group(1)!));
        final accessVlan = RegExp(
          r'^switchport\s+access\s+vlan\s+(\d+)',
          caseSensitive: false,
        ).firstMatch(clean);
        if (accessVlan != null) vlans.add(int.parse(accessVlan.group(1)!));
        final ipv4 = RegExp(
          r'^ip\s+address\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})',
          caseSensitive: false,
        ).firstMatch(clean);
        if (ipv4 != null && iface != null) {
          final prefix = NetworkMath.prefixFromMask(ipv4.group(2)!);
          if (prefix != null) {
            addressing.add(
              InterfaceAddr(
                node: entry.key,
                iface: iface,
                ipCidr: '${ipv4.group(1)}/$prefix',
              ),
            );
          }
        }
        final ipv6 = RegExp(
          r'^ipv6\s+address\s+(\S+)',
          caseSensitive: false,
        ).firstMatch(clean);
        if (ipv6 != null && iface != null && addressing.isNotEmpty) {
          final pos = addressing.lastIndexWhere(
            (item) => item.node == entry.key && item.iface == iface,
          );
          if (pos >= 0) {
            final prior = addressing[pos];
            addressing[pos] = InterfaceAddr(
              node: prior.node,
              iface: prior.iface,
              ipCidr: prior.ipCidr,
              ip6Cidr: ipv6.group(1),
            );
          }
        }
        if (RegExp(r'^router\s+ospf\b', caseSensitive: false).hasMatch(clean)) {
          routing = 'ospf';
        } else if (RegExp(
          r'^router\s+eigrp\b',
          caseSensitive: false,
        ).hasMatch(clean)) {
          routing = 'eigrp';
        } else if (RegExp(
          r'^router\s+bgp\b',
          caseSensitive: false,
        ).hasMatch(clean)) {
          routing = 'bgp';
        }
      }
    }

    // Endpoint devices (PC, Laptop, Server, Printer) store Desktop > IP
    // Configuration on hardware <PORT> elements rather than IOS running config.
    final linkedPortsByNode = <String, List<String>>{};
    for (final link in links) {
      if (link.aIf.isNotEmpty) {
        (linkedPortsByNode[link.a] ??= []).add(link.aIf);
      }
      if (link.bIf.isNotEmpty) {
        (linkedPortsByNode[link.b] ??= []).add(link.bIf);
      }
    }
    final nodesWithIosAddr = {
      for (final addr in addressing) addr.node.toLowerCase(),
    };
    final usedAddrKeys = {
      for (final addr in addressing)
        '${addr.node.toLowerCase()}|${addr.iface.toLowerCase()}',
    };
    for (final node in nodes) {
      if (!(deviceKindOf(node.type)?.ipConfig ?? false)) continue;
      if (nodesWithIosAddr.contains(node.name.toLowerCase())) continue;
      if ((node.serviceRules['addressing'] as Map?)?['mode'] == 'dhcp') {
        continue;
      }
      final availableLinkPorts = List<String>.from(
        linkedPortsByNode[node.name] ?? const <String>[],
      );
      for (final port
          in portEntriesByName[node.name] ?? const <_SavedPortEntry>[]) {
        if (port.dhcp == 'true' || !port.hasValidStaticIpv4) continue;
        final iface = _pickHostPortName(
          port: port,
          nodeType: node.type,
          availableLinkPorts: availableLinkPorts,
        );
        availableLinkPorts.remove(iface);
        final key = '${node.name.toLowerCase()}|${iface.toLowerCase()}';
        if (!usedAddrKeys.add(key)) continue;
        addressing.add(
          InterfaceAddr(
            node: node.name,
            iface: iface,
            ipCidr: '${port.ip}/${port.prefix}',
            ip6Cidr: port.ipv6,
          ),
        );
      }
    }

    final name = projectName.trim().isEmpty
        ? 'Imported network'
        : projectName.trim();
    final intent = NetworkIntent(
      projectName: name,
      nodes: nodes,
      links: links,
      addressing: addressing,
      vlans: vlans.toList()..sort(),
      routing: routing,
      layout: layout,
      importedConfigDigests: {
        for (final e in configByName.entries)
          if (e.value.isNotEmpty)
            e.key: PktConfigPreservation.fingerprint(e.value),
      },
      planningSource: 'packet-tracer-import',
      confidence: 0.8,
      assumptions: const [
        'This editable plan is a structural conversion of the selected Packet Tracer save.',
        'The original .pkt remains unchanged; generated copies may omit settings the editor cannot represent.',
      ],
    );
    final preserved = <String>[
      'Device names and exact model names for ${nodes.length} recognized devices.',
      'Installed hardware modules and saved canvas positions where present.',
      'Cable type, exact port endpoints, serial clock side, and IOS/host IPv4/IPv6 addresses where saved.',
      'Recognized VLAN IDs, routing protocol, and enabled server-service roles.',
    ];
    for (final node in nodes) {
      final dhcp = node.serviceRules['dhcp'];
      if (dhcp is Map) {
        final pools = (dhcp['pools'] as List?) ?? const [];
        if (pools.isNotEmpty) {
          preserved.add(
            'DHCP pools retained on ${node.name}: ${pools.length} pool(s).',
          );
        }
      }
      final dns = node.serviceRules['dns'];
      if (dns is Map) {
        final records = (dns['records'] as List?) ?? const [];
        if (records.isNotEmpty) {
          preserved.add(
            'DNS records retained on ${node.name}: ${records.length} record(s).',
          );
        }
      }
    }
    return ImportedPktPlan(
      intent: intent,
      source: source,
      observedRequirements: _observedRequirements(document, source),
      preservedDetails: preserved,
      limitations: const [
        'Service-pool records, account contents, and per-device GUI settings are summarized only when the editable plan has a matching field.',
        'Simulation scenarios, event lists, and unknown Packet Tracer save metadata are not editable in this plan.',
        'The original .pkt stays untouched. A new build is a separate file; review the retained and unsupported details before replacing any save.',
      ],
    );
  }

  /// Parse large saves away from the UI isolate. The worker reports coarse
  /// progress while decrypting and walking devices/cables, and the caller can
  /// cancel without waiting for a large file to finish.
  static Future<ImportedPktPlan> fromBytesInBackground(
    List<int> bytes, {
    String projectName = 'Imported network',
    String attachmentId = '',
    String sourceName = '',
    void Function(String stage, double progress)? onProgress,
    PktPlanImportTask? task,
    @visibleForTesting bool forceIsolate = false,
  }) async {
    if (!forceIsolate && bytes.length < backgroundThresholdBytes) {
      onProgress?.call('Reading the Packet Tracer save', 0.04);
      await Future<void>.delayed(Duration.zero);
      task?.throwIfCancelled();
      final result = fromBytes(
        bytes,
        projectName: projectName,
        attachmentId: attachmentId,
        sourceName: sourceName,
        onProgress: onProgress,
      );
      task?.throwIfCancelled();
      return result;
    }
    final worker = task ?? PktPlanImportTask();
    return worker.run(
      bytes,
      projectName: projectName,
      attachmentId: attachmentId,
      sourceName: sourceName,
      onProgress: onProgress,
    );
  }

  /// Whitelist source observations before converting a plan. Generated copper
  /// links, static routing, first-host DHCP ranges, fallback names, device
  /// defaults and inferred enabled services are deliberately not evidence.
  static List<Requirement> _observedRequirements(
    String document,
    AttachmentSource source,
  ) {
    final requirements = <Requirement>[];
    final seen = <String>{};
    final namesByRef = <String, String>{};
    final nameFrequency = <String, int>{};
    final devices = RegExp(
      r'<DEVICE(?:\s[^>]*)?>[\s\S]*?</DEVICE>',
    ).allMatches(document).toList();
    for (final device in devices) {
      final rawName = RegExp(
        r'<NAME(?:\s[^>]*)?>([^<]*)</NAME>',
      ).firstMatch(device.group(0)!)?.group(1);
      if (rawName != null && rawName.trim().isNotEmpty) {
        final name = _unescape(rawName).trim();
        nameFrequency[name] = (nameFrequency[name] ?? 0) + 1;
      }
    }
    void add({
      required String subject,
      required String property,
      required Object? value,
      required RequirementScope scope,
      required int start,
      required int end,
      required String location,
      bool unresolved = false,
    }) {
      final key = '$subject|$property|${scope.scopeId}|${jsonEncode(value)}';
      if (!seen.add(key)) return;
      requirements.add(
        Requirement(
          id: 'import-${source.contentHash}-${requirements.length}',
          subject: subject,
          property: property,
          value: unresolved ? null : value,
          scope: scope,
          origin: RequirementOrigin.imported,
          state: unresolved
              ? RequirementState.unresolved
              : RequirementState.active,
          sourceSpans: [
            SourceSpan.fromText(
              messageId: source.attachmentId,
              originalText: document,
              start: start,
              end: end,
              attachment: source.copyWith(
                location: location,
                uncertainty: unresolved
                    ? 'ambiguous_or_unsupported_source_value'
                    : source.uncertainty,
              ),
            ),
          ],
        ),
      );
    }

    for (final device in devices) {
      final block = device.group(0)!;
      if (SeedLibrary.deviceFromBlock(block) == null) continue;
      final nameMatch = RegExp(
        r'<NAME(?:\s[^>]*)?>([^<]*)</NAME>',
      ).firstMatch(block);
      if (nameMatch == null) continue;
      final name = _unescape(nameMatch.group(1)!).trim();
      if (name.isEmpty) continue;
      final ref = RegExp(
        r'<SAVE_REF_ID>save-ref-id:([^<]+)</SAVE_REF_ID>',
      ).firstMatch(block)?.group(1);
      final ambiguous = nameFrequency[name] != 1;
      if (ref != null && !ambiguous) namesByRef[ref] = name;
      final location = ref == null ? 'device:$name' : 'save-ref-id:$ref';
      final deviceScope = RequirementScope(
        kind: RequirementScopeKind.device,
        scopeId: name,
      );
      add(
        subject: 'device',
        property: 'device_name',
        value: name,
        scope: deviceScope,
        start: device.start + nameMatch.start,
        end: device.start + nameMatch.end,
        location: '$location/NAME',
        unresolved: ambiguous,
      );
      final model = RegExp(r'<TYPE\b[^>]*\bmodel="([^"]+)"').firstMatch(block);
      if (model != null) {
        add(
          subject: 'device',
          property: 'device_model',
          value: _unescape(model.group(1)!),
          scope: deviceScope,
          start: device.start + model.start,
          end: device.start + model.end,
          location: '$location/TYPE@model',
          unresolved: ambiguous,
        );
      }
      final type = RegExp(
        r'<TYPE(?:\s[^>]*)?>([^<]+)</TYPE>',
      ).firstMatch(block);
      if (type != null) {
        add(
          subject: 'device',
          property: 'device_type',
          value: _normalizedType(type.group(1)!, ''),
          scope: deviceScope,
          start: device.start + type.start,
          end: device.start + type.end,
          location: '$location/TYPE',
          unresolved: ambiguous,
        );
      }
      for (final module in RegExp(
        r'<SLOT>[\s\S]*?<MODEL>([^<]+)</MODEL>[\s\S]*?</SLOT>',
      ).allMatches(block)) {
        // The short MODEL tag is evidence, never the whole device XML.
        final tag = RegExp(
          r'<MODEL>([^<]+)</MODEL>',
        ).firstMatch(module.group(0)!)!;
        add(
          subject: 'device',
          property: 'installed_module',
          value: _unescape(tag.group(1)!),
          scope: deviceScope,
          start: device.start + module.start + tag.start,
          end: device.start + module.start + tag.end,
          location: '$location/SLOT/MODEL',
          unresolved: ambiguous,
        );
      }
      final running = RegExp(
        r'<RUNNINGCONFIG(?:\s[^>]*)?>[\s\S]*?</RUNNINGCONFIG>',
      ).firstMatch(block);
      String? iface;
      if (running != null) {
        for (final line in RegExp(
          r'<LINE>([\s\S]*?)</LINE>',
        ).allMatches(running.group(0)!)) {
          final clean = _unescape(line.group(1)!).trim();
          final interface = RegExp(
            r'^interface\s+(\S+)\s*$',
            caseSensitive: false,
          ).firstMatch(clean);
          if (interface != null) {
            iface = interface.group(1);
            continue;
          }
          if (clean == '!' || clean == 'exit' || clean == 'end') {
            iface = null;
            continue;
          }
          final start = device.start + running.start + line.start;
          final end = device.start + running.start + line.end;
          final ipv4 = RegExp(
            r'^ip\s+address\s+(\S+)\s+(\S+)\s*$',
            caseSensitive: false,
          ).firstMatch(clean);
          if (ipv4 != null && iface != null) {
            final prefix = NetworkMath.prefixFromMask(ipv4.group(2)!);
            add(
              subject: name,
              property: 'ipv4_address',
              value: prefix == null ? null : '${ipv4.group(1)}/$prefix',
              scope: RequirementScope(
                kind: RequirementScopeKind.linkInterface,
                scopeId: '$name/$iface',
              ),
              start: start,
              end: end,
              location: '$location/RUNNINGCONFIG/$iface',
              unresolved:
                  ambiguous ||
                  prefix == null ||
                  NetworkTools.ipToInt(ipv4.group(1)!) == null,
            );
          }
          final ipv6 = RegExp(
            r'^ipv6\s+address\s+(\S+)\s*$',
            caseSensitive: false,
          ).firstMatch(clean);
          if (ipv6 != null && iface != null) {
            // Conversion cannot retain an IPv6-only interface yet.
            final hasV4 = requirements.any(
              (r) =>
                  r.property == 'ipv4_address' &&
                  r.scope.scopeId == '$name/$iface' &&
                  r.state == RequirementState.active,
            );
            add(
              subject: name,
              property: 'ipv6_address',
              value: ipv6.group(1),
              scope: RequirementScope(
                kind: RequirementScopeKind.linkInterface,
                scopeId: '$name/$iface',
              ),
              start: start,
              end: end,
              location: '$location/RUNNINGCONFIG/$iface',
              unresolved: ambiguous || !hasV4,
            );
          }
          final routing = RegExp(
            r'^router\s+(ospf|eigrp|bgp|rip)\b',
            caseSensitive: false,
          ).firstMatch(clean);
          if (routing != null) {
            add(
              subject: 'network',
              property: 'routing_protocol',
              value: routing.group(1)!.toLowerCase(),
              scope: deviceScope,
              start: start,
              end: end,
              location: '$location/RUNNINGCONFIG',
              unresolved: ambiguous || routing.group(1)!.toLowerCase() == 'rip',
            );
          }
          final vlan = RegExp(
            r'^(?:vlan|switchport\s+access\s+vlan)\s+(\d+)\s*$',
            caseSensitive: false,
          ).firstMatch(clean);
          if (vlan != null) {
            add(
              subject: 'network',
              property: 'vlan_id',
              value: int.parse(vlan.group(1)!),
              scope: deviceScope,
              start: start,
              end: end,
              location: '$location/RUNNINGCONFIG',
              unresolved: ambiguous,
            );
          }
        }
      }
      final hasIosIpv4 = requirements.any(
        (r) =>
            r.subject == name &&
            r.property == 'ipv4_address' &&
            r.state == RequirementState.active,
      );
      if (!hasIosIpv4) {
        final fallbackPort = deviceKindOf(
          _normalizedType(
            RegExp(
                  r'<TYPE(?:\s[^>]*)?>([^<]+)</TYPE>',
                ).firstMatch(block)?.group(1) ??
                '',
            RegExp(
                  r'<TYPE\b[^>]*\bmodel="([^"]+)"',
                ).firstMatch(block)?.group(1) ??
                '',
          ),
        )?.port;
        for (final span in iterPortSpans(block)) {
          final portBlock = block.substring(span.$1, span.$2);
          final entry = _parsePortEntry(portBlock);
          if (entry == null ||
              entry.dhcp == 'true' ||
              !entry.hasValidStaticIpv4) {
            continue;
          }
          final ifaceName = entry.name.isNotEmpty
              ? entry.name
              : (fallbackPort ?? 'FastEthernet0');
          add(
            subject: name,
            property: 'ipv4_address',
            value: '${entry.ip}/${entry.prefix}',
            scope: RequirementScope(
              kind: RequirementScopeKind.linkInterface,
              scopeId: '$name/$ifaceName',
            ),
            start: device.start + span.$1,
            end: device.start + span.$2,
            location: '$location/PORT/$ifaceName',
            unresolved: ambiguous,
          );
        }
      }
      const roles = {
        'DHCP_SERVER': 'dhcp',
        'DNS_SERVER': 'dns',
        'HTTP_SERVER': 'http',
        'ACS_SERVER': 'aaa',
        'FTP_SERVER': 'ftp',
        'SYSLOG_SERVER': 'syslog',
        'NTP_SERVER': 'ntp',
        'TFTP_SERVER': 'tftp',
      };
      for (final role in roles.entries) {
        final enabled = RegExp(
          '<${role.key}>\\s*<ENABLED>1</ENABLED>',
        ).firstMatch(block);
        if (enabled == null) continue;
        add(
          subject: 'device',
          property: 'service_role',
          value: role.value,
          scope: deviceScope,
          start: device.start + enabled.start,
          end: device.start + enabled.end,
          location: '$location/${role.key}/ENABLED',
          unresolved: ambiguous,
        );
      }
    }
    for (final link in RegExp(r'<LINK>[\s\S]*?</LINK>').allMatches(document)) {
      final block = link.group(0)!;
      final from = RegExp(
        r'<FROM>save-ref-id:([^<]+)</FROM>\s*<PORT>([^<]*)</PORT>',
      ).firstMatch(block);
      final to = RegExp(
        r'<TO>save-ref-id:([^<]+)</TO>\s*<PORT>([^<]*)</PORT>',
      ).firstMatch(block);
      if (from == null || to == null) continue;
      final a = namesByRef[from.group(1)];
      final b = namesByRef[to.group(1)];
      if (a == null || b == null) continue;
      for (final endpoint in [(from, a, 'FROM'), (to, b, 'TO')]) {
        final port = _unescape(endpoint.$1.group(2)!);
        add(
          subject: endpoint.$2,
          property: 'link_endpoint',
          value: port,
          scope: RequirementScope(
            kind: RequirementScopeKind.linkInterface,
            scopeId: '$a/${from.group(2)}-$b/${to.group(2)}',
          ),
          start: link.start + endpoint.$1.start,
          end: link.start + endpoint.$1.end,
          location: 'link/${from.group(1)}-${to.group(1)}/${endpoint.$3}',
          unresolved: port.isEmpty,
        );
      }
    }
    return List.unmodifiable(requirements);
  }

  static List<String> _installedModules(String block) {
    final modules = <String>[];
    for (final slot in RegExp(
      r'<SLOT>.*?</SLOT>',
      dotAll: true,
    ).allMatches(block)) {
      for (final model in RegExp(
        r'<MODEL>\s*([^<\s]+)\s*</MODEL>',
      ).allMatches(slot.group(0)!)) {
        final value = _unescape(model.group(1) ?? '').trim();
        if (value.isNotEmpty && !modules.contains(value)) modules.add(value);
      }
    }
    return modules;
  }

  static Offset? _logicalPosition(String block) {
    final logical = RegExp(
      r'<LOGICAL>(.*?)</LOGICAL>',
      dotAll: true,
    ).firstMatch(block)?.group(1);
    if (logical == null) return null;
    final x = double.tryParse(
      RegExp(r'<X>\s*(-?\d+(?:\.\d+)?)\s*</X>').firstMatch(logical)?.group(1) ??
          '',
    );
    final y = double.tryParse(
      RegExp(r'<Y>\s*(-?\d+(?:\.\d+)?)\s*</Y>').firstMatch(logical)?.group(1) ??
          '',
    );
    if (x == null || y == null || !x.isFinite || !y.isFinite) return null;
    return Offset(x, y);
  }

  static String _normalizedType(String sourceType, String model) {
    final catalog = PacketTracerCatalog.instance;
    final recognized = catalog.device(model);
    if (recognized != null && recognized.type.isNotEmpty) {
      return recognized.type;
    }
    final type = sourceType.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]+'),
      '',
    );
    final fallback = sourceType
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return switch (type) {
      'router' => 'router',
      'switch' || 'multilayerswitch' => 'switch',
      'pc' || 'desktop' || 'desktopcomputer' => 'pc',
      'server' => 'server',
      'firewall' || 'asa' => 'firewall',
      'accesspoint' || 'wirelessaccesspoint' => 'wireless',
      'wirelessrouter' => 'wireless-router',
      'wirelesscontroller' || 'wlc' => 'wlc',
      'phone' || 'ipphone' => 'phone',
      'laptop' => 'laptop',
      'printer' => 'printer',
      'cloud' => 'cloud',
      'modem' || 'cablemodem' || 'dslmodem' => 'modem',
      'hub' => 'hub',
      'bridge' => 'bridge',
      'tablet' => 'tablet',
      'smartphone' || 'mobilephone' => 'smartphone',
      'tv' || 'smarttv' => 'tv',
      'homegateway' || 'iotgateway' => 'iot',
      _ => fallback.isEmpty ? 'unknown' : fallback,
    };
  }

  static List<String> _runningConfig(String block) {
    final section = RegExp(
      r'<RUNNINGCONFIG(?:\s[^>]*)?>(.*?)</RUNNINGCONFIG>',
      dotAll: true,
    ).firstMatch(block)?.group(1);
    if (section == null) return const [];
    return [
      for (final line in RegExp(
        r'<LINE>(.*?)</LINE>',
        dotAll: true,
      ).allMatches(section))
        _unescape(line.group(1) ?? ''),
    ];
  }

  static List<String> _enabledServices(String block) {
    final enabled = <String>[];
    void check(String name, String pattern) {
      if (RegExp(pattern).hasMatch(block)) {
        enabled.add(name);
      }
    }

    check('dhcp', r'<DHCP_SERVER>\s*<ENABLED>\s*1');
    check('dns', r'<DNS_SERVER>\s*<ENABLED>\s*1');
    // HTTP/HTTPS live strictly inside <HTTP_SERVER> / <HTTPS_SERVER>; stock
    // Server-PT templates carry <IOX_SEVICE><HTTPSENABLED>1</HTTPSENABLED> even
    // when web services are off, so an unscoped match creates false warnings.
    check(
      'http',
      r'<HTTP_SERVER(?:\s[^>]*)?>[\s\S]*?<ENABLED>\s*1\s*</ENABLED>[\s\S]*?</HTTP_SERVER>',
    );
    final httpsEnabled =
        RegExp(
          r'<HTTPS_SERVER(?:\s[^>]*)?>[\s\S]*?<HTTPSENABLED>\s*1\s*</HTTPSENABLED>[\s\S]*?</HTTPS_SERVER>',
        ).hasMatch(block) ||
        RegExp(
          r'<HTTP_SERVER(?:\s[^>]*)?>[\s\S]*?<HTTPSENABLED>\s*1\s*</HTTPSENABLED>[\s\S]*?</HTTP_SERVER>',
        ).hasMatch(block);
    if (httpsEnabled && !enabled.contains('http')) {
      enabled.add('http');
    }
    check('aaa', r'<ACS_SERVER>\s*<ENABLED>\s*1');
    check('ftp', r'<FTP_SERVER>\s*<ENABLED>\s*1');
    check(
      'email',
      block.contains('<EMAIL_SERVER')
          ? r'<EMAIL_SERVER(?:\s[^>]*)?>[\s\S]*?<SMTP_ENABLED>\s*1\s*</SMTP_ENABLED>[\s\S]*?</EMAIL_SERVER>'
          : r'<SMTP_ENABLED>\s*1',
    );
    check('syslog', r'<SYSLOG_SERVER>\s*<ENABLED>\s*1');
    check('ntp', r'<NTP_SERVER>\s*<ENABLED>\s*1');
    check('tftp', r'<TFTP_SERVER>\s*<ENABLED>\s*1');
    return enabled;
  }

  static String _portAfter(String block, String marker) {
    final at = block.indexOf(marker);
    if (at < 0) {
      return '';
    }
    return RegExp(
          r'<PORT>([^<]*)</PORT>',
        ).firstMatch(block.substring(at))?.group(1) ??
        '';
  }

  static String? _dceEnd(
    String a,
    String aIf,
    String b,
    String bIf,
    Map<String, List<String>> configByName,
  ) {
    bool hasClock(String name, String iface) {
      var active = false;
      for (final line in configByName[name] ?? const <String>[]) {
        final interface = RegExp(
          r'^interface\s+(\S+)',
          caseSensitive: false,
        ).firstMatch(line.trim());
        if (interface != null) {
          active = interface.group(1)!.toLowerCase() == iface.toLowerCase();
        }
        if (active &&
            RegExp(
              r'^clock\s+rate\b',
              caseSensitive: false,
            ).hasMatch(line.trim())) {
          return true;
        }
      }
      return false;
    }

    if (hasClock(a, aIf)) {
      return 'a';
    }
    if (hasClock(b, bIf)) {
      return 'b';
    }
    return null;
  }

  static String _cable(List<String> tags, String? dce) {
    final joined = tags.join(' ').toLowerCase();
    if (joined.contains('console')) {
      return 'console';
    }
    if (joined.contains('serial')) {
      return dce == 'a'
          ? 'serial-dce'
          : dce == 'b'
          ? 'serial-dte'
          : 'serial';
    }
    if (joined.contains('fiber')) {
      if (joined.contains('single')) {
        return 'fiber-single';
      }
      if (joined.contains('multi')) {
        return 'fiber-multi';
      }
      return 'fiber';
    }
    if (joined.contains('coax')) {
      return 'coaxial';
    }
    if (joined.contains('phone')) {
      return 'phone';
    }
    if (joined.contains('usb')) {
      return 'usb';
    }
    if (joined.contains('octal')) {
      return 'octal';
    }
    if (joined.contains('ioe')) {
      return 'ioe';
    }
    if (joined.contains('copper')) {
      return joined.contains('cross') ? 'copper-cross' : 'copper';
    }
    if (tags.isEmpty) {
      return 'copper';
    }
    return tags.last;
  }

  static String _unescape(String value) => value
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');

  /// GUI server services are saved as XML, rather than IOS configuration.
  static Map<String, dynamic> _guiServiceRules(String block) {
    final root = XmlDocument.parse(block);
    String value(XmlElement e, String tag) =>
        e.getElement(tag)?.innerText.trim() ?? '';
    final rules = <String, dynamic>{};
    final pools = <Map<String, dynamic>>[];
    for (final server in root.findAllElements('DHCP_SERVER')) {
      if (value(server, 'ENABLED') != '1') continue;
      for (final p in server.findAllElements('POOL')) {
        final start = value(p, 'START_IP');
        final mask = value(p, 'MASK');
        if (NetworkTools.ipToInt(start) == null ||
            NetworkMath.prefixFromMask(mask) == null) {
          continue;
        }
        pools.add({
          'poolName': value(p, 'NAME'),
          'startIp': start,
          'mask': mask,
          'gateway': value(p, 'DEFAULT_ROUTER'),
          'dnsServer': value(p, 'DNS_SERVER'),
          if (int.tryParse(value(p, 'MAX_USERS')) case final int count
              when count > 0)
            'maxUsers': count,
        });
      }
    }
    if (pools.isNotEmpty) rules['dhcp'] = {'pools': pools};
    final records = <Map<String, String>>[];
    for (final server in root.findAllElements('DNS_SERVER')) {
      if (value(server, 'ENABLED') != '1') continue;
      for (final r in server.findAllElements('RESOURCE-RECORD')) {
        if (value(r, 'TYPE') != 'A-REC') continue;
        final name = value(r, 'NAME');
        final address = value(r, 'IPADDRESS');
        if (name.isNotEmpty && NetworkTools.ipToInt(address) != null) {
          records.add({'name': name, 'address': address});
        }
      }
    }
    if (records.isNotEmpty) rules['dns'] = {'records': records};
    final httpsEnabled =
        root
            .findAllElements('HTTPS_SERVER')
            .any((server) => value(server, 'HTTPSENABLED') == '1') ||
        root
            .findAllElements('HTTP_SERVER')
            .any((server) => value(server, 'HTTPSENABLED') == '1');
    if (httpsEnabled) rules['http'] = {'https': true};
    return rules;
  }

  static List<_SavedPortEntry> _savedPortEntries(String block) {
    final entries = <_SavedPortEntry>[];
    for (final (start, end) in iterPortSpans(block)) {
      final entry = _parsePortEntry(block.substring(start, end));
      if (entry != null) entries.add(entry);
    }
    return entries;
  }

  static _SavedPortEntry? _parsePortEntry(String portBlock) {
    final type = _tagText(portBlock, 'TYPE') ?? '';
    if (type.isEmpty) return null;
    final ip = _tagText(portBlock, 'IP') ?? '';
    final mask = _tagText(portBlock, 'SUBNET') ?? '';
    final prefix = NetworkMath.prefixFromMask(mask);
    final validIpv4 =
        ip.isNotEmpty &&
        ip != '0.0.0.0' &&
        NetworkTools.ipToInt(ip) != null &&
        prefix != null;
    final lowerType = type.toLowerCase();
    const nonIpPorts = ['bluetooth', 'console', 'aux', 'modem'];
    if (!validIpv4 && nonIpPorts.any(lowerType.contains)) {
      return null;
    }
    final name = _tagText(portBlock, 'NAME') ?? '';
    final dhcp = (_tagText(portBlock, 'PORT_DHCP_ENABLE') ?? '').toLowerCase();
    String? ipv6;
    final v6Section = RegExp(
      r'<IPV6_ADDRESSES(?:\s[^>]*)?>(.*?)</IPV6_ADDRESSES>',
      dotAll: true,
    ).firstMatch(portBlock)?.group(1);
    if (v6Section != null) {
      for (final match in RegExp(
        r'<IPV6_ADDRESS(?:\s[^>]*)?>([^<]+)</IPV6_ADDRESS>',
      ).allMatches(v6Section)) {
        final raw = _unescape(match.group(1)!).trim();
        if (raw.contains('/') && !raw.toUpperCase().startsWith('FE80')) {
          ipv6 = raw;
          break;
        }
      }
    }
    return _SavedPortEntry(
      type: type,
      family: _portFamily(type),
      name: name,
      ip: ip,
      prefix: prefix,
      dhcp: dhcp,
      ipv6: ipv6,
      hasValidStaticIpv4: validIpv4,
    );
  }

  static String? _tagText(String block, String tag) {
    final match = RegExp(
      '<$tag(?:\\s[^>]*)?>([^<]*)</$tag>',
      dotAll: true,
    ).firstMatch(block);
    if (match == null) return null;
    return _unescape(match.group(1)!).trim();
  }

  static String _portFamily(String value) {
    final lower = value.toLowerCase();
    for (final family in const [
      'gigabitethernet',
      'fastethernet',
      'ethernet',
      'serial',
      'fiber',
      'wireless',
    ]) {
      if (lower.contains(family)) return family;
    }
    return '';
  }

  static String _pickHostPortName({
    required _SavedPortEntry port,
    required String nodeType,
    required List<String> availableLinkPorts,
  }) {
    if (port.name.isNotEmpty &&
        !port.name.contains(' ') &&
        RegExp(r'\d').hasMatch(port.name)) {
      return port.name;
    }
    if (port.family.isNotEmpty) {
      for (final candidate in availableLinkPorts) {
        if (_portFamily(candidate) == port.family) return candidate;
      }
    }
    if (availableLinkPorts.isNotEmpty) return availableLinkPorts.first;
    return deviceKindOf(nodeType)?.port ?? 'FastEthernet0';
  }

  /// DHCP pools and DNS records saved in a device's IOS config, mapped onto
  /// the plan's service-rule shape (`{'pools': [...]}` / `{'records': [...]}`)
  /// with the same pool keys the build path consumes (`poolName`, `startIp`,
  /// `mask`/`prefixLength`, `gateway`, `dnsServer`, `maxUsers`). Routers keep
  /// these services in config lines rather than a GUI panel, so parsed
  /// content is what promotes the matching role into [NetNode.services].
  static Map<String, dynamic> _configServiceRules(List<String> config) {
    final pools = <Map<String, String>>[];
    final records = <Map<String, String>>[];
    var dnsConfigured = false;
    Map<String, String>? pool;
    for (final raw in config) {
      final clean = raw.trim();
      final poolStart = RegExp(
        r'^ip\s+dhcp\s+pool\s+(\S+)',
        caseSensitive: false,
      ).firstMatch(clean);
      if (poolStart != null) {
        pool = {'poolName': poolStart.group(1)!};
        pools.add(pool);
        continue;
      }
      if (pool != null) {
        if (clean == '!' || clean == 'exit') {
          pool = null;
        } else if (_poolField(pool, clean)) {
          continue;
        } else if (!raw.startsWith(' ') && !raw.startsWith('\t')) {
          // An unindented command outside the pool's subcommands starts a
          // new config section, so the pool block has ended.
          pool = null;
        } else {
          // An indented subcommand we do not map still belongs to the pool.
          continue;
        }
      }
      if (RegExp(
        r'^ip\s+dns\s+server\b',
        caseSensitive: false,
      ).hasMatch(clean)) {
        dnsConfigured = true;
      }
      final host = RegExp(
        r'^ip\s+host\s+(\S+)\s+(\d{1,3}(?:\.\d{1,3}){3})\s*$',
        caseSensitive: false,
      ).firstMatch(clean);
      if (host != null) {
        records.add({'name': host.group(1)!, 'address': host.group(2)!});
        dnsConfigured = true;
      }
      if (RegExp(
        r'^ip\s+domain-name\s+\S+',
        caseSensitive: false,
      ).hasMatch(clean)) {
        dnsConfigured = true;
      }
    }
    final rules = <String, dynamic>{};
    if (pools.isNotEmpty) rules['dhcp'] = {'pools': pools};
    if (dnsConfigured) rules['dns'] = {'records': records};
    return rules;
  }

  /// One `ip dhcp pool` subcommand into the plan's pool keys. `maxUsers` is
  /// left out unless the source carries it; `domain-name` belongs to the pool
  /// block but has no matching field, so it is consumed without a key.
  /// Returns false when the line is not one of the pool's fields.
  static bool _poolField(Map<String, String> pool, String clean) {
    final network = RegExp(
      r'^network\s+(\d{1,3}(?:\.\d{1,3}){3})(?:\s+(\S+))?$',
      caseSensitive: false,
    ).firstMatch(clean);
    if (network != null) {
      final address = network.group(1)!;
      final raw = network.group(2)?.trim() ?? '';
      final prefix = raw.startsWith('/')
          ? int.tryParse(raw.substring(1))
          : raw.isEmpty
          ? null
          : NetworkMath.prefixFromMask(raw);
      // The lease range starts at the first usable host of the network,
      // falling back to the saved network field when the mask cannot be
      // applied.
      final firstHost = prefix == null
          ? null
          : NetworkTools.subnet('$address/$prefix')?.firstHost;
      pool['startIp'] = firstHost ?? address;
      if (raw.startsWith('/')) {
        if (prefix != null) pool['prefixLength'] = '$prefix';
      } else if (raw.isNotEmpty) {
        pool['mask'] = raw;
      }
      return true;
    }
    final gateway = RegExp(
      r'^default-router\s+(\S+)',
      caseSensitive: false,
    ).firstMatch(clean);
    if (gateway != null) {
      pool['gateway'] = gateway.group(1)!;
      return true;
    }
    final dns = RegExp(
      r'^dns-server\s+(\S+)',
      caseSensitive: false,
    ).firstMatch(clean);
    if (dns != null) {
      pool['dnsServer'] = dns.group(1)!;
      return true;
    }
    if (RegExp(r'^domain-name\s+\S+', caseSensitive: false).hasMatch(clean)) {
      return true;
    }
    return false;
  }
}

/// One cancellable background import. A task instance is single-use.
class PktPlanImportTask {
  final ReceivePort _messages = ReceivePort();
  final ReceivePort _exit = ReceivePort();
  final Completer<ImportedPktPlan> _result = Completer<ImportedPktPlan>();
  StreamSubscription<Object?>? _messageSubscription;
  StreamSubscription<Object?>? _exitSubscription;
  Isolate? _isolate;
  void Function(String stage, double progress)? _onProgress;
  bool _finished = false;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  Future<ImportedPktPlan> run(
    List<int> bytes, {
    required String projectName,
    String attachmentId = '',
    String sourceName = '',
    void Function(String stage, double progress)? onProgress,
  }) async {
    if (_isolate != null || _finished || _cancelled) {
      throw StateError('A Packet Tracer import task can only run once.');
    }
    _onProgress = onProgress;
    onProgress?.call('Preparing a background import', 0.02);
    _messageSubscription = _messages.listen(_handleMessage);
    _exitSubscription = _exit.listen((_) {
      if (!_finished && !_cancelled) {
        _completeError(StateError('The background import stopped early.'));
      }
    });
    try {
      final transfer = TransferableTypedData.fromList([
        bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      ]);
      _isolate = await Isolate.spawn<List<Object?>>(
        _pktPlanImportWorker,
        <Object?>[
          transfer,
          projectName,
          _messages.sendPort,
          attachmentId,
          sourceName,
        ],
        onExit: _exit.sendPort,
        errorsAreFatal: true,
      );
    } catch (error) {
      _completeError(error);
    }
    return _result.future;
  }

  void _handleMessage(Object? message) {
    if (message is! Map || _finished || _cancelled) return;
    final map = Map<String, dynamic>.from(message);
    final stage = map['stage'];
    if (stage is String) {
      final progress = (map['progress'] as num?)?.toDouble() ?? 0;
      _onProgress?.call(stage, progress.clamp(0, 1).toDouble());
      return;
    }
    if (map['error'] is String) {
      _completeError(StateError(map['error'] as String));
      return;
    }
    final rawIntent = map['intent'];
    if (rawIntent is String) {
      try {
        final decoded = jsonDecode(rawIntent);
        if (decoded is! Map) throw const FormatException('Invalid plan.');
        _finished = true;
        _result.complete(
          ImportedPktPlan(
            intent: NetworkIntent.fromJson(Map<String, dynamic>.from(decoded)),
            preservedDetails: List<String>.from(
              map['preservedDetails'] as List? ?? const [],
            ),
            limitations: List<String>.from(
              map['limitations'] as List? ?? const [],
            ),
            source: map['source'] is Map
                ? AttachmentSource.fromMap(
                    Map<String, dynamic>.from(map['source'] as Map),
                  )
                : null,
            observedRequirements: [
              for (final requirement
                  in map['observedRequirements'] as List? ?? const [])
                Requirement.fromJson(requirement),
            ],
          ),
        );
        _close();
      } catch (error) {
        _completeError(error);
      }
    }
  }

  void throwIfCancelled() {
    if (_cancelled) throw const PktPlanImportCancelled();
  }

  void cancel() {
    if (_finished || _cancelled) return;
    _cancelled = true;
    _isolate?.kill(priority: Isolate.immediate);
    if (!_result.isCompleted) {
      _result.completeError(const PktPlanImportCancelled());
    }
    _close();
  }

  void _completeError(Object error) {
    if (_finished || _cancelled) return;
    _finished = true;
    if (!_result.isCompleted) _result.completeError(error);
    _isolate?.kill(priority: Isolate.immediate);
    _close();
  }

  void _close() {
    _messageSubscription?.cancel();
    _exitSubscription?.cancel();
    _messages.close();
    _exit.close();
    _isolate = null;
  }
}

class PktPlanImportCancelled implements Exception {
  const PktPlanImportCancelled();
  @override
  String toString() => 'Import cancelled.';
}

void _pktPlanImportWorker(List<Object?> arguments) {
  final transfer = arguments[0] as TransferableTypedData;
  final projectName = arguments[1] as String;
  final send = arguments[2] as SendPort;
  try {
    send.send({'stage': 'Decrypting the Packet Tracer save', 'progress': 0.05});
    final bytes = transfer.materialize().asUint8List();
    final imported = PktPlanImportService.fromBytes(
      bytes,
      projectName: projectName,
      attachmentId: arguments.length > 3 ? arguments[3] as String : '',
      sourceName: arguments.length > 4 ? arguments[4] as String : '',
      onProgress: (stage, progress) =>
          send.send({'stage': stage, 'progress': progress}),
    );
    send.send({
      'intent': jsonEncode(imported.intent.toJson(includeSecrets: false)),
      'preservedDetails': imported.preservedDetails,
      'limitations': imported.limitations,
      'source': imported.source?.toMap(),
      'observedRequirements': imported.observedRequirements
          .map((r) => r.toJson())
          .toList(),
    });
  } catch (error) {
    send.send({'error': error.toString()});
  }
}

class _SavedPortEntry {
  final String type;
  final String family;
  final String name;
  final String ip;
  final int? prefix;
  final String dhcp;
  final String? ipv6;
  final bool hasValidStaticIpv4;

  const _SavedPortEntry({
    required this.type,
    required this.family,
    required this.name,
    required this.ip,
    required this.prefix,
    required this.dhcp,
    required this.ipv6,
    required this.hasValidStaticIpv4,
  });
}
