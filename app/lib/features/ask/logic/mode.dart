// Find or Work (the web's lib/ask/mode.ts), without the router: the pure choice of the tab.

import 'topics.dart';

/// The Find page ("/" or /ask/): the top bar shows the Find | Work tabs there instead of the search box.
bool isFindPath(String? path) => path == '/' || (path?.startsWith('/ask') ?? false);

/// Find or Work, for the page and the tabs: the open topic's own tab, else `?mode=work`.
AskMode findMode({AskTopic? topic, String? modeParam}) =>
    topic != null ? (topic.mode ?? AskMode.find) : (modeParam == 'work' ? AskMode.work : AskMode.find);
