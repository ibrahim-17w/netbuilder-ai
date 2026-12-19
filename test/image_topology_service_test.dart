import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/chat_message.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/ai_provider.dart';
import 'package:net_builder/services/image_topology_service.dart';
import 'package:net_builder/services/provider_chat_service.dart';
import 'package:net_builder/widgets/image_plan_card.dart';

class _FakeVisionProvider extends ProviderChatService {
  _FakeVisionProvider(this.reply)
    : super(
        config: const AiProviderConfig(
          kind: AiProviderKind.gemini,
          model: AiProviderConfig.defaultGeminiModel,
        ),
      );

  final String reply;
  List<ChatImage> seenAttachments = const [];
  String seenText = '';
  String seenSystem = '';

  @override
  Stream<String> stream({
    required List<ChatMessage> history,
    required String text,
    required String systemContext,
    List<ChatImage> attachments = const [],
    String networkContext = '',
    String sessionState = '',
    String mandatoryState = '',
    String memories = '',
    String storedSummary = '',
    Future<void>? abortTrigger,
    bool Function()? abortProbe,
  }) async* {
    seenAttachments = attachments;
    seenText = text;
    seenSystem = systemContext;
    yield reply;
  }
}

void main() {
  group('ImageTopologyService.parseVisionJson', () {
    test('reads plain JSON into devices and links', () {
      const raw =
          '{"title":"Branch office",'
          '"devices":['
          '{"name":"R1","type":"router","model":"2911"},'
          '{"name":"SW1","type":"switch"},'
          '{"name":"PC1","type":"PC"}'
          '],'
          '"links":['
          '{"a":"R1","aPort":"Gi0/0","b":"SW1","bPort":"Gi0/1"},'
          '{"a":"SW1","b":"PC1"}'
          '],'
          '"notes":"one LAN"}';
      final draft = ImageTopologyService.parseVisionJson(raw);
      expect(draft, isNotNull);
      expect(draft!.fromVision, isTrue);
      expect(draft.title, 'Branch office');
      expect(draft.devices.map((d) => d.name), ['R1', 'SW1', 'PC1']);
      expect(draft.devices.map((d) => d.type), ['router', 'switch', 'pc']);
      expect(draft.devices.first.model, '2911');
      expect(draft.links.length, 2);
      expect(draft.links.first.aPort, 'Gi0/0');
      expect(draft.links.first.bPort, 'Gi0/1');
      expect(draft.notes, 'one LAN');
    });

    test('reads JSON inside a markdown code fence', () {
      const raw =
          'Here is the network:\n```json\n'
          '{"devices":[{"name":"R1","type":"router"}],"links":[]}\n'
          '```\nDone.';
      final draft = ImageTopologyService.parseVisionJson(raw);
      expect(draft, isNotNull);
      expect(draft!.devices.single.name, 'R1');
    });

    test('returns null when the reply has no JSON object', () {
      expect(ImageTopologyService.parseVisionJson('I cannot see a network.'), isNull);
      expect(ImageTopologyService.parseVisionJson(''), isNull);
      expect(ImageTopologyService.parseVisionJson('{not json}'), isNull);
    });

    test('keeps a valid empty answer for a non-network picture', () {
      final draft = ImageTopologyService.parseVisionJson(
        '{"devices":[],"links":[]}',
      );
      expect(draft, isNotNull);
      expect(draft!.hasDevices, isFalse);
    });

    test('drops links to unknown devices, self links and duplicates', () {
      const raw =
          '{"devices":['
          '{"name":"R1","type":"router"},'
          '{"name":"r1","type":"router"},'
          '{"name":"SW1","type":"switch"}'
          '],"links":['
          '{"a":"R1","b":"SW1"},'
          '{"a":"R1","b":"Ghost"},'
          '{"a":"SW1","b":"SW1"}'
          ']}';
      final draft = ImageTopologyService.parseVisionJson(raw)!;
      expect(draft.devices.length, 2);
      expect(draft.links.length, 1);
      expect(draft.links.single.a, 'R1');
      expect(draft.links.single.b, 'SW1');
    });

    test('gives unnamed devices a fallback name and normalises types', () {
      const raw =
          '{"devices":['
          '{"name":"","type":"2960-24TT switch"},'
          '{"type":"AP"},'
          '{"name":"X1","type":"something odd"}'
          '],"links":[]}';
      final draft = ImageTopologyService.parseVisionJson(raw)!;
      expect(draft.devices[0].type, 'switch');
      expect(draft.devices[0].name, isNotEmpty);
      expect(draft.devices[1].type, 'ap');
      expect(draft.devices[2].type, 'unknown');
    });
  });

  group('ImageTopologyService.fromOcrText', () {
    test('finds Packet Tracer style device labels and has no links', () {
      const ocr =
          '2911 Router0\n2960-24TT Switch0\nPC-PT PC0\nPC-PT PC1\n'
          'R1# show ip interface brief\nR1#\nLaptop-PT Laptop0';
      final draft = ImageTopologyService.fromOcrText(ocr);
      expect(draft.fromVision, isFalse);
      expect(draft.links, isEmpty);
      final names = draft.devices.map((d) => d.name).toList();
      expect(names, containsAll(['Router0', 'Switch0', 'PC0', 'PC1', 'R1', 'Laptop0']));
      expect(
        draft.devices.where((d) => d.name == 'R1').length,
        1,
        reason: 'a name repeated in CLI text is one device',
      );
      final types = {for (final d in draft.devices) d.name: d.type};
      expect(types['Router0'], 'router');
      expect(types['Switch0'], 'switch');
      expect(types['PC0'], 'pc');
      expect(types['R1'], 'router');
      expect(types['Laptop0'], 'laptop');
    });

    test('returns no devices for text with no device labels', () {
      final draft = ImageTopologyService.fromOcrText('invalid input detected');
      expect(draft.hasDevices, isFalse);
    });
  });

  group('ImageTopologyService brief and summary', () {
    const draft = TopologyDraft(
      title: 'Branch',
      devices: [
        TopologyDeviceDraft(name: 'R1', type: 'router'),
        TopologyDeviceDraft(name: 'R2', type: 'router'),
        TopologyDeviceDraft(name: 'SW1', type: 'switch'),
        TopologyDeviceDraft(name: 'PC0', type: 'pc'),
        TopologyDeviceDraft(name: 'PC1', type: 'pc'),
        TopologyDeviceDraft(name: 'SRV1', type: 'server'),
      ],
      links: [
        TopologyLinkDraft(
          a: 'R1',
          aPort: 'Gi0/0',
          b: 'SW1',
          bPort: 'Gi0/1',
        ),
      ],
      fromVision: true,
    );

    test('builds a planner sentence the parser understands', () {
      final brief = ImageTopologyService.briefForPlanner(draft);
      expect(
        brief,
        'Build a network with 2 routers, 1 switch, 2 PCs and 1 server.',
      );
      final intent = NetworkIntent.parseSimple('From image', brief);
      expect(intent.nodes.length, 6);
      final types = intent.nodes.map((n) => n.type).toList();
      expect(types.where((t) => t == 'router').length, 2);
      expect(types.where((t) => t == 'switch').length, 1);
      expect(types.where((t) => t == 'server').length, 1);
    });

    test('summary names counts, source and link count', () {
      final summary = ImageTopologyService.summaryMarkdown(draft);
      expect(summary, contains('2 routers'));
      expect(summary, contains('1 switch'));
      expect(summary, contains('2 PCs'));
      expect(summary, contains('1 server'));
      expect(summary, contains('vision model'));
      expect(summary, contains('1 connection'));
      expect(summary, contains('Build this plan'));
    });

    test('OCR summary says it cannot see cables', () {
      const ocr = TopologyDraft(
        devices: [TopologyDeviceDraft(name: 'PC0', type: 'pc')],
        fromVision: false,
      );
      final summary = ImageTopologyService.summaryMarkdown(ocr);
      expect(summary, contains('OCR'));
      expect(summary, contains('cannot see cables'));
      expect(ImageTopologyService.briefForPlanner(ocr), 'Build a network with 1 PC.');
    });
  });

  group('ImageTopologyService.extractWithVision', () {
    test('sends the image to the provider and parses the reply', () async {
      final provider = _FakeVisionProvider(
        '```json\n'
        '{"devices":[{"name":"R1","type":"router"},'
        '{"name":"SW1","type":"switch"}],'
        '"links":[{"a":"R1","b":"SW1"}]}\n'
        '```',
      );
      const image = ChatImage(name: 'topology.png', path: '/tmp/topology.png');
      final draft = await ImageTopologyService.extractWithVision(
        provider: provider,
        attachments: const [image],
        userText: 'build this network',
      );
      expect(draft, isNotNull);
      expect(draft!.fromVision, isTrue);
      expect(draft.devices.length, 2);
      expect(draft.links.length, 1);
      expect(provider.seenAttachments.single.name, 'topology.png');
      expect(provider.seenText, contains('build this network'));
      expect(provider.seenSystem, contains('Return ONLY one JSON object'));
    });
  });

  group('image_plan_card action and widget', () {
    test('is an allowed action and keeps its payload when parsed', () {
      expect(ChatAction.supported, contains('image_plan_card'));
      final actions = ChatAction.parseList([
        {
          'kind': 'image_plan_card',
          'summary': 'Build from image: 2 devices',
          'payload': {
            'devices': [
              {'name': 'R1', 'type': 'router'},
            ],
            'brief': 'Build a network with 1 router.',
          },
        },
      ]);
      expect(actions.length, 1);
      expect(actions.single.label, contains('2 devices'));
    });

    testWidgets('shows the draft and calls onBuild once', (tester) async {
      var builds = 0;
      const draft = TopologyDraft(
        title: 'Lab 4',
        devices: [
          TopologyDeviceDraft(name: 'R1', type: 'router'),
          TopologyDeviceDraft(name: 'SW1', type: 'switch'),
        ],
        links: [
          TopologyLinkDraft(
            a: 'R1',
            aPort: 'Gi0/0',
            b: 'SW1',
            bPort: 'Gi0/1',
          ),
        ],
        fromVision: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ImagePlanCardWidget(
                payload: draft.toCardPayload(),
                onBuild: () => builds++,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Lab 4'), findsOneWidget);
      expect(find.textContaining('Vision model'), findsOneWidget);
      expect(find.textContaining('1 router: R1'), findsOneWidget);
      expect(find.textContaining('SW1'), findsWidgets);
      expect(find.textContaining('Gi0/0'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('image-plan-build')));
      await tester.pump();
      expect(builds, 1);
    });

    testWidgets('done disables the build button', (tester) async {
      const draft = TopologyDraft(
        devices: [TopologyDeviceDraft(name: 'R1', type: 'router')],
        fromVision: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ImagePlanCardWidget(
              payload: draft.toCardPayload(),
              done: true,
              onBuild: () {},
            ),
          ),
        ),
      );
      final button = tester.widget<FilledButton>(
        find.byKey(const ValueKey('image-plan-build')),
      );
      expect(button.onPressed, isNull);
      expect(find.text('Sent to planner'), findsOneWidget);
    });

    testWidgets('OCR draft hides connections and says so', (tester) async {
      const draft = TopologyDraft(
        devices: [TopologyDeviceDraft(name: 'PC0', type: 'pc')],
        fromVision: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ImagePlanCardWidget(
                payload: draft.toCardPayload(),
                onBuild: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('OCR text only'), findsOneWidget);
      expect(find.textContaining('OCR reads text, not cables'), findsOneWidget);
    });
  });
}
