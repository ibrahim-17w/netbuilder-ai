import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:net_builder/services/import_checkpoint_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('only a fixed step and opaque operation ID survive a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final a = ImportCheckpointStore(), b = ImportCheckpointStore();
    final marker = await a.begin();
    await a.setStep(marker, ImportReadStep.reviewing);
    expect(await a.loadInterrupted(), isNull);
    final recovered = await b.loadInterrupted();
    expect(recovered!.step, ImportReadStep.reviewing);
    final p = await SharedPreferences.getInstance();
    final stored = jsonDecode(p.getString(ImportCheckpointStore.key)!);
    expect(stored.keys.toSet(), {'id', 'step'});
    final newer = await b.begin();
    await a.finish(marker);
    await a.setStep(marker, ImportReadStep.parsing);
    expect((await b.load())!.id, newer.id);
    await b.finish(newer);
    expect(await b.load(), isNull);
  });
  test('invalid legacy marker cannot trigger a restart', () async {
    SharedPreferences.setMockInitialValues({
      ImportCheckpointStore.key: '{"id":"old","step":"arbitrary"}',
    });
    expect(await ImportCheckpointStore().load(), isNull);
  });
}
