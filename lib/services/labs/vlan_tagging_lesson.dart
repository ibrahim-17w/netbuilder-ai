enum TeachingVlan {
  staff(10),
  guest(20);

  final int number;
  const TeachingVlan(this.number);
}

enum TeachingTrunk { matched, guestNotAllowed, mismatchedNative }

enum VlanStop { none, notAllowed, classifiedToOtherVlan }

class VlanTeachingTrace {
  final int sourceVlan;
  final bool trunkSent;
  final int? trunkTag;
  final int? receiverVlan;
  final VlanStop stop;

  const VlanTeachingTrace({
    required this.sourceVlan,
    required this.trunkSent,
    required this.trunkTag,
    required this.receiverVlan,
    required this.stop,
  });

  bool get delivered => stop == VlanStop.none;
}

/// Fixed practice network: two switches and one logical trunk. Only the
/// selected destination is checked; no real packets or negotiations run.
abstract final class VlanTaggingLesson {
  static VlanTeachingTrace trace(TeachingVlan source, TeachingTrunk preset) {
    final sourceId = source.number;
    const sendingNative = 10;
    final receivingNative = preset == TeachingTrunk.mismatchedNative ? 20 : 10;
    if (preset == TeachingTrunk.guestNotAllowed && sourceId == 20) {
      return VlanTeachingTrace(
        sourceVlan: sourceId,
        trunkSent: false,
        trunkTag: null,
        receiverVlan: null,
        stop: VlanStop.notAllowed,
      );
    }
    final tag = sourceId == sendingNative ? null : sourceId;
    final receiver = tag ?? receivingNative;
    return VlanTeachingTrace(
      sourceVlan: sourceId,
      trunkSent: true,
      trunkTag: tag,
      receiverVlan: receiver,
      stop: receiver == sourceId
          ? VlanStop.none
          : VlanStop.classifiedToOtherVlan,
    );
  }
}
