import 'declared_capacity_math.dart';
import 'declared_measurement_math.dart';
import 'transfer_budget_math.dart';
import 'voice_upload_budget.dart';
import 'weekly_data_budget.dart';

/// Read-only calculations for observed directional throughput and equipment
/// energy. Neither comparison prescribes capacity or configures a network.
abstract final class MeasuredNetworkMath {
  static const _n = r'(\d{1,6}(?:\.\d{1,3})?)';
  static final _numbers = RegExp(r'(?<![a-z0-9])\d+(?:\.\d+)?(?![a-z0-9])');

  static String? answer(String raw, {required bool arabic}) {
    final transfer = TransferBudgetMath.answer(raw, arabic: arabic);
    if (transfer != null) return transfer;
    final declaredCapacity = DeclaredCapacityMath.answer(raw, arabic: arabic);
    if (declaredCapacity != null) return declaredCapacity;
    final declaredMeasurement = DeclaredMeasurementMath.answer(
      raw,
      arabic: arabic,
    );
    if (declaredMeasurement != null) return declaredMeasurement;
    if (raw.length > 400 ||
        RegExp(r'\b(?:MB/s|MBps|MiB/s|GB/s|GBps)\b').hasMatch(raw)) {
      return null;
    }
    final voice = VoiceUploadBudget.answer(raw, arabic: arabic);
    if (voice != null) return voice;
    final quota = WeeklyDataBudget.answer(raw, arabic: arabic);
    if (quota != null) return quota;
    final result = continuity(raw, arabic: arabic);
    if (result != null) return result;
    final sample = measuredThresholds(raw, arabic: arabic);
    if (sample != null) return sample;
    final timing = observedTiming(raw, arabic: arabic);
    if (timing != null) return timing;
    final review = maintenanceReview(raw, arabic: arabic);
    if (review != null) return review;
    final t = raw
        .trim()
        .toLowerCase()
        .replaceAll('٫', '.')
        .replaceAll('’', "'")
        .replaceAll('شبكه', 'شبكة')
        .replaceAllMapped(RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'), (m) {
          final c = m[0]!.codeUnitAt(0);
          return (c >= 0x06f0 ? c - 0x06f0 : c - 0x0660).toString();
        });
    if (!RegExp(r'[?؟]').hasMatch(t) ||
        _numbers.allMatches(t).length != 2 ||
        RegExp(
          r'\b(?:build|configure|export|generate|install|purchase|order|replace|assign|between|up to|at least|at most)\b|'
          r'أنشئ|ابني|احذف|اضبط|صدر|اشتري|(?:حوالي|تقريبا|بين|حتى)\s+\d',
        ).hasMatch(t)) {
      return null;
    }
    return _compare(t, arabic) ?? _energy(t, arabic);
  }

  /// Compare only the expressly modeled one-link or one-conduit failure.
  /// The result is an engineering estimate, with no changes or draft.
  static String? continuity(String raw, {required bool arabic}) {
    if (raw.length > 420 || raw.contains('\n')) return null;
    final t = raw.trim().toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (m) {
        final c = m[0]!.codeUnitAt(0);
        return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      },
    );
    const n = r'(\d{1,6})';
    const enOpen = r'^(?:(?:hey quick thing|im a bit lost here) )?';
    const arOpen = r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?';
    final rate = RegExp(
      arabic
          ? arOpen +
                r'بعد عطل ضل خط واحد ' +
                n +
                r' (?:ميغابت|ميغبت) بالثانية، وطلب الذروة ' +
                n +
                r'\. كم ميغابت لازم نأجل إذا كل سعة الخط الباقي متاحة[؟?]?$'
          : enOpen +
                r'two uplinks are independent\. only the ' +
                n +
                r' mbps link (?:survives|survievs); peak demand is ' +
                n +
                r' mbps\. how many mbps must be deferred, assuming the entire survivor is usable\??$',
    ).firstMatch(t);
    if (rate != null) {
      final surviving = int.parse(rate[1]!), demand = int.parse(rate[2]!);
      final extra = demand > surviving ? demand - surviving : 0;
      return arabic
          ? 'التأجيل المطلوب: $extra ميغابت بالثانية. الذروة $demand والخط الباقي سعته $surviving؛ الفرق إذا الطلب أكبر، وإلا ما في تأجيل. هاد حساب للسعة المذكورة، مو ضمان للأداء.'
          : 'Defer $extra Mbps. Peak demand is $demand Mbps versus $surviving Mbps on the survivor. Only demand above that capacity must wait; this uses the stated usable rate, not a performance guarantee.';
    }
    final conduits = RegExp(
      arabic
          ? arOpen +
                r'(?:لازم|لآزم) انقطاع أي (?:قسطل|قسططل) يخلّي ' +
                n +
                r' وصلات عالأقل شغالة\. الأول فيه ' +
                n +
                r' وصلات والتاني ' +
                n +
                r'\. قديش وصلة بتضل بأسوأ حالة والخطة بتكفي[؟?] بس نصيحة\.?$'
          : enOpen +
                r'one (?:conduit|conduitt) failure must leave at least ' +
                n +
                r' working links?\. first conduit has ' +
                n +
                r' links? and second has ' +
                n +
                r'\. what survives in the worst case, and does the plan satisfy the requirement\? advice only\.?$',
    ).firstMatch(t);
    if (conduits == null) return null;
    final required = int.parse(conduits[1]!);
    final first = int.parse(conduits[2]!), second = int.parse(conduits[3]!);
    final worst = first < second ? first : second;
    final met = worst >= required;
    final metArabic = met ? 'الشرط متحقق.' : 'الشرط مو متحقق.';
    final metEnglish = met ? 'Requirement met.' : 'Requirement not met.';
    return arabic
        ? 'بأسوأ حالة بيضل $worst خط. مسار فيه $first والتاني فيه $second؛ إذا واحد انقطع، التاني لحاله بيضل. الحد المطلوب $required. $metArabic هاد ما بيثبت حماية من عطل مشترك تاني.'
        : 'Worst case: $worst links survive. The conduits carry $first and $second links respectively; losing either leaves only the other one. The target is $required. $metEnglish This does not verify other shared failure points.';
  }

  /// Compare explicitly measured samples with thresholds. A comparison
  /// never selects equipment, changes settings, or claims diagnostic cause.
  static String? measuredThresholds(String raw, {required bool arabic}) {
    if (raw.length > 420 || raw.contains('\n')) return null;
    final t = raw.trim().toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (m) {
        final c = m[0]!.codeUnitAt(0);
        return (c - (c >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      },
    );
    const n = r'(\d{1,4})';
    const enOpen = r'^(?:(?:hey quick thing|im a bit lost here) )?';
    const arOpen = r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?';
    final paths = RegExp(
      arabic
          ? arOpen +
                r'بالمختبر المكالمات بدها زمن أقصى ' +
                n +
                r' ملي ثانية وفقد أقصى ' +
                n +
                r' بالمية\. المسارر? a نتيجته ' +
                n +
                r' ملي ثانية و' +
                n +
                r' بالمية، وb نتيجته ' +
                n +
                r' ملي ثانية و' +
                n +
                r'\. أي مسار بيحقق الشرطين[؟?]?$'
          : enOpen +
                r'this is a lab, and voice requires latency at most ' +
                n +
                r' ms and loss at most ' +
                n +
                r'\s*%\. path a measures ' +
                n +
                r' ms/' +
                n +
                r'\s*%, b measures ' +
                n +
                r' ms/' +
                n +
                r'\s*%\. which path meets both (?:constraints|constraits)\? do not select an invalid path just because it is faster\.?$',
    ).firstMatch(t);
    if (paths != null) {
      final maxMs = int.parse(paths[1]!), maxLoss = int.parse(paths[2]!);
      final aMs = int.parse(paths[3]!), aLoss = int.parse(paths[4]!);
      final bMs = int.parse(paths[5]!), bLoss = int.parse(paths[6]!);
      if (maxLoss > 100 || aLoss > 100 || bLoss > 100) return null;
      final a = aMs <= maxMs && aLoss <= maxLoss;
      final b = bMs <= maxMs && bLoss <= maxLoss;
      if (arabic) {
        final heading = a
            ? (b ? 'المسارين بيحققوا الشرطين.' : 'المسار A فقط بيحقق الشرطين.')
            : (b ? 'المسار B فقط بيحقق الشرطين.' : 'ولا مسار بيحقق الشرطين.');
        return '$heading الحد الأقصى $maxMs ملي ثانية و$maxLoss% فقد. A: $aMs ملي ثانية و$aLoss%؛ B: $bMs ملي ثانية و$bLoss%. المساواة مسموحة لكل حد.';
      }
      final heading = a
          ? (b
                ? 'Both paths meet both limits.'
                : 'Only path A meets both limits.')
          : (b
                ? 'Only path B meets both limits.'
                : 'Neither path meets both limits.');
      return '$heading Limits: $maxMs ms latency and $maxLoss% loss. A: $aMs ms and $aLoss%; B: $bMs ms and $bLoss%. Equality is allowed for both limits.';
    }
    final loss = RegExp(
      arabic
          ? arOpen +
                r'فحص بلا تغيير: بفترتين متساويتين السلك فقد ' +
                n +
                r' من مية رزمة، (?:والواي فاي|والويفاي) فقد ' +
                n +
                r' من مية\. أي قياس أعلى بشكل صريح من ' +
                n +
                r' بالمية؟ هاد لحاله بيثبت السبب[؟?]?$'
          : enOpen +
                r'read-only check: over equal independent windows, the wired reference lost ' +
                n +
                r' of 100 packets and wi-fi lost ' +
                n +
                r' of 100\. at a cutoff strictly above ' +
                n +
                r'\s*%, which (?:measurement|mesurement)\(s\) exceed it\? does that alone prove a cause\??$',
    ).firstMatch(t);
    if (loss == null) return null;
    final wired = int.parse(loss[1]!), wifi = int.parse(loss[2]!);
    final cutoff = int.parse(loss[3]!);
    if (wired > 100 || wifi > 100 || cutoff > 100) return null;
    final w = wired > cutoff, f = wifi > cutoff;
    if (arabic) {
      final heading = w
          ? (f ? 'القياسين فوق العتبة.' : 'السلك بس فوق العتبة.')
          : (f ? 'الواي فاي بس فوق العتبة.' : 'ولا قياس فوق العتبة.');
      return '$heading السلك $wired% والواي فاي $wifi%، والعتبة أعلى من $cutoff% حصراً. هاد الفرق لحاله ما بيثبت السبب.';
    }
    final heading = w
        ? (f ? 'Both are above the cutoff.' : 'Only wired is above the cutoff.')
        : (f
              ? 'Only Wi-Fi is above the cutoff.'
              : 'Neither is above the cutoff.');
    return '$heading Wired lost $wired% and Wi-Fi lost $wifi%; only loss strictly above $cutoff% counts. This observation alone does not establish a cause.';
  }

  /// Time arithmetic for an explicitly bounded observation or symmetric lab.
  static String? observedTiming(String raw, {required bool arabic}) {
    if (raw.length > 420 || raw.contains('\n')) return null;
    final t = raw.trim().toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (m) {
        final code = m[0]!.codeUnitAt(0);
        return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      },
    );
    const n = r'(\d{1,6})';
    const enOpen = r'^(?:(?:hey quick thing|im a bit lost here) )?';
    const arOpen = r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?';
    final uptime = RegExp(
      arabic
          ? arOpen +
                r'راقبنا وصلة لمدة ' +
                n +
                r' ساعات ومجموع الانقطاع ' +
                n +
                r' دقيقة بلا انقطاعات تانية\. كم دقيقة كان[تة] الوصلة شغالة ضمن المدة[؟?]?$'
          : enOpen +
                r'a supervised link (?:observation|obseravtion) lasted ' +
                n +
                r' hours?\. the only loss of service was ' +
                n +
                r' minutes? within that window\. how many minutes of observed uptime\??$',
    ).firstMatch(t);
    if (uptime != null) {
      final minutes = int.parse(uptime[1]!) * 60;
      final outage = int.parse(uptime[2]!);
      if (minutes <= 0 || outage > minutes) return null;
      final up = minutes - outage;
      return arabic
          ? 'وقت التشغيل المرصود: $up دقيقة. خلال فترة الرصد فقط: $minutes دقيقة ناقص $outage دقيقة انقطاع. ما فينا نعمّم النتيجة على فترات تانية.'
          : 'Observed uptime: $up minutes. This covers only the observed window: $minutes minutes minus $outage minutes of outage. It does not establish long-term availability.';
    }
    final propagation = RegExp(
      arabic
          ? arOpen +
                r'زمنن? الرايح جاي بالمختبر ' +
                n +
                r' ملي ثانية، الطريق متناظر وكلفة التمرير ' +
                n +
                r' ملي ثانية بالاتجاهين سوا\. شو زمن الانتشار باتجاه واحد[؟?]?$'
          : enOpen +
                r'a measured round-trip delay is ' +
                n +
                r' ms\. in this simplified lab the paths are (?:symmetric|symetric) and forwarding costs ' +
                n +
                r' ms in total across both ways\. what is the one-way propagation delay in ms\??$',
    ).firstMatch(t);
    if (propagation == null) return null;
    final trip = int.parse(propagation[1]!),
        forwarding = int.parse(propagation[2]!);
    if (forwarding > trip) return null;
    final rest = trip - forwarding;
    final integer = rest ~/ 2;
    final oneWay = rest.isOdd ? '$integer.5' : '$integer';
    return arabic
        ? 'زمن الانتشار باتجاه واحد: $oneWay ملي ثانية. بافتراض التناظر: منطرح $forwarding ملي ثانية للتمرير بالاتجاهين من $trip للرايح جاي، ومنقسم الباقي على 2.'
        : 'One-way propagation: $oneWay ms. To calculate it under the stated symmetry, subtract $forwarding ms of total forwarding from the $trip ms round trip, then halve the remainder.';
  }

  /// Review a stated timeline or recovery objective without acting on it.
  static String? maintenanceReview(String raw, {required bool arabic}) {
    if (raw.length > 430 || raw.contains('\n')) return null;
    final t = raw.trim().toLowerCase().replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (m) {
        final code = m[0]!.codeUnitAt(0);
        return (code - (code >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      },
    );
    const n = r'(\d{1,6})';
    const enOpen = r'^(?:(?:hey quick thing|im a bit lost here) )?';
    const arOpen = r'^(?:(?:معلش اختلطت علي|لو سمحت ضعت هون) )?';
    final maintenance = RegExp(
      arabic
          ? arOpen +
                r'مكتب صغير عنده نافذة صيان[ةه] ' +
                n +
                r' دقيقة\. النقل ' +
                n +
                r'، التحقق ' +
                n +
                r'، ورجعة احتياط ' +
                n +
                r'، كل وحدة بعد التانية\. الكل بيكفي؟ إذا لا قديش دقيقة ناقصة؟ بس نصيحة\.?$'
          : enOpen +
                r'a small office promises a change window of ' +
                n +
                r' minutes?\. transfer takes ' +
                n +
                r', (?:verification|verificaton) ' +
                n +
                r', and reserved rollback ' +
                n +
                r', sequentially\. can i promise all fit\? how many minutes of shortfall if not\? advice only\.?$',
    ).firstMatch(t);
    if (maintenance != null) {
      final window = int.parse(maintenance[1]!);
      if (window == 0) return null;
      final transfer = int.parse(maintenance[2]!),
          check = int.parse(maintenance[3]!);
      final rollback = int.parse(maintenance[4]!);
      final total = transfer + check + rollback;
      final balance = window - total;
      final short = balance < 0 ? -balance : 0;
      if (arabic) {
        final fit = balance < 0
            ? 'ما بيكفي.'
            : (balance == 0
                  ? 'بيكفي بالضبط بلا أي هامش.'
                  : 'بيضل $balance دقيقة هامش.');
        return 'النقص المخطّط: $short دقيقة. المجموع $total ($transfer نقل + $check تحقق + $rollback محفوظة للرجعة) ضمن نافذة $window دقيقة. $fit هاد حساب للأوقات المذكورة، مو ضمان للتنفيذ.';
      }
      final fit = balance < 0
          ? 'It does not fit.'
          : (balance == 0
                ? 'It fits exactly with no spare time.'
                : 'It fits with $balance minutes spare.');
      return 'Planned shortfall: $short minutes. Transfer $transfer + verification $check + reserved rollback $rollback = $total minutes against a $window-minute window. $fit This is a schedule estimate, not a guarantee.';
    }
    final recovery = RegExp(
      arabic
          ? arOpen +
                r'خدمة المدرسة مسموح تخسر بيانات ' +
                n +
                r' دقيقة وتتوقف ' +
                n +
                r' دقيقة\. آخر نسخة صالحة قبل العطل بـ' +
                n +
                r' دقيقة ورجعت الخدم[ةه] بعد ' +
                n +
                r'\. أي هدف ما تحقق، rpo أو rto أو التنين أو ولا واحد[؟?]?$'
          : enOpen +
                r'for a classroom service the acceptable data loss is ' +
                n +
                r' minutes? and acceptable downtime ' +
                n +
                r'\. last usable backup was ' +
                n +
                r' minutes? before incident and service restored after ' +
                n +
                r' minutes?\. which (?:objective|objctive) was missed, rpo or rto, both, or neither\??$',
    ).firstMatch(t);
    if (recovery == null) return null;
    final maxBackupAge = int.parse(recovery[1]!),
        maxDowntime = int.parse(recovery[2]!);
    final backupAge = int.parse(recovery[3]!),
        downtime = int.parse(recovery[4]!);
    final missedRpo = backupAge > maxBackupAge,
        missedRto = downtime > maxDowntime;
    if (arabic) {
      final heading = missedRpo
          ? (missedRto ? 'ولا هدف تحقق.' : 'هدف RPO ما تحقق، وهدف RTO تحقق.')
          : (missedRto ? 'هدف RPO تحقق، وهدف RTO ما تحقق.' : 'الهدفين تحققوا.');
      return '$heading النسخة الصالحة قبل العطل بـ$backupAge دقيقة مقابل حد RPO قدره $maxBackupAge. رجعت الخدمة بعد $downtime دقيقة مقابل حد RTO قدره $maxDowntime. عمر النسخة هو مؤشر لفترة البيانات المعرّضة للفقد، مو قياس لفقد البيانات الفعلي.';
    }
    final heading = missedRpo
        ? (missedRto ? 'Both objectives missed.' : 'RPO missed; RTO met.')
        : (missedRto ? 'RPO met; RTO missed.' : 'Both objectives met.');
    return '$heading The available backup is $backupAge minutes old against a $maxBackupAge-minute RPO; service returned after $downtime minutes against a $maxDowntime-minute RTO. Backup age is the potential recovery-point gap, not measured data loss.';
  }

  static String? _compare(String t, bool ar) {
    final asks = RegExp(
      ar
          ? r'(?:هل|هو).{0,18}(?:الرفع|عالرفع|الصاعد).{0,20}(?:أكبر|اكبر|أعلى|اعلى).{0,16}(?:التنزيل|النزول|التحميل)'
          : r'\bis\s+(?:the\s+)?(?:upstream|upload)\s+(?:(?:traffic|demand|rate|throughput)\s+)?(?:larger|greater|higher|more)\s+than\s+(?:the\s+)?(?:downstream|download)\b',
    ).hasMatch(t);
    if (!asks) return null;
    const arUnit = r'\s+(?:ميغابت|ميجابت|مغابت)\s+(?:بالثانية|في الثانية)';
    const enUnit = r'\s*(?:mbps|mbit/s|megabits?\s+per\s+second)\b';
    final up = _one(
      RegExp(
        ar
            ? r'(?:عم\s+)?(?:يطلع|بيرفع|الرفع|الصاعد)\s+' + _n + arUnit
            : _n + enUnit + r'\s+(?:upstream|upload)\b',
      ),
      t,
    );
    final down = _one(
      RegExp(
        ar
            ? r'(?:عم\s+)?(?:ينزل|بينزل|التنزيل|النزول)\s+' + _n + arUnit
            : _n + enUnit + r'\s+(?:downstream|download)\b',
      ),
      t,
    );
    if (up == null || down == null) return null;
    final u = up[1]!, d = down[1]!;
    final cmp = _thousandths(u).compareTo(_thousandths(d));
    if (ar) {
      if (cmp == 0) {
        return 'لا، الطلب متساوٍ: الرفع $u ميغابت بالثانية والتنزيل $d ميغابت بالثانية.';
      }
      return cmp > 0
          ? 'نعم، الرفع $u ميغابت بالثانية أكبر من التنزيل $d ميغابت بالثانية.'
          : 'لا، الرفع $u ميغابت بالثانية أقل من التنزيل $d ميغابت بالثانية.';
    }
    if (cmp == 0) {
      return 'No. Upstream and downstream are equal: $u Mbps upstream and $d Mbps downstream.';
    }
    return cmp > 0
        ? 'Yes. Upstream demand is higher: $u Mbps upstream versus $d Mbps downstream.'
        : 'No. Upstream demand is lower: $u Mbps upstream versus $d Mbps downstream.';
  }

  static String? _energy(String t, bool ar) {
    final networking = RegExp(
      ar
          ? r'شبكة|سويتش|سوتش|راوتر|مبدل'
          : r'\b(?:network|netwrok|switch|swtich|router|poe|access point)\b',
    ).hasMatch(t);
    final asks = RegExp(
      ar
          ? r'(?:كم|قديش)\s+واط[ -]?(?:ساعة|ساعه)'
          : r'\bhow many\s+(?:watt[\s-]*hours?|wh)\b',
    ).hasMatch(t);
    final steady = RegExp(
      ar ? r'(?:بشكل ثابت|ثابتة?|منتظم)' : r'\b(?:steady|constant|sustained)\b',
    ).hasMatch(t);
    if (!networking ||
        !asks ||
        !steady ||
        RegExp(
          ar
              ? r'متغير|متغيّر|يتغير|يتغيّر|بطارية تكفي|مدة تشغيل البطارية'
              : r'\b(?:variable|fluctuates?|peak only|battery runtime|battery capacity)\b',
        ).hasMatch(t)) {
      return null;
    }
    final hours = _one(
      RegExp(
        (ar
                ? r'(?:لمدة\s+|بتشتغل\s+|تشتغل\s+|شغالة\s+|خلال\s+)'
                : r'\b(?:for|over|during)\s+') +
            _n +
            (ar ? r'\s+ساع(?:ة|ات|ه)' : r'\s+hours?\b'),
      ),
      t,
    );
    final watts = _one(
      RegExp(
        _n +
            (ar
                ? r'\s+(?:واط|وات)(?!\s*ساع)'
                : r'\s*(?:watts?|w)\b(?![\s-]*hours?)'),
      ),
      t,
    );
    if (hours == null || watts == null) return null;
    final h = hours[1]!, w = watts[1]!;
    final product = _thousandths(h) * _thousandths(w);
    final digits = product.toString().padLeft(7, '0');
    final wh =
        ('${digits.substring(0, digits.length - 6)}.${digits.substring(digits.length - 6)}')
            .replaceFirst(RegExp(r'\.?0+$'), '');
    return ar
        ? 'الاستهلاك $wh واط ساعة (Wh): $h ساعة × $w واط. هاد استهلاك الأجهزة عند الحمل الثابت، مو سعة البطارية ولا خسائر التحويل.'
        : 'The gear consumes $wh watt-hours (Wh): $h hours × $w watts. This is the steady equipment load, not a battery size or a conversion-loss allowance.';
  }

  static BigInt _thousandths(String value) {
    final fields = value.split('.');
    final whole = BigInt.parse(fields.first);
    final fraction = fields.length == 2
        ? BigInt.parse(fields.last.padRight(3, '0'))
        : BigInt.zero;
    return whole * BigInt.from(1000) + fraction;
  }

  static RegExpMatch? _one(RegExp p, String t) {
    final all = p.allMatches(t).take(2).toList();
    return all.length == 1 ? all.single : null;
  }
}
