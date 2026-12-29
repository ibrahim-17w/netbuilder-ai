import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    _downloadTimer?.cancel();
    if (saving && _progress?.canPause == true) {
      unawaited(
        UpdateService.pause().then<void>((_) {}, onError: (Object _) {}),
      );
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(check());
  }

  Future<void> check() async {
    final platform = UpdateService.platform;
    if (checking || saving || platform != 'android') return;
    setState(() {
      checking = true;
      failed = false;
    });
    try {
      release = await UpdateService.check(
        automatic: !widget.manual,
        target: platform!,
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

  bool saving = false;
  Timer? _downloadTimer;
  UpdateProgress? _progress;
  bool _paused = false;
  bool _pausing = false;

  Future<void> _pollProgress() async {
    try {
      final progress = await UpdateService.progress();
      if (mounted && saving && progress != null && progress.phase != 'idle') {
        setState(() => _progress = progress);
      }
    } on PlatformException {
      // The final verification result remains authoritative.
    } on MissingPluginException {
      // An older or mocked host may not expose progress.
    }
  }

  Future<void> _pauseDownload() async {
    if (!saving || _pausing || _progress?.canPause != true) return;
    setState(() => _pausing = true);
    try {
      if (!await UpdateService.pause() && mounted) {
        setState(() => _pausing = false);
      }
    } on PlatformException {
      if (mounted) setState(() => _pausing = false);
    } on MissingPluginException {
      if (mounted) setState(() => _pausing = false);
    }
  }

  Future<void> open(AppRelease build) async {
    if (saving) return;
    setState(() {
      saving = true;
      _paused = false;
      _pausing = false;
      _progress = UpdateProgress('download', 0, build.bytes);
    });
    _downloadTimer = Timer.periodic(
      const Duration(milliseconds: 350),
      (_) => unawaited(_pollProgress()),
    );
    try {
      final saved = await UpdateService.save(build);
      if (mounted && saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ar
                  ? 'تم حفظ التحديث. افتحه من تطبيق الملفات لتثبيته.'
                  : 'Update saved. Open it from Files to install.',
            ),
          ),
        );
      } else if (mounted && _pausing) {
        setState(() => _paused = true);
      }
    } catch (error) {
      // The platform returned a terminal result. Do not keep requesting
      // progress while the user is reading the error dialog.
      _downloadTimer?.cancel();
      if (mounted) {
        final code = error is PlatformException ? error.code : '';
        final detail = switch (code) {
          'network_failed' =>
            ar
                ? 'انقطع الاتصال أثناء التنزيل. حاول مجددًا لاستكمال الجزء المحفوظ إن كان متاحًا.'
                : 'The download was interrupted. Retry to resume any saved progress.',
          'storage_failed' =>
            ar
                ? 'تعذّر حفظ التحديث مؤقتًا. حرّر مساحة على الجهاز ثم أعد المحاولة.'
                : 'The update could not be stored. Free space on this device and retry.',
          'verification_failed' =>
            ar
                ? 'لم يجتز ملف التحديث التحقق. جرى استبعاده ولم يُثبّت شيء.'
                : 'The APK failed verification and was discarded. Nothing was installed.',
          'save_failed' =>
            ar
                ? 'تعذّر حفظ الملف في المجلد المحدد. جرّب مجلدًا آخر.'
                : 'The file could not be saved there. Retry and choose another folder.',
          _ =>
            ar
                ? 'لم يُثبّت أي شيء. يمكنك إعادة المحاولة أو متابعة استخدام الإصدار الحالي.'
                : 'Nothing was installed. You can retry, or continue using your current version.',
        };
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(ar ? 'لم يكتمل التحديث' : 'Update not completed'),
            content: Text(detail),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(ar ? 'إغلاق' : 'Close'),
              ),
            ],
          ),
        );
      }
    } finally {
      _downloadTimer?.cancel();
      if (mounted) {
        setState(() {
          saving = false;
          _pausing = false;
          _progress = null;
        });
      }
    }
  }

  String _progressLabel(UpdateProgress progress) {
    final percent = ((progress.fraction ?? 0) * 100).round();
    return switch (progress.phase) {
      'download' => ar ? 'جارٍ التنزيل… $percent%' : 'Downloading… $percent%',
      'choose' => ar ? 'اختر مكان الحفظ' : 'Choose where to save',
      'write' => ar ? 'جارٍ الحفظ…' : 'Saving…',
      _ => ar ? 'جارٍ التحقق…' : 'Verifying…',
    };
  }

  @override
  Widget build(BuildContext context) {
    final build = release;
    if (UpdateService.platform == null) return const SizedBox.shrink();
    if (build == null) {
      if (!widget.manual) return const SizedBox.shrink();
      if (UpdateService.platform == 'windows') {
        return Text(
          ar
              ? 'لا تتوفر حالياً تحديثات Windows موثّقة داخل التطبيق.'
              : 'Verified in-app updates are not yet available for Windows.',
        );
      }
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ar
                        ? 'يتوفر التحديث ${build.version}'
                        : 'Update available · ${build.version}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                if (saving && _progress?.canPause == true)
                  TextButton(
                    onPressed: _pausing ? null : _pauseDownload,
                    child: Text(ar ? 'إيقاف مؤقت' : 'Pause'),
                  )
                else
                  TextButton(
                    onPressed: saving ? null : () => open(build),
                    child: Text(
                      saving
                          ? (ar ? 'جارٍ العمل…' : 'Working…')
                          : _paused
                          ? (ar ? 'استئناف التنزيل' : 'Resume download')
                          : (ar ? 'حفظ التحديث' : 'Save update'),
                    ),
                  ),
                if (!widget.manual && !saving)
                  IconButton(
                    tooltip: ar ? 'تجاهل هذا الإصدار' : 'Dismiss this version',
                    onPressed: () async {
                      setState(() => release = null);
                      await (await SharedPreferences.getInstance()).setString(
                        UpdateService.dismissed,
                        build.dismissalId,
                      );
                    },
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            if (_progress case final progress?)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_progressLabel(progress)),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: progress.fraction),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
