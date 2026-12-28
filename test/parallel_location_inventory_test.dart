import 'package:net_builder/services/nlu/slots.dart';
import 'package:net_builder/services/packet_tracer/brief_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/models/network_intent.dart';

void main() {
  for (final (text, expected) in [
    ('Build for 18 PCs in Accounts and 12 in Sales.', 30),
    ('Build an office LAN with 8 computers in North and 7 in South.', 15),
    ('Build with 30 PCs total: 18 PCs in Accounts and 12 in Sales.', 30),
    ('Build with 18 PCs in Accounts and 12 printers in Sales.', 18),
    ('Can you make a setup for 6 PCs in Reception and 4 in Storage?', 10),
    ('Build with 18 PCs in Accounts and 12 in total.', 18),
    ('ركّب شبكة فيها ٥ كمبيوترات بالحسابات و٣ بالدعم.', 8),
    ('اعمل شبكة فيها ٩ كمبيوترات بالاستديو و٤ بالورشة.', 13),
  ]) {
    test(text, () async {
      final plan = await NetworkIntent.parseSimpleAsync('offline-chat', text);
      expect(
        plan.nodes.where((n) => n.type == 'pc'),
        hasLength(expected),
        reason:
            "${NetworkIntent.bridgeBrief(PtBriefRequest.read(text).plannerText)} SLOTS ${BriefSlotPipeline.extract("offline-chat", text).count("pc")} ${plan.notes}",
      );
    });
  }
}
