import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Password-encrypted backup envelopes.
///
/// A memory backup is one JSON document holding chats, rules and build
/// history, and a `.pkt` can carry credentials in saved configs - so a
/// backup meant to leave the device (cloud drive, chat attachment, USB)
/// should not be readable by whoever finds the file. This wraps the same
/// JSON in AES-256-GCM with a PBKDF2-HMAC-SHA256 key derived from a user
/// password; the envelope records its own parameters so the work factor can
/// rise later without breaking older backups.
///
/// There is no password recovery by design: forget it and the backup is
/// gone, which is exactly the property the encryption is for. Plain backups
/// keep working untouched - [isEncrypted] tells the two apart.
class EncryptedBackupService {
  EncryptedBackupService._();

  static const format = 'netbuilder-encrypted-backup';
  static const version = 1;
  static const _kdf = 'PBKDF2-HMAC-SHA256';
  static const _iterations = 120000;
  static const _saltBytes = 16;
  static const _nonceBytes = 12;
  static const _macBytes = 16;
  static const maxEnvelopeBytes = 50 * 1024 * 1024;
  static const _maxCipherBytes = 36 * 1024 * 1024;

  /// The shortest password the export dialog accepts. Enforced here too so
  /// no caller can quietly encrypt with something weaker.
  static const minPasswordLength = 8;

  /// True when [contents] is an encrypted backup envelope, not plain JSON.
  static bool isEncrypted(String contents) => _tryEnvelope(contents) != null;

  static Map<String, dynamic>? _tryEnvelope(String contents) {
    try {
      final decoded = jsonDecode(contents);
      if (decoded is Map<String, dynamic> &&
          decoded['format'] == format &&
          decoded['version'] == version) {
        return decoded;
      }
    } on Object {
      // Not JSON at all - certainly not an envelope.
    }
    return null;
  }

  /// Encrypt [plaintext] (normally a memory backup JSON document).
  static Future<String> encrypt(String plaintext, String password) async {
    _checkPassword(password);
    final clearBytes = utf8.encode(plaintext);
    if (clearBytes.length > _maxCipherBytes) {
      throw const FormatException(
        'This backup is too large for encrypted export.',
      );
    }
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List.generate(_saltBytes, (_) => random.nextInt(256)),
    );
    final nonce = Uint8List.fromList(
      List.generate(_nonceBytes, (_) => random.nextInt(256)),
    );
    final key = await _deriveKey(password, salt, _iterations);
    final box = await AesGcm.with256bits().encrypt(
      clearBytes,
      secretKey: key,
      nonce: nonce,
    );
    return jsonEncode({
      'format': format,
      'version': version,
      'kdf': _kdf,
      'iterations': _iterations,
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  /// Decrypt an envelope produced by [encrypt].
  ///
  /// Throws a [FormatException] for anything that is not a well-formed
  /// envelope, and for a wrong password or a tampered file (AES-GCM
  /// authentication fails, which is how the two are told apart from data).
  static Future<String> decrypt(String envelope, String password) async {
    _checkPassword(password);
    if (envelope.length > maxEnvelopeBytes) {
      throw const FormatException(
        'This encrypted backup is larger than 50 MB.',
      );
    }
    final decoded = _tryEnvelope(envelope);
    if (decoded == null) {
      throw const FormatException('This file is not an encrypted backup.');
    }
    if (decoded['kdf'] != _kdf) {
      throw FormatException(
        'Unsupported backup encryption: ${decoded['kdf']}.',
      );
    }
    final List<int> salt;
    final List<int> nonce;
    final List<int> cipherText;
    final List<int> mac;
    final iterations = decoded['iterations'];
    try {
      if (iterations is! int || iterations != _iterations) {
        throw const FormatException(
          'Unsupported parameters for this backup version.',
        );
      }
      salt = _decodeBounded(decoded['salt'], _saltBytes, exact: true);
      nonce = _decodeBounded(decoded['nonce'], _nonceBytes, exact: true);
      cipherText = _decodeBounded(decoded['ciphertext'], _maxCipherBytes);
      mac = _decodeBounded(decoded['mac'], _macBytes, exact: true);
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('This encrypted backup is damaged.');
    }
    final key = await _deriveKey(password, salt, iterations);
    try {
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      return utf8.decode(clear);
    } on Object {
      throw const FormatException(
        'Wrong password, or this encrypted backup was changed. '
        'Nothing was restored.',
      );
    }
  }

  static List<int> _decodeBounded(
    Object? value,
    int max, {
    bool exact = false,
  }) {
    final encodedMax = ((max + 2) ~/ 3) * 4;
    if (value is! String ||
        value.length > encodedMax ||
        (exact && value.length != encodedMax)) {
      throw const FormatException(
        'Invalid or oversized backup envelope field.',
      );
    }
    final bytes = base64Decode(value);
    if (bytes.length > max || (exact && bytes.length != max)) {
      throw const FormatException('Invalid backup envelope field length.');
    }
    return bytes;
  }

  static Future<SecretKey> _deriveKey(
    String password,
    List<int> salt,
    int iterations,
  ) => Pbkdf2.hmacSha256(
    iterations: iterations,
    bits: 256,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  static void _checkPassword(String password) {
    if (password.length < minPasswordLength) {
      throw ArgumentError(
        'A backup password needs at least $minPasswordLength characters.',
      );
    }
  }
}
