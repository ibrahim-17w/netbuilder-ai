// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get customLabVlan => 'VLAN';

  @override
  String get customLabMinimum => 'Required count';

  @override
  String get customLabVlans => 'VLANs';

  @override
  String get customLabArea => 'Area';

  @override
  String get customLabSubnet => 'Subnet';

  @override
  String get customLabGateway => 'Gateway';

  @override
  String get customLabAddress => 'Address';

  @override
  String get customLabType => 'Device type';
}
