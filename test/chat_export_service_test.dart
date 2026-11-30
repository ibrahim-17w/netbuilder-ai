import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:net_builder/services/chat_export_service.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('netbuilder-export-');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('bundles chats, generated files and open questions', () {
    final chatDir = Directory(p.join(root.path, 'netbuilder', 'chat'))
      ..createSync(recursive: true);
    final pktDir = Directory(p.join(root.path, 'pkt'))..createSync();
    final image = File(p.join(chatDir.path, 'shot.png'))
      ..writeAsBytesSync([1, 2, 3, 4]);
    final pkt = File(p.join(pktDir.path, 'office.pkt'))
      ..writeAsBytesSync([9, 8, 7]);
    File('${pkt.path}.netbuilder.json').writeAsStringSync('{"generated":true}');
    // The database and logs inside the working folder are not attachments.
    File(p.join(chatDir.path, 'memory.db')).writeAsBytesSync([1, 2]);

    final memory = <String, dynamic>{
      'schemaVersion': 6,
      'conversations': [
        {'id': 'c1', 'title': 'Office lab', 'project': 'office'},
      ],
      'chat': [
        {
          'id': 1,
          'conversation': 'c1',
          'role': 'user',
          'text': 'build a small office lab',
          'images': [
            {'path': image.path, 'name': 'shot.png'},
          ],
          'actions': <Map<String, dynamic>>[],
          'executed': <String>[],
          'createdAt': '2026-01-01T00:00:00',
          'source': '',
        },
        {
          'id': 2,
          'conversation': 'c1',
          'role': 'model',
          'text': 'Here is the lab.',
          'images': <Map<String, dynamic>>[],
          'actions': [
            {
              'kind': 'pkt_generate',
              'payload': {'path': pkt.path},
              'summary': 'Build the .pkt',
            },
          ],
          'executed': ['Built'],
          'createdAt': '2026-01-01T00:00:01',
          'source': 'from the built-in planner',
        },
      ],
      'builds': [
        {'id': 1, 'projectName': 'office'},
      ],
      'prefs': {'outputDir': root.path},
    };
    final jobs = <Map<String, dynamic>>[
      {'filePath': pkt.path, 'savedLocation': pkt.path, 'status': 'ready'},
    ];

    final result = ChatExportService.buildBundle(
      memory: memory,
      buildJobs: jobs,
      openQuestions: [
        {'question': 'why does this flap?', 'hits': 2},
      ],
      documents: root,
      appLog: 'a redacted log line',
      appVersion: '1.1.0+2',
      platform: 'windows',
      platformVersion: '10.0',
      now: DateTime.utc(2026, 1, 2, 3, 4),
    );
    final doc = jsonDecode(utf8.decode(result.bytes)) as Map<String, dynamic>;

    expect(doc['format'], ChatExportService.format);
    expect(doc['version'], 1);
    expect(doc['app'], {
      'version': '1.1.0+2',
      'platform': 'windows',
      'platformVersion': '10.0',
    });
    expect(doc['counts'], {
      'conversations': 1,
      'messages': 2,
      'files': 3,
      'omitted': 0,
    });
    expect(result.fileName, 'netbuilder-training-export-2026-01-02-0304.json');
    expect(result.conversations, 1);
    expect(result.messages, 2);
    expect(result.files, 3);

    final files = (doc['files'] as List).cast<Map<String, dynamic>>();
    final paths = files.map((f) => f['path']).toSet();
    expect(paths, contains('files/chat/shot.png'));
    expect(paths, contains('files/generated/office.pkt'));
    expect(paths, contains('files/generated/office.pkt.netbuilder.json'));
    expect(paths.any((path) => path.toString().endsWith('.db')), isFalse);

    final training = (doc['training'] as List).cast<Map<String, dynamic>>();
    expect(training, hasLength(2));
    expect(training.first['title'], 'Office lab');
    expect(training.first['project'], 'office');
    expect(training.first['images'][0]['path'], 'files/chat/shot.png');
    expect(training.first['images'][0]['path'], isNot(image.path));
    expect(
      training[1]['actions'][0]['payload']['path'],
      'files/generated/office.pkt',
    );
    expect(training[1]['executed'], ['Built']);
    expect(training[1]['source'], 'from the built-in planner');

    final buildJobs = (doc['buildJobs'] as List).cast<Map<String, dynamic>>();
    expect(buildJobs.single['filePath'], 'files/generated/office.pkt');
    expect(
      (doc['memory'] as Map<String, dynamic>).containsKey('prefs'),
      isFalse,
      reason: 'local preferences can carry a home-directory path',
    );
    expect(doc['appLog'], 'a redacted log line');
    expect(doc['openQuestions'], hasLength(1));

    final imageEntry = files.firstWhere(
      (f) => f['path'] == 'files/chat/shot.png',
    );
    expect(base64Decode(imageEntry['data'] as String), [1, 2, 3, 4]);
    expect(imageEntry['sha256'], sha256.convert([1, 2, 3, 4]).toString());
    expect(
      files.firstWhere(
        (f) => f['path'] == 'files/generated/office.pkt',
      )['bytes'],
      3,
    );
  });

  test('a file over the cap is listed as omitted, not silently lost', () {
    final chatDir = Directory(p.join(root.path, 'netbuilder', 'chat'))
      ..createSync(recursive: true);
    final image = File(p.join(chatDir.path, 'big.png'))
      ..writeAsBytesSync(List<int>.filled(20, 7));

    final result = ChatExportService.buildBundle(
      memory: {
        'conversations': [
          {'id': 'c1', 'title': 'One'},
        ],
        'chat': [
          {
            'conversation': 'c1',
            'role': 'user',
            'text': 'see attached',
            'images': [
              {'path': image.path},
            ],
          },
        ],
      },
      documents: root,
      maxFileBytes: 5,
    );
    final doc = jsonDecode(utf8.decode(result.bytes)) as Map<String, dynamic>;

    expect(result.files, 0);
    expect(result.omitted, 1);
    expect((doc['omitted'] as List).single['name'], 'big.png');
    expect((doc['omitted'] as List).single['reason'], contains('per-file'));
    expect(
      (doc['training'] as List).single['images'][0]['path'],
      'files/omitted/big.png',
      reason: 'an omitted attachment must not leak its absolute path either',
    );
  });

  test('an empty store still produces a valid, labelled document', () {
    final result = ChatExportService.buildBundle(
      memory: const {},
      documents: root,
      now: DateTime.utc(2026, 5, 6, 7, 8),
    );
    final doc = jsonDecode(utf8.decode(result.bytes)) as Map<String, dynamic>;

    expect(doc['format'], ChatExportService.format);
    expect(result.fileName, 'netbuilder-training-export-2026-05-06-0708.json');
    expect(result.conversations, 0);
    expect(result.messages, 0);
    expect(result.files, 0);
    expect(doc['training'], isEmpty);
    expect(doc['privacy']['localOnly'], isTrue);
  });
}
