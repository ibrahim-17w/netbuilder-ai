import 'package:flutter/material.dart';
import '../models/network_intent.dart';
import '../services/ip_renumber_review.dart';

class IpRenumberDialog extends StatefulWidget {
  const IpRenumberDialog({
    required this.plan,
    this.initial,
    this.ipv6 = false,
    super.key,
  });
  final NetworkIntent plan;
  final InterfaceAddr? initial;
  final bool ipv6;

  @override
  State<IpRenumberDialog> createState() => _IpRenumberDialogState();
}

class _IpRenumberDialogState extends State<IpRenumberDialog> {
  final _cidr = TextEditingController();
  InterfaceAddr? _source;
  var _ipv6 = false;
  IpRenumberReview? _review;

  @override
  void initState() {
    super.initState();
    _source = widget.initial;
    _ipv6 = widget.ipv6;
  }

  @override
  void dispose() {
    _cidr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('IP renumber preview'),
    scrollable: true,
    content: SizedBox(
      width: 470,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Changes one interface in the local design only. Stored references are not edited automatically; unmodeled references cannot be checked. No commands are sent.',
          ),
          DropdownButtonFormField<InterfaceAddr>(
            initialValue: widget.initial,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Interface'),
            items: [
              for (final row in widget.plan.addressing)
                DropdownMenuItem(
                  value: row,
                  child: Text('${row.node} ${row.iface}'),
                ),
            ],
            onChanged: widget.initial != null
                ? null
                : (row) => setState(() {
                    _source = row;
                    _review = null;
                  }),
          ),
          SwitchListTile(
            title: const Text('IPv6'),
            value: _ipv6,
            onChanged: widget.initial != null
                ? null
                : (value) => setState(() {
                    _ipv6 = value;
                    _review = null;
                  }),
          ),
          if (_source != null)
            Text(
              'Current: ${(_ipv6 ? _source!.ip6Cidr : _source!.ipCidr) ?? 'unassigned'}',
            ),
          TextField(
            controller: _cidr,
            decoration: const InputDecoration(labelText: 'New address/prefix'),
            onChanged: (_) => setState(() => _review = null),
          ),
          if (_review != null) ...[
            for (final error in _review!.result.errors) Text(error),
            for (final row in _review!.result.changes) Text(row),
            if (_review!.result.plan != null) ...[
              const Text('Review separately (unchanged):'),
              if (_review!.evidence.isEmpty)
                const Text('No explicit references found.'),
              for (final hit in _review!.evidence) Text(hit),
            ] else if (_review!.result.errors.isEmpty)
              const Text('Nothing to change.'),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      OutlinedButton(
        onPressed: _source == null
            ? null
            : () => setState(
                () => _review = IpRenumberReview.inspect(
                  widget.plan,
                  _source!,
                  _cidr.text,
                  ipv6: _ipv6,
                ),
              ),
        child: const Text('Review renumbering'),
      ),
      FilledButton(
        onPressed: _review?.result.plan == null
            ? null
            : () => Navigator.pop(context, _review!.result.plan),
        child: const Text('Apply interface change'),
      ),
    ],
  );
}
