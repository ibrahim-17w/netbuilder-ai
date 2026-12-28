import 'package:flutter/material.dart';
import '../services/pkt/pkt_native_transcript.dart';

/// Nothing is attributed to a source based on the generic PC command prompt.
Future<NativeTranscript?> showNativeImport(
  BuildContext context,
  String hash,
  String source,
  String? sourceIp,
  String destination,
  String target,
) async {
  NativeTranscript? parsed;
  var confirmed = false, attempted = false;
  return showDialog<NativeTranscript>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('Import simulator output'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$source (${sourceIp ?? "unknown"}) → $destination ($target)',
              ),
              SelectableText('Saved file SHA-256: $hash'),
              TextField(
                key: const ValueKey('native-output'),
                maxLength: 16000,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Paste one numeric IPv4 ping or traceroute result',
                ),
                onChanged: (text) => update(() {
                  parsed = NativeTranscript.parse(text, target);
                  attempted = text.trim().isNotEmpty;
                  confirmed = false;
                }),
              ),
              if (attempted)
                Text(
                  parsed == null
                      ? 'Target mismatch, incomplete summary, or unsupported transcript.'
                      : parsed!.sent != null
                      ? '${parsed!.received}/${parsed!.sent} echo replies'
                      : 'Observed hops: ${parsed!.hops.join(", ")}',
                ),
              CheckboxListTile(
                value: confirmed,
                onChanged: parsed == null
                    ? null
                    : (v) => update(() => confirmed = v == true),
                title: const Text(
                  'I ran this on the source shown, using this exact saved file.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: confirmed ? () => Navigator.pop(dialog, parsed) : null,
            child: const Text('Use observation'),
          ),
        ],
      ),
    ),
  );
}
