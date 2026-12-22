import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/topology_draft_store.dart';

enum PktReviewProfile { android, desktop, designOnly }

abstract final class PktReviewProfiles {
  static String _key(String scope) =>
      'netbuilder.pkt_review_profile.v1.${LocalProjectScope.storageKey(scope)}';

  static Future<PktReviewProfile?> read(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_key(scope));
    return PktReviewProfile.values.where((v) => v.name == value).firstOrNull;
  }

  static Future<void> save(String scope, PktReviewProfile? profile) async {
    final prefs = await SharedPreferences.getInstance();
    final ok = profile == null
        ? await prefs.remove(_key(scope))
        : await prefs.setString(_key(scope), profile.name);
    if (!ok) throw StateError('Could not store project review preference.');
  }
}

class PktReviewProfileCard extends StatefulWidget {
  const PktReviewProfileCard({
    super.key,
    required this.scope,
    required this.workflow,
  });
  final String? scope;
  final PktReviewProfile workflow;

  @override
  State<PktReviewProfileCard> createState() => _PktReviewProfileCardState();
}

class _PktReviewProfileCardState extends State<PktReviewProfileCard> {
  PktReviewProfile? _chosen;
  bool _busy = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final scope = widget.scope;
    try {
      final selected = scope == null
          ? null
          : await PktReviewProfiles.read(scope);
      if (mounted) {
        setState(() {
          _chosen = selected;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(PktReviewProfile? profile) async {
    final scope = widget.scope;
    if (scope == null || _busy) return;
    setState(() => _busy = true);
    try {
      await PktReviewProfiles.save(scope, profile);
      if (mounted) {
        setState(() {
          _chosen = profile;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String t(String en, String ar) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'ar' ? ar : en;

  String _label(PktReviewProfile profile) => switch (profile) {
    PktReviewProfile.android => t('Android .pkt', 'ملف باكيت تريسر لأندرويد'),
    PktReviewProfile.desktop => t(
      'Desktop Packet Tracer',
      'باكيت تريسر لسطح المكتب',
    ),
    PktReviewProfile.designOnly => t('Local design only', 'مخطط محلي فقط'),
  };

  @override
  Widget build(BuildContext context) {
    final current = _chosen;
    return ExpansionTile(
      key: const Key('pkt-target-profile'),
      title: Text(t('Project target preference', 'تفضيل هدف المشروع')),
      subtitle: current != null && current != widget.workflow
          ? Text(
              t(
                'Preference differs from this review',
                'التفضيل مختلف عن هذه المراجعة',
              ),
              key: const Key('pkt-target-mismatch'),
            )
          : null,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(
            t(
              'This review: ${_label(widget.workflow)}',
              'هذه المراجعة: ${_label(widget.workflow)}',
            ),
          ),
        ),
        if (widget.scope == null)
          ListTile(
            title: Text(
              t(
                'Open a saved project or conversation to store a preference.',
                'افتح مشروعاً أو محادثة محفوظة لتخزين التفضيل.',
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButton<PktReviewProfile>(
              key: const Key('pkt-target-choice'),
              value: current,
              isExpanded: true,
              hint: Text(t('No preference set', 'لم يُحدد تفضيل')),
              items: [
                for (final profile in PktReviewProfile.values)
                  DropdownMenuItem(
                    value: profile,
                    child: Text(
                      _label(profile),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _busy ? null : _choose,
            ),
          ),
          if (current != null)
            TextButton(
              onPressed: _busy ? null : () => _choose(null),
              child: Text(t('Clear preference', 'امسح التفضيل')),
            ),
        ],
        if (_error)
          ListTile(
            title: Text(
              t(
                'Could not read or save preference.',
                'تعذرت قراءة التفضيل أو حفظه.',
              ),
            ),
          ),
        ListTile(
          title: Text(
            t(
              'Saved locally. Does not change build limits or prove device compatibility.',
              'يُحفظ محلياً ولا يغيّر حدود البناء أو يثبت التوافق مع الجهاز.',
            ),
          ),
        ),
      ],
    );
  }
}
