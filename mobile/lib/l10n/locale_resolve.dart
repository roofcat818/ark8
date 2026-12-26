/// Supported UI languages. Unsupported OS locales fall back to English.
const supportedLanguages = ['tr', 'en', 'es', 'de', 'fr', 'ar', 'ru', 'pt', 'ja', 'zh'];

const languageNativeNames = {
  'tr': 'Türkçe',
  'en': 'English',
  'es': 'Español',
  'de': 'Deutsch',
  'fr': 'Français',
  'ar': 'العربية',
  'ru': 'Русский',
  'pt': 'Português',
  'ja': '日本語',
  'zh': '中文',
};

String languageCodeOf(String tag) {
  final cleaned = tag.trim().toLowerCase().replaceAll('_', '-');
  if (cleaned.isEmpty) return '';
  return cleaned.split('-').first;
}

/// Resolve the UI language from an optional Settings override and OS locales.
/// [override] is `system` (or null) to follow the phone, otherwise a language code.
String resolveLanguage({
  required List<String> osLanguageCodes,
  String? override,
}) {
  if (override != null && override != 'system' && supportedLanguages.contains(override)) {
    return override;
  }
  for (final raw in osLanguageCodes) {
    final code = languageCodeOf(raw);
    if (supportedLanguages.contains(code)) return code;
  }
  return 'en';
}

bool isRtlLanguage(String code) => languageCodeOf(code) == 'ar';
