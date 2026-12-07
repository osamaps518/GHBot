import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/foods/food.dart';
import 'package:ghbot/l10n/app_localizations.dart';

void main() {
  test('every unit code has a name in both languages', () {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      final l10n = lookupAppLocalizations(locale);
      for (final code in [...unitCodes, mlUnit]) {
        expect(l10n.unitName(code, 1), isNotEmpty, reason: '$code $locale');
      }
    }
  });

  test('English says "cups" for anything but exactly 1, Arabic keeps the '
      'singular after the number', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ar = lookupAppLocalizations(const Locale('ar'));
    expect(en.unitName('cup', 1), 'cup');
    expect(en.unitName('cup', 2), 'cups');
    expect(en.unitName('cup', 2.5), 'cups');
    expect(en.unitName('cup', 0.5), 'cups');
    expect(ar.unitName('cup', 1), 'كوب');
    expect(ar.unitName('cup', 2.5), 'كوب');
    expect(ar.unitName('tablespoon', 2), 'ملعقة كبيرة');
  });
}
