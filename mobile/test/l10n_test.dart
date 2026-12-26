import 'package:flutter_test/flutter_test.dart';
import 'package:ark8/l10n/ark8_l10n.dart';
import 'package:ark8/l10n/locale_resolve.dart';

void main() {
  test('resolves OS locales, honors Settings override, and falls back to English', () {
    expect(resolveLanguage(osLanguageCodes: ['tr-TR']), 'tr');
    expect(resolveLanguage(osLanguageCodes: ['es-MX']), 'es');
    expect(resolveLanguage(osLanguageCodes: ['de-DE']), 'de');
    expect(resolveLanguage(osLanguageCodes: ['fr-CA']), 'fr');
    expect(resolveLanguage(osLanguageCodes: ['ar-SA']), 'ar');
    expect(resolveLanguage(osLanguageCodes: ['ru-RU']), 'ru');
    expect(resolveLanguage(osLanguageCodes: ['pt-BR']), 'pt');
    expect(resolveLanguage(osLanguageCodes: ['ja-JP']), 'ja');
    expect(resolveLanguage(osLanguageCodes: ['zh-Hans-CN']), 'zh');
    expect(resolveLanguage(osLanguageCodes: ['zh-Hant-TW']), 'zh');
    expect(resolveLanguage(osLanguageCodes: ['it-IT', 'nl-NL']), 'en');
    expect(resolveLanguage(osLanguageCodes: ['it-IT', 'tr-TR']), 'tr');
    expect(resolveLanguage(osLanguageCodes: ['tr-TR'], override: 'de'), 'de');
    expect(resolveLanguage(osLanguageCodes: ['ja-JP'], override: 'system'), 'ja');
    expect(resolveLanguage(osLanguageCodes: ['sv-SE'], override: 'system'), 'en');
    expect(isRtlLanguage('ar'), true);
    expect(isRtlLanguage('en'), false);
  });

  test('every supported language has a complete translation table', () {
    final english = Ark8L10n.keysFor('en');
    expect(english, isNotEmpty);
    expect(supportedLanguages.toSet(), Ark8L10n.tables.keys.toSet());
    for (final code in supportedLanguages) {
      expect(Ark8L10n.keysFor(code), english, reason: 'missing keys in $code');
      final l10n = Ark8L10n(code);
      expect(l10n.t('unlock'), isNotEmpty);
      expect(l10n.t('kiss'), isNotEmpty);
      expect(l10n.t('hug'), isNotEmpty);
      expect(l10n.t('waterBalloon'), isNotEmpty);
      expect(l10n.t('languageSystem'), isNotEmpty);
      expect(l10n.fill('nudge', {'quota': '2/2'}), contains('2/2'));
    }
    expect(const Ark8L10n('tr').t('kiss'), 'Öpücük');
    expect(const Ark8L10n('tr').t('hug'), 'Sarılma');
    expect(const Ark8L10n('ar').isRtl, true);
    expect(const Ark8L10n('zz').t('unlock'), 'Unlock');
  });
}
