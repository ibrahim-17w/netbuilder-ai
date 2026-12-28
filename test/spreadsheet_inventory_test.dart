import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/screens/inventory_import_screen.dart';
import 'package:net_builder/services/spreadsheet_inventory.dart';

void main() {
  test(
    'works with reordered pasted columns, BOM, CRLF, non-Latin sites; no guessed links',
    () {
      final p = SpreadsheetInventory.parse(
        '\uFEFFsite\ttype\tname\tconnected_to\r\nدمشق\tpc\tPC1\tSW2\r\nHQ\tswitch\tSW2\t',
      );
      expect(p.canOpen, true);
      final d = p.draft('Lab')!;
      expect(d.nodes.map((n) => n.name), ['PC1', 'SW2']);
      expect(d.nodes.first.siteId, 'دمشق');
      expect(d.addressing, isEmpty);
      expect(d.links, isEmpty);
      expect(p.unconfirmedLinks.single, contains('SW2'));
    },
  );
  test('wrong or duplicated facts are identified by row; no partial draft', () {
    final p = SpreadsheetInventory.parse(
      'name,type,site,model\nA,pc,HQ,\na,router,,\nB,mystery,HQ,\nC,pc,HQ,not-a-real-model',
    );
    expect(p.errors.join(' '), contains('Row 3'));
    expect(p.errors.join(' '), contains('duplicate'));
    expect(p.errors.join(' '), contains('Row 5'));
    expect(p.draft('lab'), isNull);
  });
  test('quoted hints and bounds; malformed cells cannot be applied', () {
    final p = SpreadsheetInventory.parse(
      'name,type,site,connected_to\n"A",pc,HQ,"SW1, SW2"',
    );
    expect(p.canOpen, true);
    expect(p.unconfirmedLinks.single, contains('SW1, SW2'));
    for (final bad in [
      'name,type,site,site\n1,pc,Q,Q',
      'x,y\n1,2',
      'name,type,site\n"bad,pc,HQ',
      'name,type,site\n"x"x,pc,HQ',
      'name,type,site\nA,pc',
      'name,type,site\n${List.generate(501, (i) => 'D$i,pc,HQ').join('\n')}',
      'x' * 65537,
    ]) {
      expect(SpreadsheetInventory.parse(bad).canOpen, false);
    }
  });
  testWidgets('review before creating; editing invalidates preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: InventoryImportScreen()));
    expect(find.text('Open as new draft'), findsNothing);
    await tester.tap(find.text('Use example'));
    await tester.tap(find.text('Review inventory'));
    await tester.pump();
    expect(
      find.text('3 devices recognized · 0 cables created'),
      findsOneWidget,
    );
    expect(find.text('Open as new draft', skipOffstage: false), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).last,
      'name,type,site\nNEW,pc,HQ',
    );
    await tester.pump();
    expect(find.text('Open as new draft', skipOffstage: false), findsNothing);
  });
}
