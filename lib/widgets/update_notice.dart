import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/app_version.dart';
import '../services/update_service.dart';

class UpdateNotice extends StatefulWidget {
  final bool manual;
  const UpdateNotice({super.key, this.manual = false});
  @override
  State<UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends State<UpdateNotice>
    with WidgetsBindingObserver {
  AppRelease? release;
  bool checking = false, failed = false, checked = false;
  bool get ar => Localizations.localeOf(context).languageCode == 'ar';
  @override
  void initState() {
    super.initState();
    if (!widget.manual) {
      WidgetsBinding.instance.addObserver(this);
      unawaited(check());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(check());
  }

  Future<void> check() async {
    final platform = UpdateService.platform;
    if (checking || platform == null) return;
    setState(() {
      checking = true;
      failed = false;
    });
    try {
      release = await UpdateService.check(
        automatic: !widget.manual,
        target: platform,
      );
    } catch (_) {
      failed = true;
      release = null;
    } finally {
      if (mounted) {
        setState(() {
          checking = false;
          checked = true;
        });
      }
    }
  }

  Future<void> open(AppRelease build) async {
    try {
      if (await launchUrl(build.url, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      /* Provide a copyable link if no browser is available. */
    }
    if (mounted) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(ar ? 'رابط التحديث' : 'Update link'),
          content: SelectableText(
            build.url.toString(),
            textDirection: TextDirection.ltr,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(ar ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final build = release;
    if (UpdateService.platform == null) return const SizedBox.shrink();
    if (build == null) {
      if (!widget.manual) return const SizedBox.shrink();
      final label = checking
          ? (ar ? 'جارٍ التحقق…' : 'Checking…')
          : failed
          ? (ar ? 'تعذر التحقق. أعد المحاولة' : 'Check failed. Try again')
          : checked
          ? (ar
                ? 'لا يوجد إصدار أحدث. تحقق مجدداً'
                : 'No newer release. Check again')
          : (ar ? 'التحقق من التحديثات' : 'Check for updates');
      return TextButton.icon(
        onPressed: checking ? null : check,
        icon: const Icon(Icons.refresh),
        label: Text('$label · ${AppVersion.full}'),
      );
    }
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                ar
                    ? 'يتوفر تحديث ${build.version}'
                    : 'Update available · ${build.version}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
            ),
            TextButton(
              onPressed: () => open(build),
              child: Text(ar ? 'عرض الإصدار' : 'View release'),
            ),
            if (!widget.manual)
              IconButton(
                tooltip: ar ? 'إخفاء هذا الإصدار' : 'Dismiss this version',
                onPressed: () async {
                  setState(() => release = null);
                  await (await SharedPreferences.getInstance()).setString(
                    UpdateService.dismissed,
                    build.version,
                  );
                },
                icon: const Icon(Icons.close),
              ),
          ],
        ),
      ),
    );
  }
}
