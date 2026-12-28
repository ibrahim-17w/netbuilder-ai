import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';
import 'package:net_builder/services/packet_tracer/brief_reader.dart';

void main() {
  for (final (text, routers) in [
    ('بدّي ٣ سويتشات Catalyst 2950 و٤ كمبيوترات مع راوتر.', 1),
    ('بدّي ٣ سويتشات Catalyst 2950 و٤ كمبيوترات مع راوتر واحد.', 1),
    ('بدّي ٣ سويتشات Catalyst 2950 و٤ كمبيوترات مع ٢ راوتر.', 2),
    ('بدّي ٣ سويتشات Catalyst 2950 و٤ كمبيوترات بدون راوتر.', 0),
    ('Build 3 Catalyst 2950 switches and 4 PCs with a router.', 1),
    ('بدّي ٣ سويتشات Catalyst 2950 و٤ كمبيوترات مع راوتر إذا احتجنا.', 0),
    ('Buld 3 Catalyst 2950 switches and 4 PCs with a router.', 1),
  ]) {
    test(text, () async {
      final plan = await NetworkIntent.parseSimpleAsync('offline-chat', text);
      expect(
        plan.nodes.where((n) => n.type == 'router'),
        hasLength(routers),
        reason:
            '${PtBriefRequest.read(text).plannerText} | ${NetworkIntent.bridgeBrief(text)} | ${plan.notes.join(' ')}',
      );
    });
  }
}
