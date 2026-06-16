import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import 'locale_service.dart';

/// Resolve [AppLocalizations] without a [BuildContext] (services, DB layer).
AppLocalizations appL10n() =>
    lookupAppLocalizations(LocaleService.instance.locale);
