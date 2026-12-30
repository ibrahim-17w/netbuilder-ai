import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' show Offset;
import '../models/network_intent.dart';
import 'device_cli_simulator.dart';
import 'adapters/cisco_adapter.dart';

typedef ScriptResult = ({
  DeviceCliSession session,
  String transcript,
  String comparison,
  int errors,
  int updates,
  int temporary,
});

/// Runs the same local interpreter as the interactive console against a private
/// copy. Never forwards a line to a shell, a device, or a network service.
abstract final class CliScript {
  static Future<ScriptResult> simulate(
    NetworkIntent plan,
    String name,
    String text, {
    bool arabic = false,
    Map<String, Offset> drawing = const {},
  }) => Isolate.run(
    () => run(plan, name, text, arabic: arabic, drawing: drawing),
  );
  static String compare(NetworkIntent before, NetworkIntent after) {
    final a = CiscoAdapter.render(before), b = CiscoAdapter.render(after);
    final diff = StringBuffer();
    for (final device in {...a.keys, ...b.keys}) {
      if (a[device] == b[device]) continue;
      final old = NetworkIntent.redactSecrets(a[device] ?? '').split('\n');
      final next = NetworkIntent.redactSecrets(b[device] ?? '').split('\n');
      var start = 0, end = 0;
      while (start < old.length &&
          start < next.length &&
          old[start] == next[start]) {
        start++;
      }
      while (end < old.length - start &&
          end < next.length - start &&
          old[old.length - end - 1] == next[next.length - end - 1]) {
        end++;
      }
      diff.writeln('@@ $device · ${start + 1} @@');
      if (start > 0) diff.writeln('  ${old[start - 1]}');
      for (final line in old.getRange(start, old.length - end)) {
        diff.writeln('- $line');
      }
      for (final line in next.getRange(start, next.length - end)) {
        diff.writeln('+ $line');
      }
      if (end > 0) diff.writeln('  ${next[next.length - end]}');
    }
    return diff.toString();
  }

  static ScriptResult run(
    NetworkIntent plan,
    String name,
    String text, {
    bool arabic = false,
    Map<String, Offset> drawing = const {},
  }) {
    final copy = NetworkIntent.fromJson(plan.toJson());
    final cli =
        DeviceCliSession(intent: copy, deviceName: name, sharedDraft: true)
          ..drawing = drawing
          ..arabicReports = arabic;
    final log = StringBuffer();
    int errors = 0, updates = 0, temporary = 0;
    final config = RegExp(
      r'^(?:interface|ip |ipv6 |router |vlan |line |no |service |spanning-tree |vtp |access-list |hostname )',
      caseSensitive: false,
    );
    final private = RegExp(
      r'\b(?:passw\w*|passwd|secret|community|username|token|passphrase|key|psk|credential)\b',
      caseSensitive: false,
    );
    String t(String en, String ar) => arabic ? ar : en;
    void error(int i, String message) {
      errors++;
      log.writeln('$i · $message');
    }

    bool started = false;
    for (final (index, raw) in const LineSplitter().convert(text).indexed) {
      final i = index + 1;
      if (i > 5000 || log.length > 1000000) {
        error(i, t('Simulation limit reached', 'تم بلوغ حد المحاكاة'));
        break;
      }
      var cmd = raw.trim();
      // Allow pasted input with this device's IOS prompt. Never silently
      // route a command from an unrelated session to the selected device.
      final prefix = RegExp(
        r'^([A-Za-z][\w.-]*)(?:\([\w-]+\))?[>#]\s*',
      ).firstMatch(cmd);
      if (prefix != null) {
        if (prefix[1]!.toLowerCase() !=
            name.replaceAll(RegExp(r'\s+'), '-').toLowerCase()) {
          error(
            i,
            t(
              'Prompt belongs to another device',
              'موجّه الأوامر يخص جهازًا آخر',
            ),
          );
          break;
        }
        cmd = cmd.substring(prefix.end).trim();
      }
      if (cmd.isEmpty || cmd.startsWith('!') || cmd.startsWith('#')) continue;
      final lower = cmd.toLowerCase();
      if ((private.hasMatch(cmd) && lower != 'service password-encryption') ||
          RegExp(r'[\x00-\x08\x0b-\x1f]').hasMatch(cmd)) {
        error(
          i,
          t(
            'Private or invalid line omitted',
            'تم استبعاد سطر خاص أو غير صالح',
          ),
        );
        continue;
      }
      if (!cli.isHost) {
        if (!started && lower != 'enable' && lower != 'en') {
          cli.handle('enable');
        }
        if (cli.prompt.endsWith('#') &&
            !cli.prompt.contains('(') &&
            config.hasMatch(cmd)) {
          cli.handle('configure terminal');
        }
        if (lower ==
                'hostname ${name.toLowerCase().replaceAll(RegExp(r'\s+'), '-')}' ||
            lower == 'service password-encryption') {
          log.writeln('$i · $cmd · ${t("unchanged", "دون تغيير")}');
          continue;
        }
        if (!raw.startsWith(RegExp(r'\s')) &&
            cli.prompt.contains('(') &&
            !cli.prompt.endsWith('(config)#') &&
            RegExp(
              r'^(interface |router |ip route |ip dhcp pool |vlan |line |ip access-list |ipv6 route )',
            ).hasMatch(lower)) {
          cli.handle('exit');
        }
      }
      started = true;
      final prompt = cli.prompt;
      log.writeln('$i · $prompt $cmd');
      try {
        final reply = cli.handle(cmd);
        final output = NetworkIntent.redactSecrets(reply.lines.join('\n'));
        if (output.isNotEmpty) log.writeln(output);
        if (reply.lines.any(
          (l) =>
              (l.trimLeft().startsWith('%') &&
                  !l.startsWith('%LINK-') &&
                  !l.startsWith('%LINEPROTO-') &&
                  !l.startsWith('%SYS-')) ||
              l.contains('not recognized') ||
              l.contains('Invalid command'),
        )) {
          error(
            i,
            t('Command rejected in $prompt', 'رُفض الأمر في الوضع $prompt'),
          );
          break;
        }
        if (reply.updatedIntent != null) {
          updates++;
          log.writeln(t('✓ Draft change', '✓ تغيير في المسودة'));
        } else if (reply.lines.isEmpty &&
            cli.prompt == prompt &&
            prompt.contains('(')) {
          temporary++;
          log.writeln(t('Session only', 'لهذه الجلسة فقط'));
        }
      } catch (_) {
        error(i, t('Command could not be simulated', 'تعذرت محاكاة الأمر'));
        break;
      }
    }
    return (
      session: cli,
      transcript: log.toString(),
      comparison: compare(plan, cli.intent),
      errors: errors,
      updates: updates,
      temporary: temporary,
    );
  }
}
