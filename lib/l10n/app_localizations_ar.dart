// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get customLabVlan => 'VLAN';

  @override
  String get customLabMinimum => 'العدد المطلوب';

  @override
  String get customLabVlans => 'VLANs';

  @override
  String get customLabArea => 'المنطقة';

  @override
  String get customLabSubnet => 'الشبكة';

  @override
  String get customLabGateway => 'البوابة';

  @override
  String get customLabAddress => 'العنوان';

  @override
  String get customLabType => 'نوع الجهاز';
}
