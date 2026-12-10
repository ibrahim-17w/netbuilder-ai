import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:net_builder/l10n/app_localizations.dart';
import 'package:net_builder/screens/lab_custom_screen.dart';

/// The gen-l10n slice: rubric labels resolve from the ARB files in both
/// locales, byte-for-byte the strings the old hand-twinned ternaries
/// produced, and an unknown key still shows itself.
void main() {
  test('english labels come from the template arb', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(l10n.customLabMinimum, 'Required count');
    expect(l10n.customLabArea, 'Area');
    expect(l10n.customLabSubnet, 'Subnet');
    expect(l10n.customLabGateway, 'Gateway');
    expect(l10n.customLabAddress, 'Address');
    expect(l10n.customLabType, 'Device type');
  });

  test('arabic labels keep the wording the ternaries had', () {
    final l10n = lookupAppLocalizations(const Locale('ar'));
    expect(l10n.customLabMinimum, 'العدد المطلوب');
    expect(l10n.customLabArea, 'المنطقة');
    expect(l10n.customLabSubnet, 'الشبكة');
    expect(l10n.customLabGateway, 'البوابة');
    expect(l10n.customLabAddress, 'العنوان');
    expect(l10n.customLabType, 'نوع الجهاز');
  });

  test('labelFor maps rubric keys in both languages', () {
    expect(LabCustomLabels.labelFor('vlan', false), 'VLAN');
    expect(LabCustomLabels.labelFor('minimum', false), 'Required count');
    expect(LabCustomLabels.labelFor('minimum', true), 'العدد المطلوب');
    expect(LabCustomLabels.labelFor('vlans', true), 'VLANs');
    expect(LabCustomLabels.labelFor('area', true), 'المنطقة');
    expect(LabCustomLabels.labelFor('subnet', false), 'Subnet');
    expect(LabCustomLabels.labelFor('gateway', true), 'البوابة');
    expect(LabCustomLabels.labelFor('address', false), 'Address');
    expect(LabCustomLabels.labelFor('type', true), 'نوع الجهاز');
    expect(LabCustomLabels.labelFor('somethingElse', true), 'somethingElse');
  });
}
