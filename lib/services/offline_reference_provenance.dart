import 'network_study_entry.dart';

enum OfflineReferenceStatus {
  sourceMissing,
  sourceRecorded,
  reviewed,
  recheckDue,
}

/// Review of a scoped claim; not evidence about the user's network.
typedef OfflineReferenceReview = ({
  String url,
  String edition,
  String reviewedOn,
  String recheckOn,
  String scope,
  String scopeAr,
});

abstract final class OfflineReferenceProvenance {
  static const _reviews = <String, OfflineReferenceReview>{
    'ospf-two-way-expected': (
      url: 'https://www.rfc-editor.org/rfc/rfc2328.html#section-10.4',
      edition: 'RFC 2328 section 10.4 (OSPFv2)',
      reviewedOn: '2026-12-29',
      recheckOn: '2027-12-29',
      scope:
          'OSPFv2 broadcast adjacency only: two routers that are neither DR nor BDR can remain at 2-Way with one another.',
      scopeAr:
          'تجاور OSPFv2 على شبكة بثّ فقط: قد تبقى علاقة موجّهين لا يعملان بوصفهما DR أو BDR عند 2-Way.',
    ),
    'paired-dhcp-relay-pair': (
      url: 'https://www.rfc-editor.org/rfc/rfc2131.html#section-4.1',
      edition: 'RFC 2131 section 4.1 (DHCPv4)',
      reviewedOn: '2026-12-29',
      recheckOn: '2027-12-29',
      scope:
          'With a nonzero giaddr, the DHCPv4 server sends return messages to the relay at that address. This does not validate capture syntax or client delivery.',
      scopeAr:
          'عندما لا يكون giaddr صفراً، يرسل خادم DHCPv4 الردود إلى المُرحّل عند ذلك العنوان. لا يثبت ذلك صحة تنسيق الالتقاط أو وصول الرد إلى العميل.',
    ),
  };

  static OfflineReferenceReview? reviewFor(String id) => _reviews[id];

  static OfflineReferenceStatus status(NetworkStudyEntry entry, DateTime now) {
    final review = reviewFor(entry.id);
    if (review != null) {
      return now.toUtc().isBefore(
            DateTime.parse('${review.recheckOn}T00:00:00Z'),
          )
          ? OfflineReferenceStatus.reviewed
          : OfflineReferenceStatus.recheckDue;
    }
    return entry.sourceLabel?.trim().isNotEmpty == true
        ? OfflineReferenceStatus.sourceRecorded
        : OfflineReferenceStatus.sourceMissing;
  }
}
