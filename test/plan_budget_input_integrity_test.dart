import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/services/plan_working_data_budget.dart';

void main() {
  test('invalid existing-size measurements cannot create false capacity', () {
    expect(
      PlanWorkingDataBudget.fits(BigInt.one, existingBytes: -384),
      isFalse,
    );
    expect(
      PlanWorkingDataBudget.fits(
        BigInt.zero,
        existingBytes: PlanWorkingDataBudget.maxBytes + 1,
      ),
      isFalse,
    );
    expect(PlanWorkingDataBudget.fits(BigInt.from(-1)), isFalse);
  });

  test('300 devices use the same byte estimate without a device ceiling', () {
    final n = BigInt.from(300);
    const headroom =
        PlanWorkingDataBudget.maxBytes -
        300 * PlanWorkingDataBudget.projectedBytesPerDevice;
    expect(PlanWorkingDataBudget.fits(n, existingBytes: headroom), isTrue);
    expect(PlanWorkingDataBudget.fits(n, existingBytes: headroom + 1), isFalse);
  });
}
