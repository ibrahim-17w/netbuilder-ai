import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/hard_plan_feasibility.dart';

void main() {
  test('one physical uplink cannot protect two logical paths', () {
    final reply = HardPlanFeasibility.singleUplinkConflict(
      'One service must survive a cable break, but the rules permit only one physical uplink and both logical paths use the same cable. Is the setup redundant?',
      arabic: false,
    );
    expect(reply, contains('single point of failure'));
    expect(reply, contains('second physically independent uplink'));
  });
  test('independent physical links are not blocked', () {
    expect(
      HardPlanFeasibility.singleUplinkConflict(
        'Draft a fictional access switch with two physical uplinks, each on a separate cable. The two logical paths must remain independent.',
        arabic: false,
      ),
      isNull,
    );
  });
  test('corrected rules and unknown shared medium are not inferred', () {
    expect(
      HardPlanFeasibility.singleUplinkConflict(
        'We used to allow exactly one physical uplink and both logical links ran over the same cable. For redundancy we now allow two physical uplinks.',
        arabic: false,
      ),
      isNull,
    );
    expect(
      HardPlanFeasibility.singleUplinkConflict(
        'There are two logical links but I do not know the path. Can you assess redundancy?',
        arabic: false,
      ),
      isNull,
    );
  });
}
