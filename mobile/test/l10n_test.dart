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
      expect(l10n.t('knock'), isNotEmpty);
      expect(l10n.t('highFive'), isNotEmpty);
      expect(l10n.t('shhh'), isNotEmpty);
      expect(l10n.t('winkEffect'), isNotEmpty);
      expect(l10n.t('nudgeEffect'), isNotEmpty);
      expect(l10n.winkName('knock'), l10n.t('knock'));
      expect(l10n.winkName('high_five'), l10n.t('highFive'));
      expect(l10n.winkName('shhh'), l10n.t('shhh'));
      expect(l10n.winkName('wink'), l10n.t('winkEffect'));
      expect(l10n.winkName('nudge'), l10n.t('nudgeEffect'));
      expect(l10n.t('languageSystem'), isNotEmpty);
      expect(l10n.t('chooseCharacter'), isNotEmpty);
      expect(l10n.t('characterHint'), isNotEmpty);
      expect(l10n.t('nickname'), isNotEmpty);
      expect(l10n.t('nicknameHint'), isNotEmpty);
      expect(l10n.t('contactAdded'), isNotEmpty);
      expect(l10n.t('myCode'), isNotEmpty);
      expect(l10n.t('connectingRelay'), isNotEmpty);
      expect(l10n.t('relayOffline'), isNotEmpty);
      expect(l10n.t('start'), isNotEmpty);
      expect(l10n.t('panicWipe'), isNotEmpty);
      expect(l10n.t('status_available'), isNotEmpty);
      expect(l10n.t('privacy'), isNotEmpty);
      expect(l10n.t('pinRotatesIn'), contains('{seconds}'));
      expect(l10n.t('tabChats'), isNotEmpty);
      expect(l10n.t('addByQrPin'), isNotEmpty);
      expect(l10n.t('e2eeVerified'), isNotEmpty);
      expect(l10n.fill('nudge', {'quota': '2/2'}), contains('2/2'));
    }
    expect(const Ark8L10n('tr').t('nickname'), 'Takma isim');
    expect(const Ark8L10n('tr').t('myCode'), 'Benim Kodum');
    expect(const Ark8L10n('tr').t('connectingRelay'), 'Sunucuya bağlanılıyor...');
    expect(const Ark8L10n('tr').t('panicWipe'), 'İmha');
    expect(const Ark8L10n('en').t('continue'), 'Continue');
    expect(const Ark8L10n('tr').t('tabChats'), 'Sohbetler');
    expect(const Ark8L10n('tr').t('e2eeVerified'), 'Uçtan uca şifreli');
    expect(const Ark8L10n('tr').t('status'), 'Durum');
    expect(const Ark8L10n('tr').t('privacy'), 'Gizlilik');
    expect(const Ark8L10n('tr').t('readReceipts'), 'Okundu bilgisi');
    expect(const Ark8L10n('en').t('nickname'), 'Nickname');
    expect(const Ark8L10n('tr').t('kiss'), 'Öpücük');
    expect(const Ark8L10n('tr').t('hug'), 'Sarılma');
    expect(const Ark8L10n('tr').t('knock'), 'Tık Tık');
    expect(const Ark8L10n('tr').t('highFive'), 'Çak Bir Beşlik');
    expect(const Ark8L10n('tr').t('shhh'), 'Şşş');
    expect(const Ark8L10n('tr').t('winkEffect'), 'Göz Kırpma');
    expect(const Ark8L10n('ar').isRtl, true);
    expect(const Ark8L10n('zz').t('unlock'), 'Unlock');
  });
}
