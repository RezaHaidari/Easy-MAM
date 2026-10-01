import 'package:flutter/widgets.dart';

import '../../app/l10n.dart';
import 'library_controller.dart';

/// The message to show for a failed analysis ([LibraryState.analysisFailed]).
String analysisErrorText(BuildContext context, String error) =>
    error == stoppedBySystem ? context.l10n.stoppedBySystem : error;
