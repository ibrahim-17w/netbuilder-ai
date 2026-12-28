/// Working-data budget for one local plan operation. The budget covers
/// projected serialized records and temporary compiler structures, not a
/// published device count or guarantee of simulator interoperability.
abstract final class PlanWorkingDataBudget {
  static const maxBytes = 8 * 1024 * 1024;
  static const projectedBytesPerDevice = 384;

  static bool fits(BigInt devices, {int existingBytes = 0}) =>
      existingBytes >= 0 &&
      existingBytes <= maxBytes &&
      devices >= BigInt.zero &&
      BigInt.from(existingBytes) +
              devices * BigInt.from(projectedBytesPerDevice) <=
          BigInt.from(maxBytes);
}
