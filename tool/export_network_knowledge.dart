import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:net_builder/services/diagnostic_playbooks.dart';
import 'package:net_builder/services/networking_catalog.dart';
import 'package:net_builder/services/networking_facts.dart';
import 'package:net_builder/services/networking_intellect.dart';

void main() {
  test('export networking corpus for the local FTS5 benchmark', _export);
}

void _export() {
  const prompts = {
    'packet-capture':
        'What is the difference between a capture filter and a '
        'display filter in Wireshark?',
    'wireguard': 'How does AllowedIPs work in WireGuard?',
    'tailscale': 'How do I check if Tailscale is using a relay?',
    'pppoe': 'What is PPPoE and how does it work?',
    'docker-networking': 'How does Docker bridge networking work?',
    'restconf': 'What is RESTCONF?',
    'http3-quic': 'How does HTTP/3 work?',
    'firewall-platforms': 'How do I verify the matched policy on pfSense?',
    'netconf-yang': 'How does NETCONF candidate configuration work?',
    'gnmi': 'How does gNMI streaming telemetry work?',
  };
  File('build/network-knowledge-export.json').writeAsStringSync(
    jsonEncode({
      'topics': [
        for (final item in networkCatalog)
          {
            'id': item.id,
            'title': item.name,
            'terms': [...item.aliases, ...item.aspects],
            'sections': {
              'summary': item.summary,
              'mechanism': item.mechanism,
              'whenToUse': item.whenToUse,
              'tradeoffs': item.tradeoffs,
              'commands': item.commands,
              'verify': item.verify,
              'pitfalls': item.pitfalls,
              'facts': item.facts,
            },
          },
      ],
      'playbooks': [
        for (final item in diagnosticPlaybooks)
          {
            'id': item.id,
            'title': item.title,
            'terms': [...item.subjects, ...item.signals],
            'sections': {
              'meaning': item.meaning,
              'causes': item.causes,
              'checks': {
                for (final check in item.checks) check.command: check.proves,
              },
              'fix': item.fix,
              'rule': item.rule,
              'variants': {
                for (final variant in item.variants)
                  variant.platform: variant.commands,
              },
            },
          },
      ],
      'facts': [
        for (final item in networkingFacts)
          {
            'id': item.id,
            'title': item.id.replaceAll('-', ' '),
            'terms': item.requires.expand((group) => group).toList(),
            'sections': {'answer': item.answer},
          },
      ],
      'queries': [
        for (final entry in prompts.entries)
          {
            'query': entry.value,
            'expected': 'topics:${entry.key}',
            'current': NetworkingIntellect.answer(entry.value)?.topic,
          },
      ],
    }),
  );
}
