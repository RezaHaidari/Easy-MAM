import 'dart:ui';

import '../../l10n/app_localizations.dart';

/// The app's strings where no BuildContext is at hand (menus built on demand, the
/// results view's helpers): the system's language when the app has it, else English.
AppLocalizations get tr {
  final locale = PlatformDispatcher.instance.locale;
  final supported = AppLocalizations.supportedLocales.any((l) => l.languageCode == locale.languageCode);
  return lookupAppLocalizations(supported ? Locale(locale.languageCode) : const Locale('en'));
}
