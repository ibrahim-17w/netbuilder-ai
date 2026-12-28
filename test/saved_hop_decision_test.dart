import 'package:flutter_test/flutter_test.dart';
import 'support/saved_hop_decision_checks.dart' as checks;

void main() => test(
  'saved candidate cable decisions stay directional and evidence-bound',
  checks.main,
);
