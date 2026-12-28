import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/network_math.dart';
import 'package:net_builder/services/nlu/parser.dart';

void main() {
  test('valid pasted masks normalize to the exact prefix', () {
    expect(
      bridgeBrief('10.1.2.0 subnet mask 255.255.255.252'),
      contains('10.1.2.0/30'),
    );
  });

  test('malformed pasted masks are not turned into invented CIDRs', () {
    for (final mask in ['255.0.255.0', '255.255.255.256', '255.255.x.0']) {
      expect(
        bridgeBrief('10.1.2.0 subnet mask $mask'),
        isNot(contains('10.1.2.0/')),
      );
    }
  });

  test('wildcards refuse out-of-range prefixes and keep valid boundaries', () {
    expect(NetworkMath.wildcardFromPrefix(-1), isEmpty);
    expect(NetworkMath.wildcardFromPrefix(33), isEmpty);
    expect(NetworkMath.wildcardFromPrefix(0), '255.255.255.255');
    expect(NetworkMath.wildcardFromPrefix(32), '0.0.0.0');
  });
}
