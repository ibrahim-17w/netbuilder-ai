import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/encrypted_backup_service.dart';

const _password = 'correct horse battery staple';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a backup survives an encrypt/decrypt round trip', () async {
    const plaintext = '{"schemaVersion":13,"builds":[{"name":"lab.pkt"}]}';
    final envelope = await EncryptedBackupService.encrypt(plaintext, _password);
    expect(EncryptedBackupService.isEncrypted(envelope), isTrue);
    expect(envelope, isNot(contains('lab.pkt')));
    expect(
      await EncryptedBackupService.decrypt(envelope, _password),
      plaintext,
    );
  });

  test('plain backup JSON is not mistaken for an envelope', () async {
    expect(EncryptedBackupService.isEncrypted('{"schemaVersion":13}'), isFalse);
    expect(EncryptedBackupService.isEncrypted('not json at all'), isFalse);
    await expectLater(
      EncryptedBackupService.decrypt('{"schemaVersion":13}', _password),
      throwsFormatException,
    );
  });

  test('a wrong password restores nothing', () async {
    final envelope = await EncryptedBackupService.encrypt(
      '{"builds":[]}',
      _password,
    );
    await expectLater(
      EncryptedBackupService.decrypt(envelope, 'a different passphrase'),
      throwsFormatException,
    );
  });

  test('a tampered envelope fails authentication', () async {
    final envelope = await EncryptedBackupService.encrypt(
      '{"builds":[]}',
      _password,
    );
    final decoded = jsonDecode(envelope) as Map<String, dynamic>;
    final cipher = decoded['ciphertext'] as String;
    decoded['ciphertext'] =
        (cipher.startsWith('A') ? 'B' : 'A') + cipher.substring(1);
    await expectLater(
      EncryptedBackupService.decrypt(jsonEncode(decoded), _password),
      throwsFormatException,
    );
  });

  test('each encryption gets its own salt and nonce', () async {
    final first = await EncryptedBackupService.encrypt('x', _password);
    final second = await EncryptedBackupService.encrypt('x', _password);
    expect(first, isNot(second));
    expect(await EncryptedBackupService.decrypt(second, _password), 'x');
  });

  test('short passwords are refused on both sides', () async {
    await expectLater(
      EncryptedBackupService.encrypt('x', 'short'),
      throwsArgumentError,
    );
    final envelope = await EncryptedBackupService.encrypt('x', _password);
    await expectLater(
      EncryptedBackupService.decrypt(envelope, 'short'),
      throwsArgumentError,
    );
  });
  test('a v1 envelope rejects unsupported costs and field lengths', () async {
    final record =
        jsonDecode(await EncryptedBackupService.encrypt('fixture', _password))
            as Map<String, dynamic>;
    for (final replacement in <Map<String, dynamic>>[
      {'iterations': 2000000000},
      {'iterations': 1},
      {'nonce': 'AAAA'},
      {'salt': 'A' * 200},
      {'mac': 'AAAA'},
    ]) {
      await expectLater(
        EncryptedBackupService.decrypt(
          jsonEncode({...record, ...replacement}),
          _password,
        ),
        throwsFormatException,
      );
    }
  });
}
