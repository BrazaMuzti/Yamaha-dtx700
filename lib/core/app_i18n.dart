// Bilingual Localization Helper (`English` & `Bahasa Indonesia`) for DTX700 Studio & Touch.
// Preserves official Yamaha DTX700 hardware terms unchanged (`Kit Edit`, `Trigger Edit`,
// `Layer Sound`, `Master EQ`, `Phones EQ`, `Reverb`, `Chorus`, `Variation`, `Vol. & Pan`).

class AppI18n {
  const AppI18n._();

  static bool isEnglish(String language) =>
      language.trim().toLowerCase().startsWith('en');

  /// Return [en] when [language] is English, otherwise [id] (Bahasa Indonesia).
  static String t(String language, {required String id, required String en}) {
    return isEnglish(language) ? en : id;
  }
}
