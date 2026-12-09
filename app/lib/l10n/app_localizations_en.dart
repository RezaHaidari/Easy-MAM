// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get aboutDescription => 'Offline AI video tagging';

  @override
  String get active => 'Active';

  @override
  String get activityAllSteps => 'All steps';

  @override
  String get activityBack => 'All processes';

  @override
  String get activityClear => 'Clear';

  @override
  String get activityClearHistory => 'Clear history';

  @override
  String get activityClearHistoryBody => 'Finished processes and their logs are removed. Running processes are kept.';

  @override
  String get activityClearHistoryTitle => 'Clear the activity history?';

  @override
  String get activityCopyLog => 'Copy log';

  @override
  String get activityCopyReport => 'Copy report';

  @override
  String get activityDetailedLogs => 'Detailed logs';

  @override
  String get activityDetailedLogsTooltip =>
      'Also record the engine\'s debug messages. Turn on while investigating a problem.';

  @override
  String get activityEmptyBody =>
      'Add a photo or video, or search. Each task appears here with its steps and messages.';

  @override
  String get activityEmptyTitle => 'Nothing here yet';

  @override
  String get activityEngineLogEmpty => 'The engine has not logged anything yet.';

  @override
  String get activityEngineLogSearch => 'Filter messages';

  @override
  String activityErrors(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count errors', one: '1 error');
    return '$_temp0';
  }

  @override
  String get activityFilterAll => 'All';

  @override
  String get activityFilterIndexing => 'Indexing';

  @override
  String get activityFilterModels => 'Models';

  @override
  String get activityFilterProblems => 'Problems';

  @override
  String get activityFilterRunning => 'Running';

  @override
  String get activityFilterScript => 'Script';

  @override
  String get activityFilterSearch => 'Search';

  @override
  String get activityFollow => 'Follow new lines';

  @override
  String get activityGroupEarlier => 'Earlier';

  @override
  String get activityGroupRunning => 'Running now';

  @override
  String get activityGroupToday => 'Today';

  @override
  String get activityGroupYesterday => 'Yesterday';

  @override
  String get activityKindAnalyze => 'Writing script';

  @override
  String get activityKindDownload => 'Model download';

  @override
  String get activityKindImage => 'Image analysis';

  @override
  String get activityKindIndex => 'Indexing';

  @override
  String get activityKindQuery => 'Search in video';

  @override
  String get activityKindSearch => 'Library search';

  @override
  String get activityKindValidate => 'Model check';

  @override
  String get activityLevelAll => 'All';

  @override
  String get activityLevelInfo => 'Info and above';

  @override
  String get activityLevelProblems => 'Warnings and errors';

  @override
  String activityLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count lines', one: '1 line');
    return '$_temp0';
  }

  @override
  String get activityLogCopied => 'Log copied';

  @override
  String get activityLogTitle => 'Log';

  @override
  String get activityNoLogLines => 'No messages for this filter.';

  @override
  String get activityNoMatches => 'No processes match this filter';

  @override
  String get activityOpenFolder => 'Open log folder';

  @override
  String get activityReportCopied => 'Report copied. Paste it when asking for help.';

  @override
  String activityRunningFor(String duration) {
    return 'running for $duration';
  }

  @override
  String get activitySelectHint => 'Select a process to see its steps and log.';

  @override
  String get activitySettingsTitle => 'Settings used';

  @override
  String get activityShowAllLog => 'Show all messages';

  @override
  String activityShowStepLog(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show its $count messages',
      one: 'Show its message',
    );
    return '$_temp0';
  }

  @override
  String activityStalledBody(String step) {
    return '\"$step\" has not reported progress for a while. It may simply be slow on this device; the log below shows what it is doing.';
  }

  @override
  String activityStalledTitle(String duration) {
    return 'No progress for $duration';
  }

  @override
  String activityStartedAt(String time) {
    return 'Started $time';
  }

  @override
  String get activityStatusCancelled => 'Cancelled';

  @override
  String get activityStatusFailed => 'Failed';

  @override
  String get activityStatusRunning => 'Running';

  @override
  String get activityStatusSucceeded => 'Completed';

  @override
  String get activityStepsTitle => 'Steps';

  @override
  String get activitySubtitle => 'Every task the app runs, step by step. Pick one to see what happened and why.';

  @override
  String get activitySuggestion => 'What to try';

  @override
  String get activityTabEngineLog => 'Engine log';

  @override
  String get activityTabProcesses => 'Processes';

  @override
  String activityTook(String duration) {
    return 'took $duration';
  }

  @override
  String get activityViewForVideo => 'History';

  @override
  String activityWarnings(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count warnings', one: '1 warning');
    return '$_temp0';
  }

  @override
  String get activityWhatWentWrong => 'What went wrong';

  @override
  String get addFolderConfirm => 'Add model';

  @override
  String get addFromFolder => 'Add from folder';

  @override
  String get addMedia => 'Add';

  @override
  String addedItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: 'Added $count items', one: 'Added 1 item');
    return '$_temp0';
  }

  @override
  String addingItems(int done, int total) {
    return 'Adding $done of $total…';
  }

  @override
  String analysisFailed(String message) {
    return 'Analysis failed: $message';
  }

  @override
  String get analyze => 'Analyze';

  @override
  String get analyzeImage => 'Analyze image';

  @override
  String analyzeImageWith(String depth) {
    return 'Analyze · $depth';
  }

  @override
  String analyzeWith(String depth) {
    return 'Write script · $depth';
  }

  @override
  String analyzedAtDepth(String depth) {
    return 'Current script was written at $depth depth';
  }

  @override
  String get appTitle => 'Easy MAM';

  @override
  String get back => 'Back';

  @override
  String get boxOnly => 'box';

  @override
  String get cacheCleared => 'Analysis cache cleared';

  @override
  String get cancel => 'Cancel';

  @override
  String get cancelAnalysis => 'Stop writing script';

  @override
  String get cancelIndexing => 'Cancel indexing';

  @override
  String get cancelled => 'Cancelled';

  @override
  String get clear => 'Clear';

  @override
  String get clearCache => 'Clear analysis cache';

  @override
  String get clearCacheBody => 'Indexes are rebuilt the next time you search a video. Your searches are kept.';

  @override
  String get clearCacheDescription => 'Deletes frame indexes. Videos will be re-indexed when searched.';

  @override
  String get clearCacheTitle => 'Clear the analysis cache?';

  @override
  String clearSelection(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Clear selection ($count)',
      one: 'Clear selection',
    );
    return '$_temp0';
  }

  @override
  String get computeDevice => 'Compute device';

  @override
  String get computeDeviceDescription =>
      'Used by the frame encoder and shot detector. Falls back to the CPU when unavailable.';

  @override
  String confidence(String percent) {
    return 'Confidence $percent';
  }

  @override
  String get copyCommand => 'Copy command';

  @override
  String creatingProxy(String percent) {
    return 'Creating proxy… $percent';
  }

  @override
  String get dataFolder => 'Data folder';

  @override
  String get defaultDepth => 'Default depth';

  @override
  String get defaultDepthDescription =>
      'How finely new videos are described. Each video can be changed in its Script tab.';

  @override
  String get defaultMode => 'Default search mode';

  @override
  String get defaultModeDescription => 'Accurate is slower but checks each result.';

  @override
  String get delete => 'Delete';

  @override
  String get deleteProxy => 'Delete proxy';

  @override
  String get depthDeep => 'Deep';

  @override
  String get depthDeepHint => 'Short windows and more frames: every detail, slowest';

  @override
  String get depthQuick => 'Quick';

  @override
  String get depthQuickHint => 'One description every ~10 s: fastest';

  @override
  String get depthStandard => 'Standard';

  @override
  String get depthStandardHint => 'One description per shot: balanced';

  @override
  String get detailActions => 'Actions';

  @override
  String get detailAnimals => 'Animals';

  @override
  String get detailObjects => 'Things';

  @override
  String get detailPeople => 'People';

  @override
  String get detailSetting => 'Setting';

  @override
  String get detailSport => 'Sport';

  @override
  String get deviceAuto => 'Automatic';

  @override
  String get deviceCpu => 'CPU only';

  @override
  String get download => 'Download';

  @override
  String downloadProgress(String received, String total) {
    return '$received of $total';
  }

  @override
  String get downloadStarting => 'Starting download…';

  @override
  String downloadWithSize(String size) {
    return 'Download · $size';
  }

  @override
  String get dropHint => 'Drop videos, images or folders to add them';

  @override
  String get emptyLibrarySubtitle =>
      'Drop video files here or browse. Search them with plain words like \"a red car\" or \"people cheering\" — all offline.';

  @override
  String get emptyLibrarySubtitleMedia =>
      'Add videos, images or whole folders. Everything is analysed automatically: described, tagged and made searchable, privately on this device.';

  @override
  String get emptyLibraryTitle => 'Find any moment in your videos';

  @override
  String engineUnavailable(String reason) {
    return 'The analysis engine could not be loaded: $reason';
  }

  @override
  String get exactResults => 'Exact results';

  @override
  String get exactResultsDescription =>
      'On Macs with 8 GB, the engine saves memory with near-lossless settings (8-bit model cache, reused prompt prefix). Turn on for bit-identical results at the cost of more memory and time.';

  @override
  String get example1 => 'a person riding a bicycle';

  @override
  String get example2 => 'a dog';

  @override
  String get example3 => 'crowd cheering';

  @override
  String get example4 => 'text on screen';

  @override
  String get example5 => 'a car driving at night';

  @override
  String get export => 'Export';

  @override
  String exportAs(String format) {
    return 'Export as $format';
  }

  @override
  String get exportRequired => 'Not available as a download. Export it with the command, then add the folder.';

  @override
  String exportScriptAs(String format) {
    return 'Script as $format';
  }

  @override
  String exportedTo(String path) {
    return 'Exported to $path';
  }

  @override
  String fileMissing(String path) {
    return 'The file was moved or deleted: $path';
  }

  @override
  String get filterAll => 'All';

  @override
  String filterAllMedia(int count) {
    return 'All · $count';
  }

  @override
  String filterImages(int count) {
    return 'Images · $count';
  }

  @override
  String get filterScript => 'Filter the script…';

  @override
  String filterVideos(int count) {
    return 'Videos · $count';
  }

  @override
  String get fitImage => 'Fit';

  @override
  String get folderHasNoMedia => 'No videos or images in that folder.';

  @override
  String fpsShort(String value) {
    return '$value fps';
  }

  @override
  String get framesPerSegment => 'Frames checked per moment';

  @override
  String get framesPerSegmentDescription => 'Accurate mode: more frames, better judgement, slower.';

  @override
  String get freeMemory => 'Free memory now';

  @override
  String get hideOnTimeline => 'Hide on timeline';

  @override
  String get hideRejected => 'Hide rejected';

  @override
  String get hintDecode =>
      'The video could not be decoded. The file may be damaged or use a codec this build does not support.';

  @override
  String get hintDiskFull => 'The device is full. Free some space, then try again.';

  @override
  String get hintDownload => 'Check your internet connection and free disk space, then try the download again.';

  @override
  String get hintInternal => 'Something unexpected happened. Copy the report and include it when asking for help.';

  @override
  String get hintInvalidArgument =>
      'The request was not valid. Check the settings shown above; resetting a changed option usually helps.';

  @override
  String get hintIo =>
      'A file could not be read or written. Check free disk space and that the folders are accessible.';

  @override
  String get hintModel => 'Part of the app\'s AI could not start. Try again; if it keeps failing, restart the app.';

  @override
  String get hintNotFound => 'The file was moved or deleted.';

  @override
  String get hintNotIndexed => 'This file has to be read again. Analyse it again from the Library.';

  @override
  String get hintUnavailable =>
      'The analysis engine could not be loaded. Reinstall the app, or copy the report and send it to support.';

  @override
  String get hintUnsupported => 'This file type is not supported yet.';

  @override
  String get hintValidation => 'Some checks failed, so results may be wrong. Reinstall the model or export it again.';

  @override
  String imageAnalyzingStage(String stage) {
    return 'Analyzing: $stage';
  }

  @override
  String get imageDepthDeepHint => 'More detail (larger image) and up to 60 objects. Slower.';

  @override
  String get imageDepthQuickHint => 'Description and keywords, no object outlines. About 5 s per image.';

  @override
  String get imageDepthStandardHint => 'Also finds up to 40 objects and cuts their outlines. About 15–20 s per image.';

  @override
  String get imageDepthTooltip => 'How thoroughly the image is analysed';

  @override
  String get imageHit => 'Image';

  @override
  String importDepth(String depth) {
    return 'Depth: $depth';
  }

  @override
  String get importDepthTooltip => 'How finely newly added videos are described';

  @override
  String get importVideos => 'Import videos';

  @override
  String get indexNow => 'Index now';

  @override
  String indexingVideo(String percent) {
    return 'Indexing video… $percent';
  }

  @override
  String get keepAlways => 'Until the app closes';

  @override
  String keepMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(minutes, locale: localeName, other: '$minutes minutes', one: '1 minute');
    return '$_temp0';
  }

  @override
  String get keepModelsReady => 'Keep models ready';

  @override
  String get keepModelsReadyDescription =>
      'How long an unused model stays loaded. Its large working buffers are released after one idle minute either way.';

  @override
  String get keywordGroupObjects => 'Objects';

  @override
  String get keywordGroupTags => 'Tags';

  @override
  String get keywordGroupThings => 'Things and place';

  @override
  String keywordShowsObjects(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Highlights $count objects',
      one: 'Highlights 1 object',
    );
    return '$_temp0';
  }

  @override
  String get keywordsEmpty => 'Keywords appear here once the video\'s script has been written.';

  @override
  String get keywordsHint =>
      'Select a keyword to highlight it on the image. To select several, ⌘/Ctrl-click or touch and hold.';

  @override
  String get kindSafety => 'Safety';

  @override
  String get kindScene => 'Scene';

  @override
  String get kindScenes => 'Scenes';

  @override
  String get kindSpeech => 'Speech';

  @override
  String get kindTag => 'Tag';

  @override
  String get kindTags => 'Tags';

  @override
  String get kindVisual => 'Visual';

  @override
  String get kwActions => 'Actions';

  @override
  String get kwAnimals => 'Animals';

  @override
  String get kwDetected => 'Detected concepts';

  @override
  String get kwObjects => 'Objects';

  @override
  String get kwPeople => 'People';

  @override
  String get kwPlaces => 'Places';

  @override
  String get kwSafety => 'Content flags';

  @override
  String get kwSports => 'Sports';

  @override
  String get kwTags => 'Tags';

  @override
  String get kwTeams => 'Teams';

  @override
  String get labelFailed => 'Search failed';

  @override
  String get labelNeedsIndex => 'The video must be indexed first';

  @override
  String get labelSearching => 'Searching…';

  @override
  String labelVerifying(String percent) {
    return 'Verifying… $percent';
  }

  @override
  String get languageAuto => 'Detect automatically';

  @override
  String get librarySearchHint => 'Search every video… e.g. horse running, final score, someone drinking';

  @override
  String get librarySearchIntro => 'Search what happens, what is said and what is shown, across all videos. Try:';

  @override
  String librarySubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count videos', one: '1 video');
    return '$_temp0 · everything stays on this device';
  }

  @override
  String get librarySubtitleEmpty => 'Import a video to start finding moments in it.';

  @override
  String get licenseReview => 'Check this license before commercial use';

  @override
  String get markCorrect => 'Correct';

  @override
  String get markWrong => 'Wrong';

  @override
  String get maskOutlines => 'Outlines';

  @override
  String get masksNeedModels =>
      'Descriptions, objects and outlines appear as soon as the app has finished getting ready.';

  @override
  String get maxVerified => 'Moments verified per search';

  @override
  String memoryFreed(String amount) {
    return 'Freed $amount';
  }

  @override
  String memoryGpu(String size) {
    return 'GPU can use $size';
  }

  @override
  String get memoryInUse => 'Memory in use';

  @override
  String get memoryLimit => 'Memory limit for models';

  @override
  String get memoryLimitAuto => 'Automatic (60% of RAM)';

  @override
  String get memoryLimitDescription => 'When loading a model would exceed this, idle models are unloaded first.';

  @override
  String memoryOfTotal(String used, String total) {
    return '$used of $total';
  }

  @override
  String memoryPeak(String size) {
    return 'Peak $size';
  }

  @override
  String get mergeGap => 'Merge moments closer than';

  @override
  String get methodHysteresis => 'Hysteresis';

  @override
  String get methodThreshold => 'Simple threshold';

  @override
  String get methodViterbi => 'Viterbi (HMM)';

  @override
  String get minDuration => 'Ignore moments shorter than';

  @override
  String get modeAccurate => 'Accurate';

  @override
  String get modeAccurateTooltip => 'Also double-checks every result and writes a caption';

  @override
  String get modeAccurateUnavailable => 'Accurate mode is available once the app has finished getting ready';

  @override
  String get modeFast => 'Fast';

  @override
  String get modeFastTooltip => 'Instant results';

  @override
  String get modelActive => 'Working';

  @override
  String modelAdded(String name) {
    return 'Added $name';
  }

  @override
  String get modelLight => 'Idle';

  @override
  String get modelReady => 'Ready';

  @override
  String get modelsSubtitle => 'Everything runs locally. Pick one model per role; swap them any time.';

  @override
  String momentsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count moments',
      one: '1 moment',
      zero: 'no moments',
    );
    return '$_temp0';
  }

  @override
  String momentsFor(String query) {
    return 'Moments · $query';
  }

  @override
  String get moreActions => 'More actions';

  @override
  String get navActivity => 'Activity';

  @override
  String get navLibrary => 'Library';

  @override
  String get navModels => 'Models';

  @override
  String get navSearch => 'Search';

  @override
  String get navFind => 'Find';

  @override
  String get navBrowse => 'Browse';

  @override
  String get navTimeline => 'Timeline';

  @override
  String get navPeople => 'People';

  @override
  String get navMain => 'Main';

  @override
  String navRailTip(String label, String shortcut) {
    return '$label · $shortcut';
  }

  @override
  String get connectAi => 'Connect AI';

  @override
  String get navHelp => 'Help';

  @override
  String get contactSheetTitle => 'Contact sheet';

  @override
  String get publicShareTitle => 'Shared with you';

  @override
  String get pageNotReady => 'This page is being brought over from the web app.';

  @override
  String get findStartTitle => 'What are you looking for?';

  @override
  String get workStartTitle => 'What should we work on?';

  @override
  String get findTab => 'Find';

  @override
  String get workTab => 'Work';

  @override
  String get findTabHint => 'Search and explore your media';

  @override
  String get workTabHint => 'Tag, mark, trim, cut, move and more';

  @override
  String get findOrWork => 'Find or work';

  @override
  String get connectAiTip => 'Connect your AI assistant: ChatGPT, Claude, Gemini';

  @override
  String get navSettings => 'Settings';

  @override
  String get nextFrame => 'Next frame';

  @override
  String get nextImage => 'Next image';

  @override
  String get nextMoment => 'Next moment (K)';

  @override
  String get noDescriptionYet => 'Analyze the image to get its description.';

  @override
  String get noEncoderBanner => 'The app is still getting ready. Your files are analysed as soon as it is.';

  @override
  String get noKeywordsYet => 'Analyze the image to get its keywords.';

  @override
  String get noMoments => 'Nothing found. Try other words, or lower the detection threshold in Settings.';

  @override
  String get noObjectsYet => 'No objects yet';

  @override
  String get noScriptMatches => 'Nothing in the script matches this filter.';

  @override
  String noSearchResults(String query) {
    return 'No moments found for “$query”.';
  }

  @override
  String get noSearchesBody =>
      'Describe people, objects, actions or scenes. Separate alternative phrasings with \"|\".';

  @override
  String get noSearchesTitle => 'What are you looking for?';

  @override
  String objectsAndMasks(int objects, int masks) {
    String _temp0 = intl.Intl.pluralLogic(objects, locale: localeName, other: '$objects objects', one: '1 object');
    return '$_temp0 · $masks masks';
  }

  @override
  String get onScreenText => 'On-screen text';

  @override
  String get open => 'Open';

  @override
  String get openFolder => 'Open folder';

  @override
  String get openModels => 'Open Models';

  @override
  String get platform => 'Platform';

  @override
  String get playPause => 'Play / pause (Space)';

  @override
  String get playbackSpeed => 'Playback speed';

  @override
  String get previewOriginal => 'Original';

  @override
  String previewProxy(int height) {
    return 'Proxy ${height}p';
  }

  @override
  String get previewSourceTooltip => 'Play the lightweight proxy or the original file';

  @override
  String get previousFrame => 'Previous frame';

  @override
  String get previousImage => 'Previous image';

  @override
  String get previousMoment => 'Previous moment (J)';

  @override
  String get proxyApply => 'Apply to all videos';

  @override
  String get proxyApplyStarted => 'Updating proxies in the background. Unchanged ones are kept.';

  @override
  String get proxyAudio => 'Include audio';

  @override
  String get proxyAudioDescription =>
      'Needed to hear the preview; speech is transcribed from the original when the proxy is silent.';

  @override
  String get proxyBadgeTooltip => 'A lightweight proxy is used for preview and processing';

  @override
  String get proxyDeleteAll => 'Delete all';

  @override
  String get proxyEnabled => 'Create proxies';

  @override
  String get proxyEnabledDescription =>
      'Made once while a video is indexed. Videos already as light as the proxy keep using the original.';

  @override
  String get proxyEncoder => 'Encoder';

  @override
  String get proxyEncoderAuto => 'Automatic';

  @override
  String get proxyEncoderDescription => 'Automatic picks the best one this device has.';

  @override
  String get proxyForAnalysis => 'Use for AI processing';

  @override
  String get proxyForAnalysisDescription =>
      'Indexing, scene descriptions, speech and verification read the proxy instead of the original.';

  @override
  String get proxyForPreview => 'Use for preview';

  @override
  String get proxyForPreviewDescription =>
      'Play the proxy in the video workspace. You can switch to the original there at any time.';

  @override
  String get proxyFrameRate => 'Maximum frame rate';

  @override
  String get proxyFrameRateOriginal => 'Same as original';

  @override
  String get proxyQuality => 'Quality';

  @override
  String get proxyQualityDescription => 'Higher quality makes larger files.';

  @override
  String get proxyResolution => 'Resolution';

  @override
  String get proxyResolutionDescription =>
      'Height of the proxy (the shorter side for portrait video). Never larger than the original.';

  @override
  String proxyStorage(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count proxies', one: '1 proxy');
    return '$_temp0 · $size';
  }

  @override
  String get proxyStorageNone => 'No proxies yet.';

  @override
  String get qualityHigh => 'High';

  @override
  String get qualityLow => 'Low';

  @override
  String get qualityStandard => 'Standard';

  @override
  String get reanalyze => 'Rewrite';

  @override
  String get reanalyzeImage => 'Analyze again';

  @override
  String get rebuildProxy => 'Rebuild proxy';

  @override
  String get recommended => 'Recommended';

  @override
  String get reindex => 'Re-index';

  @override
  String get relevance => 'Relevance';

  @override
  String get remove => 'Remove';

  @override
  String get removeFromLibrary => 'Remove from library';

  @override
  String get rerunAccurate => 'Run again (Accurate)';

  @override
  String get rerunFast => 'Run again (Fast)';

  @override
  String get resetDefaults => 'Reset to defaults';

  @override
  String get roleEncoder => 'Frame encoder';

  @override
  String get roleEncoderDescription => 'Turns video frames and your search text into comparable vectors. Required.';

  @override
  String get roleSegmenter => 'Object masks (segmenter)';

  @override
  String get roleSegmenterDescription =>
      'Cuts the exact outline of each object found in an image, so selecting a keyword highlights it. Optional; needs the vision-language model.';

  @override
  String get roleShots => 'Shot detector';

  @override
  String get roleShotsDescription => 'Finds scene cuts so results start and end on them.';

  @override
  String get roleTranscriber => 'Speech transcriber';

  @override
  String get roleTranscriberDescription => 'Turns speech into searchable, time-coded text. Optional.';

  @override
  String get roleVerifier => 'Verifier (vision-language model)';

  @override
  String get roleVerifierDescription =>
      'Double-checks candidate moments in Accurate mode and writes a caption. Optional.';

  @override
  String get samplingRate => 'Frames analysed per second';

  @override
  String get samplingRateDescription => 'Higher catches short moments but takes longer. Requires re-indexing.';

  @override
  String get scriptBackToPlayhead => 'Back to playhead';

  @override
  String get scriptBeingWritten => 'Writing the script…';

  @override
  String get scriptEmptyBody =>
      'The script describes every segment: actions, people, animals, objects, on-screen text, teams and scores, speech and content flags. It is searchable here and in Search.';

  @override
  String get scriptEmptyTitle => 'No script yet';

  @override
  String get search => 'Search';

  @override
  String get searchHint => 'Find a moment… e.g. a dog on the beach';

  @override
  String searchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count moments', one: '1 moment');
    return '$_temp0';
  }

  @override
  String searchSubtitle(int videos, int analyzed) {
    String _temp0 = intl.Intl.pluralLogic(videos, locale: localeName, other: '$videos items', one: '1 item');
    return '$_temp0 · $analyzed analysed';
  }

  @override
  String get searches => 'Searches';

  @override
  String secondsShort(String value) {
    return '$value s';
  }

  @override
  String get sectionAbout => 'About';

  @override
  String get sectionAnalysis => 'Video script';

  @override
  String get sectionAnalysisDescription => 'What is extracted from each video and how finely.';

  @override
  String get sectionGeneral => 'General';

  @override
  String get sectionIndexing => 'Indexing';

  @override
  String get sectionMemory => 'Memory';

  @override
  String get sectionMemoryDescription =>
      'Models stay loaded while you work so every task starts at once, and give memory back when idle.';

  @override
  String get sectionPerformance => 'Performance';

  @override
  String get sectionPerformanceDescription => 'Choose the hardware the models run on.';

  @override
  String get sectionProxy => 'Proxy';

  @override
  String get sectionProxyDescription =>
      'A lightweight MP4 copy of each video. Previews play smoothly and AI processing runs many times faster, especially for 4K. Originals are never changed.';

  @override
  String get sectionResults => 'Result tuning';

  @override
  String get sectionResultsDescription => 'How frame scores become time ranges.';

  @override
  String get sectionStorage => 'Storage';

  @override
  String get segmentCandidate => 'Not verified yet';

  @override
  String get segmentRejected => 'Rejected by the verifier';

  @override
  String get segmentVerified => 'Confirmed by the verifier';

  @override
  String get settingsFile => 'Advanced settings file';

  @override
  String get settingsFileDescription => 'All options, including ones not shown here, live in settings.json.';

  @override
  String get settingsSubtitle => 'Tune performance and how results are detected. Changes apply immediately.';

  @override
  String shotsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count shots', one: '1 shot');
    return '$_temp0';
  }

  @override
  String get showAllMasks => 'All masks';

  @override
  String get showOnTimeline => 'Show on timeline';

  @override
  String get showRejected => 'Show rejected';

  @override
  String get smoothingMethod => 'Segmentation method';

  @override
  String get smoothingMethodDescription => 'Viterbi gives the most stable segments.';

  @override
  String get smoothingWindow => 'Smoothing window';

  @override
  String get snapToShots => 'Snap to scene cuts';

  @override
  String get snapToShotsDescription => 'Align start and end with the nearest cut.';

  @override
  String someFilesSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files were skipped (not supported videos or images).',
      one: '1 file was skipped (not a supported video or image).',
    );
    return '$_temp0';
  }

  @override
  String get speechLanguage => 'Speech language';

  @override
  String get speechLanguageDescription => 'Language spoken in your videos, or automatic detection.';

  @override
  String get stageAudio => 'Extracting audio';

  @override
  String get stageAudioHint => 'Decodes the soundtrack for transcription.';

  @override
  String get stageDecoding => 'Reading the image';

  @override
  String get stageDecodingHint => 'Opens the file and turns it upright (EXIF orientation).';

  @override
  String get stageDescribing => 'Describing and finding objects';

  @override
  String get stageDescribingHint =>
      'The vision-language model writes the full description, then lists every notable object with its position.';

  @override
  String get stageDownloading => 'Downloading files';

  @override
  String get stageDownloadingHint => 'Fetches the model files and checks them.';

  @override
  String get stageEmbedding => 'Encoding for visual search';

  @override
  String get stageEmbeddingHint => 'The frame encoder turns the image into a vector, so visual search finds it.';

  @override
  String get stageIndexing => 'Reading and encoding frames';

  @override
  String get stageIndexingHint => 'Decodes frames and turns each one into a search vector with the frame encoder.';

  @override
  String get stageLoadingSegmenter => 'Loading the mask model';

  @override
  String get stageLoadingSegmenterHint => 'Loads SAM 2.1 into memory.';

  @override
  String get stageLoadingTranscriber => 'Loading the speech model';

  @override
  String get stageLoadingTranscriberHint => 'Loads the Whisper speech model into memory.';

  @override
  String get stageLoadingVlm => 'Loading the vision-language model';

  @override
  String get stageLoadingVlmHint => 'Loads the vision-language model into memory.';

  @override
  String get stageMasking => 'Cutting out objects';

  @override
  String get stageMaskingHint => 'SAM 2.1 cuts the exact outline of each object, so it can be highlighted.';

  @override
  String get stagePreparing => 'Preparing';

  @override
  String get stagePreparingHint => 'Opens the video and reads its format.';

  @override
  String get stageProxy => 'Creating a proxy';

  @override
  String get stageProxyHint =>
      'Makes a small 480p copy of a heavy video (4K, high frame rate, HEVC/ProRes) once, so every later step decodes it quickly.';

  @override
  String get stageSaving => 'Saving the index';

  @override
  String get stageSavingHint => 'Writes the index to the cache so later searches are instant.';

  @override
  String get stageScenes => 'Describing scenes';

  @override
  String get stageScenesHint => 'Describes each shot with the vision-language model.';

  @override
  String get stageScoring => 'Scoring frames';

  @override
  String get stageScoringHint => 'Compares your text with every indexed frame.';

  @override
  String get stageSearching => 'Searching the library';

  @override
  String get stageSearchingHint => 'Looks through the scripts and frame vectors of your videos.';

  @override
  String get stageSpeech => 'Transcribing speech';

  @override
  String get stageSpeechHint => 'Turns speech into time-coded text.';

  @override
  String get stageStarting => 'Starting';

  @override
  String get stageStartingHint =>
      'Waits for earlier tasks to finish and loads the models it needs. The first run of a large model can take a while.';

  @override
  String get stageTags => 'Tagging objects and actions';

  @override
  String get stageTagsHint =>
      'Matches every frame against about 300 known objects, actions and scenes using the frame encoder.';

  @override
  String get stageValidating => 'Running checks';

  @override
  String get stageValidatingHint =>
      'Runs the model on reference inputs and compares the output with known-good values.';

  @override
  String get stageVerifying => 'Checking candidate moments';

  @override
  String get stageVerifyingHint =>
      'The vision-language model looks at each candidate moment and confirms or rejects it.';

  @override
  String get statusAnalysisFailed => 'Script failed';

  @override
  String get statusAnalysisQueued => 'Script queued';

  @override
  String statusAnalyzing(String percent) {
    return 'Writing script $percent';
  }

  @override
  String statusCreatingProxy(String percent) {
    return 'Creating proxy $percent';
  }

  @override
  String get statusDescribed => 'Described';

  @override
  String get statusFailed => 'Failed';

  @override
  String statusImageAnalyzing(String percent) {
    return 'Analyzing $percent';
  }

  @override
  String statusIndexing(String percent) {
    return 'Indexing $percent';
  }

  @override
  String get statusNotAnalyzed => 'Not analyzed';

  @override
  String get statusNotIndexed => 'Not indexed';

  @override
  String statusObjects(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count objects', one: '1 object');
    return '$_temp0';
  }

  @override
  String get statusOutdated => 'Needs re-index';

  @override
  String get statusQueued => 'Queued';

  @override
  String get statusReady => 'Ready';

  @override
  String statusScript(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Script · $count items',
      one: 'Script · 1 item',
      zero: 'Script',
    );
    return '$_temp0';
  }

  @override
  String get statusWaitingForModel => 'Getting ready';

  @override
  String get tabDetails => 'Details';

  @override
  String get tabKeywords => 'Keywords';

  @override
  String get tabObjects => 'Objects';

  @override
  String get tabScript => 'Script';

  @override
  String get tabSearch => 'Search';

  @override
  String get tagThreshold => 'Tag sensitivity';

  @override
  String get tagThresholdDescription => 'Confidence a detected object or action needs. Higher keeps fewer, surer tags.';

  @override
  String get theme => 'Theme';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get themeSystem => 'System';

  @override
  String get threads => 'CPU threads';

  @override
  String get threadsAuto => 'Automatic';

  @override
  String get threshold => 'Detection threshold';

  @override
  String get thresholdDescription => 'Lower finds more moments, higher is stricter.';

  @override
  String get timelineEmpty => 'Search results appear here as coloured bars';

  @override
  String get timelineFit => 'Show the whole video';

  @override
  String get timelineZoomIn => 'Zoom in';

  @override
  String get timelineZoomOut => 'Zoom out';

  @override
  String get useModel => 'Use';

  @override
  String get validate => 'Validate';

  @override
  String get verifierOnGpu => 'Run the verifier on the GPU';

  @override
  String get verifierOnGpuDescription => 'Turn off if the GPU runs out of memory.';

  @override
  String get videoNotFound => 'This video is no longer in the library.';

  @override
  String get visualMatch => 'Visual match';

  @override
  String get importPanelMessage => 'Choose videos, images or folders — folders are searched, including subfolders.';

  @override
  String get importPanelButton => 'Add';

  @override
  String get mediaTypeGroup => 'Videos and images';

  @override
  String get importTooltip => 'Add videos, images or folders (⌘O). You can also drop them anywhere.';

  @override
  String get importMediaMenu => 'Add videos, images or folders…';

  @override
  String analyzePending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Analyse $count items not yet analysed',
      one: 'Analyse 1 item not yet analysed',
    );
    return '$_temp0';
  }

  @override
  String alreadyInLibrary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'All $count items are already in the library.',
      one: 'That item is already in the library.',
    );
    return '$_temp0';
  }

  @override
  String importedSomeSkipped(int added, int skipped) {
    return 'Added $added; skipped $skipped (already in the library or not supported).';
  }

  @override
  String get openItem => 'Open';

  @override
  String get showInFinder => 'Show in Finder';

  @override
  String get showInExplorer => 'Show in File Explorer';

  @override
  String get showInFolder => 'Show in folder';

  @override
  String get importFromPhotos => 'Photos';

  @override
  String get importFromPhotosHint => 'Videos and pictures from your photo library';

  @override
  String get importFromFiles => 'Files';

  @override
  String get importFromFilesHint => 'Files and whole folders from iCloud Drive, this device or other apps';

  @override
  String copyingItems(int done, int total) {
    return 'Copying $done of $total…';
  }

  @override
  String get shareItem => 'Share…';

  @override
  String get backgroundTitle => 'Analysing your media';

  @override
  String backgroundProgress(int done, int total) {
    return '$done of $total done';
  }

  @override
  String get backgroundPaused => 'Paused — open Easy MAM to continue';

  @override
  String get pausedForHeat => 'Analysis is paused while your device cools down. It continues by itself.';

  @override
  String modelTooLarge(String memory) {
    return 'Needs a device that lets apps use $memory.';
  }

  @override
  String get modelFitsDevice => 'Runs on this device';

  @override
  String get modelNeedsMoreMemory => 'Needs more memory';

  @override
  String videoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count videos', one: '1 video');
    return '$_temp0';
  }

  @override
  String imageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count images', one: '1 image');
    return '$_temp0';
  }

  @override
  String get statusImageQueued => 'Queued';

  @override
  String notEnoughSpace(String needed, String free) {
    return 'Not enough free space: this model needs about $needed and $free is free.';
  }

  @override
  String get cellularDownloads => 'Download over mobile data';

  @override
  String get cellularDownloadsDescription =>
      'The app downloads its AI once (up to a few GB). Off: it waits for Wi-Fi, and continues in the background either way.';

  @override
  String get stoppedBySystem =>
      'The system closed the app twice while analysing this (the device ran out of memory), so it is not restarted automatically. Try again from the menu, or use smaller models.';

  @override
  String get objectsNeedVlm => 'Descriptions and objects appear as soon as the app has finished getting ready.';

  @override
  String get masksNeedSegmenter => 'Object outlines appear as soon as the app has finished getting ready.';

  @override
  String get deviceTooSmallForVlm =>
      'This device does not have enough memory to describe images, so they get tags and search only.';

  @override
  String get searchSettings => 'Search settings';

  @override
  String get developerModeOn => 'Developer options are on: models, logs and advanced settings are shown.';

  @override
  String get storageUsed => 'Space used by the app';

  @override
  String get storageUsedDescription =>
      'AI models, thumbnails and analysis results. Your photos and videos stay where they are.';

  @override
  String get sectionDeveloper => 'Developer';

  @override
  String get sectionDeveloperDescription => 'Models, engine logs and advanced settings.';

  @override
  String get developerMode => 'Developer options';

  @override
  String get developerModeDescription => 'Turn off to hide the technical parts again.';

  @override
  String get historySubtitle => 'What was done to each file, step by step.';

  @override
  String get historyEmptyBody =>
      'Add photos or videos. Each file shows here with what was done to it and how long it took.';

  @override
  String get historyOpen => 'Opening the file';

  @override
  String get historyPreview => 'Making a smooth preview';

  @override
  String get historyFrames => 'Learning what it looks like';

  @override
  String get historyTopics => 'Spotting topics and objects';

  @override
  String get historySpeech => 'Listening to speech';

  @override
  String get historyScenes => 'Describing each scene';

  @override
  String get historyImage => 'Describing the image';

  @override
  String get historyOutlines => 'Outlining objects';

  @override
  String get historyReady => 'Ready';

  @override
  String get historyWorking => 'Working…';

  @override
  String get historyStopped => 'Stopped';

  @override
  String get historyFailed => 'Couldn\'t finish';

  @override
  String get historyJustNow => 'Just now';

  @override
  String historyMinutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String historyReadyIn(String duration) {
    return 'Ready · took $duration';
  }

  @override
  String get historyMenu => 'History';

  @override
  String get setupTitle => 'Getting things ready';

  @override
  String get setupSubtitle => 'The app downloads its AI once. After that, everything runs privately on this device.';

  @override
  String setupProgress(String received, String total) {
    return '$received of $total';
  }

  @override
  String setupMinutesLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'about $minutes minutes left',
      one: 'about 1 minute left',
    );
    return '$_temp0';
  }

  @override
  String get setupUnderAMinute => 'less than a minute left';

  @override
  String get setupPreparing => 'Preparing…';

  @override
  String get setupPartVisual => 'Visual search';

  @override
  String get setupPartVisualHint => 'Finds moments and photos by what they show';

  @override
  String get setupPartScenes => 'Scene understanding';

  @override
  String get setupPartScenesHint => 'Describes scenes and finds objects';

  @override
  String get setupPartSpeech => 'Speech';

  @override
  String get setupPartSpeechHint => 'Turns what is said into searchable text';

  @override
  String get setupPartOutlines => 'Object outlines';

  @override
  String get setupPartOutlinesHint => 'Cuts out each object it finds';

  @override
  String get setupOffline => 'No internet connection. Setup continues as soon as you are online.';

  @override
  String get setupWaitingForWifi => 'Waiting for Wi-Fi.';

  @override
  String setupUseMobileData(String size) {
    return 'Use mobile data ($size)';
  }

  @override
  String setupNotEnoughSpace(String needed, String free) {
    return 'Not enough free space: about $needed is needed and $free is free. Free some space; setup continues by itself.';
  }

  @override
  String get setupFailed => 'A download did not finish. Check the connection and try again.';

  @override
  String get setupRetry => 'Try again';

  @override
  String get setupContinue => 'Continue';

  @override
  String get setupContinueHint =>
      'Downloads continue in the background. New files are analysed as soon as they finish.';

  @override
  String get setupDone => 'All set';

  @override
  String setupChip(String percent) {
    return 'Getting ready · $percent';
  }

  @override
  String get setupShowProgress => 'Show progress';

  @override
  String get sectionSources => 'Library sources';

  @override
  String get sectionSourcesDescription =>
      'The library keeps up with these by itself: new photos and videos are added and analysed, deleted ones leave it. Files always stay where they are.';

  @override
  String get sourcePhotos => 'All photos and videos';

  @override
  String get sourcePhotosDescription => 'Everything in Photos, and new photos and videos as you take them.';

  @override
  String get sourceEverything => 'All photos and videos on this Mac';

  @override
  String get sourceEverythingDescription =>
      'Every photo and video in your home folder; new ones are added as they appear.';

  @override
  String get sourceFolders => 'Watched folders';

  @override
  String get sourceFoldersDescription => 'New files in these folders (and their subfolders) are added and analysed.';

  @override
  String get sourceAddFolder => 'Add folder';

  @override
  String get sourceRemove => 'Stop watching';

  @override
  String get sourceScanning => 'Checking for new files…';

  @override
  String get sourcePhotosDenied =>
      'Allow access to all photos in the Settings app (Privacy & Security › Photos) to watch the library.';

  @override
  String sourceStopTitle(String name) {
    return 'Stop watching $name?';
  }

  @override
  String sourceStopBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Its $count items leave the library.',
      one: 'Its 1 item leaves the library.',
      zero: 'Nothing from it is in the library.',
    );
    return '$_temp0 The files stay where they are.';
  }

  @override
  String get sourcePhotosName => 'Photos';

  @override
  String get sourceEverythingName => 'This Mac';

  @override
  String get viewAll => 'All';

  @override
  String get viewFolders => 'Folders';

  @override
  String get viewAllTooltip => 'Every photo and video';

  @override
  String get viewFoldersTooltip => 'By the folders they are in';

  @override
  String get folderRoot => 'Folders';

  @override
  String folderItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count items', one: '1 item');
    return '$_temp0';
  }

  @override
  String get folderAnalyzeAll => 'Analyze all';

  @override
  String get folderWatched => 'Watched';

  @override
  String get folderUp => 'Up';

  @override
  String get skipBack => 'Back 10 seconds';

  @override
  String get skipForward => 'Forward 10 seconds';

  @override
  String get fullScreen => 'Full screen';

  @override
  String get exitFullScreen => 'Exit full screen';

  @override
  String get maskOptions => 'Masks and outlines';

  @override
  String get navCloud => 'Cloud';

  @override
  String get sectionCloud => 'Easy MAM Cloud';

  @override
  String get sectionCloudSignedOut => 'Keep your media in the cloud and share it with your team.';

  @override
  String get change => 'Change';

  @override
  String get create => 'Create';

  @override
  String get save => 'Save';

  @override
  String get refresh => 'Refresh';

  @override
  String get retry => 'Retry';

  @override
  String get copied => 'Copied';

  @override
  String get copyName => 'Copy name';

  @override
  String get copyPath => 'Copy path';

  @override
  String get openWithDefaultApp => 'Open with default app';

  @override
  String get kindVideo => 'Video';

  @override
  String get kindImage => 'Image';

  @override
  String get kindAudio => 'Audio';

  @override
  String get kindFile => 'File';

  @override
  String get cloudWelcomeTitle => 'Easy MAM Cloud';

  @override
  String get cloudWelcomeText =>
      'Sign in to keep your media safe in the cloud, open it anywhere and work on it with your team.';

  @override
  String get cloudBenefitUpload => 'Upload photos and videos with one click; they stay on this device too.';

  @override
  String get cloudBenefitAnywhere => 'Browse and preview your cloud library from any device.';

  @override
  String get cloudBenefitTeam => 'Share projects with your team.';

  @override
  String get cloudSignIn => 'Sign in';

  @override
  String get cloudCreateAccount => 'Create account';

  @override
  String get cloudNewHere => 'New to Easy MAM?';

  @override
  String get cloudSecureNote => 'You sign in on Easy MAM\'s secure page. The app never sees your password.';

  @override
  String get cloudServerTitle => 'Cloud server';

  @override
  String get cloudServerText =>
      'The address of your Easy MAM server. Change it only if your organization runs its own.';

  @override
  String get cloudSigningInTitle => 'Continue in the sign-in window';

  @override
  String get cloudSigningInText =>
      'Finish signing in on the secure page that opened. You\'ll come back here automatically.';

  @override
  String get cloudChooseProject => 'Choose a project';

  @override
  String get cloudChooseProjectText => 'Your account belongs to several projects. Which one do you want to open?';

  @override
  String get cloudCreateWorkspace => 'Create my workspace';

  @override
  String get cloudJoinTeam => 'Join the team';

  @override
  String cloudCreateWorkspaceText(String email) {
    return 'Welcome! $email is new to Easy MAM Cloud. Create your workspace to start uploading. Storage is managed for you.';
  }

  @override
  String get cloudTakeOverTitle => 'Continue on this device?';

  @override
  String get cloudTakeOverText =>
      'You\'re signed in to this project somewhere else. Continuing here signs that session out; unsaved work there may be lost.';

  @override
  String get cloudTakeOverContinue => 'Continue here';

  @override
  String get cloudUpgradeTitle => 'Upgrade your plan';

  @override
  String get cloudUpgradeText => 'Your subscription may have ended. Choose a plan to get back to your project.';

  @override
  String get cloudUpgradePlan => 'Upgrade plan';

  @override
  String get cloudUpgradeActivated => 'Already activated your subscription?';

  @override
  String get cloudSignInAgain => 'Sign in again';

  @override
  String get cloudSignOutStore => 'Sign out of Easy MAM and EMS Store';

  @override
  String get cloudSigningOut => 'Signing out…';

  @override
  String get cloudSignInToUpload => 'Sign in to Easy MAM Cloud to upload.';

  @override
  String get cloudSignOut => 'Sign out';

  @override
  String get cloudSignOutConfirm => 'Sign out of Easy MAM Cloud?';

  @override
  String get cloudSignOutText => 'Uploads in progress stop. Your files stay in the cloud and on this device.';

  @override
  String cloudProjectRole(String project, String role) {
    return '$project · $role';
  }

  @override
  String get cloudPlan => 'Plan';

  @override
  String get cloudPlanUnknown => 'Plan details are not available right now.';

  @override
  String cloudPlanTrial(String plan) {
    return '$plan (free trial)';
  }

  @override
  String get cloudPlanExpired => 'expired';

  @override
  String cloudPlanRenews(String date) {
    return 'until $date';
  }

  @override
  String cloudLicenseStatus(String status) {
    return 'Project license: $status';
  }

  @override
  String get cloudManagePlan => 'Manage plan';

  @override
  String get cloudStorage => 'Storage';

  @override
  String cloudStorageUsed(String used, String total) {
    return '$used of $total used';
  }

  @override
  String cloudStorageUnlimited(String used) {
    return '$used used';
  }

  @override
  String get cloudCannotUpload => 'Uploads are paused for this project (storage full or plan ended). Review your plan.';

  @override
  String get cloudUpload => 'Upload';

  @override
  String get cloudUploadFiles => 'Upload files';

  @override
  String get cloudUploadFilesHere => 'Upload files here';

  @override
  String get cloudUploadHere => 'Upload here';

  @override
  String get cloudUploadTo => 'Upload to';

  @override
  String get cloudUploadFolder => 'Upload folder to Cloud…';

  @override
  String get cloudUploadToCloud => 'Upload to Cloud';

  @override
  String get cloudUploadToCloudChoose => 'Upload to Cloud…';

  @override
  String get cloudShowInCloud => 'Show in Cloud';

  @override
  String get cloudDefaultFolderHint => 'The folder for uploads from this app';

  @override
  String get cloudNoFolders => 'No folders here';

  @override
  String get cloudNewFolder => 'New folder';

  @override
  String get cloudFolderName => 'Folder name';

  @override
  String get cloudEmptyTop => 'Your cloud library is empty. Upload photos and videos to get started.';

  @override
  String get cloudEmptyFolder => 'This folder is empty.';

  @override
  String get cloudProcessing => 'Processing…';

  @override
  String get cloudOnThisDevice => 'Also on this device';

  @override
  String get cloudOnThisDeviceText => 'This file is also in your library on this device.';

  @override
  String get cloudShowLocal => 'Open on this device';

  @override
  String get cloudDownload => 'Download';

  @override
  String get cloudDownloadToLibrary => 'Download to library';

  @override
  String cloudDownloading(String name) {
    return 'Downloading $name…';
  }

  @override
  String cloudDownloaded(String name) {
    return '$name downloaded';
  }

  @override
  String cloudDownloadedToLibrary(String name) {
    return '$name added to your library';
  }

  @override
  String get cloudDownloadFailed => 'The download failed. Please try again.';

  @override
  String get cloudDeleteFromCloud => 'Delete from Cloud…';

  @override
  String cloudDeleteTitle(String name) {
    return 'Delete $name from the cloud?';
  }

  @override
  String get cloudDeleteText => 'It moves to the project\'s recycle bin. A copy on this device is not touched.';

  @override
  String get cloudDetailType => 'Type';

  @override
  String get cloudDetailSize => 'Size';

  @override
  String get cloudDetailDuration => 'Duration';

  @override
  String get cloudDetailResolution => 'Resolution';

  @override
  String get cloudDetailAdded => 'Added';

  @override
  String get cloudDetailStatus => 'Status';

  @override
  String cloudUploadStarted(int count, String folder) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uploading $count files to $folder',
      one: 'Uploading 1 file to $folder',
    );
    return '$_temp0';
  }

  @override
  String get cloudShowUploads => 'Show';

  @override
  String get cloudUploadsTitle => 'Uploads';

  @override
  String get cloudUploadsIdle => 'Nothing is uploading right now.';

  @override
  String cloudUploadsSummary(int count, String sent, String total) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count files', one: '1 file');
    return '$_temp0 · $sent of $total';
  }

  @override
  String get cloudUploadsEmpty => 'Files you upload appear here with their progress.';

  @override
  String cloudRetryFailed(int count) {
    return 'Retry $count failed';
  }

  @override
  String get cloudClearFinished => 'Clear finished';

  @override
  String get cloudDownloadsTitle => 'Downloads';

  @override
  String get cloudBadgeUploaded => 'In Easy MAM Cloud';

  @override
  String get cloudBadgeChecking => 'Uploaded: the cloud is checking it';

  @override
  String cloudBadgeUploading(String percent) {
    return 'Uploading to Easy MAM Cloud ($percent)';
  }

  @override
  String get cloudBadgeFailed => 'Upload failed: see Uploads';

  @override
  String uploadsActive(int count, String percent) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uploading $count · $percent',
      one: 'Uploading · $percent',
    );
    return '$_temp0';
  }

  @override
  String uploadsFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uploads failed',
      one: '1 upload failed',
    );
    return '$_temp0';
  }

  @override
  String get uploadWaiting => 'Waiting';

  @override
  String get uploadPreparing => 'Preparing…';

  @override
  String uploadProgress(String sent, String total) {
    return '$sent of $total';
  }

  @override
  String uploadTimeLeft(String time) {
    return '$time left';
  }

  @override
  String uploadPaused(String percent) {
    return 'Paused at $percent';
  }

  @override
  String get uploadChecking => 'Checking the file…';

  @override
  String get uploadCheckingType => 'Checking the file type…';

  @override
  String get uploadScanning => 'Scanning for malware…';

  @override
  String get uploadFinishing => 'Finishing…';

  @override
  String uploadDone(String folder) {
    return 'In the cloud · $folder';
  }

  @override
  String get uploadFailed => 'Upload failed';

  @override
  String get uploadCancelled => 'Cancelled';

  @override
  String get uploadPause => 'Pause';

  @override
  String get uploadResume => 'Resume';

  @override
  String get playFromHere => 'Play from here';

  @override
  String get copyText => 'Copy text';

  @override
  String get copyTimecode => 'Copy timecode';

  @override
  String get findInVideo => 'Find in this video';

  @override
  String get layoutLarge => 'Large icons';

  @override
  String get layoutSmall => 'Small icons';

  @override
  String get layoutList => 'List';

  @override
  String get layoutTooltip => 'View';

  @override
  String get cloudFoldersUnavailable => 'Folders could not be read';

  @override
  String get flagThumbnailReady => 'T · Thumbnail ready';

  @override
  String get flagThumbnailMissing => 'T · No thumbnail yet';

  @override
  String flagProxyReady(int height) {
    return 'P · Proxy ready (${height}p)';
  }

  @override
  String get flagProxyMissing => 'P · No proxy yet';

  @override
  String get flagPreviewReady => 'P · Preview ready';

  @override
  String get flagPreviewMissing => 'P · No preview yet';

  @override
  String get flagDescribed => 'D · Described by AI';

  @override
  String get flagNotDescribed => 'D · Not described yet';

  @override
  String get settingsTabLibrary => 'Library & folders';

  @override
  String get settingsTabAdvanced => 'Advanced';

  @override
  String get cloudNoFilesHere => 'No files here. Choose a folder on the left, or upload files into this one.';

  @override
  String get close => 'Close';

  @override
  String get ratingNone => 'Not rated';

  @override
  String ratingOf5(int n) {
    return 'Rated $n of 5';
  }

  @override
  String ratingStars(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n stars', one: '1 star');
    return '$_temp0';
  }

  @override
  String get labelRed => 'Red';

  @override
  String get labelOrange => 'Orange';

  @override
  String get labelYellow => 'Yellow';

  @override
  String get labelGreen => 'Green';

  @override
  String get labelBlue => 'Blue';

  @override
  String get labelPurple => 'Purple';

  @override
  String get labelGrey => 'Grey';

  @override
  String get done => 'Done';

  @override
  String get revert => 'Revert';

  @override
  String get cloudReady => 'Ready';

  @override
  String get cloudDetailFrameRate => 'Frame rate';

  @override
  String get cloudTabInfo => 'Info';

  @override
  String get cloudTabTags => 'Tags';

  @override
  String get cloudTabMetadata => 'Metadata';

  @override
  String get cloudTabMarks => 'Markers & trims';

  @override
  String get downloadOriginal => 'Download original';

  @override
  String get downloadPreview => 'Download preview (proxy)';

  @override
  String get markMarker => 'Marker';

  @override
  String get markIn => 'Mark In';

  @override
  String get markOut => 'Mark Out';

  @override
  String markPending(String time) {
    return 'In $time · go to the end, then Mark Out';
  }

  @override
  String get markOutAfterIn => 'The Out point must be at least one frame after In.';

  @override
  String get markAt => 'At';

  @override
  String get markInPoint => 'In';

  @override
  String get markOutPoint => 'Out';

  @override
  String get markEdit => 'Edit';

  @override
  String get markEditMarker => 'Edit marker';

  @override
  String get markEditTrim => 'Edit trim';

  @override
  String get markNewMarker => 'New marker';

  @override
  String get markNewTrim => 'New trim';

  @override
  String get markEmpty => 'No markers or trims yet. Play the video and choose Marker, or Mark In and then Mark Out.';

  @override
  String get markNoMatches => 'Nothing matches.';

  @override
  String get markFrameBack => 'One frame earlier';

  @override
  String get markFrameForward => 'One frame later';

  @override
  String get markGoTo => 'Go to';

  @override
  String get markPlay => 'Play the trim';

  @override
  String get markUsePlayhead => 'Use the playhead';

  @override
  String get markName => 'Name';

  @override
  String get markNameMarkerHint => 'e.g. Goal replay';

  @override
  String get markNameTrimHint => 'e.g. Opening shot';

  @override
  String get markNameNeeded => 'Enter a name before saving.';

  @override
  String get markNewAsset => 'New asset from this trim';

  @override
  String get markNote => 'Note (optional)';

  @override
  String get markSearchHint => 'Search name, note or timecode';

  @override
  String markDeleteTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String markDuration(String time) {
    return 'Duration $time';
  }

  @override
  String markFilterAll(int count) {
    return 'All $count';
  }

  @override
  String markNewAssetStarted(String name) {
    return 'A new asset is being made from “$name”.';
  }

  @override
  String markOutOfRange(String end) {
    return 'Use a time between 00:00:00:00 and $end.';
  }

  @override
  String markTimecodeInvalid(int last) {
    return 'Enter HH:MM:SS:FF (frames 00 to $last).';
  }

  @override
  String get metadataNone => 'This file has no metadata fields.';

  @override
  String get metadataSaved => 'Saved';

  @override
  String get tagAdd => 'Add tag';

  @override
  String get tagAddHint => 'Add a tag and press Return';

  @override
  String get tagNone => 'No tags yet.';

  @override
  String get tagRemove => 'Remove tag';

  @override
  String get shareLink => 'Share link';

  @override
  String shareTitle(String name) {
    return 'Share “$name”';
  }

  @override
  String get shareAnyoneCanView => 'Anyone with the link can view';

  @override
  String get shareNoSignIn => 'No sign-in needed. Playback works once a preview is ready.';

  @override
  String get shareAllowDownloads => 'Allow downloads of the originals';

  @override
  String get shareAllowDownloadsText => 'Let people save the original files.';

  @override
  String get shareExpires => 'Link expires in';

  @override
  String get share24Hours => '24 hours';

  @override
  String shareDays(int count) {
    return '$count days';
  }

  @override
  String get shareExpiryNote => 'Every link expires within 30 days.';

  @override
  String get shareAdvanced => 'Advanced';

  @override
  String get shareLabel => 'Link label (optional)';

  @override
  String get shareLabelHint => 'e.g. Customer preview';

  @override
  String get sharePlayLimit => 'Playback limit';

  @override
  String get shareDownloadLimit => 'Download limit';

  @override
  String get shareUnlimited => 'Unlimited';

  @override
  String get shareFolderLimits => 'Limits are shared by every file in this folder and its folders.';

  @override
  String get shareLimitInvalid => 'Limits must be whole numbers above zero, or left empty.';

  @override
  String get shareCreate => 'Create link';

  @override
  String shareCreated(String date) {
    return 'Link created. It works until $date.';
  }

  @override
  String get shareNoUrl => 'The link was created; open Manage links to copy it.';

  @override
  String get shareCopy => 'Copy link';

  @override
  String get shareCopied => 'Link copied';

  @override
  String get shareOpen => 'Open in browser';

  @override
  String get shareManage => 'Manage links';

  @override
  String get shareActive => 'Active';

  @override
  String get shareRevoked => 'Revoked';

  @override
  String get shareExpired => 'Expired';

  @override
  String get shareNone => 'No links here.';

  @override
  String get shareNewAddress => 'New address (the old one stops working)';

  @override
  String get shareRevoke => 'Revoke';

  @override
  String shareExpiresOn(String date) {
    return 'expires $date';
  }

  @override
  String sharePlays(int count, String limit) {
    return '$count$limit plays';
  }

  @override
  String shareDownloads(int count, String limit) {
    return '$count$limit downloads';
  }

  @override
  String get cloudSearchHint => 'Search the cloud';

  @override
  String get cloudSearchVisualHint => 'Describe what you see';

  @override
  String get cloudSearchMode => 'Search by';

  @override
  String get cloudSearchWords => 'Words (names, tags, metadata)';

  @override
  String get cloudSearchVisual => 'Pictures (visual search)';

  @override
  String get cloudFilters => 'Filters';

  @override
  String get cloudEditFilters => 'Edit filters';

  @override
  String get cloudClearSearch => 'Clear';

  @override
  String get cloudSearching => 'Searching…';

  @override
  String get cloudSearchingVisual => 'Looking through the pictures…';

  @override
  String get cloudNoResults => 'Nothing found. Try other words or fewer filters.';

  @override
  String get cloudResultsFiltered => 'Filtered results';

  @override
  String cloudResultsFor(String query) {
    return '“$query”';
  }

  @override
  String cloudResultsVisual(String query) {
    return 'Looks like “$query”';
  }

  @override
  String cloudResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count files', one: '1 file');
    return '$_temp0';
  }

  @override
  String get filterAny => 'Any';

  @override
  String get filterApply => 'Search';

  @override
  String get filterReset => 'Reset';

  @override
  String get filterName => 'Name';

  @override
  String get filterType => 'Type';

  @override
  String get filterDocument => 'Document';

  @override
  String get filterAdded => 'Added';

  @override
  String get filterToday => 'Today';

  @override
  String get filter7Days => '7 days';

  @override
  String get filter30Days => '30 days';

  @override
  String get filterLength => 'Length';

  @override
  String get filterUnder1Min => '< 1 min';

  @override
  String get filter1To10Min => '1–10 min';

  @override
  String get filter10To60Min => '10–60 min';

  @override
  String get filterOver1Hour => '> 1 hour';

  @override
  String get filterTag => 'Tag';

  @override
  String get filterDescription => 'Description';

  @override
  String get filterMinWidth => 'Width at least';

  @override
  String get filterMinHeight => 'Height at least';

  @override
  String get filterHasProxy => 'Preview copy (proxy)';

  @override
  String get filterHasThumbnail => 'Thumbnail';

  @override
  String get filterYes => 'Yes';

  @override
  String get filterNo => 'No';

  @override
  String get cloudUploadsSection => 'Uploads';

  @override
  String get cloudUploadsSectionDescription =>
      'Where files go when you upload without choosing a folder, and which watched folders follow into the cloud.';

  @override
  String get cloudUploadFolderTitle => 'Default upload folder';

  @override
  String get cloudUploadFolderChoose => 'Choose a cloud folder…';

  @override
  String get cloudUploadFolderName => 'Name a new folder…';

  @override
  String get cloudUploadFolderNameHelp => 'Created at the top of the project with the first upload.';

  @override
  String get cloudUploadFolderReset => 'Use the standard folder';

  @override
  String get cloudAutoUpload => 'Upload watched folders';

  @override
  String get cloudAutoUploadNone => 'Add a watched folder in Library to upload it automatically.';

  @override
  String cloudAutoUploadFolder(String name) {
    return 'Upload “$name” automatically';
  }

  @override
  String cloudAutoUploadInto(String path) {
    return 'New files go to $path';
  }

  @override
  String get sourceAutoUpload => 'Upload to cloud';

  @override
  String get sourceAutoUploadHint =>
      'New files in this folder are uploaded to Easy MAM Cloud, into a folder of the same name.';

  @override
  String get cloudLicenseSection => 'Plan & license';

  @override
  String get cloudLicenseStatusTitle => 'License';

  @override
  String get cloudLicenseLoading => 'Checking…';

  @override
  String cloudLicenseUntil(String date) {
    return 'until $date';
  }

  @override
  String get cloudLicenseActions => 'Plan actions';

  @override
  String get cloudLicenseRenew => 'Check for renewed license';

  @override
  String get cloudLicenseSync => 'Synchronize';

  @override
  String get cloudMembersSection => 'Members';

  @override
  String get cloudMembersSectionDescription => 'People in this project and the invitations not yet accepted.';

  @override
  String cloudMembersCount(int count) {
    return 'Members ($count)';
  }

  @override
  String cloudInvitationsCount(int count) {
    return 'Invitations ($count)';
  }

  @override
  String get cloudInvite => 'Invite';

  @override
  String get cloudInviteTitle => 'Invite to this project';

  @override
  String get cloudInviteEmail => 'Email address';

  @override
  String get cloudInviteRole => 'Project role';

  @override
  String get cloudRoleUser => 'User';

  @override
  String get cloudRoleAdmin => 'Admin';

  @override
  String get cloudRoleUserText => 'Can browse, upload and work with files.';

  @override
  String get cloudRoleAdminText => 'Can also invite people and manage members.';

  @override
  String get cloudInviteExpires => 'Invitation expires in';

  @override
  String cloudInviteDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count days', one: '1 day');
    return '$_temp0';
  }

  @override
  String get cloudInviteSend => 'Send invitation';

  @override
  String cloudInviteSent(String email) {
    return 'Invitation sent to $email';
  }

  @override
  String cloudInviteNoMail(String email) {
    return 'No email went out to $email. The invitation link is copied — send it yourself.';
  }

  @override
  String cloudMemberYou(String name) {
    return '$name (you)';
  }

  @override
  String get cloudMemberManage => 'Manage';

  @override
  String get cloudMakeAdmin => 'Make Admin';

  @override
  String get cloudMakeUser => 'Make User';

  @override
  String get cloudRemoveMember => 'Remove member';

  @override
  String get cloudChangeRoleTitle => 'Change member role?';

  @override
  String cloudChangeRoleBody(String email, String role) {
    return '$email will become $role in this project.';
  }

  @override
  String get cloudRemoveMemberTitle => 'Remove member?';

  @override
  String cloudRemoveMemberBody(String email) {
    return '$email will lose access to this project.';
  }

  @override
  String get cloudNoInvitations => 'No open invitations.';

  @override
  String get cloudInvitationExpired => 'Expired';

  @override
  String cloudInvitationExpires(String date) {
    return 'Expires $date';
  }

  @override
  String get cloudInvitationNoMail => 'Email not sent';

  @override
  String get cloudCancelInvitation => 'Cancel invitation';

  @override
  String get cloudCancelInvitationTitle => 'Cancel invitation?';

  @override
  String cloudCancelInvitationBody(String email) {
    return 'The link sent to $email will stop working.';
  }

  @override
  String get activityTabOverview => 'Overview';

  @override
  String get activityTabHistory => 'History';

  @override
  String get overviewFiles => 'Files';

  @override
  String overviewFilesDetail(int videos, int images) {
    final intl.NumberFormat videosNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String videosString = videosNumberFormat.format(videos);
    final intl.NumberFormat imagesNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String imagesString = imagesNumberFormat.format(images);

    String _temp0 = intl.Intl.pluralLogic(videos, locale: localeName, other: '$videosString videos', one: '1 video');
    String _temp1 = intl.Intl.pluralLogic(images, locale: localeName, other: '$imagesString images', one: '1 image');
    return '$_temp0 · $_temp1';
  }

  @override
  String get overviewDescribed => 'Described by AI';

  @override
  String overviewOfFiles(String done, String total) {
    return '$done of $total files';
  }

  @override
  String get overviewVideoAnalysed => 'Video analysed';

  @override
  String overviewOfVideo(String total) {
    return 'of $total of video';
  }

  @override
  String get overviewInCloud => 'In the cloud';

  @override
  String overviewOfLibrary(String percent) {
    return '$percent of the library';
  }

  @override
  String get overviewCloudSignedOut => 'Not signed in';

  @override
  String get overviewAnalysis => 'AI analysis';

  @override
  String get overviewRingDescribed => 'Described';

  @override
  String get overviewRingDescribedHint => 'Scenes, speech and objects described by the AI';

  @override
  String get overviewRingSearchable => 'Searchable';

  @override
  String get overviewRingSearchableHint => 'Indexed for visual search';

  @override
  String get overviewRingThumbnails => 'Thumbnails';

  @override
  String get overviewRingThumbnailsHint => 'Files with a thumbnail';

  @override
  String get overviewRingProxies => 'Proxies';

  @override
  String get overviewRingProxiesHint => 'Videos with a smaller copy for smooth playback';

  @override
  String overviewVideoAnalysedOf(String done, String total) {
    return '$done of $total of video described';
  }

  @override
  String get overviewDescribedPart => 'Described';

  @override
  String get overviewNotYet => 'Not yet';

  @override
  String overviewDescribedSplit(int videos, int images) {
    String _temp0 = intl.Intl.pluralLogic(videos, locale: localeName, other: '$videos videos', one: '1 video');
    String _temp1 = intl.Intl.pluralLogic(images, locale: localeName, other: '$images images', one: '1 image');
    return '$_temp0 and $_temp1 described';
  }

  @override
  String overviewDays(int days) {
    return 'Last $days days';
  }

  @override
  String get overviewSeriesAdded => 'Added';

  @override
  String get overviewSeriesAnalysed => 'Analysed';

  @override
  String overviewDayAdded(int count) {
    return '$count added';
  }

  @override
  String overviewDayAnalysed(int count) {
    return '$count analysed';
  }

  @override
  String overviewDaySpent(String time) {
    return '$time of work';
  }

  @override
  String get overviewRuns => 'Files analysed';

  @override
  String get overviewTimeSpent => 'Time spent';

  @override
  String get overviewPerFile => 'Per file';

  @override
  String get overviewLibrary => 'Library';

  @override
  String get overviewKinds => 'Kinds';

  @override
  String overviewVideos(String count) {
    return 'Videos $count';
  }

  @override
  String overviewImages(String count) {
    return 'Images $count';
  }

  @override
  String get overviewStorage => 'Storage';

  @override
  String overviewOriginals(String size) {
    return 'Originals $size';
  }

  @override
  String overviewProxies(String size) {
    return 'Proxies $size';
  }

  @override
  String get overviewQueue => 'Queue';

  @override
  String get overviewWorking => 'Working';

  @override
  String get overviewWaiting => 'Waiting';

  @override
  String get overviewFailed => 'Failed';

  @override
  String get overviewCloud => 'Easy MAM Cloud';

  @override
  String get overviewCloudSignedOutText => 'Sign in to back up your library and share files with your team.';

  @override
  String get overviewUploadsOpen => 'Uploads';

  @override
  String overviewInCloudOf(String done, String total) {
    return '$done of $total files uploaded';
  }

  @override
  String overviewUploading(int count, String sent, String size) {
    return 'Uploading $count · $sent of $size';
  }

  @override
  String get overviewNoUploads => 'Nothing uploading right now.';

  @override
  String get overviewUploadsActive => 'Uploading';

  @override
  String get overviewUploadsDone => 'Uploaded';

  @override
  String get cloudRetryingSoon => 'Trying again automatically…';

  @override
  String get cloudCheckConnection => 'Check connection';

  @override
  String get cloudCheckTitle => 'Cloud connection';

  @override
  String get cloudCheckServer => 'Server';

  @override
  String get cloudCheckAccount => 'Account and project';

  @override
  String get cloudCheckFolders => 'Folders';

  @override
  String get cloudCheckFiles => 'Files';

  @override
  String get cloudCheckSharing => 'Sharing';

  @override
  String get cloudCheckMembers => 'Members';

  @override
  String get cloudCheckNoAnswer => 'no answer';

  @override
  String get cloudCheckAllGood => 'Everything answers normally.';

  @override
  String get cloudCheckServerDown =>
      'The server can\'t be reached. Check your internet connection or the server address.';

  @override
  String get cloudCheckAccountProblem => 'The server answers, but not for this account. Try signing out and in again.';

  @override
  String get cloudCheckSomeDown =>
      'The server answers, but some of its services are failing. This is on the server\'s side: try again later or tell your administrator.';

  @override
  String get cloudCheckCopy => 'Copy report';

  @override
  String get cloudCheckCopied => 'Report copied';

  @override
  String get cloudCheckAgain => 'Check again';

  @override
  String get cloudDriveTitleFinder => 'Show in Finder';

  @override
  String get cloudDriveTitleFiles => 'Show in the Files app';

  @override
  String get cloudDriveDescription =>
      'Easy MAM appears under Locations, like Dropbox: files download when you open them, and files you add there upload.';

  @override
  String get cloudDriveOpen => 'Open';

  @override
  String get cloudDriveShowFinder => 'Show in Finder';

  @override
  String get cloudDriveShowFiles => 'Show in Files';

  @override
  String get cloudDriveOffFinder =>
      'Turn it on in System Settings → General → Login Items & Extensions → File Providers.';

  @override
  String get cloudDriveOffFiles => 'In Files, tap ⋯ › Edit and switch on Easy MAM.';

  @override
  String get cloudDriveOffFinderTitle => 'Show your library in Finder';

  @override
  String get cloudDriveOffFilesTitle => 'Show your library in the Files app';

  @override
  String get cloudDriveOpenFiles => 'Open Files';

  @override
  String get cloudDriveTurnOn => 'Turn on…';

  @override
  String get markTimeline => 'Timeline';

  @override
  String get markGoToOut => 'Go to Out';

  @override
  String markGoHere(String time) {
    return 'Go to $time';
  }

  @override
  String get markMarkerHere => 'Add marker here';

  @override
  String get markInHere => 'Mark In here';

  @override
  String get markOutHere => 'Mark Out here';

  @override
  String get markHintMove => 'Drag to move · right-click for more';

  @override
  String get markHintResize => 'Drag to change the In or Out';

  @override
  String get forward => 'Forward';

  @override
  String get toggleSidebar => 'Show or hide the sidebar';

  @override
  String get toolbarSearchHint => 'Search';

  @override
  String get navSectionCloud => 'Easy MAM Cloud';

  @override
  String get navSectionApp => 'App';

  @override
  String get menuFile => 'File';

  @override
  String get menuView => 'View';

  @override
  String get menuGo => 'Go';

  @override
  String get menuWindow => 'Window';

  @override
  String get menuHelp => 'Help';

  @override
  String get menuImport => 'Import…';

  @override
  String get menuSettings => 'Settings…';

  @override
  String get menuShowSidebar => 'Show Sidebar';

  @override
  String get menuHideSidebar => 'Hide Sidebar';

  @override
  String get menuFind => 'Find';

  @override
  String statusItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'No items',
    );
    return '$_temp0';
  }

  @override
  String statusUploading(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uploading $count files',
      one: 'Uploading 1 file',
    );
    return '$_temp0';
  }

  @override
  String statusRunning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks running',
      one: '1 task running',
    );
    return '$_temp0';
  }

  @override
  String get selectionClear => 'Clear selection';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get selectAll => 'Select all';

  @override
  String get selectItems => 'Select';

  @override
  String get sortBy => 'Sort';

  @override
  String get sortNewest => 'Newest';

  @override
  String get sortOldest => 'Oldest';

  @override
  String get sortNameAz => 'Name A–Z';

  @override
  String get sortNameZa => 'Name Z–A';

  @override
  String get sortLongest => 'Longest';

  @override
  String get sortShortest => 'Shortest';

  @override
  String get sortLargest => 'Largest';

  @override
  String get navFavorites => 'Favorites';

  @override
  String get navRecent => 'Recently opened';

  @override
  String get favoritesEmpty => 'Mark videos and images as favorites to find them here.';

  @override
  String get recentEmpty => 'Videos and images you open appear here.';

  @override
  String get addToFavorites => 'Add to Favorites';

  @override
  String get removeFromFavorites => 'Remove from Favorites';

  @override
  String get quickLook => 'Quick Look';

  @override
  String get showPreviewPanel => 'Show preview';

  @override
  String get hidePreviewPanel => 'Hide preview';

  @override
  String removeItemsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove $count items from the library?',
      one: 'Remove 1 item from the library?',
    );
    return '$_temp0';
  }

  @override
  String get removeItemsBody => 'The files stay where they are; only their analysis is removed from the app.';

  @override
  String get previewNothing => 'Select a video or image to see it here.';

  @override
  String get infoPath => 'Location';

  @override
  String get infoDuration => 'Length';

  @override
  String get infoResolution => 'Resolution';

  @override
  String get infoSize => 'Size';

  @override
  String get infoAdded => 'Added';

  @override
  String get infoModified => 'Modified';

  @override
  String get infoFormat => 'Format';

  @override
  String get infoScript => 'Script';

  @override
  String get searchTypeVideos => 'Videos';

  @override
  String get searchTypeImages => 'Images';

  @override
  String get saveSearch => 'Save search';

  @override
  String get unsaveSearch => 'Saved';

  @override
  String get clearFilters => 'Clear all';

  @override
  String get savedSearches => 'Saved searches';

  @override
  String get recentSearches => 'Recent searches';

  @override
  String get clearRecentSearches => 'Clear';

  @override
  String get searchTips => 'Search tips';

  @override
  String get searchTipsBody =>
      'Add filters to the words: type:, dur:, res:, aspect:, said:, tag:, has:, added:, is:favorite.';

  @override
  String get removeFilter => 'Remove filter';

  @override
  String get scopeEverything => 'Everything';

  @override
  String get navRecycleBin => 'Recycle bin';

  @override
  String get recycleTitle => 'Recycle Bin';

  @override
  String get recycleSubtitle => 'Deleted files stay here until they are restored or deleted for good.';

  @override
  String get recycleEmpty => 'The Recycle Bin is empty.';

  @override
  String get recycleRestore => 'Restore';

  @override
  String get recycleDeleteForever => 'Delete permanently';

  @override
  String recycleDeleteTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count files permanently?',
      one: 'Delete 1 file permanently?',
    );
    return '$_temp0';
  }

  @override
  String get recycleDeleteBody => 'This cannot be undone.';

  @override
  String recycleRestored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files restored',
      one: '1 file restored',
    );
    return '$_temp0';
  }

  @override
  String recycleDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files deleted permanently',
      one: '1 file deleted permanently',
    );
    return '$_temp0';
  }

  @override
  String get mfaTitle => 'Approve with your authenticator';

  @override
  String get mfaSetupTitle => 'Set up an authenticator';

  @override
  String get mfaSetupBody =>
      'Permanent deletion needs approval. Add Easy MAM to an authenticator app (scan the link or type the key), then enter the 6-digit code it shows.';

  @override
  String get mfaVerifyBody => 'Enter the 6-digit code from your authenticator app to approve this deletion.';

  @override
  String get mfaKey => 'Key';

  @override
  String get mfaOpenApp => 'Open in authenticator';

  @override
  String get mfaCode => '6-digit code';

  @override
  String get mfaApprove => 'Approve';

  @override
  String get versionsTab => 'Versions';

  @override
  String get versionsEmpty => 'This file has no other versions.';

  @override
  String get versionCurrent => 'This version';

  @override
  String get collectionTab => 'Collection & CC';

  @override
  String get collectionEmpty => 'No files belong with this one yet. Add captions or other parts.';

  @override
  String get collectionCaptions => 'Caption lines';

  @override
  String get collectionMakeCC => 'Make Closed Caption';

  @override
  String get collectionMakeSubtitle => 'Make subtitle';

  @override
  String get collectionClosedCaption => 'Closed Caption';

  @override
  String get collectionAddCaptions => 'Add captions…';

  @override
  String get collectionUploadCaptionsFromScript => 'Add the transcript as captions';

  @override
  String get jobsTab => 'Cloud jobs';

  @override
  String get jobsRunning => 'Waiting and running';

  @override
  String get jobsFinished => 'Finished';

  @override
  String get jobsEmpty => 'No jobs.';

  @override
  String get jobsPause => 'Pause';

  @override
  String get jobsResume => 'Resume';

  @override
  String get jobsRetry => 'Run again';

  @override
  String get jobsProcess => 'Process…';

  @override
  String get jobsProcessTitle => 'Process on the server';

  @override
  String jobsQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count jobs queued', one: '1 job queued');
    return '$_temp0';
  }

  @override
  String get jobThumbnail => 'Thumbnails';

  @override
  String get jobProxy => 'Proxy';

  @override
  String get jobTranscode => 'Transcode';

  @override
  String get jobQualityCheck => 'Quality check';

  @override
  String get jobVisualIndex => 'Visual search index';

  @override
  String get jobSpeechToText => 'Speech to text';

  @override
  String get jobFingerprint => 'Fingerprint';

  @override
  String get historyTab => 'History';

  @override
  String get historyEmpty => 'Nothing has been logged yet.';

  @override
  String get historyMore => 'Load more';

  @override
  String get exportAsFile => 'Export as file';

  @override
  String get exportAsAsset => 'Export as new asset';

  @override
  String exportStarted(String name) {
    return 'Rendering $name…';
  }

  @override
  String exportReady(String name) {
    return '$name is ready';
  }

  @override
  String exportFailed(String error) {
    return 'The export failed: $error';
  }

  @override
  String get cloudCut => 'Cut';

  @override
  String get cloudCopy => 'Copy';

  @override
  String get cloudPaste => 'Paste';

  @override
  String cloudPasteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count items', one: '1 item');
    return 'Paste $_temp0';
  }

  @override
  String get cloudMoveTo => 'Move to…';

  @override
  String get cloudCopyTo => 'Copy to…';

  @override
  String get cloudColor => 'Colour';

  @override
  String get cloudColorNone => 'None';

  @override
  String get cloudRename => 'Rename';

  @override
  String get cloudDescription => 'Description';

  @override
  String get cloudSaved => 'Saved';

  @override
  String cloudCopied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items copied',
      one: '1 item copied',
    );
    return '$_temp0';
  }

  @override
  String cloudMoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count items moved', one: '1 item moved');
    return '$_temp0';
  }

  @override
  String get tabMore => 'More';

  @override
  String get tabTranscript => 'Transcript';

  @override
  String get tabOnScreen => 'On screen';

  @override
  String get tabPeople => 'People';

  @override
  String get transcriptEmpty => 'No speech has been transcribed yet. Analyse the video to write its transcript.';

  @override
  String get transcriptFind => 'Find in transcript';

  @override
  String transcriptMatches(int index, int count) {
    return '$index of $count';
  }

  @override
  String get transcriptFollow => 'Follow playback';

  @override
  String get transcriptCopyAll => 'Copy all';

  @override
  String transcriptExport(String format) {
    return 'Export transcript as $format';
  }

  @override
  String get onScreenEmpty =>
      'No text was read on screen. Analysing at Standard or Deep depth reads the text in the picture.';

  @override
  String get onScreenSearch => 'Find in the library';

  @override
  String get peopleEmpty => 'No people were described yet. Analysing at Standard or Deep depth describes who appears.';

  @override
  String appearances(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count appearances', one: '1 appearance');
    return '$_temp0';
  }

  @override
  String get notifications => 'Notifications';

  @override
  String get notificationsEmpty => 'Nothing new. Finished analyses and uploads appear here.';

  @override
  String get notificationsMarkRead => 'Mark all as read';

  @override
  String get notificationsClear => 'Clear';

  @override
  String get notifyAll => 'All';

  @override
  String get notifyJobs => 'Jobs';

  @override
  String get notifyUploads => 'Uploads';

  @override
  String notifyAnalysed(String name) {
    return '$name analysed';
  }

  @override
  String notifyIndexed(String name) {
    return '$name indexed';
  }

  @override
  String notifyFailed(String name) {
    return '$name failed';
  }

  @override
  String notifyUploaded(String name) {
    return '$name uploaded';
  }

  @override
  String notifyUploadFailed(String name) {
    return '$name did not upload';
  }

  @override
  String notifyDownloaded(String name) {
    return '$name downloaded';
  }

  @override
  String planTrialLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days left',
      one: '1 day left',
      zero: 'Trial ends today',
    );
    return '$_temp0';
  }

  @override
  String get planExpired => 'Plan expired';

  @override
  String get planUpgrade => 'Upgrade';

  @override
  String get cloudFindByMedia => 'Find by picture or clip…';

  @override
  String get shareSystem => 'Share…';

  @override
  String shareOn(String network) {
    return 'Share on $network';
  }

  @override
  String get publishTitle => 'Publish to social media';

  @override
  String get publishMenu => 'Publish to social media…';

  @override
  String get publishAccount => 'Account';

  @override
  String get publishNoAccounts => 'No social accounts are connected to this project yet.';

  @override
  String publishConnect(String network) {
    return 'Connect $network';
  }

  @override
  String get publishConnectHint => 'Finish connecting in the browser, then refresh.';

  @override
  String get publishType => 'Post as';

  @override
  String get publishVisibility => 'Visibility';

  @override
  String get publishPart => 'Video';

  @override
  String get publishWhole => 'Whole video';

  @override
  String publishTrim(String name) {
    return 'Trim · $name';
  }

  @override
  String get publishCaptionTitle => 'Title';

  @override
  String get publishDescription => 'Description';

  @override
  String get publishWhen => 'When';

  @override
  String get publishNow => 'Now';

  @override
  String get publishLater => 'Schedule';

  @override
  String get publishMusic => 'I confirm the music in this video may be used on TikTok.';

  @override
  String get publishButton => 'Publish';

  @override
  String publishStarted(String network) {
    return 'Publishing to $network…';
  }

  @override
  String publishDone(String network) {
    return 'Published on $network';
  }

  @override
  String publishScheduled(String network) {
    return 'Scheduled on $network';
  }

  @override
  String publishFailed(String error) {
    return 'Publishing failed: $error';
  }

  @override
  String get publishedSection => 'Published on social media';

  @override
  String get publishOpen => 'Open post';

  @override
  String get privacyPublic => 'Public';

  @override
  String get privacyUnlisted => 'Unlisted';

  @override
  String get privacyPrivate => 'Private';

  @override
  String get privacyFriends => 'Friends';

  @override
  String get privacyFollowers => 'Followers';

  @override
  String get typeVideo => 'Video';

  @override
  String get typeShort => 'Short';

  @override
  String get typeReel => 'Reel';

  @override
  String cloudDragCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count items', one: '1 item');
    return '$_temp0';
  }

  @override
  String cloudDeleteItemsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count items from the cloud?',
      one: 'Delete 1 item from the cloud?',
    );
    return '$_temp0';
  }

  @override
  String cloudDownloadingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Downloading $count files…',
      one: 'Downloading 1 file…',
    );
    return '$_temp0';
  }

  @override
  String cloudDownloadedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files downloaded',
      one: '1 file downloaded',
    );
    return '$_temp0';
  }

  @override
  String get cloudMoveHere => 'Move here';

  @override
  String get cloudCopyHere => 'Copy here';

  @override
  String get layoutWall => 'Photo wall';

  @override
  String get layoutFilmstrip => 'Filmstrip';

  @override
  String get markMakeTrim => 'Make trim';

  @override
  String get markClearInOut => 'Clear In and Out';

  @override
  String get playerVolume => 'Volume';

  @override
  String get playerMute => 'Mute';

  @override
  String get playerUnmute => 'Unmute';

  @override
  String get tabMarkers => 'Markers';

  @override
  String markInAt(String time) {
    return 'In $time';
  }

  @override
  String markOutAt(String time) {
    return 'Out $time';
  }

  @override
  String get cloudQuickLookHint => 'Word, Excel, PowerPoint, PDF and text files open in Quick Look.';

  @override
  String cloudPreparingPreview(String name) {
    return 'Getting $name ready…';
  }

  @override
  String get navManage => 'Manage';

  @override
  String get manageTitle => 'Manage project';

  @override
  String manageSubtitle(String project) {
    return 'Users, groups, permissions, metadata and outputs of $project.';
  }

  @override
  String get manageUsers => 'Users';

  @override
  String get manageUsersText => 'People with access to this project. Cloud accounts join by invitation.';

  @override
  String get manageInviteMembers => 'Invite members';

  @override
  String get manageGroups => 'Groups';

  @override
  String get manageGroupsText => 'Groups grant permissions to several people at once.';

  @override
  String get managePermissions => 'Permissions';

  @override
  String get managePermissionsText =>
      'What each user or group may do across the project, unless a folder grants its own access.';

  @override
  String get manageMetadata => 'Metadata';

  @override
  String get manageMetadataFieldsText => 'The fields people fill in to describe assets and filter searches by.';

  @override
  String get manageMetadataGroupsText => 'Fields are shown in groups, one page each on an asset\'s Metadata tab.';

  @override
  String get manageFormats => 'Formats';

  @override
  String get manageFormatsText => 'The file types the project takes in, and as what.';

  @override
  String get managePresets => 'Transcode presets';

  @override
  String get managePresetsText => 'Outputs for transcoding and exports.';

  @override
  String get manageAdmin => 'Admin';

  @override
  String get manageDisabled => 'Disabled';

  @override
  String get manageActive => 'Active';

  @override
  String get manageNew => 'New';

  @override
  String get manageNewGroup => 'New group';

  @override
  String get manageNewField => 'New field';

  @override
  String get manageNewMetadataGroup => 'New metadata group';

  @override
  String get manageNewFormat => 'New format';

  @override
  String get manageNewPreset => 'New preset';

  @override
  String get manageEditPreset => 'Edit preset';

  @override
  String get manageName => 'Name';

  @override
  String get manageType => 'Type';

  @override
  String get manageExtension => 'Extension';

  @override
  String get manageDescription => 'Description';

  @override
  String get manageTitleField => 'Title';

  @override
  String get managePresetXml => 'Preset (XML)';

  @override
  String get manageRename => 'Rename';

  @override
  String get manageEnable => 'Enable';

  @override
  String get manageDisable => 'Disable';

  @override
  String manageDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get manageDeleteText => 'This cannot be undone.';

  @override
  String manageMembersOf(String group) {
    return 'Members of $group';
  }

  @override
  String get manageAddMember => 'Add a member';

  @override
  String get manageNoMembers => 'No members yet.';

  @override
  String get manageRemoveFromGroup => 'Remove from the group';

  @override
  String get manageGrantAccess => 'Grant access to';

  @override
  String get manageGroup => 'Group';

  @override
  String get manageUser => 'User';

  @override
  String get manageListItems => 'List items';

  @override
  String get manageAddItem => 'Add an item';

  @override
  String get manageAddField => 'Add a field';

  @override
  String get manageNoFields => 'No fields in this group.';

  @override
  String get manageEmpty => 'Nothing here yet.';

  @override
  String get manageNotAllowed => 'Only the project\'s owner and administrators can manage it.';

  @override
  String get manageSaved => 'Saved';

  @override
  String get manageOpen => 'Open Manage';

  @override
  String get manageCardText => 'Users, groups and permissions, the metadata schema, formats and transcode presets.';

  @override
  String get permRead => 'View';

  @override
  String get permWrite => 'Add';

  @override
  String get permEdit => 'Edit';

  @override
  String get permDelete => 'Delete';

  @override
  String get permDownload => 'Download';

  @override
  String get permDownloadProxy => 'Download proxy';

  @override
  String get permDownloadWatermark => 'Download with watermark';

  @override
  String get permRequest => 'Request';

  @override
  String get permArchive => 'Archive';

  @override
  String get permBroadcast => 'Broadcast';

  @override
  String get permAuthorize => 'Manage access';

  @override
  String get metaInteger => 'Whole number';

  @override
  String get metaDecimal => 'Decimal number';

  @override
  String get metaCheck => 'Check box';

  @override
  String get metaText => 'Text';

  @override
  String get metaDateTime => 'Date and time';

  @override
  String get metaList => 'List';

  @override
  String get metaMultiline => 'Text (several lines)';

  @override
  String get metaDate => 'Date';

  @override
  String get metaTime => 'Time';

  @override
  String get cloudResendInvitation => 'Resend invitation';

  @override
  String cloudInvitationResent(String email) {
    return 'Invitation sent again to $email.';
  }

  @override
  String get cloudMailTitle => 'Send invitations from your own mail server';

  @override
  String get cloudMailText =>
      'Optional. Invitations are sent for you; set this only if they must come from your organisation\'s address.';

  @override
  String get cloudMailHost => 'SMTP host';

  @override
  String get cloudMailPort => 'Port';

  @override
  String get cloudMailEmail => 'Sender email';

  @override
  String get cloudMailPassword => 'SMTP password';

  @override
  String get cloudMailPasswordHint => 'The stored password is never shown.';

  @override
  String get cloudMailSave => 'Save mail settings';

  @override
  String get cloudMailSaved => 'Mail settings saved';

  @override
  String get cloudMailStored => 'A password is stored.';

  @override
  String get cloudMailNotStored => 'No password is stored.';

  @override
  String get cloudMailSetUp => 'Set up a mail server';

  @override
  String get searchFilters => 'Filters';

  @override
  String get searchFiltersReset => 'Reset';

  @override
  String get searchFiltersShowHide => 'Show or hide the filters';

  @override
  String searchShowResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count results',
      one: 'Show 1 result',
    );
    return '$_temp0';
  }

  @override
  String get filterSearchIn => 'Search in';

  @override
  String get filterDateAdded => 'Date added';

  @override
  String get filterThisWeek => 'This week';

  @override
  String get filterThisMonth => 'This month';

  @override
  String get filterThisYear => 'This year';

  @override
  String get filterDuration => 'Duration';

  @override
  String get filterUnder30s => 'Under 30 s';

  @override
  String get filter30sTo2m => '30 s – 2 min';

  @override
  String get filter2mTo10m => '2 – 10 min';

  @override
  String get filterOver10m => 'Over 10 min';

  @override
  String get filterFrom => 'From';

  @override
  String get filterTo => 'To';

  @override
  String get filterDurationHint => 'Seconds, or m:ss. Press Enter to apply.';

  @override
  String get filterResolution => 'Resolution';

  @override
  String get filterAspect => 'Aspect ratio';

  @override
  String get filterLandscape => 'Landscape';

  @override
  String get filterPortrait => 'Portrait';

  @override
  String get filterSquare => 'Square';

  @override
  String get filterMediaState => 'Media state';

  @override
  String get filterHasScript => 'Script (described)';

  @override
  String get filterHasPoster => 'Thumbnail';

  @override
  String get filterCollection => 'Collection';

  @override
  String get filterFavoritesOnly => 'Favorites only';

  @override
  String get filterWords => 'Words';

  @override
  String get filterFileName => 'File name';

  @override
  String get filterSpoken => 'Spoken words';

  @override
  String get filterWordsHint => 'Press Enter to apply.';

  @override
  String get filterLabelType => 'Type';

  @override
  String get filterDateCreated => 'Date created';

  @override
  String get filterLast7Days => 'Last 7 days';

  @override
  String get filterLast30Days => 'Last 30 days';

  @override
  String get filterThisYearShort => 'This year';

  @override
  String get searchTypeAudio => 'Audio';

  @override
  String get searchTypeDocuments => 'Documents';

  @override
  String get cloudSearchStartTitle => 'What are you looking for?';

  @override
  String get cloudSearchStartText => 'Type in the search box, pick a media type, or add filters.';

  @override
  String get cloudSearchTextNames => 'Text matches names';

  @override
  String get cloudSearchTextNamesTip =>
      'With filters active, the search text is matched against file names. Remove the filters to search everything.';

  @override
  String get cloudSearchSignIn => 'Sign in to Easy MAM Cloud to search it.';

  @override
  String get filterMinWidthLabel => 'Minimum width';

  @override
  String get localSection => 'On this device';

  @override
  String get localSectionText =>
      'Easy MAM works fully in the cloud, as the web app does. Turn these on to also work with files on this device.';

  @override
  String get localAiTitle => 'On-device AI';

  @override
  String get localAiText =>
      'Downloads AI models and describes, transcribes and indexes videos on this device, so they can be searched here. Adds the Library of files on this device.';

  @override
  String get localProcessingTitle => 'On-device processing';

  @override
  String get localProcessingText =>
      'Makes thumbnails and preview copies (proxies) of files on this device. Proxies are made while videos are indexed, so they also need on-device AI.';

  @override
  String get cloudSignInTagline => 'Your media library, everywhere.';

  @override
  String get cloudFavoritesEmpty => 'Star files in the cloud to find them here.';

  @override
  String get navSaved => 'Saved';

  @override
  String get navLocalFiles => 'Files';

  @override
  String get navSectionLocal => 'On this device';

  @override
  String get homeLabel => 'Easy MAM home';

  @override
  String get uploadFiles => 'Upload files';

  @override
  String get uploadFolder => 'Upload a folder';

  @override
  String get uploadToAnotherFolder => 'Upload to another folder';

  @override
  String get uploadMoreOptions => 'More upload options';

  @override
  String uploadFilesTo(Object folder) {
    return 'Upload files to $folder';
  }

  @override
  String get themeLightTip => 'Light theme';

  @override
  String get themeDarkTip => 'Dark theme';

  @override
  String get planTrialEnded => 'Trial ended';

  @override
  String get planExpiredShort => 'Expired';

  @override
  String get planTrial => 'Trial';

  @override
  String get planEndsToday => 'Ends today';

  @override
  String planDaysLeftShort(Object days) {
    return '${days}d left';
  }

  @override
  String planDaysLeft(num days) {
    String _temp0 = intl.Intl.pluralLogic(days, locale: localeName, other: '$days days left', one: '1 day left');
    return '$_temp0';
  }

  @override
  String get planFreeTrial => 'Free trial';

  @override
  String get planProjectLicense => 'Project license';

  @override
  String planRenewsOrEnds(Object date) {
    return 'Renews or ends $date';
  }

  @override
  String planTrialEnds(Object date) {
    return 'Trial ends $date';
  }

  @override
  String get planActive => 'Active';

  @override
  String get planExpiring => 'Expiring soon';

  @override
  String get planInvalid => 'Invalid';

  @override
  String get planSuspended => 'Suspended';

  @override
  String get planRevoked => 'Revoked';

  @override
  String get planInactive => 'Inactive';

  @override
  String get planUnknown => 'Status unavailable';

  @override
  String get planLoading => 'Loading plan…';

  @override
  String get planAndBilling => 'Plan & billing';

  @override
  String get storageLabel => 'Storage';

  @override
  String get storageNoLimit => 'no limit';

  @override
  String get storageMeterLabel => 'Storage used';

  @override
  String get account => 'Account';

  @override
  String get accountMembers => 'Members';

  @override
  String get deploymentCloud => 'Cloud';

  @override
  String get keyboardShortcuts => 'Keyboard shortcuts';

  @override
  String notificationsUnread(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread notifications',
      one: '1 unread notification',
    );
    return '$_temp0';
  }

  @override
  String get notifyClearAll => 'Clear all';

  @override
  String get notifyClearThese => 'Clear these';

  @override
  String get notifyAssets => 'Assets';

  @override
  String get notifySystem => 'System';

  @override
  String get notificationsNone => 'No notifications';

  @override
  String get notificationsNoneText => 'Finished jobs, uploads and changes made by others appear here.';

  @override
  String get notificationUnread => 'Unread';

  @override
  String get notificationDismiss => 'Dismiss';

  @override
  String notifyUploadedTo(num count, Object folder) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uploaded $count files to $folder',
      one: 'Uploaded 1 file to $folder',
    );
    return '$_temp0';
  }

  @override
  String notifyUploadedFiles(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uploaded $count files',
      one: 'Uploaded 1 file',
    );
    return '$_temp0';
  }

  @override
  String notifyUploadsFailed(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uploads failed',
      one: '1 upload failed',
    );
    return '$_temp0';
  }

  @override
  String get commandPalette => 'Command palette';

  @override
  String get paletteHint => 'Type a command or a saved search';

  @override
  String get paletteEmpty => 'No matching command.';

  @override
  String get paletteGoTo => 'Go to';

  @override
  String get paletteAsset => 'Asset';

  @override
  String get paletteView => 'View';

  @override
  String get paletteApplication => 'Application';

  @override
  String get paletteSavedSearches => 'Saved searches';

  @override
  String get paletteFocusSearch => 'Focus search';

  @override
  String get paletteNewSearch => 'New search';

  @override
  String get commandOn => 'On';

  @override
  String get shortcutsFilter => 'Filter shortcuts';

  @override
  String get shortcutsAnywhere => 'Anywhere';

  @override
  String get shortcutsGoTo => 'Search, Library, Saved, Uploads, Activity, Recycle bin';

  @override
  String get shortcutsResults => 'Results';

  @override
  String get shortcutsMove => 'Move between results';

  @override
  String get shortcutsExtend => 'Extend the selection';

  @override
  String get shortcutsSelectAll => 'Select all loaded results';

  @override
  String get shortcutsQuickLook => 'Quick look';

  @override
  String get shortcutsOpenAsset => 'Open asset';

  @override
  String get shortcutsPreview => 'Toggle the preview panel';

  @override
  String get shortcutsCopyIds => 'Copy asset IDs';

  @override
  String get shortcutsClearSelection => 'Clear the selection';

  @override
  String get shortcutsViews => 'Grid, photo, list, filmstrip view';

  @override
  String get shortcutsSizes => 'Bigger / smaller thumbnails';

  @override
  String get shortcutsPlayer => 'Player';

  @override
  String get shortcutsPlayPause => 'Play / pause';

  @override
  String get shortcutsShuttle => 'Play backwards / forwards (press again to go faster)';

  @override
  String get shortcutsFrame => 'Previous / next frame';

  @override
  String get shortcutsSecond => 'Back / forward 1 second';

  @override
  String get shortcutsStartEnd => 'Start / end';

  @override
  String get shortcutsInOut => 'Mark in / out';

  @override
  String get shortcutsMarker => 'Add marker at the playhead';

  @override
  String get shortcutsFullScreen => 'Full screen';

  @override
  String get shortcutsJump => 'Jump to 0% … 90%';

  @override
  String get shortcutsQuickLookGroup => 'Quick look';

  @override
  String get shortcutsPrevNext => 'Previous / next result';

  @override
  String get shortcutsClose => 'Close';

  @override
  String get statusLabel => 'Status';

  @override
  String get statusLinkTip => 'Live updates from the MAM server';

  @override
  String get statusNoLiveUpdates => 'No live updates';

  @override
  String get statusOffline => 'Offline';

  @override
  String statusUploadingCount(Object count) {
    return 'Uploading $count';
  }

  @override
  String statusFailedCount(Object count) {
    return '$count failed';
  }

  @override
  String get menuUploadFiles => 'Upload Files…';

  @override
  String get menuUploadFolder => 'Upload a Folder…';

  @override
  String get menuCommandPalette => 'Command Palette…';

  @override
  String get menuNotifications => 'Notifications';

  @override
  String get playerAudioLevel => 'Audio level';

  @override
  String get playerWaitingForLevels => 'Waiting for audio samples';

  @override
  String get playerClip => 'Clip';

  @override
  String get playerCouldNotPlay => 'The preview could not be played.';

  @override
  String get playerNoPicture => 'No picture to capture yet.';

  @override
  String get playerFrameCopied => 'Frame copied as an image';

  @override
  String get playerCouldNotCopyFrame => 'Could not copy the frame';

  @override
  String get playerCouldNotSaveFrame => 'Could not save the frame';

  @override
  String get playerPlay => 'Play';

  @override
  String get playerPause => 'Pause';

  @override
  String get playerMarkInHere => 'Mark in here';

  @override
  String get playerMarkOutHere => 'Mark out here';

  @override
  String get playerAddMarkerHere => 'Add marker here';

  @override
  String get playerMakeTrim => 'Make a trim from in to out';

  @override
  String get playerClearInOut => 'Clear in and out';

  @override
  String playerCopiedTimecode(String tc) {
    return 'Copied $tc';
  }

  @override
  String get playerCopyFrame => 'Copy frame as image';

  @override
  String get playerSaveFrame => 'Save frame as PNG';

  @override
  String get playerSpeed => 'Speed';

  @override
  String get playerAudioTrack => 'Audio track';

  @override
  String get playerShowCaptions => 'Show captions';

  @override
  String get playerHideCaptions => 'Hide captions';

  @override
  String get playerLabel => 'Media player';

  @override
  String get playerPauseKey => 'Pause (K)';

  @override
  String get playerPlayKey => 'Play (K)';

  @override
  String get playerPreviousFrame => 'Previous frame (←)';

  @override
  String get playerNextFrame => 'Next frame (→)';

  @override
  String get playerAddTrimKey => 'Add trim from in to out (T)';

  @override
  String get playerTrim => 'Trim';

  @override
  String get playerAddMarkerKey => 'Add marker here (M)';

  @override
  String get playerMarker => 'Marker';

  @override
  String get playerClearInOutKey => 'Clear in and out (X)';

  @override
  String get playerFullScreenKey => 'Full screen (F)';

  @override
  String get playerMarkInKey => 'Mark in (I)';

  @override
  String get playerMarkOutKey => 'Mark out (O)';

  @override
  String get playerGoToIn => 'Go to in (Shift+I)';

  @override
  String get playerGoToOut => 'Go to out (Shift+O)';

  @override
  String get playerPosition => 'Position';

  @override
  String get timelineTitle => 'Timeline';

  @override
  String timelineCounts(String n, String m) {
    return '$n markers · $m trims';
  }

  @override
  String get timelinePlayFromHere => 'Play from here';

  @override
  String get timelineZoomInHere => 'Zoom in here';

  @override
  String get timelineUseAsInOut => 'Use as in / out (then name a trim)';

  @override
  String get timelineZoomHint => 'Ctrl + wheel to zoom';

  @override
  String get timelineZoom => 'Timeline zoom';

  @override
  String get timelineMarkers => 'Markers';

  @override
  String get timelineTrims => 'Trims';

  @override
  String get timelineDragIn => 'Drag to move the in point';

  @override
  String get timelineDragOut => 'Drag to move the out point';

  @override
  String get timelineFitClip => 'Fit the whole clip';

  @override
  String get loggingOutAfterIn => 'Out must be after in';

  @override
  String loggingTrimN(String n) {
    return 'Trim $n';
  }

  @override
  String loggingMarkerN(String n) {
    return 'Marker $n';
  }

  @override
  String loggingTrimAdded(String name) {
    return 'Trim “$name” added';
  }

  @override
  String loggingMarkerAdded(String name) {
    return 'Marker “$name” added';
  }

  @override
  String get loggingNameTrim => 'Name this trim, then Enter';

  @override
  String get loggingNameMarker => 'Name this marker, then Enter';

  @override
  String get loggingCancel => 'Cancel (Esc)';

  @override
  String get gridFilterRows => 'Filter rows';

  @override
  String gridRows(String n) {
    return '$n rows';
  }

  @override
  String gridRowsOf(String n, String total) {
    return '$n of $total';
  }

  @override
  String get gridName => 'Name';

  @override
  String get gridIn => 'In';

  @override
  String get gridOut => 'Out';

  @override
  String get gridDuration => 'Duration';

  @override
  String get gridNotes => 'Notes';

  @override
  String get markRenameMarker => 'Rename marker';

  @override
  String get markRenameTrim => 'Rename trim';

  @override
  String get markRename => 'Rename';

  @override
  String get markEditShort => 'Edit';

  @override
  String get markExportFile => 'Export as file';

  @override
  String get markExportAsset => 'Export as a new asset';

  @override
  String get markSubClip => 'Make a sub-clip asset';

  @override
  String markSubClipMade(String name) {
    return 'New asset created from “$name”';
  }

  @override
  String get markAddAtPlayhead => 'Add marker at playhead (M)';

  @override
  String get markTrimHint => 'Mark in (I), then out (O): the trim is named over the picture';

  @override
  String get markNoneYet => 'No markers yet';

  @override
  String get markNoneYetHint => 'Press M while playing to drop a marker, or I and O to mark a range.';

  @override
  String get markFormEdit => 'Edit';

  @override
  String get markFormNew => 'New';

  @override
  String get markFormMarker => 'marker';

  @override
  String get markFormTrim => 'trim';

  @override
  String get markFormTrimRange => 'Trim (range)';

  @override
  String get markFormNameHint => 'Name (e.g. Goal, Interview start)';

  @override
  String get markFormAt => 'At';

  @override
  String get markFormNotes => 'Notes (optional)';

  @override
  String get markSetToPlayhead => 'Set to playhead';

  @override
  String get infoNameAndDescription => 'Name & description';

  @override
  String get infoNoDescription => 'No description';

  @override
  String get infoTechnical => 'Technical';

  @override
  String get infoMediaId => 'Media ID';

  @override
  String get infoType => 'Type';

  @override
  String get infoFrameSize => 'Frame size';

  @override
  String get infoAspect => 'Aspect';

  @override
  String get infoFrameRate => 'Frame rate';

  @override
  String get infoAudioChannels => 'Audio channels';

  @override
  String get infoBitrate => 'Bitrate';

  @override
  String get infoFileSize => 'File size';

  @override
  String get infoVersion => 'Version';

  @override
  String get infoHistory => 'History';

  @override
  String get infoCreated => 'Created';

  @override
  String get infoUpdated => 'Updated';

  @override
  String get tagCouldNotAdd => 'Could not add the tag.';

  @override
  String get tagAddEnter => 'Add a tag and press Enter';

  @override
  String get tagNoneYet => 'No tags yet.';

  @override
  String get tagAddShort => 'Add';

  @override
  String get assetBackEsc => 'Back (Esc)';

  @override
  String get assetMore => 'More actions';

  @override
  String get assetShare => 'Share';

  @override
  String get assetDownload => 'Download';

  @override
  String get assetOriginalFile => 'Original file';

  @override
  String get assetProxyFile => 'Proxy (preview quality)';

  @override
  String get assetNoProxy => 'No proxy yet';

  @override
  String get assetDownloadOriginal => 'Download original';

  @override
  String get assetDownloadProxy => 'Download proxy';

  @override
  String get assetCopyMediaId => 'Copy media ID';

  @override
  String get assetCopyLink => 'Copy link';

  @override
  String get assetMoveTo => 'Move to';

  @override
  String get assetCopyTo => 'Copy to';

  @override
  String get assetMoveToBin => 'Move to recycle bin';

  @override
  String get assetPublish => 'Publish to social media';

  @override
  String get assetShareLink => 'Share link';

  @override
  String get assetStateReady => 'Ready';

  @override
  String get assetStateProcessing => 'Processing';

  @override
  String get assetStateAvailable => 'Available';

  @override
  String get assetFactsTip => 'Frame size · frame rate · audio · format · duration';

  @override
  String get assetTabCollection => 'Collection & CC';

  @override
  String get assetTabVersions => 'Versions';

  @override
  String get assetTabMetadata => 'Metadata';

  @override
  String get assetTabInfo => 'Info';

  @override
  String get assetTabMarkers => 'Markers';

  @override
  String get assetNoProxyYet => 'No playable proxy yet — the file may still be processing.';

  @override
  String get assetGoToFrame => 'Go to this frame';

  @override
  String get assetSetInHere => 'Set in point here';

  @override
  String get assetSetOutHere => 'Set out point here';

  @override
  String get assetSetOutAndName => 'Set out point here and name the trim';

  @override
  String get assetOpenLocal => 'Open the copy on this device';

  @override
  String get assetFavorite => 'Add to Favorites';

  @override
  String get assetUnfavorite => 'Remove from Favorites';

  @override
  String get assetCopied => 'Copied';

  @override
  String get playerPreviousMoment => 'Previous moment';

  @override
  String get playerNextMoment => 'Next moment';

  @override
  String get timelineShowInScript => 'Show in the script';

  @override
  String get playerPreviewSource => 'Preview';

  @override
  String get libShowColumns => 'Show columns';

  @override
  String get libResetColumns => 'Reset columns';

  @override
  String get libSortAscending => 'Sort ascending';

  @override
  String get libSortDescending => 'Sort descending';

  @override
  String get libClearSort => 'Clear sort';

  @override
  String get libMoveLeft => 'Move left';

  @override
  String get libMoveRight => 'Move right';

  @override
  String libHideN(Object cName) {
    return 'Hide $cName';
  }

  @override
  String get libAtLeastOneColumnStaysVisible => 'At least one column stays visible';

  @override
  String get libCopy => 'Copy';

  @override
  String get libCopyCell => 'Copy cell';

  @override
  String libCopyNRows(Object count) {
    return 'Copy $count rows';
  }

  @override
  String get libCopyRow => 'Copy row';

  @override
  String get libTable => 'Table';

  @override
  String get libClickToSortRightClickFor => 'Click to sort · right-click for columns';

  @override
  String get libRightClickForColumns => 'Right-click for columns';

  @override
  String get libFolderName => 'Folder name';

  @override
  String get libView => 'View';

  @override
  String get libGrid => 'Grid';

  @override
  String get libPhotoWall => 'Photo wall';

  @override
  String get libList => 'List';

  @override
  String get libSortBy => 'Sort by';

  @override
  String get libThumbnailSize => 'Thumbnail size';

  @override
  String get libShowNamesUnderThumbnails => 'Show names under thumbnails';

  @override
  String get libSelectAll => 'Select all';

  @override
  String get libClearSelection => 'Clear selection';

  @override
  String get libHidePreviewPanel => 'Hide preview panel';

  @override
  String get libShowPreviewPanel => 'Show preview panel';

  @override
  String get libDownload => 'Download';

  @override
  String get libFavorite => 'Favorite';

  @override
  String get libMove => 'Move';

  @override
  String get libCopyTo => 'Copy to';

  @override
  String get libDelete => 'Delete';

  @override
  String get libLoadingMore => 'Loading more…';

  @override
  String get libLoadMore => 'Load more';

  @override
  String libAllNResultsShown(Object loaded) {
    return 'All $loaded results shown';
  }

  @override
  String get libThumbnail => 'Thumbnail';

  @override
  String get libName => 'Name';

  @override
  String get libMediaId => 'Media ID';

  @override
  String get libType => 'Type';

  @override
  String get libDuration => 'Duration';

  @override
  String get libResolution => 'Resolution';

  @override
  String get libFps => 'FPS';

  @override
  String get libFormat => 'Format';

  @override
  String get libSize => 'Size';

  @override
  String get libCreated => 'Created';

  @override
  String get libCreatedBy => 'Created by';

  @override
  String get libBestMatch => 'Best match';

  @override
  String get libDefaultOrder => 'Default order';

  @override
  String get libNewestFirst => 'Newest first';

  @override
  String get libOldestFirst => 'Oldest first';

  @override
  String get libNameAZ => 'Name A–Z';

  @override
  String get libNameZA => 'Name Z–A';

  @override
  String get libLongestFirst => 'Longest first';

  @override
  String get libShortestFirst => 'Shortest first';

  @override
  String get libLargestFileFirst => 'Largest file first';

  @override
  String get libSearching => 'Searching…';

  @override
  String libNResults(Object _thousandsTotal) {
    return '$_thousandsTotal results';
  }

  @override
  String libNResults2(int total) {
    final intl.NumberFormat totalNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    String _temp0 = intl.Intl.pluralLogic(total, locale: localeName, other: '$totalString results', one: '1 result');
    return '$_temp0';
  }

  @override
  String get libSort => 'Sort';

  @override
  String libTheServerRanksSearchResultsSorting(Object loaded) {
    return 'The server ranks search results; sorting applies to the $loaded results loaded so far.';
  }

  @override
  String get libGrid2 => 'Grid (1)';

  @override
  String get libPhotoWall2 => 'Photo wall (2)';

  @override
  String get libList2 => 'List (3)';

  @override
  String get libFilmstrip => 'Filmstrip (4)';

  @override
  String get libHidePreviewI => 'Hide preview (I)';

  @override
  String get libShowPreviewI => 'Show preview (I)';

  @override
  String get libThumbnailSize2 => 'Thumbnail size (+ / −)';

  @override
  String libNSelected(Object count) {
    return '$count selected';
  }

  @override
  String get libQuickLook => 'Quick look';

  @override
  String get libShare => 'Share';

  @override
  String get libDeselect => 'Deselect';

  @override
  String get libSelect => 'Select';

  @override
  String get libPlayFromHere => 'Play from here';

  @override
  String get libFolder => 'Folder';

  @override
  String get libInfo => 'Info';

  @override
  String get libPreview => 'Preview';

  @override
  String libNSelected2(Object count1) {
    return '+$count1 selected';
  }

  @override
  String get libOpenEnter => 'Open (Enter)';

  @override
  String get libFindAssetsContainingThisMedia => 'Find assets containing this media';

  @override
  String get libQuickLookSpace => 'Quick look (Space)';

  @override
  String get libClosePreviewI => 'Close preview (I)';

  @override
  String get libFrame => 'Frame';

  @override
  String get libFrameRate => 'Frame rate';

  @override
  String get libAudio => 'Audio';

  @override
  String get libBitrate => 'Bitrate';

  @override
  String get libFileSize => 'File size';

  @override
  String get libUpdated => 'Updated';

  @override
  String get libArchived => 'Archived';

  @override
  String get libDescription => 'Description';

  @override
  String get libNoDescription => 'No description';

  @override
  String get libTechnical => 'Technical';

  @override
  String libQuickLookN(Object aName) {
    return 'Quick look: $aName';
  }

  @override
  String get libOpen => 'Open';

  @override
  String get libClose => 'Close';

  @override
  String get libPrevious => 'Previous';

  @override
  String get libNext => 'Next';

  @override
  String get libAltOrPageUpDownPrevious => 'Alt+← / → or Page Up / Down: previous / next';

  @override
  String get libPreviousNext => '← / →: previous / next';

  @override
  String get libEnterOpen => 'Enter: open';

  @override
  String get libEscClose => 'Esc: close';

  @override
  String libFolderN(Object fName) {
    return 'Folder $fName';
  }

  @override
  String get libVideo => 'Video';

  @override
  String get libImage => 'Image';

  @override
  String get libDocument => 'Document';

  @override
  String get libGraphics => 'Graphics';

  @override
  String get libSubtitle => 'Subtitle';

  @override
  String get libCaptions => 'Captions';

  @override
  String get libFile => 'File';

  @override
  String get libMediaError => 'Media error';

  @override
  String get libProcessing => 'Processing';

  @override
  String get libReady => 'Ready';

  @override
  String get libProxy => 'Proxy';

  @override
  String get libFingerprint => 'Fingerprint';

  @override
  String libPasteMetadataOntoNAssets(Object count) {
    return 'Paste metadata onto $count assets';
  }

  @override
  String get libPasteMetadata => 'Paste metadata';

  @override
  String get libCopyMetadataFromAnAssetFirst => 'Copy metadata from an asset first';

  @override
  String libFromN(Object source) {
    return 'From “$source”';
  }

  @override
  String libAllMetadataNFields(Object all) {
    return 'All metadata ($all fields)';
  }

  @override
  String get libNoProxyToDownloadProxiesAre =>
      'No proxy to download — proxies are made after upload; this asset has none yet.';

  @override
  String libDownloadFailedN(Object aName) {
    return 'Download failed: $aName';
  }

  @override
  String libNOriginals(Object itemsLength) {
    return '$itemsLength originals';
  }

  @override
  String get libOriginalFile => 'Original file';

  @override
  String libNProxies(Object itemsLength) {
    return '$itemsLength proxies';
  }

  @override
  String get libProxyPreviewQuality => 'Proxy (preview quality)';

  @override
  String get libNoProxyYet => 'No proxy yet';

  @override
  String get libRemovedFromFavorites => 'Removed from favorites';

  @override
  String get libAddedToFavorites => 'Added to favorites';

  @override
  String libNAssetsAddedToFavorites(Object itemsLength) {
    return '$itemsLength assets added to favorites';
  }

  @override
  String get libRenameAsset => 'Rename asset';

  @override
  String get libRename => 'Rename';

  @override
  String get libCouldNotRename => 'Could not rename';

  @override
  String get libRenamed => 'Renamed';

  @override
  String libCutN(Object singleName) {
    return 'Cut “$singleName”';
  }

  @override
  String libCutNAssets(Object itemsLength) {
    return 'Cut $itemsLength assets';
  }

  @override
  String libCopiedN(Object singleName) {
    return 'Copied “$singleName”';
  }

  @override
  String libCopiedNAssets(Object itemsLength) {
    return 'Copied $itemsLength assets';
  }

  @override
  String libCopyNAssetsTo(Object n) {
    return 'Copy $n assets to';
  }

  @override
  String libMoveNAssetsTo(Object n) {
    return 'Move $n assets to';
  }

  @override
  String get libCopyHere => 'Copy here';

  @override
  String get libMoveHere => 'Move here';

  @override
  String get libCouldNotCopy => 'Could not copy';

  @override
  String get libCouldNotMove => 'Could not move';

  @override
  String get libCouldNotStartTheTransfer => 'Could not start the transfer';

  @override
  String libSendingToN(Object targetName) {
    return 'Sending to $targetName';
  }

  @override
  String get libCouldNotCreateTheJobs => 'Could not create the jobs';

  @override
  String libMetadataOfNCopied(Object aName) {
    return 'Metadata of “$aName” copied';
  }

  @override
  String libCouldNotCopyTheMetadataN(Object eMessage) {
    return 'Could not copy the metadata: $eMessage';
  }

  @override
  String get libCouldNotPasteMetadata => 'Could not paste metadata';

  @override
  String get libMetadataPasted => 'Metadata pasted';

  @override
  String libMetadataPastedOntoNAssets(Object targetsLength) {
    return 'Metadata pasted onto $targetsLength assets';
  }

  @override
  String libMoveNToTheRecycleBin(Object singleName) {
    return 'Move “$singleName” to the recycle bin?';
  }

  @override
  String libMoveNAssetsToTheRecycle(Object itemsLength) {
    return 'Move $itemsLength assets to the recycle bin?';
  }

  @override
  String get libYouCanRestoreThemFromThe => 'You can restore them from the recycle bin.';

  @override
  String get libMoveToRecycleBin => 'Move to recycle bin';

  @override
  String get libCouldNotDelete => 'Could not delete';

  @override
  String get libMovedToTheRecycleBin => 'Moved to the recycle bin';

  @override
  String libNAssetsMovedToTheRecycle(Object itemsLength) {
    return '$itemsLength assets moved to the recycle bin';
  }

  @override
  String get libShareLink => 'Share link';

  @override
  String get libPublishToSocialMedia => 'Publish to social media';

  @override
  String get libYoutubeInstagramFacebookLinkedinOrTiktok => 'YouTube, Instagram, Facebook, LinkedIn or TikTok';

  @override
  String libNAssetsSelected(Object listLength) {
    return '$listLength assets selected';
  }

  @override
  String get libShowInFolder => 'Show in folder';

  @override
  String get libCollectionCc => 'Collection & CC';

  @override
  String get libRemoveFromFavorites => 'Remove from favorites';

  @override
  String get libAddToFavorites => 'Add to favorites';

  @override
  String libNOriginals2(Object listLength) {
    return '$listLength originals';
  }

  @override
  String libNProxies2(Object listLength) {
    return '$listLength proxies';
  }

  @override
  String get libMediaIds => 'Media IDs';

  @override
  String libNMediaIdsCopied(Object listLength) {
    return '$listLength media IDs copied';
  }

  @override
  String get libMediaIdCopied => 'Media ID copied';

  @override
  String get libNames => 'Names';

  @override
  String get libNamesCopied => 'Names copied';

  @override
  String get libLink => 'Link';

  @override
  String get libLinkCopied => 'Link copied';

  @override
  String get libCopyMetadata => 'Copy metadata';

  @override
  String get libCut => 'Cut';

  @override
  String get libCopyForPasting => 'Copy for pasting';

  @override
  String get libMoveTo => 'Move to';

  @override
  String get libSendTo => 'Send to';

  @override
  String get libProcess => 'Process';

  @override
  String get libMetadata => 'Metadata';

  @override
  String get libTrims => 'Trims';

  @override
  String get libQuickLook2 => 'Quick Look';

  @override
  String get libAddMarker => 'Add marker';

  @override
  String get libNameTheTrim => 'Name the trim';

  @override
  String get libAdd => 'Add';

  @override
  String get libMarker => 'Marker';

  @override
  String get libTrim => 'Trim';

  @override
  String get libCopyTimecode => 'Copy timecode';

  @override
  String get libAddAMarkerAtThePlayhead => 'Add a marker at the playhead (M)';

  @override
  String get libSetTheInPointHereI => 'Set the in point here (I); then set the out point (O)';

  @override
  String get libSetTheOutPointHereAnd => 'Set the out point here and name the trim (O)';

  @override
  String get libStartTrim => 'Start trim';

  @override
  String get libEndTrim => 'End trim';

  @override
  String get libNoMarkersOrTrimsYetUse => 'No markers or trims yet. Use the buttons above or I, O and M in the player.';

  @override
  String get libCouldNotCreateTheFolder => 'Could not create the folder';

  @override
  String get libCouldNotRenameTheFolder => 'Could not rename the folder';

  @override
  String libDeleteFolderN(Object bName) {
    return 'Delete folder “$bName”?';
  }

  @override
  String get libTheFolderAndEverythingInIt => 'The folder and everything in it move to the recycle bin.';

  @override
  String get libDeleteFolder => 'Delete folder';

  @override
  String get libCouldNotDeleteTheFolder => 'Could not delete the folder';

  @override
  String get libFolderMovedToTheRecycleBin => 'Folder moved to the recycle bin';

  @override
  String libDeleteNFolders(Object binsLength) {
    return 'Delete $binsLength folders?';
  }

  @override
  String get libTheFoldersAndEverythingInThem => 'The folders and everything in them move to the recycle bin.';

  @override
  String get libDeleteFolders => 'Delete folders';

  @override
  String get libCouldNotDeleteTheFolders => 'Could not delete the folders';

  @override
  String libNFoldersMovedToTheRecycle(Object binsLength) {
    return '$binsLength folders moved to the recycle bin';
  }

  @override
  String libCutFolderN(Object bName) {
    return 'Cut folder “$bName”';
  }

  @override
  String libCopiedFolderN(Object bName) {
    return 'Copied folder “$bName”';
  }

  @override
  String libCopyNTo(Object bName) {
    return 'Copy “$bName” to';
  }

  @override
  String libMoveNTo(Object bName) {
    return 'Move “$bName” to';
  }

  @override
  String get libCouldNotCopyTheFolder => 'Could not copy the folder';

  @override
  String get libCouldNotMoveTheFolder => 'Could not move the folder';

  @override
  String get libAFolderCannotBePastedInto => 'A folder cannot be pasted into itself';

  @override
  String libNHasNoAssets(Object bName) {
    return '“$bName” has no assets';
  }

  @override
  String libPasteMetadataOntoNAssetsIn(Object targetsLength, Object bName) {
    return 'Paste metadata onto $targetsLength assets in “$bName”?';
  }

  @override
  String get libFieldsThatHaveAValueIn =>
      'Fields that have a value in the copied metadata are filled in; other fields are kept. Subfolders are not changed.';

  @override
  String libCouldNotPasteMetadataN(Object eMessage) {
    return 'Could not paste metadata: $eMessage';
  }

  @override
  String get libCouldNotChangeTheColour => 'Could not change the colour';

  @override
  String libNPinnedToTheStartPage(Object bName) {
    return '“$bName” pinned to the start page';
  }

  @override
  String libNUnpinned(Object bName) {
    return '“$bName” unpinned';
  }

  @override
  String get libFolderLinkCopied => 'Folder link copied';

  @override
  String libPasteN(Object cLabel) {
    return 'Paste $cLabel';
  }

  @override
  String get libGeneralOptions => 'General options';

  @override
  String get libFileProcessing => 'File processing';

  @override
  String get libTranscode => 'Transcode';

  @override
  String get libPermissions => 'Permissions';

  @override
  String get libSearchInThisFolder => 'Search in this folder';

  @override
  String get libUnpinFromStartPage => 'Unpin from start page';

  @override
  String get libPinToStartPage => 'Pin to start page';

  @override
  String get libNewFolderInside => 'New folder inside';

  @override
  String get libUploadHere => 'Upload here';

  @override
  String get libPasteMetadataOntoItsAssets => 'Paste metadata onto its assets';

  @override
  String get libColour => 'Colour';

  @override
  String get libFolderSettings => 'Folder settings';

  @override
  String get libNewFolder => 'New folder';

  @override
  String get libNewTopLevelFolder => 'New top-level folder';

  @override
  String get libUploadFilesHere => 'Upload files here';

  @override
  String get libRefresh => 'Refresh';

  @override
  String get libCopyFolderLink => 'Copy folder link';

  @override
  String get libFolders => 'Folders';

  @override
  String get libFolderTree => 'Folder tree';

  @override
  String get libLibrary => 'Library';

  @override
  String get libDoubleClickToRename => 'Double-click to rename';

  @override
  String libMoveNHere(Object clipLabel) {
    return 'Move $clipLabel here';
  }

  @override
  String libPasteN2(Object clipLabel) {
    return 'Paste $clipLabel';
  }

  @override
  String get libClearTheClipboard => 'Clear the clipboard';

  @override
  String get libSearchHere => 'Search here';

  @override
  String get libFolderActions => 'Folder actions';

  @override
  String get libUpload => 'Upload';

  @override
  String get libCouldNotLoadTheFolders => 'Could not load the folders';

  @override
  String get libRetry => 'Retry';

  @override
  String get libTopLevelFolders => 'Top-level folders';

  @override
  String get libNoFolders => 'No folders';

  @override
  String get libCouldNotLoadFoldersRetry => 'Could not load folders — retry';

  @override
  String get libLoading => 'Loading…';

  @override
  String get libDefault => 'Default';

  @override
  String get libRed => 'Red';

  @override
  String get libAmber => 'Amber';

  @override
  String get libGreen => 'Green';

  @override
  String get libTeal => 'Teal';

  @override
  String get libBlue => 'Blue';

  @override
  String get libPurple => 'Purple';

  @override
  String get libPink => 'Pink';

  @override
  String get libGrey => 'Grey';

  @override
  String get libSendFileTo => 'Send 1 file to';

  @override
  String libSendNFilesTo(Object count) {
    return 'Send $count files to';
  }

  @override
  String get libCancel => 'Cancel';

  @override
  String get libStartTransfer => 'Start transfer';

  @override
  String get libNoDestinationsConfigured => 'No destinations configured';

  @override
  String get libAnAdministratorCanAddTargetLocations =>
      'An administrator can add target locations and file servers in Manage.';

  @override
  String get libTargetLocations => 'Target locations';

  @override
  String get libFileServers => 'File servers';

  @override
  String get libFollowProgressUnderActivityTransfers => 'Follow progress under Activity › Transfers.';

  @override
  String libFolderSettingsN(Object widgetName) {
    return 'Folder settings · $widgetName';
  }

  @override
  String get libFolderSettingsSaved => 'Folder settings saved';

  @override
  String libCouldNotSaveTheFolderSettings(Object eMessage) {
    return 'Could not save the folder settings: $eMessage';
  }

  @override
  String get libUnsavedChanges => 'Unsaved changes';

  @override
  String get libRevert => 'Revert';

  @override
  String get libSave => 'Save';

  @override
  String get libPlayout => 'Playout';

  @override
  String get libPlaylistFolder => 'Playlist folder';

  @override
  String get libUseAsPlaylistCategory => 'Use as playlist category';

  @override
  String get libBlockFileTransfers => 'Block file transfers';

  @override
  String get libMediaInThisFolderCannotBe => 'Media in this folder cannot be sent to target locations.';

  @override
  String get libAppearance => 'Appearance';

  @override
  String get libFolderColour => 'Folder colour';

  @override
  String get libWhenNewFilesArrive => 'When new files arrive';

  @override
  String get libProcessImmediately => 'Process immediately';

  @override
  String get libProcessInATimeWindow => 'Process in a time window';

  @override
  String get libProcessManually => 'Process manually';

  @override
  String get libTimeWindow => 'Time window';

  @override
  String get libProxiesThumbnailsAndFingerprintsRunBetween =>
      'Proxies, thumbnails and fingerprints run between these times.';

  @override
  String get libPriority => 'Priority';

  @override
  String get libHigh => 'High';

  @override
  String get libNormal => 'Normal';

  @override
  String get libLow => 'Low';

  @override
  String get libManual => 'Manual';

  @override
  String get libSameFileAgain => 'Same file again';

  @override
  String get libWhatHappensWhenAFileWith => 'What happens when a file with the same name is uploaded.';

  @override
  String get libSkipTheNewFile => 'Skip the new file';

  @override
  String get libOverwriteTheExistingAsset => 'Overwrite the existing asset';

  @override
  String get libCreateANewVersion => 'Create a new version';

  @override
  String get libQualityCheck => 'Quality check';

  @override
  String get libRunAutomaticQc => 'Run automatic QC';

  @override
  String get libTranscoding => 'Transcoding';

  @override
  String get libTranscodePreset => 'Transcode preset';

  @override
  String get libDoNotTranscode => 'Do not transcode';

  @override
  String get libWhileUploading => 'While uploading';

  @override
  String get libStartTranscodingBeforeTheUploadFinishes => 'Start transcoding before the upload finishes';

  @override
  String get libEdit => 'Edit';

  @override
  String get libDownloadProxy => 'Download proxy';

  @override
  String get libArchive => 'Archive';

  @override
  String get libBroadcast => 'Broadcast';

  @override
  String libCouldNotSaveThePermissionN(Object eMessage) {
    return 'Could not save the permission: $eMessage';
  }

  @override
  String libGroupN(Object gName) {
    return 'Group: $gName';
  }

  @override
  String libUserN(Object displayName) {
    return 'User: $displayName';
  }

  @override
  String get libFolderPermissionsReplaceTheProjectPermissions =>
      'Folder permissions replace the project permissions for this folder and the folders inside it.';

  @override
  String get libGrantAccessTo => 'Grant access to';

  @override
  String get libThisFolderUsesTheProjectPermissions => 'This folder uses the project permissions';

  @override
  String get libGrantAccessToAUserOr => 'Grant access to a user or group to give this folder its own rules.';

  @override
  String get libUserOrGroup => 'User or group';

  @override
  String get libUser => 'User';

  @override
  String get libGrantEverything => 'Grant everything';

  @override
  String get libViewOnly => 'View only';

  @override
  String get libViewAndDownload => 'View and download';

  @override
  String get libRevokeEverything => 'Revoke everything';

  @override
  String get libYourLibraryIsEmpty => 'Your library is empty';

  @override
  String get libThisFolderIsEmpty => 'This folder is empty';

  @override
  String get libStartWithAFolderForA =>
      'Start with a folder — for a show, a project or a source — then upload video, photos, audio and documents into it.';

  @override
  String get libUploadVideoPhotosAudioAndDocuments =>
      'Upload video, photos, audio and documents here, or make sub-folders to organise them.';

  @override
  String get libCreateYourFirstFolder => 'Create your first folder';

  @override
  String get libUploadFiles => 'Upload files';

  @override
  String get libTipYouCanAlsoDragFiles => 'Tip: you can also drag files anywhere onto this window.';

  @override
  String get libTipDropFilesOrWholeFolders =>
      'Tip: drop files or whole folders anywhere on this window to upload them here.';

  @override
  String get libNoFavoritesYet => 'No favorites yet';

  @override
  String get libFilmstripMenu => 'Filmstrip';

  @override
  String get libAvailable => 'Available';

  @override
  String get libGroup => 'Group';

  @override
  String libCopiedToN(Object folder) {
    return 'Copied to $folder';
  }

  @override
  String libMovedToN(Object folder) {
    return 'Moved to $folder';
  }

  @override
  String libCopiedWhatTo(Object what, Object folder) {
    return 'Copied $what to $folder';
  }

  @override
  String libMovedWhatTo(Object what, Object folder) {
    return 'Moved $what to $folder';
  }

  @override
  String libGroupFields(Object group, Object n) {
    return '$group ($n fields)';
  }

  @override
  String libPasteHereShortcut(Object shortcut) {
    return 'Paste here ($shortcut)';
  }

  @override
  String libFlagState(Object label, Object state) {
    return '$label: $state';
  }

  @override
  String get libFlagReady => 'ready';

  @override
  String get libFlagMissing => 'missing';

  @override
  String get searchTabVideo => 'Video';

  @override
  String get searchTabImages => 'Images';

  @override
  String get searchTabAudio => 'Audio';

  @override
  String get searchTabDocuments => 'Documents';

  @override
  String get searchTabGraphics => 'Graphics';

  @override
  String get searchTabCaptions => 'Captions';

  @override
  String get searchDurUnder30s => 'Under 30 s';

  @override
  String get searchDur30sTo2m => '30 s – 2 min';

  @override
  String get searchDur2mTo10m => '2 – 10 min';

  @override
  String get searchDur10mTo60m => '10 – 60 min';

  @override
  String get searchDurOver1h => 'Over 1 hour';

  @override
  String get searchResSdHint => 'below 720p';

  @override
  String get searchResUhdHint => '2160p and above';

  @override
  String get searchLast90Days => 'Last 90 days';

  @override
  String get searchLast12Months => 'Last 12 months';

  @override
  String get searchHasProxy => 'Has proxy';

  @override
  String get searchNoProxy => 'No proxy';

  @override
  String get searchHasThumbnail => 'Has thumbnail';

  @override
  String get searchNoThumbnail => 'No thumbnail';

  @override
  String get searchQcPassed => 'QC passed';

  @override
  String get searchQcNotPassed => 'QC not passed';

  @override
  String get searchCompleted => 'Completed';

  @override
  String get searchNotCompleted => 'Not completed';

  @override
  String searchHours(String n) {
    return '$n h';
  }

  @override
  String searchMinutes(String n) {
    return '$n min';
  }

  @override
  String searchSeconds(String n) {
    return '$n s';
  }

  @override
  String searchOverDuration(String duration) {
    return 'over $duration';
  }

  @override
  String searchUnderDuration(String duration) {
    return 'under $duration';
  }

  @override
  String searchFromDate(String date) {
    return 'from $date';
  }

  @override
  String searchUntilDate(String date) {
    return 'until $date';
  }

  @override
  String get searchChipInFolder => 'In folder';

  @override
  String get searchChipWidth => 'Width';

  @override
  String get searchFrameRate => 'Frame rate';

  @override
  String get searchChipAspect => 'Aspect';

  @override
  String get searchChipAudio => 'Audio';

  @override
  String get searchChipCreated => 'Created';

  @override
  String get searchChipUpdated => 'Updated';

  @override
  String get searchCreatedBy => 'Created by';

  @override
  String get searchChipName => 'Name';

  @override
  String get searchChipMarker => 'Marker';

  @override
  String get searchChipFormat => 'Format';

  @override
  String get searchChipPerson => 'Person';

  @override
  String get searchUnknownPerson => 'Unknown person';

  @override
  String get searchTextInPicture => 'Text in picture';

  @override
  String get searchSpokenWords => 'Spoken words';

  @override
  String get searchChipState => 'State';

  @override
  String get searchMetadata => 'Metadata';

  @override
  String get searchEverything => 'Everything';

  @override
  String get searchActive => 'active';

  @override
  String get searchAddFilter => 'Add filter';

  @override
  String searchAddedToday(int count) {
    return '$count added today';
  }

  @override
  String get searchAddedTodayLabel => 'Added today';

  @override
  String get searchAdvancedSearch => 'Advanced search';

  @override
  String searchAgainAt(int percent) {
    return 'Search again at $percent%';
  }

  @override
  String get searchAllFavorites => 'All favorites';

  @override
  String get searchAnyone => 'Anyone';

  @override
  String get searchApply => 'Apply';

  @override
  String get searchAspectRatio => 'Aspect ratio';

  @override
  String get searchAssetName => 'Asset name';

  @override
  String get searchAssets => 'Assets';

  @override
  String searchAssetsContaining(String name) {
    return 'Assets containing “$name”';
  }

  @override
  String get searchAudioChannels => 'Audio channels';

  @override
  String get searchAverageMatch => 'Average match';

  @override
  String get searchAverageSimilarity => 'Average similarity';

  @override
  String get searchButton => 'Search';

  @override
  String get searchByType => 'Search by type';

  @override
  String get searchCheckSpelling => 'Check the spelling, or try a shorter word.';

  @override
  String get searchClear => 'Clear search';

  @override
  String get searchClearFilters => 'Clear filters';

  @override
  String get searchClearHistory => 'Clear history';

  @override
  String get searchClearRecent => 'Clear recent searches';

  @override
  String get searchClickToCompare => 'Click to compare · double-click to open';

  @override
  String get searchClipsWithAll => 'Clips with all of them';

  @override
  String get searchCompareHelp =>
      'Both pictures move together · Space play · ← → frame (Shift: 1 s) · [ ] previous / next match · O loop · Z zoom · click or drag a track to scrub';

  @override
  String get searchCompareTimeline => 'Compare timeline';

  @override
  String get searchComparingPictures => 'Comparing pictures across the library…';

  @override
  String get searchContinue => 'Continue where you left off';

  @override
  String get searchCopyTimecodes => 'Copy timecodes';

  @override
  String get searchCouldNotAddMarker => 'Could not add the marker.';

  @override
  String get searchCouldNotLoad => 'The search results could not be loaded';

  @override
  String get searchCsv => 'CSV (spreadsheet)';

  @override
  String get searchCustomDuration => 'Custom duration';

  @override
  String get searchCustomizeFilters => 'Customize filters';

  @override
  String get searchCustomizeHint =>
      'Drag a handle to reorder (or ⌥↑ / ⌥↓). The eye shows or hides a filter. Your layout is saved.';

  @override
  String searchDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count days ago', one: '1 day ago');
    return '$_temp0';
  }

  @override
  String get searchDescribeScene => 'Describe a scene, e.g. “goal celebration at night”';

  @override
  String get searchDragOrAltArrows => 'Drag, or ⌥↑ / ⌥↓';

  @override
  String get searchDropAClip => 'Use the paperclip in the search box to search with a clip or picture.';

  @override
  String searchDurAtLeast(String duration) {
    return 'At least $duration';
  }

  @override
  String searchDurAtMost(String duration) {
    return 'At most $duration';
  }

  @override
  String searchDurBetween(String min, String max) {
    return 'Between $min and $max';
  }

  @override
  String get searchDurMaxBeforeMin => 'The maximum must be longer than the minimum';

  @override
  String get searchDurOwnRange => 'Or set your own range';

  @override
  String get searchDurCustom => 'Custom';

  @override
  String get searchExport => 'Export';

  @override
  String get searchFavoritesTab => 'Favorites';

  @override
  String get searchFileFormat => 'File format';

  @override
  String get searchFindByMedia => 'Find by media';

  @override
  String get searchFindByMediaFingerprintTip => 'Find by media: upload a clip to find assets that contain it';

  @override
  String get searchFindByMediaVisualTip =>
      'Find by media: upload an image or short clip to find scenes that look like it';

  @override
  String get searchFindPerson => 'Find a person';

  @override
  String get searchFingerprintMatch => 'Audio/video fingerprint match';

  @override
  String get searchFolders => 'Folders';

  @override
  String get searchGood => 'Good';

  @override
  String get searchHaveAClip => 'Have a clip? Use the paperclip in the search box to find where it is used.';

  @override
  String get searchHeroPlaceholder => 'Search names, tags, markers and metadata';

  @override
  String searchHiddenCount(int count) {
    return '$count hidden';
  }

  @override
  String get searchHiddenFilters => 'Hidden filters';

  @override
  String get searchHideFilter => 'Hide this filter';

  @override
  String searchHideFilterNamed(String name) {
    return 'Hide $name';
  }

  @override
  String get searchHomeAdvanced => 'Advanced search';

  @override
  String get searchHomeAdvancedHint =>
      'Opens straight on the search page: filters beside the results, everything listed newest first until you narrow it.';

  @override
  String get searchHomeClassic => 'Classic';

  @override
  String get searchHomeClassicHint =>
      'A large search box with advanced search, then your folders and saved searches, recent work and new arrivals.';

  @override
  String get searchHomeDesk => 'Desk';

  @override
  String get searchHomeDeskHint =>
      'Three panes like a desktop app: shortcuts and searches, the latest media, and your recent assets.';

  @override
  String get searchHomeFocus => 'Focus';

  @override
  String get searchHomeFocusHint =>
      'A large search box first, with recent and saved searches under it. Clean and quiet.';

  @override
  String get searchHomeNewsroom => 'Newsroom';

  @override
  String get searchHomeNewsroomHint => 'Today\'s numbers and a dense list of the latest ingest, like a rundown.';

  @override
  String searchHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count hours ago', one: '1 hour ago');
    return '$_temp0';
  }

  @override
  String searchInFolder(String folder) {
    return 'in $folder';
  }

  @override
  String get searchInSync => 'in sync';

  @override
  String get searchInTheLibrary => 'In the library';

  @override
  String get searchJustNow => 'just now';

  @override
  String get searchKeepWorking => 'You can keep working; the results stay here.';

  @override
  String get searchLastUpdated => 'Last updated';

  @override
  String get searchLatestInLibrary => 'Latest in the library';

  @override
  String get searchLatestIngest => 'Latest ingest · last 7 days';

  @override
  String get searchLibrary => 'Library';

  @override
  String get searchLibraryEmpty => 'The library is empty';

  @override
  String get searchLibraryEmptyText => 'Upload video, photos, audio or documents, or drop files anywhere on this page.';

  @override
  String get searchLibraryInOut => 'Library in → out';

  @override
  String get searchLibraryPosition => 'Library position';

  @override
  String get searchListeningLooking => 'Listening and looking across the library…';

  @override
  String get searchLoadingMetadata => 'Loading metadata fields…';

  @override
  String get searchLoadingPeople => 'Loading people…';

  @override
  String get searchLogMatch => 'Log match';

  @override
  String get searchLogMatchTip => 'Log the match as a trim on the asset';

  @override
  String get searchLoop => 'Loop';

  @override
  String get searchLoopTip => 'Loop the match (O)';

  @override
  String get searchLowerMinimum => 'Lower the minimum match, or try a longer clip.';

  @override
  String get searchMarkerOrTrimName => 'Marker / trim name';

  @override
  String get searchMatch => 'Match';

  @override
  String searchMatchIOfN(int index, int count) {
    return 'Match $index of $count';
  }

  @override
  String searchMatchLogged(String name) {
    return 'Match logged on “$name”';
  }

  @override
  String searchMatchMarkName(String source) {
    return 'Match: $source';
  }

  @override
  String searchMatchPercent(int percent) {
    return '$percent% match';
  }

  @override
  String get searchMatchedTime => 'Matched time';

  @override
  String get searchMatches => 'Matches';

  @override
  String get searchMatchesInAsset => 'Matches in this asset';

  @override
  String get searchMax => 'Max';

  @override
  String get searchMediaSearchFailed => 'The media search failed';

  @override
  String get searchMediaType => 'Media type';

  @override
  String searchMetadataFailed(String reason) {
    return 'The metadata fields could not be loaded: $reason';
  }

  @override
  String get searchMin => 'Min';

  @override
  String get searchMinimumMatch => 'Minimum match';

  @override
  String get searchMinimumWidth => 'Minimum width';

  @override
  String searchMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count minutes ago', one: '1 minute ago');
    return '$_temp0';
  }

  @override
  String get searchMoveDown => 'Move down';

  @override
  String get searchMoveToTop => 'Move to top';

  @override
  String get searchMoveUp => 'Move up';

  @override
  String searchNAssets(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count assets', one: '1 asset');
    return '$_temp0';
  }

  @override
  String searchNMatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count matches', one: '1 match');
    return '$_temp0';
  }

  @override
  String get searchNameDescriptionFormat => 'Name, description & format';

  @override
  String get searchNeedsAttention => 'Needs attention';

  @override
  String get searchNewArrivals => 'New arrivals';

  @override
  String get searchNewSearch => 'New search';

  @override
  String get searchNextFrameTip => 'Next frame (→)';

  @override
  String get searchNextMatchTip => 'Next match (])';

  @override
  String get searchNoMatches => 'No matches in the library';

  @override
  String get searchNoMetadataYet =>
      'This project has no metadata fields yet. When an administrator adds metadata groups (Manage → Metadata), each group appears here as a filter.';

  @override
  String searchNoTypeYet(String type) {
    return 'No $type yet.';
  }

  @override
  String get searchNobodyRecognised => 'Nobody recognised yet. Analyse clips from their People tab.';

  @override
  String get searchNothingHereYet => 'Nothing here yet.';

  @override
  String get searchNothingIngested => 'Nothing was ingested in the last 7 days.';

  @override
  String get searchNothingMatches => 'Nothing matches this search';

  @override
  String get searchNothingSearchedYet => 'Nothing searched yet';

  @override
  String get searchOffset => 'Offset';

  @override
  String get searchOmniboxPlaceholder => 'Search video, photos, audio, markers';

  @override
  String get searchOpen => 'Open';

  @override
  String get searchOpenAsSearch => 'Open as search';

  @override
  String get searchOpenAtMoment => 'Open the asset at this moment';

  @override
  String get searchOpenLibrary => 'Open library';

  @override
  String get searchOpenedHint => 'Assets you open appear here.';

  @override
  String searchOpenedWhen(String when) {
    return 'Opened $when';
  }

  @override
  String get searchPause => 'Pause';

  @override
  String get searchPauseBothTip => 'Pause both (Space)';

  @override
  String get searchPeopleOnScreen => 'People on screen';

  @override
  String get searchPhotos => 'Photos';

  @override
  String get searchPhotosToday => 'Photos today';

  @override
  String get searchPinAFolder => 'Pin a folder';

  @override
  String get searchPinFolder => 'Pin folder';

  @override
  String get searchPinFolderTitle => 'Pin a folder to the start page';

  @override
  String get searchPinFoldersHint =>
      'Pin the folders you use most to keep them first: use the pin, or right-click any folder in the Library.';

  @override
  String get searchPinToStart => 'Pin to the start page';

  @override
  String get searchPlayBoth => 'Play both';

  @override
  String get searchPlayBothTip => 'Play both from the match (Space)';

  @override
  String get searchPrevFrameTip => 'Previous frame (←)';

  @override
  String get searchPrevMatchTip => 'Previous match ([)';

  @override
  String get searchRecent => 'Recent';

  @override
  String get searchRecentSearches => 'Recent searches';

  @override
  String get searchRecentlyOpened => 'Recently opened';

  @override
  String get searchRemoveAFilter => 'Remove a filter or two — every filter must match.';

  @override
  String searchRemoveFilterNamed(String name) {
    return 'Remove filter $name';
  }

  @override
  String searchRemoveRecent(String search) {
    return 'Remove “$search” from recent searches';
  }

  @override
  String get searchReorderFiltersTip => 'Reorder, hide or show filters';

  @override
  String get searchResetLayout => 'Reset layout';

  @override
  String get searchSaidInClip => 'Said in the clip';

  @override
  String get searchSaidInClipExample => 'e.g. welcome back, city hall';

  @override
  String get searchSaveFromResults => 'Save a search from the results to keep it here.';

  @override
  String get searchSaveSearch => 'Save search';

  @override
  String get searchSaveSearchExample => 'e.g. UHD drone shots this month';

  @override
  String get searchSaved => 'Search saved.';

  @override
  String get searchSavedHint =>
      'Run a search and choose Save search above the results. It then waits here, one click away.';

  @override
  String get searchSavedSearches => 'Saved searches';

  @override
  String get searchSavedText => 'Find it on the start page and in the search box.';

  @override
  String searchScenesLike(String name) {
    return 'Scenes that look like “$name”';
  }

  @override
  String get searchScopeTip => 'Searching this folder — click to search everywhere';

  @override
  String get searchSearchedWith => 'Searched with';

  @override
  String searchSearchingProject(String project) {
    return 'Searching $project';
  }

  @override
  String searchSectionOptions(String name) {
    return '$name options';
  }

  @override
  String get searchSeeAll => 'See all';

  @override
  String searchSeeAllType(String type) {
    return 'See all $type';
  }

  @override
  String searchShowAllN(int count) {
    return 'Show all $count';
  }

  @override
  String get searchShowFewer => 'Show fewer';

  @override
  String searchShowFilter(String name) {
    return 'Show $name';
  }

  @override
  String get searchShowInFolder => 'Show in folder';

  @override
  String get searchSimilarity => 'Similarity';

  @override
  String get searchSort => 'Sort';

  @override
  String get searchSortBestMatch => 'Best match';

  @override
  String get searchSortLargest => 'Largest file first';

  @override
  String get searchSortLongest => 'Longest first';

  @override
  String get searchSortNameAz => 'Name A–Z';

  @override
  String get searchSortNameZa => 'Name Z–A';

  @override
  String get searchSortNewest => 'Newest first';

  @override
  String get searchSortOldest => 'Oldest first';

  @override
  String get searchSortShortest => 'Shortest first';

  @override
  String get searchSource => 'Source';

  @override
  String get searchSourceIn => 'Source in';

  @override
  String get searchSourcePosition => 'Source position';

  @override
  String get searchSourceWord => 'source';

  @override
  String get searchStarHint => 'Star an asset (press S, or use its menu) to keep it here.';

  @override
  String get searchStarred => 'Starred';

  @override
  String get searchStartPageLayout => 'Start page layout';

  @override
  String get searchStartTyping => 'Start typing';

  @override
  String get searchStartTypingText =>
      'Type in the search box above, pick a media type, or add filters. Press / from anywhere to start typing.';

  @override
  String get searchStrong => 'Strong';

  @override
  String get searchStrongMatches => 'Strong matches';

  @override
  String get searchTagsAndMarkers => 'Tags & markers';

  @override
  String get searchTextMatchesNamesTip =>
      'With filters active, the search text is matched against asset names. Use tag:, marker: or desc: to search other fields, or remove the filters to search everything.';

  @override
  String get searchTheMediaLibrary => 'Search the media library';

  @override
  String get searchThisFolder => 'This folder';

  @override
  String get searchTimecodesCopied => 'Timecodes copied';

  @override
  String get searchTodaysDesk => 'Today\'s desk';

  @override
  String get searchTryAnotherPicture => 'Try another picture or a clearer frame.';

  @override
  String get searchUnitH => 'h';

  @override
  String get searchUnitHours => 'hours';

  @override
  String get searchUnitMin => 'min';

  @override
  String get searchUnitMinutes => 'minutes';

  @override
  String get searchUnitS => 's';

  @override
  String get searchUnitSeconds => 'seconds';

  @override
  String get searchUnpin => 'Unpin';

  @override
  String get searchUploadFiles => 'Upload files';

  @override
  String get searchUploadingClip => 'Uploading the clip…';

  @override
  String get searchUserName => 'User name';

  @override
  String get searchVideoToday => 'Video today';

  @override
  String get searchVideoWithoutProxy => 'Video without a proxy';

  @override
  String get searchVisualOnTip => 'Visual search is on: describe what is in the picture';

  @override
  String get searchVisualSimilarity => 'Visual similarity (vector search)';

  @override
  String get searchVisualTip => 'Visual search: find scenes by describing them';

  @override
  String get searchWeak => 'Weak';

  @override
  String get searchWhatLookingFor => 'What are you looking for?';

  @override
  String get searchWordsOnScreen => 'Words on screen';

  @override
  String get searchWordsOnScreenExample => 'e.g. breaking, platform 9';

  @override
  String get searchYourSearchesHere => 'Your searches appear here.';

  @override
  String get searchZoom => 'Zoom';

  @override
  String get searchZoomOutTip => 'Show the whole clip (Z)';

  @override
  String get searchZoomTip => 'Zoom the library track to the match (Z)';

  @override
  String get pgLoading => 'Loading…';

  @override
  String get pgNotPermitted => 'Not permitted';

  @override
  String pgNotPermittedBody(Object what) {
    return 'Your account cannot view $what. Ask an administrator for the required permission.';
  }

  @override
  String pgCouldNotLoad(Object what) {
    return 'Could not load $what';
  }

  @override
  String get pgGridFilterRows => 'Filter rows';

  @override
  String pgGridRowCount(Object n) {
    return '$n rows';
  }

  @override
  String pgGridRowsOf(Object shown, Object total) {
    return '$shown of $total';
  }

  @override
  String pgGridSelected(Object n) {
    return '$n selected';
  }

  @override
  String get pgGridColumns => 'Columns';

  @override
  String get pgGridColumnsTip => 'Show, hide and order columns';

  @override
  String get pgGridCsv => 'CSV';

  @override
  String get pgGridCsvTip => 'Export the visible columns as CSV';

  @override
  String get pgGridNothing => 'Nothing to show';

  @override
  String get pgGridSortAsc => 'Sort ascending';

  @override
  String get pgGridSortDesc => 'Sort descending';

  @override
  String get pgGridClearSort => 'Clear sort';

  @override
  String get pgGridMoveLeft => 'Move left';

  @override
  String get pgGridMoveRight => 'Move right';

  @override
  String pgGridHide(Object column) {
    return 'Hide $column';
  }

  @override
  String get pgGridShowColumns => 'Show columns';

  @override
  String get pgGridArrange => 'Arrange columns';

  @override
  String get pgGridReset => 'Reset columns';

  @override
  String get pgGridExport => 'Export CSV';

  @override
  String get pgGridCopy => 'Copy';

  @override
  String get pgGridCopyCell => 'Copy cell';

  @override
  String get pgGridCopyRow => 'Copy row';

  @override
  String pgGridCopyRows(Object n) {
    return 'Copy $n rows';
  }

  @override
  String get pgGridTable => 'Table';

  @override
  String get pgGridResetDefault => 'Reset to default';

  @override
  String get pgGridDone => 'Done';

  @override
  String get pgGridHeaderTip => 'Click to sort · right-click for columns';

  @override
  String pgTypeToConfirm(Object word) {
    return 'Type $word to confirm';
  }

  @override
  String get pgUploadTitle => 'Upload files';

  @override
  String get pgUploadDestination => 'Destination';

  @override
  String get pgUploadDrop => 'Drop files or folders here';

  @override
  String get pgUploadReading => 'Reading folder…';

  @override
  String get pgUploadChooseFiles => 'Choose files';

  @override
  String get pgUploadChooseFolder => 'Choose folder';

  @override
  String get pgUploadHint => 'Video, photos, audio, documents and caption files · resumable 10 MB chunks';

  @override
  String pgUploadKeepStructure(Object m) {
    return 'Keep the folder structure ($m folders)';
  }

  @override
  String get pgUploadReused => 'Existing folders with the same name are reused';

  @override
  String pgUploadAllInto(Object folder) {
    return 'All files go into $folder';
  }

  @override
  String get pgUploadTheDestination => 'the destination';

  @override
  String pgUploadFilesCount(Object n) {
    return '$n files';
  }

  @override
  String pgUploadRemoveFolder(Object name) {
    return 'Remove folder $name';
  }

  @override
  String pgUploadRemove(Object name) {
    return 'Remove $name';
  }

  @override
  String pgUploadMore(Object n) {
    return '… and $n more files';
  }

  @override
  String pgUploadSummaryFolders(Object n, Object m, Object size) {
    return '$n files in $m folders · $size';
  }

  @override
  String pgUploadSummary(Object n, Object size) {
    return '$n files · $size';
  }

  @override
  String get pgUploadNoFiles => 'No files chosen';

  @override
  String get pgUploadTo => 'to';

  @override
  String get pgUploadStart => 'Start upload';

  @override
  String get pgUploadChooseDestination => 'Choose a destination folder';

  @override
  String get pgUploadAddFirst => 'Add files first';

  @override
  String get pgUploadCreatingFolders => 'Creating folders…';

  @override
  String pgUploadCreatingFoldersN(Object done, Object all) {
    return 'Creating folders $done / $all';
  }

  @override
  String pgUploadStarted(Object n) {
    return 'Uploading $n files';
  }

  @override
  String pgUploadStartedTo(Object folder) {
    return 'to $folder';
  }

  @override
  String pgUploadStartedToFolders(Object folder, Object m) {
    return 'to $folder, in $m folders';
  }

  @override
  String get pgUploadShow => 'Show';

  @override
  String get pgUploadNotStarted => 'Upload not started';

  @override
  String get pgUpWaiting => 'Waiting…';

  @override
  String get pgUpPreparing => 'Checking for duplicates…';

  @override
  String pgUpPercentLeft(Object p, Object left) {
    return '$p% · $left left';
  }

  @override
  String pgUpPausedAt(Object p) {
    return 'Paused at $p%';
  }

  @override
  String get pgUpUploaded => 'Uploaded';

  @override
  String get pgUpFailed => 'Failed';

  @override
  String get pgUpCancelled => 'Cancelled';

  @override
  String get pgUpCheckingFile => 'Checking file…';

  @override
  String get pgUpUploadingOne => 'Uploading 1 file';

  @override
  String pgUpUploadingN(Object n) {
    return 'Uploading $n files';
  }

  @override
  String get pgUpFailedOne => '1 upload failed';

  @override
  String pgUpFailedN(Object n) {
    return '$n uploads failed';
  }

  @override
  String get pgUpCompleteOne => '1 upload complete';

  @override
  String pgUpCompleteN(Object n) {
    return '$n uploads complete';
  }

  @override
  String get pgUpShowList => 'Show the uploads';

  @override
  String get pgUpHideList => 'Hide the list';

  @override
  String get pgUpHideContinue => 'Hide (uploads continue)';

  @override
  String get pgUpClose => 'Close';

  @override
  String get pgUpViewAll => 'View all uploads';

  @override
  String get pgUpClearFinished => 'Clear finished';

  @override
  String get pgUpPause => 'Pause';

  @override
  String get pgUpResume => 'Resume';

  @override
  String get pgUpRetry => 'Retry';

  @override
  String get pgUpCancel => 'Cancel';

  @override
  String get pgUpRemoveFromList => 'Remove from the list';

  @override
  String pgUpOpenFolder(Object folder) {
    return 'Open $folder';
  }

  @override
  String get pgUpHereOne => 'Uploading 1 file here';

  @override
  String pgUpHereN(Object n) {
    return 'Uploading $n files here';
  }

  @override
  String get pgUpAll => 'All uploads';

  @override
  String get pgUpShowFewer => 'Show fewer';

  @override
  String pgUpShowAll(Object n) {
    return 'Show all $n';
  }

  @override
  String pgUpSeconds(Object n) {
    return '$n s';
  }

  @override
  String pgUpMinutes(Object n) {
    return '$n min';
  }

  @override
  String pgUpHours(Object h, Object m) {
    return '$h h $m min';
  }

  @override
  String get pgUploadsTitle => 'Uploads';

  @override
  String pgUploadsUploadingN(Object n) {
    return 'Uploading $n';
  }

  @override
  String get pgUploadsKeepOpen =>
      'Keep the app open until uploads finish. Paused and failed uploads resume from the last completed part.';

  @override
  String get pgUploadsEmptyTitle => 'No uploads in this session';

  @override
  String get pgUploadsEmptyBody => 'Drop files anywhere in the app, or use the Upload button.';

  @override
  String get pgColFile => 'File';

  @override
  String get pgColStatus => 'Status';

  @override
  String get pgColProgress => 'Progress';

  @override
  String get pgColSize => 'Size';

  @override
  String get pgColSpeed => 'Speed';

  @override
  String get pgColDestination => 'Destination';

  @override
  String get pgColStarted => 'Started';

  @override
  String get pgColDetails => 'Details';

  @override
  String get pgStQueued => 'Queued';

  @override
  String get pgStChecking => 'Checking';

  @override
  String get pgStUploading => 'Uploading';

  @override
  String get pgStPaused => 'Paused';

  @override
  String get pgStCheckingFile => 'Checking file';

  @override
  String get pgStDone => 'Done';

  @override
  String get pgStFailed => 'Failed';

  @override
  String get pgStCancelled => 'Cancelled';

  @override
  String get pgUpResumeRetry => 'Resume / retry';

  @override
  String get pgUpAnyway => 'Upload anyway';

  @override
  String get pgUpRemoveList => 'Remove from list';

  @override
  String get pgDownloadsTitle => 'Downloads';

  @override
  String get pgMfaSetupTitle => 'Set up an authenticator';

  @override
  String get pgMfaApproveTitle => 'Approve permanent deletion';

  @override
  String pgMfaDescription(Object n) {
    return 'Permanently deleting $n items cannot be undone. Approve it with a code from your authenticator app.';
  }

  @override
  String get pgMfaConfirmSetup => 'Confirm setup';

  @override
  String get pgMfaDeletePermanently => 'Delete permanently';

  @override
  String get pgMfaTryAgain => 'Try again';

  @override
  String get pgMfaChecking => 'Checking your authenticator…';

  @override
  String get pgMfaScan =>
      'Scan this code in your authenticator app, or enter the setup key, then type the six-digit code it shows.';

  @override
  String get pgMfaQrLabel => 'Authenticator setup QR code';

  @override
  String get pgMfaCopyKey => 'Copy setup key';

  @override
  String get pgMfaCode => 'Authenticator code';

  @override
  String pgMfaNextCode(Object s) {
    return 'Next code in $s s';
  }

  @override
  String get pgMfaWaitNext => 'Wait for the next authenticator code. The previous code has already been used.';

  @override
  String get pgMfaSixDigits => 'Enter the six-digit authenticator code.';

  @override
  String get pgRecycleTitle => 'Recycle bin';

  @override
  String get pgRecycleRestore => 'Restore';

  @override
  String get pgRecycleDeletePermanently => 'Delete permanently';

  @override
  String get pgRecycleWhat => 'the recycle bin';

  @override
  String get pgRecycleEmpty => 'The recycle bin is empty';

  @override
  String pgRecycleRestored(Object n) {
    return '$n items restored';
  }

  @override
  String pgRecycleDeleted(Object n) {
    return '$n items deleted permanently';
  }

  @override
  String get pgRecycleCouldNotRestore => 'Could not restore';

  @override
  String get pgRecycleCouldNotDelete => 'Could not delete';

  @override
  String pgRecycleAskTitle(Object n) {
    return 'Delete $n items permanently?';
  }

  @override
  String get pgRecycleAskBody => 'This cannot be undone. The files are removed from storage.';

  @override
  String get pgColName => 'Name';

  @override
  String get pgColType => 'Type';

  @override
  String get pgColDeleted => 'Deleted';

  @override
  String get pgColBy => 'By';

  @override
  String get pgTypeVideo => 'Video';

  @override
  String get pgTypeImage => 'Image';

  @override
  String get pgTypeAudio => 'Audio';

  @override
  String get pgTypeDocument => 'Document';

  @override
  String get pgTypeGraphics => 'Graphics';

  @override
  String get pgTypeSubtitle => 'Subtitle';

  @override
  String get pgTypeCaptions => 'Captions';

  @override
  String get pgTypeFile => 'File';

  @override
  String get pgTypeFolder => 'Folder';

  @override
  String get pgFrom => 'From';

  @override
  String get pgTo => 'To';

  @override
  String pgLastSpan(Object span) {
    return 'Last $span';
  }

  @override
  String get pgSpan1h => '1 h';

  @override
  String get pgSpan24h => '24 h';

  @override
  String get pgSpan7d => '7 days';

  @override
  String get pgSpan30d => '30 days';

  @override
  String pgUpdatedAt(Object time) {
    return 'Updated $time';
  }

  @override
  String get pgAll => 'All';

  @override
  String pgPageRange(Object from, Object to, Object total) {
    return '$from–$to of $total';
  }

  @override
  String pgPageOf(Object page, Object pages) {
    return '· page $page/$pages';
  }

  @override
  String get pgFirstPage => 'First page';

  @override
  String get pgPrevPage => 'Previous page';

  @override
  String get pgNextPage => 'Next page';

  @override
  String get pgLastPage => 'Last page';

  @override
  String get pgActivityTitle => 'Activity';

  @override
  String get pgTabProcessing => 'Processing';

  @override
  String get pgTabExports => 'Exports';

  @override
  String get pgTabHistory => 'History';

  @override
  String get pgTabDevice => 'On this device';

  @override
  String get pgJobsInProgress => 'In progress';

  @override
  String get pgJobsCompleted => 'Completed';

  @override
  String get pgJobRunning => 'Running';

  @override
  String get pgJobQueued => 'Queued';

  @override
  String get pgJobDone => 'Done';

  @override
  String get pgJobFailed => 'Failed';

  @override
  String get pgJobPaused => 'Paused';

  @override
  String get pgJobFilter => 'File, job or server';

  @override
  String pgJobsSelected(Object n) {
    return '$n selected';
  }

  @override
  String get pgSelectJobsFirst => 'Select jobs first';

  @override
  String get pgSelectFailedFirst => 'Select failed jobs first';

  @override
  String get pgJobPause => 'Pause';

  @override
  String get pgJobResume => 'Resume';

  @override
  String get pgJobRetry => 'Retry';

  @override
  String get pgJobRunAgain => 'Run again';

  @override
  String get pgJobCopyFile => 'Copy file name';

  @override
  String pgJobsResumed(Object n) {
    return '$n jobs resumed';
  }

  @override
  String pgJobsPaused(Object n) {
    return '$n jobs paused';
  }

  @override
  String get pgJobsChangeFailed => 'Could not change the jobs';

  @override
  String pgJobsQueuedAgain(Object n) {
    return '$n jobs queued again';
  }

  @override
  String pgJobsRetryFailed(Object n) {
    return '$n jobs could not be retried';
  }

  @override
  String get pgJobsNoMatch => 'No jobs match these filters';

  @override
  String get pgJobsNothingRunning => 'Nothing is processing right now';

  @override
  String get pgJobsNoneCompleted => 'No completed jobs in this period';

  @override
  String pgJobsCount(Object n) {
    return '$n jobs';
  }

  @override
  String get pgJobsWhat => 'the job list';

  @override
  String get pgColJob => 'Job';

  @override
  String get pgColServer => 'Server';

  @override
  String get pgColCreated => 'Created';

  @override
  String get pgColElapsed => 'Elapsed';

  @override
  String get pgColResult => 'Result';

  @override
  String get pgColPriority => 'Priority';

  @override
  String get pgColActivity => 'Activity';

  @override
  String get pgColUser => 'User';

  @override
  String get pgColReference => 'Reference';

  @override
  String get pgColTime => 'Time';

  @override
  String get pgColExport => 'Export';

  @override
  String get pgHistAllActions => 'All actions';

  @override
  String get pgHistAllResults => 'All results';

  @override
  String get pgHistSucceeded => 'Succeeded';

  @override
  String get pgHistFailed => 'Failed';

  @override
  String get pgHistFilter => 'User, object or details';

  @override
  String get pgHistOpenAsset => 'Open asset';

  @override
  String get pgHistCopyDetails => 'Copy details';

  @override
  String get pgHistEmpty => 'No activity in this period';

  @override
  String get pgHistEmptyBody => 'Widen the date range or clear the filters.';

  @override
  String get pgHistWhat => 'the activity log';

  @override
  String get pgExpQueued => 'Queued';

  @override
  String get pgExpReading => 'Reading source';

  @override
  String get pgExpRendering => 'Rendering';

  @override
  String get pgExpSaving => 'Saving';

  @override
  String get pgExpReady => 'Ready';

  @override
  String get pgExpFailed => 'Failed';

  @override
  String get pgExpExpired => 'Expired';

  @override
  String get pgExpNewAsset => 'New asset';

  @override
  String get pgExpFile => 'File download';

  @override
  String get pgExpDownload => 'Download';

  @override
  String get pgExpOpenAsset => 'Open the new asset';

  @override
  String get pgExpRefresh => 'Refresh status';

  @override
  String get pgExpRemove => 'Remove from list';

  @override
  String get pgExpEmpty => 'No exports in this session';

  @override
  String get pgExpEmptyBody => 'Exports of trims and markers appear here while they render.';

  @override
  String get pgPriorityHigh => 'High';

  @override
  String get pgPriorityNormal => 'Normal';

  @override
  String get pgPriorityLow => 'Low';

  @override
  String get pgPriorityManual => 'Manual';

  @override
  String get pgLicInvalid => 'Invalid';

  @override
  String get pgLicInvalidSummary => 'We couldn’t validate this license.';

  @override
  String get pgLicSuspended => 'Suspended';

  @override
  String get pgLicRevoked => 'Revoked';

  @override
  String get pgLicSuspendedSummary => 'Your project license is suspended.';

  @override
  String get pgLicRevokedSummary => 'Your project license is revoked.';

  @override
  String get pgLicInactive => 'Inactive';

  @override
  String get pgLicInactiveSummary => 'No active project license.';

  @override
  String get pgLicExpired => 'Expired';

  @override
  String get pgLicTrialEnded => 'Your free trial has ended.';

  @override
  String get pgLicExpiredSummary => 'Your project license has expired.';

  @override
  String get pgLicUnknown => 'Status unavailable';

  @override
  String get pgLicUnknownSummary => 'License status needs to be checked.';

  @override
  String get pgLicExpiring => 'Expiring soon';

  @override
  String pgLicTrialEndsIn(Object when) {
    return 'Your free trial ends $when.';
  }

  @override
  String pgLicExpiresIn(Object when) {
    return 'Your project license expires $when.';
  }

  @override
  String get pgLicLessThanDay => 'in less than a day';

  @override
  String pgLicInDays(Object n) {
    return 'in $n days';
  }

  @override
  String get pgLicActive => 'Active';

  @override
  String get pgLicTrialActive => 'Your free trial is active.';

  @override
  String get pgLicActiveSummary => 'Your project license is active.';

  @override
  String get pgLicGuideOwnerActive => 'Your project owner manages this license.';

  @override
  String get pgLicGuideContactOwner => 'Contact your project owner for help.';

  @override
  String get pgLicGuidePurchase => 'Purchase a license in EMS Store, then check for updates below.';

  @override
  String get pgLicGuideRenew => 'Renew in EMS Store, then check for your renewed license below.';

  @override
  String get pgLicGuideSync => 'Synchronize to check the latest license status.';

  @override
  String get pgLicGuideReview => 'Review your license in EMS Store or contact your administrator.';

  @override
  String get pgLicGuideAfter => 'After purchasing or renewing, check for updates to apply your license.';

  @override
  String get pgLicFreeTrial => 'Free trial';

  @override
  String get pgLicProjectLicense => 'Project license';

  @override
  String get pgLicCurrentPlan => 'Current plan';

  @override
  String get pgLicDayLeft => 'day left';

  @override
  String get pgLicDaysLeft => 'days left';

  @override
  String pgLicTrialEnds(Object date) {
    return 'Trial ends $date';
  }

  @override
  String pgLicValidUntil(Object date) {
    return 'Valid until $date';
  }

  @override
  String get pgLicNoEndDate => 'No end date';

  @override
  String get pgLicChoosePlan => 'Choose a plan';

  @override
  String get pgLicUpgrade => 'Upgrade';

  @override
  String get pgLicManageSubscription => 'Manage subscription';

  @override
  String get pgLicSyncFailedBanner =>
      'The last synchronization was unsuccessful. Your current license information is shown above.';

  @override
  String get pgLicDetails => 'License details';

  @override
  String get pgLicTrialEndsLabel => 'Trial ends';

  @override
  String get pgLicExpires => 'Expires';

  @override
  String get pgLicLastSynced => 'Last synchronized';

  @override
  String get pgLicAccount => 'License account';

  @override
  String get pgLicConnected => 'Connected';

  @override
  String get pgLicNotConnected => 'Not connected';

  @override
  String get pgLicLicense => 'License';

  @override
  String get pgLicAfterPurchase =>
      'After purchasing or renewing a license, check for updates to apply it to this project.';

  @override
  String get pgLicCheckRenewed => 'Check for renewed license';

  @override
  String get pgLicSynchronize => 'Synchronize';

  @override
  String get pgLicReconnect => 'Reconnect EMS Store / License Manager';

  @override
  String get pgLicConnect => 'Connect EMS Store / License Manager';

  @override
  String get pgLicOwnerOnly => 'Only the project owner can renew or synchronize the license.';

  @override
  String get pgLicLoading => 'Loading your plan…';

  @override
  String get pgLicWhat => 'the project license';

  @override
  String get pgLicChecked => 'Checked for a renewed license';

  @override
  String get pgLicSynced => 'License synchronized';

  @override
  String get pgLicUpdateFailed => 'Could not update the license';

  @override
  String get pgUsageLoading => 'Loading usage…';

  @override
  String get pgUsageWhat => 'the project usage';

  @override
  String get pgUsageStorage => 'Storage';

  @override
  String pgUsageOf(Object total) {
    return 'of $total';
  }

  @override
  String get pgUsageNoLimit => '· no limit';

  @override
  String get pgUsageUnlimited => 'Unlimited storage';

  @override
  String pgUsageAvailable(Object size) {
    return '$size available';
  }

  @override
  String pgUsageReserved(Object size) {
    return '$size reserved for uploads in progress';
  }

  @override
  String get pgUsageUploadsPaused => 'Uploads are paused: storage or license limit reached.';

  @override
  String get pgUsageMembers => 'Members';

  @override
  String pgUsageOfSeats(Object total) {
    return 'of $total seats';
  }

  @override
  String get pgUsageUnlimitedSeats => '· unlimited seats';

  @override
  String pgUsageActivePending(Object a, Object p) {
    return '$a active · $p pending invitations';
  }

  @override
  String get pgUsageSeatLimit => 'Seat limit reached: new invitations are paused.';

  @override
  String get pgMemInvite => 'Invite member';

  @override
  String get pgMemChangeFailed => 'The change was not saved';

  @override
  String get pgMemMailFailed =>
      'Invitation created, but the email could not be delivered. Copy the invitation link or check your mail settings.';

  @override
  String get pgMemUpdatedResent => 'Invitation updated and resent.';

  @override
  String get pgMemSent => 'Invitation sent.';

  @override
  String get pgMemLinkCopied => 'Invitation link copied';

  @override
  String get pgMemOwnerFixed => 'The owner cannot be changed';

  @override
  String get pgMemMakeUser => 'Make User';

  @override
  String get pgMemMakeAdmin => 'Make Admin';

  @override
  String get pgMemChangeRoleTitle => 'Change member role?';

  @override
  String pgMemChangeRoleBody(Object who, Object role) {
    return '$who will become $role in this project.';
  }

  @override
  String get pgMemChangeRole => 'Change role';

  @override
  String get pgMemRoleChanged => 'Role changed';

  @override
  String get pgMemRemove => 'Remove member';

  @override
  String get pgMemRemoveTitle => 'Remove member?';

  @override
  String pgMemRemoveBody(Object who) {
    return '$who will lose access to this project.';
  }

  @override
  String get pgMemRemoveConfirm => 'Remove';

  @override
  String get pgMemRemoved => 'Member removed';

  @override
  String get pgMemResend => 'Resend invitation';

  @override
  String get pgMemCopyLink => 'Copy invitation link';

  @override
  String get pgMemCancelInvite => 'Cancel invitation';

  @override
  String get pgMemCancelTitle => 'Cancel invitation?';

  @override
  String pgMemCancelBody(Object who) {
    return '$who will no longer be able to use this invitation.';
  }

  @override
  String get pgMemCancelled => 'Invitation cancelled';

  @override
  String pgMemManage(Object who) {
    return 'Manage $who';
  }

  @override
  String pgMemManageInvite(Object who) {
    return 'Manage invitation for $who';
  }

  @override
  String get pgMemColMember => 'Member';

  @override
  String get pgMemColRole => 'Role';

  @override
  String get pgMemColAccount => 'Account';

  @override
  String get pgMemColEmail => 'Email';

  @override
  String get pgMemColExpires => 'Expires';

  @override
  String get pgMemMembers => 'Members';

  @override
  String get pgMemInvitations => 'Invitations';

  @override
  String get pgMemSearch => 'Search by name or email';

  @override
  String get pgMemRefresh => 'Refresh members';

  @override
  String get pgMemWhat => 'the project members';

  @override
  String get pgMemNoMatch => 'No matching results';

  @override
  String get pgMemNoMatchBody => 'Try a different name or email.';

  @override
  String get pgMemNoMatchEmail => 'Try a different email.';

  @override
  String get pgMemNone => 'No members to show';

  @override
  String get pgMemStart => 'Invite someone to start collaborating.';

  @override
  String get pgMemNoInvites => 'No invitations yet';

  @override
  String get pgMemDismiss => 'Dismiss';

  @override
  String get pgMemInviteTitle => 'Invite a member';

  @override
  String get pgMemInviteDesc => 'They’ll receive a secure link to join this project. Invitations expire after 7 days.';

  @override
  String get pgMemSending => 'Sending…';

  @override
  String get pgMemSend => 'Send invitation';

  @override
  String get pgMemEmailAddress => 'Email address';

  @override
  String get pgMemProjectRole => 'Project role';

  @override
  String get pgMemAdminHint => 'Administrators can manage project members and settings.';

  @override
  String get pgMemUserHint => 'Members work with media according to their project permissions.';

  @override
  String get pgMemRoleUser => 'User';

  @override
  String get pgMemRoleAdmin => 'Admin';

  @override
  String get pgMemRoleOwner => 'Owner';

  @override
  String get pgMemPending => 'Pending';

  @override
  String get pgMemExpired => 'Expired';

  @override
  String get pgMailTitle => 'Send invitations from your own mail server';

  @override
  String get pgMailBody =>
      'Optional. Invitations are sent for you; set this only if they must come from your organisation\'s address.';

  @override
  String get pgMailHost => 'SMTP host';

  @override
  String get pgMailPort => 'Port';

  @override
  String get pgMailSender => 'Sender email';

  @override
  String get pgMailPassword => 'SMTP password';

  @override
  String get pgMailPasswordHint => 'The stored password is never displayed.';

  @override
  String get pgMailSaving => 'Saving…';

  @override
  String get pgMailSave => 'Save mail settings';

  @override
  String get pgMailStored => 'A password is stored.';

  @override
  String get pgMailNotStored => 'No password is stored.';

  @override
  String get pgMailSaved => 'Mail settings saved';

  @override
  String get pgMailFailed => 'Could not save the mail settings';

  @override
  String get pgMemOnlyAdmins => 'Only project owners and administrators can manage members';

  @override
  String get pgSettings => 'Settings';

  @override
  String get pgSettingsSections => 'Settings sections';

  @override
  String get pgSecPlan => 'Plan & billing';

  @override
  String get pgSecPlanDesc => 'Your plan, what it includes, and how much of it is in use.';

  @override
  String get pgSecPreferences => 'Preferences';

  @override
  String get pgSecPreferencesDesc => 'How Easy MAM looks and behaves on this device.';

  @override
  String get pgSecMembers => 'Members';

  @override
  String get pgSecMembersDesc => 'Invite your team and manage access to this project.';

  @override
  String get pgSecLibraryDesc => 'Folders and Photos the library on this device watches.';

  @override
  String get pgSecAnalysisDesc => 'How videos are described and searched on this device.';

  @override
  String get pgSecStorageDesc => 'Space the app uses on this device.';

  @override
  String get pgSecAdvancedDesc => 'Options for developers.';

  @override
  String get pgSecAboutDesc => 'Easy MAM version, deployment and legal policies.';

  @override
  String get pgManageProject => 'Manage project';

  @override
  String get pgAppearance => 'Appearance';

  @override
  String get pgTheme => 'Theme';

  @override
  String get pgSecurityTitle => 'Authenticator approval';

  @override
  String get pgSecurityBody =>
      'Permanently deleting from the Recycle Bin is approved with a six-digit code from an authenticator app (Google Authenticator, Microsoft Authenticator, 1Password …).';

  @override
  String get pgSecurityChecking => 'Checking…';

  @override
  String get pgSecurityOn => 'On';

  @override
  String get pgSecurityOff => 'Off';

  @override
  String pgSecuritySetUpOn(Object date) {
    return 'Set up $date';
  }

  @override
  String get pgSecuritySetUp => 'Set up';

  @override
  String get pgSecurityFirstTime => 'You set it up the first time you permanently delete something.';

  @override
  String get pgSecurityTurnOff => 'Turn off';

  @override
  String get pgSecurityCurrentCode => 'Current authenticator code';

  @override
  String get pgSecurityTurnedOff => 'Authenticator turned off';

  @override
  String get pgConnection => 'Connection';

  @override
  String get pgConnDeployment => 'Deployment';

  @override
  String get pgConnApi => 'API';

  @override
  String get pgConnProject => 'Project';

  @override
  String get pgConnSignedInAs => 'Signed in as';

  @override
  String get pgConnRole => 'Role';

  @override
  String get pgConnVersion => 'Version';

  @override
  String get pgSearchSettings => 'Search settings';

  @override
  String get pgMgOnlyAdmins => 'Only project administrators can manage the project';

  @override
  String get pgMgBack => 'Back to search';

  @override
  String get pgMgOverview => 'Overview';

  @override
  String get pgMgOverviewDesc => 'Library, jobs, servers and storage at a glance.';

  @override
  String get pgMgPeople => 'People & access';

  @override
  String get pgMgUsers => 'Users';

  @override
  String get pgMgUsersDesc => 'Who can sign in to this project.';

  @override
  String get pgMgGroups => 'Groups';

  @override
  String get pgMgGroupsDesc => 'Teams that share the same access.';

  @override
  String get pgMgPermissions => 'Permissions';

  @override
  String get pgMgPermissionsDesc => 'What users and groups may do across the project.';

  @override
  String get pgMgContent => 'Content';

  @override
  String get pgMgMetadata => 'Metadata';

  @override
  String get pgMgMetadataDesc => 'Fields people fill in on assets, and the groups that show them.';

  @override
  String get pgMgFormats => 'Formats';

  @override
  String get pgMgFormatsDesc => 'File types the project accepts and how each is processed.';

  @override
  String get pgMgTranscode => 'Transcode presets';

  @override
  String get pgMgTranscodeDesc => 'Output formats for transcoding and exports.';

  @override
  String get pgMgSocial => 'Social accounts';

  @override
  String get pgMgSocialDesc => 'YouTube, Instagram, Facebook, LinkedIn and TikTok accounts videos are published to.';

  @override
  String get pgMgShares => 'Shared links';

  @override
  String get pgMgSharesDesc => 'Public links to assets and folders: who can open them, and until when.';

  @override
  String get pgRsFilter => 'Filter';

  @override
  String pgRsFilterWhat(Object what) {
    return 'Filter $what';
  }

  @override
  String pgRsNew(Object what) {
    return 'New $what';
  }

  @override
  String get pgRsEdit => 'Edit';

  @override
  String pgRsEditName(Object name) {
    return 'Edit $name';
  }

  @override
  String get pgRsDuplicate => 'Duplicate';

  @override
  String get pgRsCopyName => 'Copy name';

  @override
  String get pgRsCopied => 'Copied';

  @override
  String get pgRsDelete => 'Delete';

  @override
  String pgRsDeleteTitle(Object what, Object name) {
    return 'Delete $what “$name”?';
  }

  @override
  String get pgRsCannotUndo => 'This cannot be undone.';

  @override
  String pgRsDeleted(Object name) {
    return '$name deleted';
  }

  @override
  String get pgRsCouldNotDelete => 'Could not delete';

  @override
  String pgRsCreated(Object name) {
    return '$name created';
  }

  @override
  String pgRsSaved(Object name) {
    return '$name saved';
  }

  @override
  String get pgRsNothingMatches => 'Nothing matches the filter';

  @override
  String pgRsNoneYet(Object what) {
    return 'No $what yet';
  }

  @override
  String get pgRsRefresh => 'Refresh';

  @override
  String get pgRsSaving => 'Saving…';

  @override
  String get pgRsCreate => 'Create';

  @override
  String get pgRsSave => 'Save';

  @override
  String pgRsCopyOf(Object name) {
    return '$name copy';
  }

  @override
  String get pgRsKeepEmpty => 'Leave empty to keep the current value.';

  @override
  String get pgRsYes => 'Yes';

  @override
  String get pgRsNo => 'No';

  @override
  String get pgUsersCloudDesc => 'People with access to this project.';

  @override
  String get pgUsersInviteNote => 'Cloud accounts join by invitation.';

  @override
  String get pgUsersInviteLink => 'Invite members';

  @override
  String get pgColUserName => 'User name';

  @override
  String get pgColEmailShort => 'Email';

  @override
  String get pgColDomain => 'Domain';

  @override
  String get pgColAdministrator => 'Administrator';

  @override
  String get pgAdmin => 'Admin';

  @override
  String get pgActive => 'Active';

  @override
  String get pgDisabled => 'Disabled';

  @override
  String get pgGroupsDescLong =>
      'Groups grant permissions to several users at once. Select a group to manage its members.';

  @override
  String get pgColGroup => 'Group';

  @override
  String get pgColDirectoryGroup => 'Directory group';

  @override
  String get pgFieldName => 'Name';

  @override
  String get pgFieldActive => 'Active';

  @override
  String get pgSingGroup => 'group';

  @override
  String get pgSingField => 'field';

  @override
  String get pgSingFormat => 'format';

  @override
  String get pgSingPreset => 'preset';

  @override
  String get pgSingUser => 'user';

  @override
  String pgMembersOf(Object group) {
    return 'Members of $group';
  }

  @override
  String get pgAddMember => 'Add a member';

  @override
  String get pgRemoveFromGroup => 'Remove from the group';

  @override
  String pgRemoveNMembers(Object n) {
    return 'Remove $n members';
  }

  @override
  String pgRemoveWho(Object who) {
    return 'Remove $who from the group';
  }

  @override
  String get pgNoMembersYet => 'No members yet.';

  @override
  String get pgCouldNotAddMember => 'Could not add the member';

  @override
  String get pgCouldNotRemoveMember => 'Could not remove the member';

  @override
  String get pgPermProject => 'Project permissions';

  @override
  String get pgPermProjectDesc => 'Applies everywhere in the project unless a folder grants its own access.';

  @override
  String get pgPermGrantTo => 'Grant access to';

  @override
  String get pgPermWho => 'User or group';

  @override
  String get pgPermGroup => 'Group';

  @override
  String get pgPermUser => 'User';

  @override
  String get pgPermEverything => 'Grant everything';

  @override
  String get pgPermViewOnly => 'View only';

  @override
  String get pgPermViewDownload => 'View and download';

  @override
  String get pgPermRevoke => 'Revoke everything';

  @override
  String get pgPermNone => 'No project permissions yet';

  @override
  String get pgPermNoneBody => 'Grant access to a user or group to start.';

  @override
  String get pgPermWhat => 'the permissions';

  @override
  String get pgPermCouldNotSave => 'Could not save the permission';

  @override
  String get pgPermView => 'View';

  @override
  String get pgPermAdd => 'Add';

  @override
  String get pgPermEdit => 'Edit';

  @override
  String get pgPermDelete => 'Delete';

  @override
  String get pgPermDownload => 'Download';

  @override
  String get pgPermDownloadProxy => 'Download proxy';

  @override
  String get pgPermDownloadWm => 'Download with watermark';

  @override
  String get pgPermRequest => 'Request';

  @override
  String get pgPermArchive => 'Archive';

  @override
  String get pgPermBroadcast => 'Broadcast';

  @override
  String get pgPermManageAccess => 'Manage access';

  @override
  String get pgMetaFields => 'Metadata fields';

  @override
  String get pgMetaFieldsDesc => 'Fields people fill in on assets. Select a list field to edit its choices.';

  @override
  String get pgMetaGroups => 'Metadata groups';

  @override
  String get pgMetaGroupsDesc => 'Tabs of fields on the asset page. Select a group to choose its fields.';

  @override
  String get pgMetaTabFields => 'Fields';

  @override
  String get pgMetaTabGroups => 'Groups';

  @override
  String get pgColField => 'Field';

  @override
  String get pgFieldType => 'Type';

  @override
  String get pgMetaOnlyList => 'Only list fields have choices.';

  @override
  String pgMetaChoicesOf(Object field) {
    return 'Choices of $field';
  }

  @override
  String get pgMetaNewChoice => 'New choice';

  @override
  String get pgMetaAddChoice => 'Add choice';

  @override
  String get pgMetaChoice => 'Choice';

  @override
  String get pgMetaRemoveChoice => 'Remove choice';

  @override
  String pgMetaRemoveNChoices(Object n) {
    return 'Remove $n choices';
  }

  @override
  String pgMetaRemoveItem(Object item) {
    return 'Remove $item';
  }

  @override
  String get pgMetaNoChoices => 'No choices yet';

  @override
  String get pgMetaCouldNotChange => 'Could not change the list';

  @override
  String pgMetaFieldsIn(Object group) {
    return 'Fields in $group';
  }

  @override
  String get pgMetaNoFieldsYet => 'No fields in this group yet. Add some below.';

  @override
  String get pgMetaAddFields => 'Add fields';

  @override
  String pgMetaAddAll(Object n) {
    return 'Add all $n';
  }

  @override
  String get pgMetaFindField => 'Find a field';

  @override
  String pgMetaNoMatch(Object q) {
    return 'No field matches “$q”';
  }

  @override
  String get pgMetaEveryField => 'Every field is in this group.';

  @override
  String pgMetaAddTo(Object group) {
    return 'Add to $group';
  }

  @override
  String get pgMetaAdd => 'Add';

  @override
  String pgMetaAddField(Object field) {
    return 'Add $field';
  }

  @override
  String pgMetaRemoveField(Object field) {
    return 'Remove $field from the group';
  }

  @override
  String pgMetaAddSelected(Object n) {
    return 'Add $n selected';
  }

  @override
  String pgMetaFieldsAdded(Object n, Object group) {
    return '$n fields added to $group';
  }

  @override
  String pgMetaFieldsRemoved(Object n) {
    return '$n fields removed';
  }

  @override
  String get pgMetaCouldNotChangeGroup => 'Could not change the group';

  @override
  String get pgMetaText => 'Text';

  @override
  String get pgMetaMultiline => 'Multiline text';

  @override
  String get pgMetaInteger => 'Integer number';

  @override
  String get pgMetaDecimal => 'Decimal number';

  @override
  String get pgMetaCheck => 'Check';

  @override
  String get pgMetaDate => 'Date';

  @override
  String get pgMetaTime => 'Time';

  @override
  String get pgMetaDateTime => 'Date time';

  @override
  String get pgMetaList => 'List';

  @override
  String get pgFmtTitle => 'Supported formats';

  @override
  String get pgFmtDesc => 'File extensions the server accepts and how it treats them.';

  @override
  String get pgColExtension => 'Extension';

  @override
  String get pgColMediaType => 'Media type';

  @override
  String get pgColDescription => 'Description';

  @override
  String get pgPresetTitle => 'Transcode presets';

  @override
  String get pgPresetDesc => 'Output presets for transcoding and exports.';

  @override
  String get pgColPreset => 'Preset';

  @override
  String get pgColUpdatedBy => 'Updated by';

  @override
  String get pgColUpdated => 'Updated';

  @override
  String get pgPresetXml => 'Preset XML';

  @override
  String get pgOvAssets => 'Assets';

  @override
  String get pgOvJobsRunning => 'Jobs running';

  @override
  String pgOvQueued(Object n) {
    return '$n queued';
  }

  @override
  String get pgOvFailed24 => 'Failed (24 h)';

  @override
  String pgOvDone(Object n) {
    return '$n done';
  }

  @override
  String get pgOvUsers => 'Users';

  @override
  String pgOvGroupsN(Object n) {
    return '$n groups';
  }

  @override
  String get pgOvLibrary => 'Library';

  @override
  String pgOvByType(Object n) {
    return '$n assets by media type';
  }

  @override
  String get pgOvSearch => 'Search';

  @override
  String get pgOvJobs => 'Jobs';

  @override
  String get pgOvJobs24 => 'Processing in the last 24 hours';

  @override
  String get pgOvRunning => 'Running';

  @override
  String get pgOvQueuedLabel => 'Queued';

  @override
  String get pgOvDoneLabel => 'Done';

  @override
  String get pgOvFailedLabel => 'Failed';

  @override
  String get pgOvNoFailures => 'No failed jobs in the last 24 hours.';

  @override
  String get pgOvSetup => 'Project setup';

  @override
  String get pgOvSetupDesc => 'What the project still needs';

  @override
  String get pgOvSetupMeta => 'Metadata fields and groups';

  @override
  String get pgOvSetupMetaHint => 'Lets people describe assets and filter searches by them.';

  @override
  String get pgOvSetupFormats => 'Accepted file formats';

  @override
  String get pgOvSetupFormatsHint => 'Which uploads are taken in and how they are processed.';

  @override
  String get pgOvSetupPresets => 'Transcode presets';

  @override
  String get pgOvSetupPresetsHint => 'Outputs for transcoding and exports.';

  @override
  String get pgOvSetupGroups => 'User groups';

  @override
  String get pgOvSetupGroupsHint => 'Grant access to teams rather than one person at a time.';

  @override
  String get pgOvSetUp => 'Set up';

  @override
  String get pgOvContent => 'Content';

  @override
  String get pgOvContentDesc => 'Schema and outputs';

  @override
  String get pgOvMetaFields => 'Metadata fields';

  @override
  String get pgOvMetaGroups => 'Metadata groups';

  @override
  String get pgOvFormats => 'Formats';

  @override
  String get pgOvPresets => 'Transcode presets';

  @override
  String get pgOvActivity => 'Activity';

  @override
  String get pgTypeAll => 'All';

  @override
  String get pgTypeDocuments => 'Documents';

  @override
  String pgShTitle(Object name) {
    return 'Share “$name”';
  }

  @override
  String get pgShFolderDesc => 'A public link to this folder and everything in it.';

  @override
  String get pgShItemDesc => 'A public link to this item.';

  @override
  String get pgShAnyone => 'Anyone with the link can view, without signing in. Playback works once a preview is ready.';

  @override
  String get pgShExpires => 'Expires';

  @override
  String pgShInDays(Object n) {
    return 'In $n days';
  }

  @override
  String get pgShInOneDay => 'In 1 day';

  @override
  String get pgShOnDate => 'On a date';

  @override
  String get pgShExpiryDate => 'Expiry date';

  @override
  String get pgShAllowDownload => 'Allow downloading the original';

  @override
  String get pgShNoDownload => 'Downloads are not allowed for you on this item';

  @override
  String get pgShPlayLimit => 'Play limit';

  @override
  String get pgShDownloadLimit => 'Download limit';

  @override
  String get pgShBlankNoLimit => 'Blank for no limit';

  @override
  String get pgShNote => 'Note (only you see it)';

  @override
  String get pgShCreate => 'Create link';

  @override
  String get pgShSave => 'Save';

  @override
  String get pgShEditLink => 'Edit link';

  @override
  String get pgShNewLink => 'New link';

  @override
  String get pgShInFuture => 'Choose an expiry in the future.';

  @override
  String get pgShUpTo30 => 'Links can expire up to 30 days from now.';

  @override
  String get pgShWholeNumbers => 'Usage limits must be whole numbers greater than zero, or left blank.';

  @override
  String get pgShActive => 'Active';

  @override
  String get pgShExpired => 'Expired';

  @override
  String get pgShRevoked => 'Revoked';

  @override
  String pgShExpiresOn(Object date) {
    return 'Expires $date';
  }

  @override
  String get pgShPlays => 'Plays';

  @override
  String get pgShDownloads => 'Downloads';

  @override
  String get pgShCopy => 'Copy';

  @override
  String get pgShQr => 'QR code';

  @override
  String get pgShQrLabel => 'QR code of the link';

  @override
  String get pgShEdit => 'Edit';

  @override
  String get pgShNewAddress => 'New address';

  @override
  String get pgShNewAddressTip => 'A new address; the current one stops working';

  @override
  String get pgShRevoke => 'Revoke';

  @override
  String get pgShNoAddress =>
      'The address of this link was created in another browser. Make a new address to copy it here.';

  @override
  String get pgShCopyLink => 'Copy link';

  @override
  String get pgShOpenLink => 'Open link';

  @override
  String get pgShShowQr => 'Show QR code';

  @override
  String get pgShHideQr => 'Hide QR code';

  @override
  String get pgShNoLonger => 'This link no longer works';

  @override
  String get pgShRotateTitle => 'Make a new address?';

  @override
  String get pgShRotateBody => 'People with the current address lose access. Share the new one with them again.';

  @override
  String get pgShRotated => 'New address ready';

  @override
  String get pgShRevokeTitle => 'Revoke this link?';

  @override
  String get pgShRevokeBody => 'It stops working at once. This cannot be undone.';

  @override
  String get pgShRevoked2 => 'Link revoked';

  @override
  String get pgShUpdated => 'Link updated';

  @override
  String get pgShCouldNotUpdate => 'Could not update the link';

  @override
  String get pgShCouldNotCreate => 'Could not create the link';

  @override
  String get pgShCopied => 'Link copied';

  @override
  String get pgShCreated => 'Link created';

  @override
  String get pgShMakeAnother => 'Make another';

  @override
  String get pgShExisting => 'Existing links';

  @override
  String get pgShNoActive => 'No active links yet.';

  @override
  String get pgShNothing => 'Nothing here.';

  @override
  String get pgShLinksWhat => 'the links';

  @override
  String get pgShNoLinks => 'No links here';

  @override
  String get pgShNoLinksBody => 'Share an asset or a folder from its menu to create a public link.';

  @override
  String get pgShPostTo => 'Post to';

  @override
  String pgShShareTo(Object network) {
    return 'Share to $network';
  }

  @override
  String get pgShMoreApps => 'More apps';

  @override
  String get pgShShare => 'Share';

  @override
  String get pgShShareLink => 'Share link';

  @override
  String get pgShPublish => 'Publish to social media';

  @override
  String get pgShPublishTip => 'YouTube, Instagram, Facebook, LinkedIn or TikTok';

  @override
  String get pgShNotReady => 'This upload is still being checked and cannot be published yet';

  @override
  String get pgShNeedDownload => 'You need download permission to publish this video';

  @override
  String pgPubTitle(Object name) {
    return 'Publish “$name”';
  }

  @override
  String get pgPubWhere => 'Where to publish';

  @override
  String get pgPubFormat => 'Format and audience';

  @override
  String get pgPubVideo => 'Video';

  @override
  String get pgPubText => 'Post text';

  @override
  String get pgPubWhen => 'When';

  @override
  String get pgPubPostAs => 'Post as';

  @override
  String get pgPubWhoCanSee => 'Who can see it';

  @override
  String pgPubAlwaysPublic(Object platform) {
    return '$platform posts from this app are always public.';
  }

  @override
  String get pgPubWhole => 'Whole video';

  @override
  String get pgPubATrim => 'A trim';

  @override
  String get pgPubNoTrims => 'This asset has no trims';

  @override
  String get pgPubChooseTrim => 'Choose a trim';

  @override
  String get pgPubUntitled => 'Untitled';

  @override
  String get pgPubTitleLabel => 'Title';

  @override
  String get pgPubDescription => 'Description';

  @override
  String get pgPubEmptyDesc => 'Empty: the title is posted as the text.';

  @override
  String pgPubPlatformText(Object platform) {
    return '$platform text';
  }

  @override
  String get pgPubNow => 'Publish now';

  @override
  String get pgPubSchedule => 'Schedule';

  @override
  String get pgPubLocalTime => 'Your local time';

  @override
  String get pgPubMusic => 'Music usage';

  @override
  String get pgPubMusicBody =>
      'I confirm the music in this video may be used on TikTok, as TikTok\'s Music Usage Confirmation requires.';

  @override
  String get pgPubNoDestination => 'No destination yet';

  @override
  String get pgPubUntitledPost => 'Untitled post';

  @override
  String get pgPubChooseWhere => 'Choose where to publish.';

  @override
  String get pgPubChooseTrimBlock => 'Choose the trim to publish.';

  @override
  String get pgPubAddTitle => 'Add a title.';

  @override
  String get pgPubTitleLong => 'The title is too long.';

  @override
  String get pgPubDescLong => 'The description is too long.';

  @override
  String pgPubTextLong(Object platform) {
    return 'The post text is too long for $platform.';
  }

  @override
  String get pgPubTwoMinutes => 'Schedule at least two minutes from now.';

  @override
  String get pgPubConfirmMusic => 'Confirm the music can be used on TikTok.';

  @override
  String get pgPubReadySchedule => 'Ready to schedule.';

  @override
  String get pgPubReady => 'Ready to publish.';

  @override
  String get pgPubSchedulePost => 'Schedule post';

  @override
  String pgPubPublishTo(Object platform) {
    return 'Publish to $platform';
  }

  @override
  String get pgPubPublish => 'Publish';

  @override
  String get pgPubNoAccounts => 'No social accounts are connected yet';

  @override
  String get pgPubNoAccountsAdmin =>
      'Connect a YouTube channel, Instagram account, Facebook Page, LinkedIn profile or TikTok account. You come back here afterwards.';

  @override
  String get pgPubNoAccountsUser => 'Ask a project administrator to connect the accounts you publish to.';

  @override
  String get pgPubConnectAccount => 'Connect an account';

  @override
  String get pgPubConnect => 'Connect';

  @override
  String get pgPubRefreshAccounts => 'Refresh accounts';

  @override
  String get pgPubLoadingAccounts => 'Loading accounts…';

  @override
  String get pgPubTryAgain => 'Try again';

  @override
  String get pgSocIntro =>
      'Videos can be published to these accounts from an asset\'s menu. Connecting opens the platform\'s own sign-in, where you choose what Easy MAM may post to.';

  @override
  String get pgSocRefreshed => 'Accounts refreshed';

  @override
  String get pgSocRefreshFailed => 'Could not refresh the accounts';

  @override
  String get pgSocConnectFailed => 'Could not start connecting';

  @override
  String pgSocConnectA(Object platform) {
    return 'Connect a $platform account';
  }

  @override
  String get pgSocRefreshThe => 'Refresh the accounts';

  @override
  String get pgSocNone => 'No account connected.';

  @override
  String get pgSocDisconnect =>
      'To disconnect an account, remove Easy MAM\'s access in that platform\'s settings, then refresh the accounts here.';

  @override
  String get pgSocUnavailable => 'Social publishing is not available';

  @override
  String get pgSocUnavailableBody => 'This Easy MAM Cloud server does not publish to social networks.';

  @override
  String get pgSaved => 'Saved';

  @override
  String get pgNewSearch => 'New search';

  @override
  String get pgSavedSearches => 'Saved searches';

  @override
  String get pgFavorites => 'Favorites';

  @override
  String get pgRecentSearches => 'Recent searches';

  @override
  String get pgColSearch => 'Search';

  @override
  String get pgColSaved => 'Saved';

  @override
  String get pgColMediaId => 'Media ID';

  @override
  String get pgRunSearch => 'Run search';

  @override
  String get pgCopySearch => 'Copy search';

  @override
  String get pgRenameSaved => 'Rename saved search';

  @override
  String get pgRename => 'Rename';

  @override
  String pgDeleteNamed(Object name) {
    return 'Delete “$name”?';
  }

  @override
  String pgDeleteNSearches(Object n) {
    return 'Delete $n saved searches?';
  }

  @override
  String pgDeleteNSearchesItem(Object n) {
    return 'Delete $n saved searches';
  }

  @override
  String get pgNoSavedTitle => 'No saved searches yet';

  @override
  String get pgNoSavedBody => 'Run a search, then choose Save search above the results.';

  @override
  String get pgStartSearch => 'Start a search';

  @override
  String get pgOpen => 'Open';

  @override
  String get pgCopyMediaId => 'Copy media ID';

  @override
  String get pgRemoveFav => 'Remove from favorites';

  @override
  String pgRemoveNFav(Object n) {
    return 'Remove $n from favorites';
  }

  @override
  String get pgNoFavTitle => 'No favorites yet';

  @override
  String get pgNoFavBody => 'Star assets with S, or Add to favorites in their menu, to find them here.';

  @override
  String get pgClearHistory => 'Clear history';

  @override
  String get pgSaveSearch => 'Save search';

  @override
  String get pgNoRecent => 'No recent searches';

  @override
  String get pgThumbnail => 'Thumbnail';

  @override
  String get panelOpenWindow => 'Open main window';

  @override
  String get panelHide => 'Hide panel';

  @override
  String get panelQuit => 'Quit Easy MAM';

  @override
  String get askGuidePeople => 'People';

  @override
  String get askGuideSaid => 'What is said';

  @override
  String get askGuideText => 'Text in the picture';

  @override
  String get askGuideLooks => 'How it looks';

  @override
  String get askGuideTags => 'Tags';

  @override
  String get askGuideMarkers => 'Markers';

  @override
  String get askGuideTrims => 'Trims';

  @override
  String get askGuideCut => 'Cut and export';

  @override
  String get askGuidePictures => 'Pictures';

  @override
  String get askGuideFolders => 'Folders';

  @override
  String get askGuideNames => 'Names and fields';

  @override
  String get askGuideLabels => 'Labels and bookmarks';

  @override
  String get askGuideLists => 'Lists and sheets';

  @override
  String get askGuideIdeas => 'Summaries and ideas';

  @override
  String get askGuideTranslate => 'Translate';

  @override
  String get askGuideRatings => 'Ratings and more';

  @override
  String get askWhatWorkCanDo => 'What Work can do';

  @override
  String get askWhatFindCanDo => 'What Find can do';

  @override
  String get askGuideWorkIntro =>
      'Say what to do. Actions work on the picked results, the open one, or the last answer; you see what will change before it runs, and most changes can be undone. Summaries and ideas come from what is said and written in the clips.';

  @override
  String get askGuideFindIntro =>
      'Describe what you are looking for: who, what is said or written, how it looks, the format. To act on the results, switch to Work.';

  @override
  String get askStartTagLabel => 'Tag what you find';

  @override
  String get askStartTagText => 'Find interviews from last week and tag them |';

  @override
  String get askStartCutLabel => 'Cut the moments something is said';

  @override
  String get askStartCutText => 'Find interviews about the election and cut where they say |';

  @override
  String get askStartMoveLabel => 'Move files to a folder';

  @override
  String get askStartMoveText => 'Move today\'s uploads to |';

  @override
  String get askStartSummaryLabel => 'Summarise a clip';

  @override
  String get askStartSummaryText => 'Find interviews about climate and summarise them|';

  @override
  String askStartPerson(Object name) {
    return '$name in an HD 16:9 video';
  }

  @override
  String get askStartSmiling => 'Someone smiling, close-up';

  @override
  String get askStartDrone => 'Drone shots at sunset in 4K';

  @override
  String get askStartElection => 'Interviews that mention the election';

  @override
  String get askStartBreaking => 'Photos with text “breaking news”';

  @override
  String get askExamples => 'Examples';

  @override
  String get askTopics => 'Topics';

  @override
  String get askShowTopics => 'Show topics';

  @override
  String get askHideTopics => 'Hide topics';

  @override
  String get askNewTopic => 'New topic';

  @override
  String get askNewTopicAlready => 'This is a new topic already';

  @override
  String get askNoTopicsYet => 'No topics yet';

  @override
  String get askNoTopicMentions => 'No topic mentions that.';

  @override
  String get askSearchTopics => 'Search topics';

  @override
  String askDeleteTopic(Object name) {
    return 'Delete topic $name';
  }

  @override
  String askInTheLibraryN(Object n) {
    return 'in the library · $n';
  }

  @override
  String get askInTheLibrary => 'in the library';

  @override
  String get askRecent => 'recent';

  @override
  String get askOnTheseClips => 'on these clips';

  @override
  String get askYourSearch => 'your search';

  @override
  String get askInTheClip => 'in the clip';

  @override
  String askNMedia(Object n) {
    return '$n media';
  }

  @override
  String get askTags => 'Tags';

  @override
  String get askSuggestedNames => 'Suggested names';

  @override
  String get askPeople => 'People';

  @override
  String get askNames => 'Names';

  @override
  String get askSearchWithMedia => 'Search with a photo, video or sound';

  @override
  String get askUseContext => 'Use context';

  @override
  String get askUseContextHint => 'Follow-ups refine the answer before them';

  @override
  String get askVoiceLanguage => 'Voice language';

  @override
  String get askAuto => 'Auto';

  @override
  String get askAdd => 'Add';

  @override
  String get askContextOff => 'Context off';

  @override
  String get askContextOffHint =>
      'Every message is a search of its own. Click to let follow-ups refine the answer before them.';

  @override
  String get askSpeakNowWork => 'Speak now. It sends when you pause.';

  @override
  String get askSpeakNowFind => 'Speak now. It searches when you pause.';

  @override
  String get askStartingMicrophone => 'Starting the microphone…';

  @override
  String askWorkPlaceholderN(Object n) {
    return 'What should we do with these $n? e.g. “tag them archive”';
  }

  @override
  String get askWorkPlaceholder => 'Say what to do, e.g. “find interviews from last week and tag them archive”';

  @override
  String get askRefinePlaceholder => 'Refine it, or ask something new, e.g. “only 4K”';

  @override
  String get askFindPlaceholder => 'Describe what you are looking for, e.g. someone smiling in a 60 fps video';

  @override
  String askListeningWork(Object language) {
    return 'Listening in $language. It sends when you pause, and waits for you to run it. Esc cancels.';
  }

  @override
  String askListeningFind(Object language) {
    return 'Listening in $language. It searches when you pause. Esc cancels.';
  }

  @override
  String get askSayWhatToDo => 'Say what to do';

  @override
  String get askDescribeWhat => 'Describe what you are looking for';

  @override
  String askVoiceLanguageIs(Object language) {
    return 'Voice language: $language';
  }

  @override
  String get askCancelVoice => 'Cancel voice search';

  @override
  String get askCancelEsc => 'Cancel (Esc)';

  @override
  String get askSearchNow => 'Search now';

  @override
  String get askSearchByVoice => 'Search by voice';

  @override
  String get askVoiceUnavailable => 'Voice search needs on-device speech recognition, which this device does not have';

  @override
  String get askVoiceNeedsModel => 'Voice search needs the on-device speech model. Set it up in Settings.';

  @override
  String get askSend => 'Send';

  @override
  String get askSending => 'Sending';

  @override
  String get askHistoryNotSaved => 'Search history couldn’t be saved on this device.';

  @override
  String get askSendFailed => 'Couldn’t send this request.';

  @override
  String get askWhyItMatched => 'Why it matched';

  @override
  String get askUnselect => 'Unselect';

  @override
  String get askSelect => 'Select';

  @override
  String askPlayFrom(Object time) {
    return 'Play from $time';
  }

  @override
  String get askShowFewer => 'Show fewer';

  @override
  String askShowAllN(Object n) {
    return 'Show all $n';
  }

  @override
  String get askOpenMediaResults => 'Open media search results';

  @override
  String get askSameFootage => 'Same footage';

  @override
  String get askLooksLikeYourFile => 'Looks like your file';

  @override
  String get askMatch => 'Match';

  @override
  String askMatchesYourFilters(Object list) {
    return 'Matches your filters: $list.';
  }

  @override
  String get askMetadata => 'Metadata';

  @override
  String get askTrims => 'Trims';

  @override
  String askOpenAt(Object time) {
    return 'Open at $time';
  }

  @override
  String get askOpen => 'Open';

  @override
  String get askDownload => 'Download';

  @override
  String get askShare => 'Share';

  @override
  String get askShareNotYet => 'This upload is still being checked and cannot be shared yet';

  @override
  String get askCloseEsc => 'Close (Esc)';

  @override
  String get askClose => 'Close';

  @override
  String askContainsFootage(Object file, Object n) {
    return 'Contains footage from $file ($n% match)';
  }

  @override
  String askStrengthFor(Object strength, Object file) {
    return '$strength for $file';
  }

  @override
  String askStrengthForWords(Object strength, Object what) {
    return '$strength for “$what”';
  }

  @override
  String get askEvidencePeople => 'People';

  @override
  String get askEvidenceVisual => 'Visual match';

  @override
  String get askEvidenceTranscript => 'Transcript';

  @override
  String get askEvidenceOcr => 'Text in picture';

  @override
  String get askEvidenceTitle => 'Title';

  @override
  String get askEvidenceDescription => 'Description';

  @override
  String get askEvidenceTags => 'Tags';

  @override
  String get askEvidenceMarkers => 'Markers';

  @override
  String get askStrongMatch => 'Strong match';

  @override
  String get askGoodMatch => 'Good match';

  @override
  String get askPossibleMatch => 'Possible match';

  @override
  String get askUnderstoodAs => 'Understood as';

  @override
  String askRemoveWhat(Object what) {
    return 'Remove $what';
  }

  @override
  String get askUploading => 'Uploading';

  @override
  String get askFindingMatches => 'Finding matches';

  @override
  String askAttachAgainHint(Object name) {
    return 'Files are not kept after the app restarts. Attach $name again to search with it.';
  }

  @override
  String get askAttachAgain => 'Attach again';

  @override
  String get askEditPreview => 'Preview of the edit';

  @override
  String get askHoldOriginal => 'Hold to see the original';

  @override
  String get askOriginal => 'Original';

  @override
  String get askTheOriginal => 'The original';

  @override
  String get askEditPreviewNote =>
      'A preview: the copy is saved next to the original when you run it. The original is not changed.';

  @override
  String get askCannotSearchFile => 'This file cannot be searched.';

  @override
  String get askDropToSearch => 'Drop to search with this file';

  @override
  String get askDropHint => 'It searches at once for the same footage and look-alikes.';

  @override
  String get aiNotSetUp => 'On-device AI is not set up on this device. You can set it up in Settings → Preferences.';

  @override
  String aiUnavailableWhat(String what) {
    return '$what is not available on this device.';
  }

  @override
  String get aiWhatTranslation => 'Translation';

  @override
  String get aiWhatDetection => 'Language detection';

  @override
  String get aiWhatSummaries => 'Summaries';

  @override
  String get aiWhatModel => 'The on-device language model';

  @override
  String get aiCouldNotFinish => 'On-device AI could not finish';

  @override
  String get aiOpenSettings => 'Settings';

  @override
  String get aiMarkTip => 'Made on this device by on-device AI. Check it before you use it.';

  @override
  String get aiMarkLabel => 'Made by on-device AI';

  @override
  String aiThisDevice(String lang) {
    return '$lang (this device)';
  }

  @override
  String get aiAboutClip => 'About this clip';

  @override
  String aiPlayFrom(String time) {
    return 'Play from $time';
  }

  @override
  String get aiWriteShortSummary => 'Write a short summary';

  @override
  String get aiCouldNotSummarize => 'Could not summarize';

  @override
  String get aiCouldNotSuggestTags => 'Could not suggest tags';

  @override
  String aiCouldNotAddTag(String tag) {
    return 'Could not add “$tag”';
  }

  @override
  String get aiAddingTags => 'Adding tags';

  @override
  String aiTagsAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count tags added', one: '1 tag added');
    return '$_temp0';
  }

  @override
  String get aiUndo => 'Undo';

  @override
  String get aiSuggestTags => 'Suggest tags from the clip';

  @override
  String get aiSuggested => 'Suggested';

  @override
  String get aiTopicsTip => 'Topics from on-device AI';

  @override
  String get aiMore => 'More';

  @override
  String get aiAddAll => 'Add all';

  @override
  String get aiCloseSuggestions => 'Close the suggestions';

  @override
  String get aiNothingNew => 'Nothing new to suggest: the clip\'s main names and topics are already tagged.';

  @override
  String get aiCouldNotDescribe => 'Could not write a description';

  @override
  String get aiSuggestAnotherDescription => 'Suggest another description';

  @override
  String get aiSuggestDescription => 'Suggest a description';

  @override
  String get aiWriting => 'Writing…';

  @override
  String get aiWrittenNote => 'Written by on-device AI from what the clip says. Check it before saving.';

  @override
  String get aiKeyLinesNote => 'The clip\'s key lines, in its own words.';

  @override
  String get aiRewriteAsProse => 'Rewrite as prose';

  @override
  String get aiDiscard => 'Discard';

  @override
  String get aiAddToIt => 'Add to it';

  @override
  String get aiReplace => 'Replace';

  @override
  String get aiUse => 'Use';

  @override
  String get aiCouldNotSuggestTitle => 'Could not suggest a title';

  @override
  String get aiSuggestTitle => 'Suggest a title';

  @override
  String get aiBetterTitles => 'Better titles';

  @override
  String get aiClose => 'Close';

  @override
  String get aiCouldNotTranslate => 'Could not translate';

  @override
  String get aiShowTheOriginal => 'Show the original';

  @override
  String aiTranslateInto(String lang) {
    return 'Translate into $lang';
  }

  @override
  String get aiTranslate => 'Translate';

  @override
  String get aiHideSummary => 'Hide the summary';

  @override
  String get aiSummarize => 'Summarize';

  @override
  String get aiSummarizing => 'Summarizing…';

  @override
  String get aiCopySummary => 'Copy the summary';

  @override
  String get aiCopied => 'Copied';

  @override
  String aiTranslatingProgress(String lang, int done, int total) {
    return 'Translating into $lang… $done of $total';
  }

  @override
  String aiTranslatedInto(String lang) {
    return 'Translated into $lang';
  }

  @override
  String get aiShowOriginal => 'Show original';

  @override
  String get aiCardTitle => 'On-device AI';

  @override
  String get aiPrivacy =>
      'Runs on this device with its own AI models. Text never leaves it, and it works offline once downloaded.';

  @override
  String get aiUseOnDevice => 'Use on-device AI';

  @override
  String get aiUnsupported => 'Not available on this device.';

  @override
  String get aiTranslateIntoLabel => 'Translate into';

  @override
  String get aiTranslateIntoHint =>
      'Summaries and answers to requests in other languages are written in this language.';

  @override
  String get aiAbilityTranslate => 'Translate';

  @override
  String get aiAbilityTranslateHint => 'Lets Find understand requests in other languages and answer in them.';

  @override
  String get aiAbilityDetect => 'Detect language';

  @override
  String get aiAbilityDetectHint =>
      'Knows which language a text or a request is in, so translation is offered only when it helps.';

  @override
  String get aiAbilityModel => 'Language model';

  @override
  String get aiAbilityModelHint =>
      'Writes summaries as prose, better chapter titles, tags and titles, and reads chatty Find requests. Key moments, chapters, tags and descriptions work without it.';

  @override
  String get aiReady => 'Ready';

  @override
  String get aiDownload => 'Download';

  @override
  String aiDownloadingPct(int pct) {
    return 'Downloading $pct%';
  }

  @override
  String get aiWaitingForDownload => 'Waiting for the download';

  @override
  String get aiNotAvailableHere => 'Not available here';

  @override
  String assetRated(String name, int n) {
    return 'Rated “$name” $n of 5';
  }

  @override
  String assetRatingCleared(String name) {
    return 'Rating cleared from “$name”';
  }

  @override
  String get assetRatingNotSaved => 'Could not save the rating';

  @override
  String get assetUndo => 'Undo';

  @override
  String get assetEdit => 'Edit';

  @override
  String get assetFindSimilar => 'Find similar media';

  @override
  String get assetNoFingerprint => 'No fingerprint yet';

  @override
  String get assetStateMediaError => 'Media error';

  @override
  String get assetStateArchived => 'Archived';

  @override
  String get assetNoAssetSelected => 'No asset selected';

  @override
  String get assetOpening => 'Opening asset…';

  @override
  String get assetNotShareableYet => 'This upload is still being checked and cannot be shared yet';

  @override
  String get assetLinkCopied => 'Link copied';

  @override
  String get assetTabTranscript => 'Transcript';

  @override
  String get assetTabPeople => 'People';

  @override
  String get assetTabOcr => 'OCR';

  @override
  String get assetLanePeople => 'People';

  @override
  String get assetLaneSpeech => 'Speech';

  @override
  String get assetLaneOcr => 'OCR';

  @override
  String get assetUnknownPerson => 'Unknown person';

  @override
  String get assetShowInPeople => 'Show in People';

  @override
  String get assetEverywhereTheyAppear => 'Everywhere they appear';

  @override
  String get assetTrimsFromAppearances => 'Make trims from all appearances';

  @override
  String get assetShowInTranscript => 'Show in the transcript';

  @override
  String get assetCopyText => 'Copy the text';

  @override
  String get assetTrimOfLine => 'Make a trim of this line';

  @override
  String get assetTrimsWhereTextShows => 'Make trims wherever this text shows';

  @override
  String get assetOverlayText => 'Text (OCR)';

  @override
  String get assetOverlayTranscript => 'Transcript captions';

  @override
  String get assetPlayFromHere => 'Play from here';

  @override
  String get assetAddMarkerHere => 'Add marker here';

  @override
  String get assetClearInOut => 'Clear in and out';

  @override
  String get assetTrimInToOut => 'Make a trim from in to out';

  @override
  String get assetCopyTimecode => 'Copy timecode';

  @override
  String get assetZoomOut => 'Zoom out';

  @override
  String get assetZoomIn => 'Zoom in';

  @override
  String get assetActualPixels => 'Actual pixels';

  @override
  String get assetFit => 'Fit';

  @override
  String get assetCannotPreview => 'This file type cannot be previewed in the browser.';

  @override
  String get assetCannotPreviewApp => 'This file type cannot be previewed here.';

  @override
  String get assetFileUnreadable => 'The file could not be read.';

  @override
  String get assetQuickLook => 'Quick Look';

  @override
  String get assetImageEditorSoon => 'The image editor is not available yet.';

  @override
  String get assetOverlayFaces => 'Faces';

  @override
  String get assetThisAsset => 'this asset';

  @override
  String get assetPreviewUnavailable => 'The preview is currently unavailable.';

  @override
  String get ocrTab => 'OCR';

  @override
  String get ocrAlreadyHasJob => 'This file already has a text-reading job. It is shown here.';

  @override
  String get ocrNoAccess =>
      'You cannot read the text of this file. Ask the project owner about the license or your access.';

  @override
  String get ocrStarted => 'Reading the text';

  @override
  String get ocrStartedBody => 'Progress shows here. You can keep working meanwhile.';

  @override
  String get ocrAlreadyBeingRead => 'Already being read';

  @override
  String get ocrCouldNotStart => 'Could not start reading the text';

  @override
  String get ocrTryingAgain => 'Trying again';

  @override
  String get ocrCouldNotRetry => 'Could not retry';

  @override
  String ocrMarkerAdded(String tc) {
    return 'Marker added at $tc';
  }

  @override
  String get ocrCouldNotAddMarker => 'Could not add the marker';

  @override
  String get ocrDescriptionUpdated => 'Description updated';

  @override
  String get ocrCouldNotUpdateDescription => 'Could not update the description';

  @override
  String get ocrNothingToRead => 'Nothing to read';

  @override
  String get ocrNoMediaFile => 'This asset has no media file.';

  @override
  String get ocrNotAvailableToYou => 'The text of this file is not available to you';

  @override
  String get ocrWhat => 'the text in the picture';

  @override
  String get ocrLoading => 'Loading the text…';

  @override
  String get ocrNoTextFound => 'No text found';

  @override
  String get ocrNothingReadable => 'Nothing readable was found in the picture.';

  @override
  String get ocrNotAnalysed => 'This file has not been analysed yet';

  @override
  String get ocrNotAnalysedBody =>
      'Read the text that appears in the picture, such as names, headlines, signs and scoreboards, and find footage by it.';

  @override
  String get ocrReadTheText => 'Read the text';

  @override
  String get ocrColSure => 'Sure';

  @override
  String get ocrColSeen => 'Seen';

  @override
  String ocrPieces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pieces of text',
      one: '1 piece of text',
    );
    return '$_temp0';
  }

  @override
  String get ocrCopyAllTip => 'Copy all the text';

  @override
  String get ocrUseAsInOut => 'Use as in / out';

  @override
  String get ocrAddAsMarker => 'Add as marker';

  @override
  String get ocrUseAsDescription => 'Use as description';

  @override
  String get ocrFindElsewhere => 'Find elsewhere';

  @override
  String get ocrFindClips => 'Find clips showing this text';

  @override
  String ocrReadingProgress(int percent) {
    return 'Reading the text… $percent%';
  }

  @override
  String get ocrReadSoon => 'The text will be read soon…';

  @override
  String get ocrProgressLabel => 'Text reading progress';

  @override
  String get ocrDisabled =>
      'Reading the text is switched off for this file\'s job. It starts when someone turns it on under Activity.';

  @override
  String get ocrFailed => 'Reading the text failed.';

  @override
  String get ocrCanceled => 'Reading the text was canceled.';

  @override
  String get assetPanelOutAfterIn => 'The out point must be after the in point';

  @override
  String get assetPanelCouldNotSave => 'Could not save';

  @override
  String assetPanelRenamedTo(String name) {
    return 'Renamed to “$name”';
  }

  @override
  String assetPanelDeletedNamed(String name) {
    return 'Deleted “$name”';
  }

  @override
  String assetPanelDeleteNMarkers(int n) {
    return 'Delete $n markers?';
  }

  @override
  String assetPanelDeleteNMarkersLabel(int n) {
    return 'Delete $n markers';
  }

  @override
  String assetPanelNDeleted(int n) {
    return '$n deleted';
  }

  @override
  String assetPanelNNotDeleted(int n, int total) {
    return '$n of $total were not deleted';
  }

  @override
  String get assetPanelNoMetadataFields => 'No metadata fields';

  @override
  String get assetPanelNoMetadataFieldsBody => 'An administrator can add metadata groups to this project.';

  @override
  String get assetPanelTheMetadata => 'the metadata';

  @override
  String get assetPanelCouldNotSaveMetadata => 'Could not save metadata';

  @override
  String assetPanelChangesStillHere(String reason) {
    return 'Your changes are still here. $reason';
  }

  @override
  String get assetPanelNothingToAdd => 'Nothing to add';

  @override
  String get assetPanelTagRule => 'Tags need at least 2 characters and can\'t repeat an existing tag.';

  @override
  String get assetPanelAddTagsHint => 'Add tags, separated by commas';

  @override
  String get assetPanelNewTags => 'New tags';

  @override
  String get assetPanelTagTooShort => 'Tags need at least 2 characters';

  @override
  String get assetPanelSaveTag => 'Save tag';

  @override
  String get assetPanelShowAllWithTag => 'Show all with this tag';

  @override
  String assetPanelCouldNotAddTag(String tag) {
    return 'Could not add “$tag”';
  }

  @override
  String assetPanelSkippedTags(String tags) {
    return 'Skipped $tags';
  }

  @override
  String assetPanelTagChanged(String to) {
    return 'Tag changed to “$to”';
  }

  @override
  String assetPanelTagMerged(String from, String to) {
    return '“$from” merged into “$to”';
  }

  @override
  String assetPanelCouldNotChangeTag(String tag) {
    return 'Could not change “$tag”';
  }

  @override
  String assetPanelCouldNotRemoveTag(String tag) {
    return 'Could not remove “$tag”';
  }

  @override
  String assetPanelEditTag(String tag) {
    return 'Edit tag $tag';
  }

  @override
  String assetPanelRemoveTag(String tag) {
    return 'Remove tag $tag';
  }

  @override
  String assetPanelNewNameForTag(String tag) {
    return 'New name for tag $tag';
  }

  @override
  String get assetPanelTheCaptions => 'the captions';

  @override
  String get assetPanelNoCaptions => 'No captions yet';

  @override
  String get assetPanelNoCaptionsBody =>
      'Add a Closed Caption or subtitle file above to read its lines here, in sync with the video.';

  @override
  String get assetPanelPlayThisLine => 'Play this line';

  @override
  String get assetPanelCaptionTrack => 'Caption track';

  @override
  String assetPanelTrackN(String id) {
    return 'Track $id';
  }

  @override
  String assetPanelNLines(int n) {
    return '$n lines';
  }

  @override
  String get assetPanelTheCollection => 'the collection';

  @override
  String get assetPanelLanguage => 'Language';

  @override
  String get assetPanelRelation => 'Relation';

  @override
  String get assetPanelPartOfAsset => 'Part of asset';

  @override
  String get assetPanelRelated => 'Related';

  @override
  String get assetPanelPart => 'Part';

  @override
  String get assetPanelConvertToSubtitle => 'Convert to subtitle';

  @override
  String get assetPanelMakeClosedCaption => 'Make this the Closed Caption';

  @override
  String get assetPanelCouldNotConvert => 'Could not convert';

  @override
  String assetPanelNowSubtitle(String name) {
    return '“$name” is now a subtitle';
  }

  @override
  String assetPanelNowClosedCaption(String name) {
    return '“$name” is now the Closed Caption';
  }

  @override
  String get assetPanelCollectionProperties => 'Collection properties';

  @override
  String get assetPanelRemoveFromCollection => 'Remove from collection';

  @override
  String assetPanelRemoveFromCollectionTitle(String name) {
    return 'Remove “$name” from the collection?';
  }

  @override
  String get assetPanelToRecycleBin => 'The files move to the recycle bin.';

  @override
  String get assetPanelRemovedFromCollection => 'Removed from the collection';

  @override
  String get assetPanelCouldNotRemove => 'Could not remove';

  @override
  String get assetPanelNoLinkedFiles => 'No linked files';

  @override
  String get assetPanelNoLinkedFilesEdit => 'Add a Closed Caption or other files to this asset\'s collection.';

  @override
  String get assetPanelNoLinkedFilesView => 'Caption files and other files attached to this asset are listed here.';

  @override
  String get assetPanelRelatedToAsset => 'Related to the asset';

  @override
  String get assetPanelPartOfTheAsset => 'Part of the asset';

  @override
  String get assetPanelPartNumber => 'Part number';

  @override
  String get assetPanelPartNumberHint => 'Order of parts when the asset is split across files.';

  @override
  String get assetPanelLanguageHint => 'ISO code, e.g. en, fa, tr.';

  @override
  String get assetPanelDownloadFailed => 'Download failed';

  @override
  String get assetPanelClosedCaptionExists =>
      'This collection already has a Closed Caption. Convert it to a subtitle before adding another.';

  @override
  String get assetPanelTheVersions => 'the versions';

  @override
  String get assetPanelOpenThisVersion => 'Open this version';

  @override
  String get assetPanelOnlyOneVersion => 'Only one version';

  @override
  String get assetPanelOnlyOneVersionBody => 'Re-uploading a file over this asset creates a new version.';

  @override
  String get assetPanelQc => 'QC';

  @override
  String get assetPanelStreams => 'Streams';

  @override
  String get assetPanelNoStreamDetails => 'No stream details yet. They appear once the file has been analysed.';

  @override
  String get assetPanelStream => 'Stream';

  @override
  String get assetPeopleFindingFaces => 'Finding faces';

  @override
  String get assetPeopleProgressHere => 'Progress shows here. You can keep working meanwhile.';

  @override
  String get assetPeopleCouldNotStart => 'Could not start finding faces';

  @override
  String get assetPeopleCouldNotRetry => 'Could not retry';

  @override
  String get assetPeopleNothingToAnalyse => 'Nothing to analyse';

  @override
  String get assetPeopleNoMediaFile => 'This asset has no media file.';

  @override
  String get assetPeopleWhat => 'the people in this clip';

  @override
  String get assetPeopleFindWho => 'Find who is in this clip';

  @override
  String get assetPeopleFindWhoBody =>
      'Faces are found once. Name someone and they are found in every clip they appear in.';

  @override
  String get assetPeopleFindPeople => 'Find people';

  @override
  String get assetPeopleEditorCanStart => 'Someone who can edit this asset can start it.';

  @override
  String get assetPeopleNoFaces => 'No faces found in this clip';

  @override
  String get assetPeopleNoFacesBody => 'Nobody was recognisable on screen.';

  @override
  String get assetPeopleRenamePerson => 'Rename person';

  @override
  String get assetPeopleRenameBody => 'The name changes everywhere this person appears.';

  @override
  String get assetPeopleCouldNotSaveName => 'Could not save the name';

  @override
  String get assetPeopleYesThem => 'Yes, this is them';

  @override
  String get assetPeopleConfirmed => 'Confirmed';

  @override
  String get assetPeopleCouldNotConfirm => 'Could not confirm';

  @override
  String get assetPeopleNotThem => 'Not this person';

  @override
  String get assetPeopleSeparated => 'Separated';

  @override
  String get assetPeopleSeparatedBody => 'The faces are back among the faces to name.';

  @override
  String get assetPeopleCouldNotChangePerson => 'Could not change the person';

  @override
  String get assetPeopleUseAsPicture => 'Use this face as their picture';

  @override
  String get assetPeoplePictureChanged => 'Picture changed';

  @override
  String get assetPeopleCouldNotChangePicture => 'Could not change the picture';

  @override
  String get assetPeopleEverywhere => 'Everywhere they appear';

  @override
  String get assetPeopleFindClips => 'Find clips with this person';

  @override
  String assetPeopleSimilarAdded(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n similar faces added',
      one: '1 similar face added',
    );
    return '$_temp0';
  }

  @override
  String get assetPeopleNoMoreLike => 'No more faces like these in this clip';

  @override
  String assetPeopleNameFaces(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: 'Name these $n faces', one: 'Name this face');
    return '$_temp0';
  }

  @override
  String get assetPeopleSelectLike => 'Select faces like this one';

  @override
  String get assetPeopleCopyTimecode => 'Copy the timecode';

  @override
  String get assetPeopleTimecodeCopied => 'Timecode copied';

  @override
  String assetPeopleCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n people', one: '1 person');
    return '$_temp0';
  }

  @override
  String get assetPeopleSomeToName => 'some to name';

  @override
  String get assetPeopleNotIdentified => 'Not identified yet';

  @override
  String assetPeopleFaces(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n faces', one: '1 face');
    return '$_temp0';
  }

  @override
  String get assetPeopleSimilarHint => 'Also pick the faces that look like the picked ones';

  @override
  String get assetPeoplePickFirst => 'Pick a face first';

  @override
  String get assetPeopleSelectSimilar => 'Select similar';

  @override
  String get assetPeopleClickHint => 'Click faces to pick them, then say who it is. Right-click for more.';

  @override
  String get assetPeopleTapHint => 'Tap faces to pick them, then say who it is. Touch and hold for more.';

  @override
  String get assetPeopleFacesNotIdentified => 'Faces not identified yet';

  @override
  String assetPeopleSelected(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n faces selected', one: '1 face selected');
    return '$_temp0';
  }

  @override
  String get assetPeopleWhoIsThis => 'Who is this?';

  @override
  String get assetPeoplePlayFirst => 'Play from their first appearance';

  @override
  String assetPeopleAppearances(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n appearances', one: '1 appearance');
    return '$_temp0';
  }

  @override
  String assetPeopleMoreFor(Object name) {
    return 'More for $name';
  }

  @override
  String get assetPeoplePrevious => 'Previous appearance';

  @override
  String get assetPeopleNext => 'Next appearance';

  @override
  String get assetPeopleAppearancesLabel => 'Appearances';

  @override
  String assetPeoplePlayFrom(Object tc) {
    return 'Play from $tc';
  }

  @override
  String assetPeopleAtMost(int n) {
    return 'At most $n faces at a time';
  }

  @override
  String assetPeopleFaceAt(Object media, Object tc) {
    return 'Face in $media at $tc';
  }

  @override
  String get assetPeopleAClip => 'a clip';

  @override
  String assetPeopleNamed(Object name) {
    return 'Named $name';
  }

  @override
  String get assetPeopleShownEverywhere => 'Shown everywhere they appear.';

  @override
  String get assetPeopleSaveName => 'Save name';

  @override
  String get assetPeopleSamePersonAs => 'Same person as';

  @override
  String assetPeopleMedia(int n) {
    return '$n media';
  }

  @override
  String assetPeopleNameThem(Object name) {
    return 'Name them “$name”';
  }

  @override
  String assetPeopleNewPerson(Object name) {
    return 'New person “$name”';
  }

  @override
  String assetPeopleFinding(int p) {
    return 'Finding faces… $p%';
  }

  @override
  String get assetPeopleWaiting => 'Waiting to find faces…';

  @override
  String get assetPeopleProgressLabel => 'Face analysis progress';

  @override
  String get assetPeopleDidNotFinish => 'Finding faces did not finish.';

  @override
  String get assetPeopleUnknown => 'Unknown';

  @override
  String get assetPeopleShowInPeople => 'Show in People';

  @override
  String get assetPeopleFacesOverlay => 'Faces';

  @override
  String get assetPeopleErrAlreadyAssigned =>
      'Some of these faces are already on another person. Take them off there first (Not this person), or merge the two people.';

  @override
  String get assetPeopleErrRejectionConflict =>
      'Someone said earlier that some of these faces are not this person. Assign them one by one to override that.';

  @override
  String get assetPeopleErrAlreadyCompleted => 'This media was already analysed.';

  @override
  String get assetPeopleErrJobExists => 'This media is already being analysed.';

  @override
  String get assetPeopleErrNotFailed => 'Only a failed analysis can be retried.';

  @override
  String get assetPeopleErrQueue => 'Analysis is not available right now. Try again later.';

  @override
  String get assetPeopleErrDisabled => 'Face recognition is off for this project.';

  @override
  String get assetPeopleOnScreen => 'People on screen';

  @override
  String assetPhoneOpenFolder(String name) {
    return 'Open folder “$name”';
  }

  @override
  String get assetPhoneHideFind => 'Hide find';

  @override
  String get playerOverlays => 'Overlays';

  @override
  String get playerShowOnPicture => 'Show on the picture';

  @override
  String get playerMarkOutSaveKey => 'Mark out (O): name and save the trim';

  @override
  String get playerLogSameFrame => 'In and out are on the same frame';

  @override
  String get playerLogSameFrameHint => 'Move the playhead, then set the out point.';

  @override
  String playerLogTrimNotSaved(String name) {
    return 'The trim “$name” was not saved';
  }

  @override
  String playerLogMarkerNotSaved(String name) {
    return 'The marker “$name” was not saved';
  }

  @override
  String get playerLogOpenAgain => 'Open it again';

  @override
  String get playerLogUndo => 'Undo';

  @override
  String get playerLogUndoFailed => 'Could not undo';

  @override
  String get playerLogSlow =>
      'Still saving: the server is slow. You can keep working; the bar closes when it is saved.';

  @override
  String get playerLogTrimFailed => 'The trim was not saved.';

  @override
  String get playerLogMarkerFailed => 'The marker was not saved.';

  @override
  String get playerLogNameKept => 'Your name is kept; press Enter to try again.';

  @override
  String playerLogSaveAs(String name) {
    return 'Save as “$name”';
  }

  @override
  String get playerLogSaveShare => 'Save & share';

  @override
  String get playerLogSaveShareTip => 'Save the trim, then share it as a clip (saved as a new asset in the background)';

  @override
  String get playerLogSaveKey => 'Save (Enter)';

  @override
  String get playerLogTryAgainKey => 'Try again (Enter)';

  @override
  String get playerTrimsNothing => 'Nothing to trim here';

  @override
  String get playerTrimsNoLength => 'These appearances have no length on the timeline.';

  @override
  String playerTrimsConfirm(int n, String name) {
    return 'Make $n trims of “$name”?';
  }

  @override
  String get playerTrimsMake => 'Make trims';

  @override
  String playerTrimsMadeOne(String name) {
    return 'Trim made: $name';
  }

  @override
  String playerTrimsMade(int n) {
    return '$n trims made';
  }

  @override
  String get playerTrimsWhere => 'Find them under Markers; share or export them from there.';

  @override
  String playerTrimsPartial(int n, int total) {
    return 'Only $n of $total trims were made';
  }

  @override
  String get playerTrimsFailed => 'Could not make the trims';

  @override
  String get timelineResizeTip => 'Drag to resize · double-click to fit';

  @override
  String get timelineResize => 'Resize the timeline';

  @override
  String timelineItemsHere(int n) {
    return '$n items here';
  }

  @override
  String get transcriptNoLicenseTitle => 'Speech to text is not available in this project';

  @override
  String get transcriptNoLicenseBody =>
      'The project\'s license does not include speech to text. Ask the project owner to add it.';

  @override
  String get transcriptNothingTitle => 'Nothing to transcribe';

  @override
  String get transcriptNoMediaBody => 'This asset has no media file.';

  @override
  String get transcriptNoMediaFile => 'This asset has no media file to transcribe.';

  @override
  String get transcriptQueued => 'Transcription queued';

  @override
  String get transcriptQueuedBody => 'Progress shows here and under Jobs.';

  @override
  String get transcriptStartFailed => 'Could not start the transcription';

  @override
  String get transcriptCorrected => 'Transcript corrected';

  @override
  String get transcriptSaveFailed => 'Could not save the correction';

  @override
  String get transcriptEditForbidden =>
      'You can no longer edit this transcript: the asset may be locked, or your permissions changed.';

  @override
  String get transcriptSegmentGone => 'This segment is no longer in the transcript. It has been reloaded.';

  @override
  String get transcriptTextRequired => 'The text cannot be empty.';

  @override
  String get transcriptMarkDescription => 'From the transcript';

  @override
  String transcriptMarkerAdded(String tc) {
    return 'Marker added at $tc';
  }

  @override
  String transcriptTrimAdded(String a, String b) {
    return 'Trim added: $a – $b';
  }

  @override
  String get transcriptMarkerFailed => 'Could not add the marker';

  @override
  String get transcriptTrimFailed => 'Could not add the trim';

  @override
  String get transcriptCopyWhole => 'Copy the whole transcript';

  @override
  String get transcriptSetInOut => 'Set in and out to this segment';

  @override
  String get transcriptCorrect => 'Correct the text';

  @override
  String get transcriptDoubleClick => 'Double-click';

  @override
  String get transcriptAddMarkerHere => 'Add marker here';

  @override
  String get transcriptMakeTrimOf => 'Make a trim of this segment';

  @override
  String get transcriptCopyText => 'Copy the text';

  @override
  String get transcriptCopyQuote => 'Copy as a quote with timecodes';

  @override
  String get transcriptFindClips => 'Find clips where this is said';

  @override
  String get transcriptSrt => 'Subtitles (.srt)';

  @override
  String get transcriptVtt => 'Web captions (.vtt)';

  @override
  String get transcriptTxtTimecodes => 'Text with timecodes (.txt)';

  @override
  String get transcriptTxtPlain => 'Plain text (.txt)';

  @override
  String get transcriptJson => 'Segments and timings (.json)';

  @override
  String get transcriptWhat => 'the transcript';

  @override
  String get transcriptLoading => 'Loading the transcript…';

  @override
  String get transcriptNoneYet => 'No transcript yet';

  @override
  String get transcriptNoneYetBody =>
      'Turn what is said into text you can read along with, search across the library, and export as captions.';

  @override
  String transcriptSegments(int n) {
    final intl.NumberFormat nNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String nString = nNumberFormat.format(n);

    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$nString segments', one: '$nString segment');
    return '$_temp0';
  }

  @override
  String transcriptTranscribedOn(String date) {
    return 'Transcribed $date';
  }

  @override
  String get transcriptLockedHint => 'The asset is locked: the transcript cannot be corrected.';

  @override
  String get transcriptFollowing => 'Following the playhead';

  @override
  String get transcriptFollowPlayhead => 'Follow the playhead';

  @override
  String get transcriptHideOnPicture => 'Hide the transcript on the picture';

  @override
  String get transcriptShowOnPicture => 'Show the transcript on the picture';

  @override
  String get transcriptMoreOptions => 'More transcript options';

  @override
  String get transcriptAgain => 'Transcribe again';

  @override
  String get transcriptNoMatch => 'No match';

  @override
  String get transcriptPrevMatch => 'Previous match';

  @override
  String get transcriptNextMatch => 'Next match';

  @override
  String get transcriptBackToPlayhead => 'Back to the playhead';

  @override
  String get transcriptSelectedText => 'Selected text';

  @override
  String get transcriptInOut => 'In / out';

  @override
  String get transcriptInOutHint => 'Set the in and out points to the selected segments';

  @override
  String get transcriptQuote => 'Quote';

  @override
  String transcriptRunning(int p) {
    return 'Transcribing… $p%';
  }

  @override
  String get transcriptWaiting => 'Waiting to transcribe…';

  @override
  String get transcriptStaysNote => 'The current transcript stays until the new one is ready.';

  @override
  String get transcriptProgress => 'Transcription progress';

  @override
  String get transcriptLastFailed => 'The last transcription failed.';

  @override
  String get transcriptKept => 'The transcript below was kept.';

  @override
  String transcriptCorrectAt(String tc) {
    return 'Correct the text at $tc';
  }

  @override
  String get transcriptEditHint => 'Enter to save · Esc to cancel';

  @override
  String get transcriptReplaceTitle => 'Replace the transcript?';

  @override
  String transcriptReplaceBody(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n segments', one: '$n segment');
    return 'This clip already has a transcript ($_temp0). If the new transcription succeeds, it replaces the current one, including any corrections. If it fails, the current transcript stays.';
  }

  @override
  String get transcriptShowOriginalHint => 'Show the original';

  @override
  String transcriptTranslateInto(String lang) {
    return 'Translate into $lang';
  }

  @override
  String get transcriptTranslate => 'Translate';

  @override
  String get transcriptHideSummary => 'Hide the summary';

  @override
  String get transcriptSummarize => 'Summarize';

  @override
  String get transcriptSummarizing => 'Summarizing…';

  @override
  String get transcriptCopySummary => 'Copy the summary';

  @override
  String transcriptTranslating(String lang, int done, int total) {
    return 'Translating into $lang… $done of $total';
  }

  @override
  String transcriptTranslated(String lang) {
    return 'Translated into $lang';
  }

  @override
  String get transcriptShowOriginal => 'Show original';

  @override
  String get transcriptTranslateFailed => 'Could not translate';

  @override
  String get transcriptSummarizeFailed => 'Could not summarize';

  @override
  String get browseShortcuts => 'Shortcuts';

  @override
  String get browseBookmarks => 'Bookmarks';

  @override
  String get browseToday => 'Today';

  @override
  String get browseWhatsNew => 'What\'s new';

  @override
  String get browseWhatsNewInFolders => 'What\'s new in folders you follow';

  @override
  String browseNNew(Object n) {
    return '$n new';
  }

  @override
  String get browseNewSinceYouLastLooked => 'New since you last looked';

  @override
  String browseNAssetsInAll(Object n) {
    return '$n assets in all';
  }

  @override
  String get browseThisFolderAndItsSubfolders => 'This folder and its subfolders';

  @override
  String get browseTheWholeLibrary => 'The whole library';

  @override
  String browseUpdatedWhen(Object when) {
    return 'Updated $when';
  }

  @override
  String browseNBookmarked(Object name) {
    return '“$name” bookmarked';
  }

  @override
  String get browseItShowsOnTheStartPage => 'It shows on the start page.';

  @override
  String browseBookmarkOnNRemoved(Object name) {
    return 'Bookmark on “$name” removed';
  }

  @override
  String browseNoLongerFollowingN(Object name) {
    return 'No longer following “$name”';
  }

  @override
  String browseFollowingN(Object name) {
    return 'Following “$name”';
  }

  @override
  String get browseNewFilesInItWillShow => 'New files in it will show under the bell and on the start page.';

  @override
  String get browseExportAsCsv => 'Export as CSV';

  @override
  String get browseRemoveBookmark => 'Remove bookmark';

  @override
  String get browseBookmark => 'Bookmark';

  @override
  String get browseUnfollow => 'Unfollow';

  @override
  String get browseFollowNewFiles => 'Follow new files';

  @override
  String get browseTranscodeFolder => 'Transcode folder';

  @override
  String get browseOneTranscodeJobQueued => '1 transcode job queued';

  @override
  String browseNTranscodeJobsQueued(int n) {
    return '$n transcode jobs queued';
  }

  @override
  String browseFilesInNAreTranscoded(Object folder) {
    return 'Files in “$folder” are transcoded when a process server is free.';
  }

  @override
  String get browseNothingToTranscode => 'Nothing to transcode';

  @override
  String browseNoFileInNNeedsTranscoding(Object folder) {
    return 'No file in “$folder” needs transcoding.';
  }

  @override
  String get browseCheckingTheFoldersTranscodeSettings => 'Checking the folder\'s transcode settings…';

  @override
  String get browseTheFoldersProcessingOptions => 'the folder\'s processing options';

  @override
  String get browseThisFolderHasNoTranscodePreset => 'This folder has no transcode preset';

  @override
  String get browseChooseOneInTheFoldersFileProcessing =>
      'Choose one in the folder\'s File processing settings, then transcode again.';

  @override
  String get browseTranscodeSettings => 'Transcode settings';

  @override
  String get browsePreset => 'Preset';

  @override
  String get browseLoading => 'Loading…';

  @override
  String browsePresetN(int id) {
    return 'Preset #$id';
  }

  @override
  String get browsePriority => 'Priority';

  @override
  String get browsePriorityHigh => 'High';

  @override
  String get browsePriorityNormal => 'Normal';

  @override
  String get browsePriorityLow => 'Low';

  @override
  String get browsePriorityManual => 'Manual';

  @override
  String browseQueueATranscodeJobForEvery(Object folder) {
    return 'Queue a transcode job for every file in “$folder”, with the folder\'s preset.';
  }

  @override
  String get browseChooseAPreset => 'Choose a preset';

  @override
  String get browseQueuing => 'Queuing…';

  @override
  String get browseTranscode => 'Transcode';

  @override
  String get browseCouldNotReadTheFolder => 'Could not read the folder';

  @override
  String browseRatedNOf5(int n) {
    return 'Rated $n of 5';
  }

  @override
  String get browseBookmarked => 'Bookmarked';

  @override
  String browseColourLabel(Object colour) {
    return '$colour label';
  }

  @override
  String get browseRate => 'Rate';

  @override
  String get browseMore => 'More';

  @override
  String get libOrganize => 'Organize';

  @override
  String get browseEdit => 'Edit';

  @override
  String get browseEditHint => 'Tags, metadata, rating or names of the selection';

  @override
  String get browseSelection => 'Selection';

  @override
  String get browseResults => 'Results';

  @override
  String browseContactSheetOfTheseN(int n) {
    return 'Contact sheet of these $n';
  }

  @override
  String browseExportTheseNAsCsv(int n) {
    return 'Export these $n as CSV';
  }

  @override
  String get browseGroupByMediaType => 'Group by media type';

  @override
  String get browseStopGroupingByMediaType => 'Stop grouping by media type';

  @override
  String get browseNoLabel => 'No label';

  @override
  String get browseClearRating => 'Clear rating';

  @override
  String get browseRateKeys => '1–5: rate, 0: clear';

  @override
  String get browseUploadFailed => 'Upload failed';

  @override
  String get browsePaused => 'Paused';

  @override
  String get browseWaiting => 'Waiting…';

  @override
  String get browsePause => 'Pause';

  @override
  String get browseResume => 'Resume';

  @override
  String get browseRemoveFromTheList => 'Remove from the list';

  @override
  String get browseUploading => 'Uploading…';

  @override
  String browseUploadingLeft(Object left) {
    return 'Uploading · $left left';
  }

  @override
  String get browseRemovedFromBookmarks => 'Removed from bookmarks';

  @override
  String browseNAssetsBookmarked(int n) {
    return '$n assets bookmarked';
  }

  @override
  String get browseCouldNotRemoveTheBookmark => 'Could not remove the bookmark';

  @override
  String get browseCouldNotBookmark => 'Could not bookmark';

  @override
  String browseNOfTotalWereNotChanged(int n, int total) {
    return '$n of $total were not changed.';
  }

  @override
  String get searchHideTheFilters => 'Hide the filters';

  @override
  String get searchFiltersTooltip => 'Filters: narrow by date, duration, people, tags and more';

  @override
  String get searchActiveFilters => 'Active filters';

  @override
  String searchNMoreFilters(int n) {
    return '$n more filters';
  }

  @override
  String get libOptLibraryOptions => 'Library options';

  @override
  String get libOptViewOptions => 'View options';

  @override
  String get libOptViewOptionsDescription =>
      'Shared with the Library. Folder options and file types are in the Library.';

  @override
  String get libOptGeneral => 'General';

  @override
  String get libOptView => 'View';

  @override
  String get libOptShow => 'Show';

  @override
  String get libOptRestoreDefaults => 'Restore defaults';

  @override
  String get libOptChangesApply => 'Changes apply right away.';

  @override
  String get libOptClickItems => 'Click items as follows';

  @override
  String get libOptOpenFolder => 'Open a folder';

  @override
  String get libOptOpenFolderSingleHint => 'One click opens it, like a web page.';

  @override
  String get libOptOpenFolderDoubleHint => 'One click selects it, a double-click opens it, like a desktop.';

  @override
  String get libOptSingleClick => 'Single click';

  @override
  String get libOptDoubleClick => 'Double-click';

  @override
  String get libOptOpenFile => 'Open a file';

  @override
  String get libOptOpenFileHint => 'What a double-click or Enter does. One click always shows it in the preview panel.';

  @override
  String get libOptAssetPage => 'Asset page';

  @override
  String get libOptQuickLook => 'Quick look';

  @override
  String get libOptNavigation => 'Navigation';

  @override
  String get libOptWhenOpens => 'When the library opens';

  @override
  String get libOptWhenOpensHint => 'What Library shows when no folder is chosen.';

  @override
  String get libOptStartFirst => 'The first folder';

  @override
  String get libOptStartLast => 'The last folder I used';

  @override
  String get libOptStartTop => 'All top-level folders';

  @override
  String get libOptShowTree => 'Show the folder tree';

  @override
  String get libOptShowTreeHint => 'The folders pane beside the files, on wide screens.';

  @override
  String get libOptBrowsing => 'Browsing';

  @override
  String get libOptLoadMore => 'Load more files';

  @override
  String get libOptAlsoInSearch => 'Also used in search results.';

  @override
  String get libOptAlsoInLibrary => 'Also used in the Library.';

  @override
  String get libOptWhileScrolling => 'While scrolling';

  @override
  String get libOptWithButton => 'With a button';

  @override
  String get libOptHoverPlay => 'Play videos when hovering';

  @override
  String get libOptHoverPlayHint => 'A muted preview plays under the pointer. Also used in search results.';

  @override
  String get libOptLayout => 'Layout';

  @override
  String get libOptThumbSizeHint => 'Also + and − on the keyboard.';

  @override
  String get libOptGroupHintLibrary =>
      'Video, photos, audio and documents under their own headings, where a folder shows no subfolders. Also used in search results.';

  @override
  String get libOptGroupHintBrowse =>
      'Video, photos, audio and documents under their own headings. Also used in the Library.';

  @override
  String get libOptFolderViews => 'Folder views';

  @override
  String get libOptPerFolder => 'Each folder keeps its own view';

  @override
  String get libOptPerFolderHint =>
      'A layout or sort you choose stays with that folder. The others use the layout above.';

  @override
  String get libOptApplyToAll => 'Apply to all folders';

  @override
  String get libOptApplyToAllTip => 'Use this folder\'s layout and sort everywhere';

  @override
  String get libOptResetAllFolders => 'Reset all folders';

  @override
  String get libOptCards => 'Cards';

  @override
  String get libOptShowFacts => 'Show file facts and age';

  @override
  String get libOptShowFactsHint => 'Frame size, frame rate, audio channels and file type under the name.';

  @override
  String get libOptShowBadges => 'Show status badges';

  @override
  String get libOptShowBadgesHint => 'Rating, bookmark, shortcut and resolution on the picture.';

  @override
  String get libOptShowFlags => 'Show P / T / F letters';

  @override
  String get libOptShowFlagsHint =>
      'Whether the proxy, thumbnail and fingerprint are ready. Face, text and transcript icons stay.';

  @override
  String get libOptShowExtensions => 'Show file extensions';

  @override
  String get libOptShowExtensionsHint => 'Interview.mp4 rather than Interview.';

  @override
  String get libOptThumbnails => 'Thumbnails';

  @override
  String get libOptFitHint => 'The whole picture, with bars when its shape differs.';

  @override
  String get libOptFillHint => 'Fill the card edge to edge; the edges may be cropped.';

  @override
  String get libOptFit => 'Fit';

  @override
  String get libOptFill => 'Fill';

  @override
  String get libOptFolders => 'Folders';

  @override
  String get libOptShowSubfolders => 'Show subfolders with the files';

  @override
  String get libOptShowSubfoldersHint => 'Folder cards come first. Off: reach subfolders from the folder tree.';

  @override
  String get libOptShowTypes => 'Show these file types';

  @override
  String get libOptShowAll => 'Show all';

  @override
  String get libOptTypesNote => 'Hidden types are left out of folder listings only; search still finds them.';

  @override
  String get libOptOtherItems => 'Other items';

  @override
  String get libOptShowShortcuts => 'Show shortcuts';

  @override
  String get libOptShowShortcutsHint => 'Links to assets that live in another folder.';

  @override
  String get libOptOnly => 'Only';

  @override
  String get libOptThisFolderOnly => 'This folder only';

  @override
  String get libOptOnCards => 'On cards';

  @override
  String get libOptNames => 'Names';

  @override
  String get libOptFactsAndAge => 'File facts and age';

  @override
  String get libOptStatusBadges => 'Status badges';

  @override
  String get libOptFileExtensions => 'File extensions';

  @override
  String get libOptFillThumbnails => 'Fill thumbnails';

  @override
  String get libOptFiles => 'Files';

  @override
  String get libOptDoubleClickQuickLook => 'Double-click opens Quick look';

  @override
  String get libOptSubfoldersWithFiles => 'Subfolders with the files';

  @override
  String get libOptOpenWithDoubleClick => 'Open with a double-click';

  @override
  String get libOptReset => 'Reset';

  @override
  String get libOptAllLibraryOptions => 'All library options';

  @override
  String get libOptAllViewOptions => 'All view options';

  @override
  String get libOptHiddenTip => 'Library options hide some file types here';

  @override
  String get libOptAllHidden => 'Everything here is hidden';

  @override
  String get libOptAllHiddenBody => 'Library options hide the file types in this folder.';

  @override
  String get libOptShowAllTypes => 'Show all file types';

  @override
  String libOptLayoutOf(String name) {
    return 'Layout of $name';
  }

  @override
  String libOptNFoldersOwnView(int n) {
    return '$n folders have their own view';
  }

  @override
  String libOptShowOnly(String type) {
    return 'Show only $type';
  }

  @override
  String libOptNHidden(String n) {
    return '$n hidden · Show all';
  }

  @override
  String bulkEditNAssets(int n) {
    return 'Edit $n assets';
  }

  @override
  String get bulkRating => 'Rating';

  @override
  String get bulkAddTags => 'Add tags';

  @override
  String get bulkSeparatedByCommas => 'Separated by commas';

  @override
  String get bulkAddTagsPlaceholder => 'e.g. flood, aerial';

  @override
  String get bulkTagsToAdd => 'Tags to add';

  @override
  String get bulkRemoveTags => 'Remove tags';

  @override
  String get bulkSeparatedAnyCase => 'Separated by commas; any case';

  @override
  String get bulkRemoveTagsPlaceholder => 'e.g. draft';

  @override
  String get bulkTagsToRemove => 'Tags to remove';

  @override
  String bulkAddsTags(String tags) {
    return 'Adds $tags';
  }

  @override
  String bulkRemovesTags(String tags) {
    return 'removes $tags';
  }

  @override
  String get bulkAnd => ' and ';

  @override
  String bulkOnNAssetsMatch(int n) {
    return 'on $n assets. Assets that already match are left as they are.';
  }

  @override
  String bulkUpdateNAssets(int n) {
    return 'Update $n assets';
  }

  @override
  String get bulkChooseField => 'Choose a field';

  @override
  String get bulkChange => 'Change';

  @override
  String get bulkSetTo => 'Set to';

  @override
  String bulkEmptiesField(String field, int n) {
    return 'Empties “$field” on $n assets.';
  }

  @override
  String bulkSetsField(String field, int n) {
    return 'Sets “$field” on $n assets; their other fields stay as they are.';
  }

  @override
  String get bulkRatingToGive => 'Rating to give';

  @override
  String bulkNOf5(int n) {
    return '$n of 5';
  }

  @override
  String bulkRatesN(int n, int stars) {
    return 'Rates $n assets $stars of 5.';
  }

  @override
  String bulkClearsRatingN(int n) {
    return 'Clears the rating of $n assets.';
  }

  @override
  String bulkRateN(int n) {
    return 'Rate $n assets';
  }

  @override
  String bulkClearNRatings(int n) {
    return 'Clear $n ratings';
  }

  @override
  String get bulkNewName => 'New name';

  @override
  String get bulkNamePattern => 'Name pattern';

  @override
  String get bulkInsert => 'Insert';

  @override
  String get bulkStartAt => 'Start at';

  @override
  String get bulkDigits => 'Digits';

  @override
  String get bulkEmptyNameShown => '(empty)';

  @override
  String get bulkEmptyName => 'Empty name';

  @override
  String get bulkSameNameAsAnother => 'Same name as another';

  @override
  String bulkAndNMore(int n) {
    return '…and $n more';
  }

  @override
  String get bulkSomeNamesEmpty => 'Some names would be empty.';

  @override
  String bulkSomeNamesSame(String token) {
    return 'Some names would be the same; add $token to number them.';
  }

  @override
  String bulkRenameNAssets(int n) {
    return 'Rename $n assets';
  }

  @override
  String bulkRatingN(int n, int stars) {
    return 'Rating $n assets $stars of 5';
  }

  @override
  String bulkClearingRatingN(int n) {
    return 'Clearing the rating of $n assets';
  }

  @override
  String get bulkAlreadyRatedSo => 'already rated so';

  @override
  String bulkRatedN(int n, int stars) {
    return 'Rated $n assets $stars of 5';
  }

  @override
  String bulkClearedRatingN(int n) {
    return 'Cleared the rating of $n assets';
  }

  @override
  String bulkUpdatingTagsN(int n) {
    return 'Updating the tags of $n assets';
  }

  @override
  String get bulkAlreadyUpToDate => 'already up to date';

  @override
  String bulkTagsUpdatedN(int n) {
    return 'Tags updated on $n assets';
  }

  @override
  String bulkClearingField(String field, int n) {
    return 'Clearing “$field” on $n assets';
  }

  @override
  String bulkSettingField(String field, int n) {
    return 'Setting “$field” on $n assets';
  }

  @override
  String get bulkFieldNotInMetadata => 'the field is not in its metadata';

  @override
  String get bulkNoPermission => 'no permission';

  @override
  String get bulkAlreadySetSo => 'already set so';

  @override
  String bulkClearedField(String field, int n) {
    return 'Cleared “$field” on $n assets';
  }

  @override
  String bulkSetField(String field, int n) {
    return 'Set “$field” on $n assets';
  }

  @override
  String bulkRenamingN(int n) {
    return 'Renaming $n assets';
  }

  @override
  String bulkRenamedN(int n) {
    return 'Renamed $n assets';
  }

  @override
  String bulkProgress(int i, int n) {
    return '$i of $n';
  }

  @override
  String get bulkUndo => 'Undo';

  @override
  String get bulkFailed => 'failed';

  @override
  String bulkSkipped(int n, String why) {
    return '$n skipped ($why).';
  }

  @override
  String get bulkNothingToChange => 'nothing to change';

  @override
  String bulkDoneFailed(int done, int n, int failed) {
    return '$done of $n done, $failed failed';
  }

  @override
  String get bulkRetryFailed => 'Retry failed';

  @override
  String bulkStoppedAfter(int done, int n) {
    return 'Stopped after $done of $n';
  }

  @override
  String get bulkUndoing => 'Undoing…';

  @override
  String bulkCouldNotUndo(int n) {
    return 'Could not undo $n changes';
  }

  @override
  String get bulkUndone => 'Undone';

  @override
  String get bulkTagNotThere => 'the tag is no longer there';

  @override
  String bulkRenamingTag(String from, String to) {
    return 'Renaming “$from” to “$to”';
  }

  @override
  String bulkRenamedTag(String from, String to, int n) {
    return 'Renamed “$from” to “$to” on $n assets';
  }

  @override
  String bulkRemovingTag(String tag) {
    return 'Removing “$tag”';
  }

  @override
  String bulkRemovedTag(String tag, int n) {
    return 'Removed “$tag” from $n assets';
  }

  @override
  String bulkMergeQuestion(String from, String to) {
    return 'Merge “$from” into “$to”?';
  }

  @override
  String bulkRenameQuestion(String from, String to) {
    return 'Rename “$from” to “$to”?';
  }

  @override
  String bulkChangesNAssets(int n) {
    return 'This changes $n assets. You can undo it from the notification afterwards.';
  }

  @override
  String get bulkMergeTags => 'Merge tags';

  @override
  String get bulkRenameTag => 'Rename tag';

  @override
  String bulkRemoveFromNQuestion(String tag, int n) {
    return 'Remove “$tag” from $n assets?';
  }

  @override
  String get bulkRemoveTagBody =>
      'The assets stay; only the tag is removed. You can undo it from the notification afterwards.';

  @override
  String get bulkTagPlaceholder => 'e.g. flood';

  @override
  String get bulkTagToFind => 'Tag to find';

  @override
  String bulkCheckingNofM(int done, int total) {
    return 'Checking $done of $total assets…';
  }

  @override
  String bulkNoAssetHasTag(String tag) {
    return 'No asset has the tag “$tag”.';
  }

  @override
  String bulkTagOnOne(String tag) {
    return '“$tag” is on 1 asset';
  }

  @override
  String bulkTagOnN(String tag, int n) {
    return '“$tag” is on $n assets';
  }

  @override
  String get bulkShowThem => 'Show them';

  @override
  String bulkOnlyFirstN(int n) {
    return 'Only the first $n assets with this tag are included.';
  }

  @override
  String get bulkAssetsWithTag => 'Assets with this tag';

  @override
  String get bulkNewTagName => 'New tag name';

  @override
  String bulkAlreadyExistsMerge(String to) {
    return '“$to” already exists: the two tags will be merged into one.';
  }

  @override
  String bulkMergeOnN(int n) {
    return 'Merge on $n assets';
  }

  @override
  String bulkRenameOnN(int n) {
    return 'Rename on $n assets';
  }

  @override
  String get bulkRemoveFromAll => 'Remove from all';

  @override
  String bulkTagEverywhere(String tag) {
    return 'Tag “$tag” everywhere';
  }

  @override
  String get bulkTagEverywhereBody => 'Rename, merge or remove this tag on every asset that has it.';

  @override
  String bulkTagInSelection(int n) {
    return 'Tags of $n assets';
  }

  @override
  String get bulkTagInSelectionBody => 'Rename, merge or remove a tag on the selected assets that have it.';

  @override
  String get bulkTagsSectionIntro =>
      'Find a tag to see where it is used, fix its spelling everywhere, merge it into another tag, or remove it. Changes are made asset by asset and can be undone.';

  @override
  String bulkExportNCsv(int n) {
    return 'Export $n assets as CSV';
  }

  @override
  String get bulkHeight => 'Height';

  @override
  String get bulkSizeMb => 'Size (MB)';

  @override
  String get bulkAddedBy => 'Added by';

  @override
  String bulkNCouldNotBeRead(int n) {
    return '$n assets could not be read completely';
  }

  @override
  String get bulkCellsEmpty => 'Their tag and metadata cells are empty.';

  @override
  String get bulkCouldNotExport => 'Could not export';

  @override
  String bulkReadingNofM(int done, int total) {
    return 'Reading $done of $total…';
  }

  @override
  String get bulkReadsPerAsset => 'Tags and metadata are read for each asset, which takes a moment for long lists.';

  @override
  String get bulkOpensIn => 'Opens in Excel, Numbers or Google Sheets.';

  @override
  String get bulkStop => 'Stop';

  @override
  String get bulkReadForEach => 'Read for each asset';

  @override
  String get bulkSelection => 'Selection';

  @override
  String get bulkExportAsCsv => 'Export as CSV';

  @override
  String bulkExportTheseNCsv(int n) {
    return 'Export these $n as CSV';
  }

  @override
  String get searchSizeUnder100MB => 'Under 100 MB';

  @override
  String get searchSize100MBTo1GB => '100 MB – 1 GB';

  @override
  String get searchSize1To10GB => '1 – 10 GB';

  @override
  String get searchSizeOver10GB => 'Over 10 GB';

  @override
  String get searchBookmarked => 'Bookmarked';

  @override
  String get searchNotBookmarked => 'Not bookmarked';

  @override
  String get searchChipRating => 'Rating';

  @override
  String get searchChipLabel => 'Label';

  @override
  String searchRatingOrMore(String stars) {
    return '$stars or more';
  }

  @override
  String searchRatedOrMore(int n) {
    return 'Rated $n or more';
  }

  @override
  String get searchColourLabel => 'Colour label';

  @override
  String get searchNobodyFoundYet => 'Nobody found yet. Analyse media from the People page.';

  @override
  String searchNobodyMatches(String query) {
    return 'Nobody matches “$query”';
  }

  @override
  String get searchPersonOnItsOwn => 'A person search shows every clip they appear in, on its own.';

  @override
  String get refineOnlyVideos => 'Only videos';

  @override
  String get refineOnlyPhotos => 'Only photos';

  @override
  String get refineOnlyDocuments => 'Only documents';

  @override
  String get refineOnly4K => 'Only 4K';

  @override
  String get refineLongerThan10Min => 'Longer than 10 min';

  @override
  String get refineShorterThan1Min => 'Shorter than 1 min';

  @override
  String get refineLast7Days => 'From the last 7 days';

  @override
  String get refineBiggerThan1GB => 'Bigger than 1 GB';

  @override
  String get typeGroupOtherFiles => 'Other files';

  @override
  String get ratingNotEditable => 'You cannot change the metadata of this asset.';

  @override
  String get ratingNoField => 'This asset has no Rating field.';

  @override
  String get ratingFieldNotCreated => 'The Rating field could not be created.';

  @override
  String get ratingGroupNotCreated => 'The Review group could not be created.';

  @override
  String get mpMoreActions => 'More actions';

  @override
  String get mpTabPresets => 'Presets';

  @override
  String get mpTabLinks => 'Links';

  @override
  String get mpTabSocial => 'Social';

  @override
  String get mpDetails => 'Details';

  @override
  String mpDeleteWhat(String what) {
    return 'Delete $what';
  }

  @override
  String get mpMembers => 'Members';

  @override
  String get mpChoices => 'Choices';

  @override
  String get mpPermAccess => 'Allowed';

  @override
  String get mpPermNone => 'No access';

  @override
  String get mpPermAll => 'Everything';

  @override
  String get mpPermAbout => 'About permissions';

  @override
  String get msNounVideo => 'videos';

  @override
  String get msNounImage => 'photos';

  @override
  String get msNounAudio => 'audio files';

  @override
  String get msNounDocument => 'documents';

  @override
  String get msNounGraphics => 'graphics';

  @override
  String get msNounCaption => 'captions';

  @override
  String get msNounFile => 'other files';

  @override
  String get msAllMedia => 'All media';

  @override
  String get msAllMediaTypes => 'All media types';

  @override
  String get msUsedFor => 'Used for';

  @override
  String get msGroupsDesc =>
      'Tabs of fields on the asset page. Select a group to choose its fields and the media types it is for.';

  @override
  String msGroupUsedFor(String group, String types) {
    return '$group is used for $types';
  }

  @override
  String msGroupUsedForAll(String group) {
    return '$group is used for all media types';
  }

  @override
  String msOnlyTypesShow(String types) {
    return 'Only $types show this group. Other assets keep any values they already have, folded away at the bottom.';
  }

  @override
  String get msEveryAssetShows =>
      'Every asset shows this group. Choose types to keep it off assets it does not fit, like “Director” on a document.';

  @override
  String msGroupsFor(String type) {
    return 'Groups for $type';
  }

  @override
  String get msCopyHint => 'Copy this asset\'s metadata, then paste it onto other assets';

  @override
  String msChooseFieldsCopiedFrom(String source) {
    return 'Choose fields copied from “$source”';
  }

  @override
  String msNoGroupsFor(String type) {
    return 'No metadata groups for $type';
  }

  @override
  String get msNoGroupsForBody =>
      'An administrator chooses which media types each group is for in Manage → Metadata → Groups.';

  @override
  String msNotUsuallyUsedFor(String type, int n) {
    return 'Not usually used for $type ($n)';
  }

  @override
  String get msOtherTypesHaveValues => 'These groups are for other media types, but this asset has values in them.';

  @override
  String msNothingToCopy(String name) {
    return '“$name” has no metadata to copy';
  }

  @override
  String get msFillInFirst => 'Fill in its fields in the Metadata tab first.';

  @override
  String get msFieldsNotInMetadata => 'the fields are not in its metadata';

  @override
  String msGroupNotUsedFor(String group, String type) {
    return '“$group” is not used for $type';
  }

  @override
  String get msAlreadyHaveValues => 'its fields already have values';

  @override
  String get msAlreadyHasTheseValues => 'it already has these values';

  @override
  String get msNothingToPaste => 'nothing to paste';

  @override
  String get msPastingMetadata => 'Pasting metadata';

  @override
  String msPastedOnto(String name) {
    return 'Pasted metadata onto “$name”';
  }

  @override
  String msPastedOntoN(int n) {
    return 'Pasted metadata onto $n assets';
  }

  @override
  String get msOneField => '1 field';

  @override
  String msNFields(int n) {
    return '$n fields';
  }

  @override
  String get msCountingAssets => 'Counting assets…';

  @override
  String get msNoAssetsToPasteOnto => 'No assets to paste onto';

  @override
  String msOnto(String name) {
    return 'Onto “$name”';
  }

  @override
  String msOntoFolder(int n, String folder) {
    return 'Onto the $n assets in “$folder”';
  }

  @override
  String msOntoN(int n) {
    return 'Onto $n assets';
  }

  @override
  String get msPasteDescription => 'Choose the fields to paste. Nothing changes until you press Paste.';

  @override
  String msPasteFields(String fields) {
    return 'Paste $fields';
  }

  @override
  String msPasteFieldsOntoN(String fields, int n) {
    return 'Paste $fields onto $n assets';
  }

  @override
  String get msTheFoldersAssets => 'the folder\'s assets';

  @override
  String get msNotUsuallyUsedForThese => 'Not usually used for these assets';

  @override
  String get msNotUsedForThese => 'Not used for these assets';

  @override
  String msAlsoOnto(String types) {
    return 'Also onto $types';
  }

  @override
  String msReachSkips(int r, int n, String types) {
    return '$r of $n assets · skips $types';
  }

  @override
  String get msTheirValues => 'Their values';

  @override
  String get msReplaceHint => 'The pasted values replace what the assets have';

  @override
  String get msOnlyFillEmpty => 'Only fill empty fields';

  @override
  String get msOnlyFillEmptyHint => 'Fields that already have a value are kept';

  @override
  String get msAlsoPasteOffType => 'Also paste onto assets a group is not used for';

  @override
  String get msFillNote => 'Fields that already have a value are kept. You can undo the paste afterwards.';

  @override
  String get msReplaceNote => 'Fields you don\'t tick are kept as they are. You can undo the paste afterwards.';

  @override
  String msNFieldsFrom(int n, String source) {
    return '$n fields from “$source”';
  }

  @override
  String msFieldN(int n) {
    return 'Field $n';
  }

  @override
  String get msRemoveThisField => 'Remove this field';

  @override
  String get msAddAnotherField => 'Add another field';

  @override
  String msSomeSkipped(int r, int n, String group, String types) {
    return 'For $r of the $n assets: “$group” is not used for $types, so those are skipped.';
  }

  @override
  String msNoneGetsIt(String group, String types) {
    return '“$group” is not used for $types: none of these assets gets it.';
  }

  @override
  String msChangesSome(String fields, int r, int n) {
    return 'Changes $fields on $r of $n assets; the rest are skipped. Fields you don\'t list stay as they are.';
  }

  @override
  String msChangesAll(String fields, int n) {
    return 'Changes $fields on $n assets. Fields you don\'t list stay as they are.';
  }

  @override
  String msSettingNFields(int f, int n) {
    return 'Setting $f fields on $n assets';
  }

  @override
  String msSetNFields(int f, int n) {
    return 'Set $f fields on $n assets';
  }

  @override
  String get pgShActionFailed =>
      'Could not complete this action. Check your access, media availability and link settings, then try again.';

  @override
  String get pgShUnexpected => 'The service returned an unexpected response. Refresh the links to check the result.';

  @override
  String get pgShAddPeople => 'Add people';

  @override
  String get pgShAddPeoplePlaceholder => 'Add people by name or email';

  @override
  String get pgShAnyoneWithLink => 'Anyone with the link';

  @override
  String get pgShSelectedPeople => 'Selected people';

  @override
  String get pgShWhoCanOpen => 'Who can open it';

  @override
  String get pgShLinkLabel => 'Link';

  @override
  String pgShNPeople(int n) {
    return '$n people';
  }

  @override
  String get pgShOnePerson => '1 person';

  @override
  String get pgShNoOne => 'No one: this link can\'t be opened';

  @override
  String get pgShNoOneFound => 'No one found';

  @override
  String get pgShSearching => 'Searching…';

  @override
  String get pgShNoteLabel => 'Note';

  @override
  String get pgShNoLinksHere => 'No links here';

  @override
  String get pgShOnlyChosen =>
      'Only the people you choose can open it, after signing in with their Easy MAM account. Playback works once a preview is ready.';

  @override
  String get pgShOpenToAnyone => 'Open to anyone';

  @override
  String get pgShOpenToAnyoneTitle => 'Make this link open to anyone?';

  @override
  String get pgShOpenToAnyoneBody => 'Anyone with the link will be able to view it without signing in.';

  @override
  String get pgShPeople => 'People';

  @override
  String get pgShPickSomeone => 'Pick at least one person.';

  @override
  String get pgShRecipientsInvalid =>
      'Some of these people can\'t receive links (their account is inactive or has no project). Remove them and try again.';

  @override
  String pgShRemovePerson(String name) {
    return 'Remove $name';
  }

  @override
  String get pgShSendToChosen => 'Send it to the people you chose. They sign in to open it.';

  @override
  String pgShUpToPeople(int n) {
    return 'Up to $n people';
  }

  @override
  String get pgAssets => 'Assets';

  @override
  String get pgBookmarks => 'Bookmarks';

  @override
  String get pgColAdded => 'Added';

  @override
  String get pgCouldNotLoadBookmarks => 'Could not load bookmarks';

  @override
  String get pgCouldNotRemoveBookmark => 'Could not remove the bookmark';

  @override
  String get pgFolders => 'Folders';

  @override
  String get pgNameAZ => 'Name A–Z';

  @override
  String get pgNewestFirst => 'Newest first';

  @override
  String get pgNoBookmarksTitle => 'No bookmarks yet';

  @override
  String get pgNoBookmarksBody =>
      'Bookmark assets with B, or choose Bookmark in the menu of an asset or folder, to find them here.';

  @override
  String get pgNoMatchingBookmarks => 'No matching bookmarks';

  @override
  String get pgRemoveBookmark => 'Remove bookmark';

  @override
  String pgRemoveNBookmarks(int n) {
    return 'Remove $n bookmarks';
  }

  @override
  String get pgSortBy => 'Sort by';

  @override
  String get pgHelpAbout => 'About Easy MAM';

  @override
  String get pgHelpAppVersion => 'App version';

  @override
  String get pgHelpDeployment => 'Deployment';

  @override
  String get pgHelpApi => 'API';

  @override
  String get pgHelpGetAround => 'Get around';

  @override
  String get pgHelpGetAroundBody =>
      'Every action has a keyboard shortcut, and the command palette finds any command by name.';

  @override
  String get pgHelpShortcuts => 'Keyboard shortcuts';

  @override
  String get pgHelpPalette => 'Command palette';

  @override
  String get pgHelpSettings => 'Settings';

  @override
  String get pgHelpReleaseNotes => 'Release notes';

  @override
  String get pgHelpSearchNotes => 'Search the release notes';

  @override
  String get pgHelpNotesWhat => 'the release notes';

  @override
  String pgHelpNoMatch(String q) {
    return 'No release mentions “$q”.';
  }

  @override
  String get pgHelpNoNotes => 'No release notes yet.';

  @override
  String get pgHelpThisVersion => 'This version';

  @override
  String pgHelpNNotes(int n) {
    return '$n notes';
  }

  @override
  String get pgHelpFeatures => 'Features';

  @override
  String get pgHelpImprovements => 'Improvements';

  @override
  String get pgHelpFixes => 'Fixes';

  @override
  String get pgJobTypeThumbnail => 'Thumbnail';

  @override
  String get pgJobTypeProxy => 'Proxy';

  @override
  String get pgJobTypeTranscode => 'Transcode';

  @override
  String get pgJobTypeQuality => 'Quality check';

  @override
  String get pgJobTypeVisual => 'Visual search index';

  @override
  String get pgJobTypeSpeech => 'Speech to text';

  @override
  String get pgJobTypeFingerprint => 'Fingerprint';

  @override
  String get pgJobTypeFace => 'Face recognition';

  @override
  String get pgJobTypeOcr => 'Text in picture (OCR)';

  @override
  String get pgJobSucceeded => 'Succeeded';

  @override
  String get pgJobCanceled => 'Canceled';

  @override
  String get pgWindowTitle => 'Processing window';

  @override
  String pgWindowBody(int n) {
    return '$n jobs run only between these times each day (server time). Use it to keep heavy work out of busy hours.';
  }

  @override
  String get pgWindowFrom => 'From';

  @override
  String get pgWindowTo => 'Until';

  @override
  String get pgWindowAnyTime => 'Any time';

  @override
  String get pgWindowSave => 'Save window';

  @override
  String get pgWindowSet => 'Processing window set';

  @override
  String get pgWindowCleared => 'Processing window cleared';

  @override
  String get pgWindowFailed => 'Could not change the schedule';

  @override
  String get pgWindowButton => 'Window';

  @override
  String get pgTimeRange => 'Time range';

  @override
  String get pgCustomRange => 'Time range';

  @override
  String get pgCustomRangeMenu => 'Custom range…';

  @override
  String get pgWindowMenu => 'Processing window';

  @override
  String get pgColWindow => 'Window';

  @override
  String get pgPsSharedWithYou => 'Shared with you';

  @override
  String pgPsAvailableUntil(String date) {
    return 'Available until $date';
  }

  @override
  String get pgPsSignOut => 'Sign out';

  @override
  String get pgPsSignIn => 'Sign in';

  @override
  String get pgPsSignInTitle => 'Sign in to open this link';

  @override
  String get pgPsSignInBody =>
      'This link is shared with specific people. Sign in with your Easy MAM account to open it.';

  @override
  String get pgPsNoAccessTitle => 'You don\'t have access to this link';

  @override
  String pgPsNoAccessNamed(String name) {
    return 'It isn\'t shared with $name. Ask the person who shared it to add you, or sign in with another account.';
  }

  @override
  String get pgPsNoAccessBody =>
      'It isn\'t shared with this account. Ask the person who shared it to add you, or sign in with another account.';

  @override
  String get pgPsAnotherAccount => 'Use another account';

  @override
  String get pgPsExpiredTitle => 'This link has expired';

  @override
  String get pgPsExpiredBody => 'Ask the person who shared it for a new one.';

  @override
  String get pgPsOriginTitle => 'This shared content can\'t be opened here';

  @override
  String get pgPsOriginBody => 'This site isn\'t allowed to open media of this link. Contact your administrator.';

  @override
  String get pgPsUnavailableTitle => 'This shared content is no longer available.';

  @override
  String get pgPsUnavailableBody =>
      'The link may have expired, been revoked, or reached its limit. Ask the person who shared it for a new one.';

  @override
  String get pgPsErrorTitle => 'Unable to load shared content.';

  @override
  String get pgPsErrorBody => 'Check your connection and try again.';

  @override
  String get pgPsTryAgain => 'Try again';

  @override
  String get pgPsOpening => 'Opening the shared link…';

  @override
  String get pgPsLoading => 'Loading…';

  @override
  String get pgPsPlay => 'Play';

  @override
  String get pgPsPause => 'Pause';

  @override
  String get pgPsDownload => 'Download';

  @override
  String get pgPsBack => 'Back';

  @override
  String pgPsNItems(int n) {
    return '$n items';
  }

  @override
  String get pgPsEmptyFolder => 'This folder is empty.';

  @override
  String get pgPsPrevious => 'Previous';

  @override
  String get pgPsNext => 'Next';

  @override
  String pgPsPageOf(int n, int total) {
    return 'Page $n of $total';
  }

  @override
  String get pgPsPlayLimit => 'This link has reached its play limit.';

  @override
  String get pgPsDownloadLimit => 'This link has reached its download limit.';

  @override
  String get pgPsDownloadNotAllowed => 'Downloading is not allowed for this link.';

  @override
  String get pgPsProcessing => 'This media is still being prepared. Try again in a few minutes.';

  @override
  String get pgPsMediaMissing => 'This media is not available right now.';

  @override
  String get pgDropTo => 'Drop to upload to';

  @override
  String get pgDropChooseNext => 'Drop to upload. You choose the folder next.';

  @override
  String get pgDropKeepStructure => 'Folders keep their structure · drop on a folder to upload into it';

  @override
  String get pgDropFilesAndFolders => 'Files and folders';

  @override
  String get seqPlayAsSequence => 'Play as sequence';

  @override
  String get seqTitle => 'Image sequence';

  @override
  String get seqNothingHere => 'No image sequence here';

  @override
  String get seqNothingHereBody =>
      'A sequence is three or more images numbered in order, like shot_010.1001.png, shot_010.1002.png. Play one from a folder\'s menu or from a selection of frames.';

  @override
  String get seqSequence => 'Sequence';

  @override
  String get seqFullImagesTip => 'Full images look best; thumbnails load faster';

  @override
  String get seqThumbnailsOnlyTip =>
      'These frames are not a format the browser can show: they play from their thumbnails';

  @override
  String get seqFullImages => 'Full images';

  @override
  String seqFrameN(int n) {
    return 'Frame $n';
  }

  @override
  String seqFrameMissing(int n) {
    return 'Frame $n is missing';
  }

  @override
  String get seqLoadingFrames => 'Loading frames';

  @override
  String get seqFirstFrame => 'First frame (Home)';

  @override
  String get seqLastFrame => 'Last frame (End)';

  @override
  String seqNFrames(int n) {
    return '$n frames';
  }

  @override
  String seqNMissing(int n) {
    return '$n missing';
  }

  @override
  String seqNUnreadable(int n) {
    return '$n could not be read';
  }

  @override
  String seqLoadingNOfTotal(int n, int total) {
    return 'Loading $n of $total';
  }

  @override
  String get seqLoopOn => 'Loop is on';

  @override
  String get seqLoopOff => 'Loop is off';

  @override
  String get seqOpenThisFrame => 'Open this frame';

  @override
  String seqSecondsPerFrame(String n) {
    return '$n s per frame';
  }

  @override
  String get secSection => 'Security';

  @override
  String get secSectionDesc => 'Your authenticator app, which approves sensitive actions.';

  @override
  String get secErrInvalidCode => 'That code was not accepted. Enter a new current code from your authenticator.';

  @override
  String get secErrRateLimited => 'Too many attempts. Wait a moment before trying again.';

  @override
  String get secErrSetupExpired => 'The setup code expired. Scan the new QR code and enter the code it shows.';

  @override
  String get secErrSetupRequired => 'Set up your authenticator first.';

  @override
  String get secAlreadyOn => 'Your authenticator is already set up.';

  @override
  String get secAlreadyOff => 'Your authenticator is already off.';

  @override
  String get secErrSessionChanged => 'The project session changed. Start again.';

  @override
  String get secErrProofInvalid => 'Approval expired or was rejected. Use a new authenticator code to approve again.';

  @override
  String get secErrProofReused => 'That approval has already been used. Use a new authenticator code to approve again.';

  @override
  String get secErrRequired => 'Approval is required again. Use a new authenticator code.';

  @override
  String get secErrUnreachable => 'The authenticator service could not be reached. Check the connection and try again.';

  @override
  String get secErrSession => 'Your session could not be verified. Sign in again, then retry.';

  @override
  String get secErrForbidden => 'You are not allowed to approve this action in this project.';

  @override
  String get secErrNoService =>
      'This server does not offer authenticator approval (the MFA service was not found). Ask your administrator to check the API gateway.';

  @override
  String secErrServer(int status) {
    return 'The authenticator service had a problem (HTTP $status). Try again in a moment.';
  }

  @override
  String get secErrFailed => 'Could not complete this action.';

  @override
  String get secSetupStep1 =>
      'Open an authenticator app on your phone, such as Google Authenticator, Microsoft Authenticator, 1Password or Authy.';

  @override
  String get secSetupStep2 => 'Scan this QR code with the app. If you can\'t scan it, enter the setup key instead.';

  @override
  String get secSetupStep2Touch => 'Add Easy MAM to the app with the button below, or by entering the setup key.';

  @override
  String get secSetupStep3 => 'Enter the six-digit code the app shows for Easy MAM.';

  @override
  String get secOpenInApp => 'Open in authenticator app';

  @override
  String get secSetupKey => 'Setup key';

  @override
  String get secKeyCopied => 'Setup key copied';

  @override
  String secSetupValid(String time) {
    return 'This setup code is valid for $time.';
  }

  @override
  String get secSetupRenewing => 'Getting a new setup code…';

  @override
  String secTooMany(String time) {
    return 'Too many attempts. Try again in $time.';
  }

  @override
  String get secUnavailable => 'Authenticator approval is not available';

  @override
  String get secUnavailableBody =>
      'This server does not offer authenticator approval. Ask your administrator if you expected it.';

  @override
  String get secAuthenticatorApp => 'Authenticator app';

  @override
  String get secAuthenticator => 'Authenticator';

  @override
  String get secIntro =>
      'Sensitive actions are approved with a six-digit code from an authenticator app on your phone, so nobody else can do them with just your session.';

  @override
  String secSetUpOn(String date) {
    return 'Set up on $date.';
  }

  @override
  String get secSetUpDone => 'Set up.';

  @override
  String get secNotSetUp => 'Not set up yet. You can do it now, or the first time an action asks for it.';

  @override
  String get secNewPhone =>
      'Got a new phone? Turn the authenticator off with a code from your current phone, then set it up again on the new one.';

  @override
  String get secSetUpButton => 'Set up authenticator';

  @override
  String get secNeedApproval => 'Actions that need approval';

  @override
  String get secPurge => 'Permanently deleting from the Recycle Bin';

  @override
  String get secPurgeHint => 'Always asks for a current code, because it cannot be undone.';

  @override
  String get secOnTitle => 'Authenticator is on';

  @override
  String get secOnBody => 'From now on, actions that need approval ask for a code from your authenticator app.';

  @override
  String get secKeepApp => 'Keep the app on your phone. If you lose it, ask your project administrator for help.';

  @override
  String get secPreparing => 'Preparing your setup code…';

  @override
  String get secTurnOffTitle => 'Turn off the authenticator?';

  @override
  String get secTurnOffBody =>
      'Enter a current code from your authenticator app to confirm. The next action that needs approval will ask you to set one up again.';

  @override
  String get secMfaDeleteOne =>
      'Permanently deleting this item cannot be undone. Approve it with a code from your authenticator app.';

  @override
  String get secMfaSetupBody =>
      'Permanently deleting is approved with a code from an authenticator app. Set one up once; after that, a code is all it takes.';

  @override
  String get secMfaEnrolled =>
      'Your authenticator is set up. Each code works once, so enter the next code your app shows to approve the deletion.';

  @override
  String get secMfaOpenApp => 'Open your authenticator app and enter the code for Easy MAM.';

  @override
  String get secMfaLost => 'Lost access to your authenticator? Ask your project administrator for help.';

  @override
  String secMfaNextCode(String time) {
    return 'Next code in $time';
  }

  @override
  String get caiTitle => 'Connect your AI assistant';

  @override
  String get caiIntro =>
      'Let your AI assistant search, log trims, find people and share from this library. It works through the Easy MAM MCP server, with a token that acts as you.';

  @override
  String get caiToken => 'Token';

  @override
  String get caiStepToken => '1. Your token';

  @override
  String get caiNoTokenApi =>
      'This server cannot issue tokens yet. Ask your administrator for one, then put it in the setup below.';

  @override
  String get caiAccess => 'Token access';

  @override
  String get caiSearchRead => 'Search and read';

  @override
  String get caiCanChange => 'Can also change';

  @override
  String get caiCreate => 'Create token';

  @override
  String get caiCreateFailed => 'Could not create the token';

  @override
  String get caiCopyNow => 'Copy it now: it is shown only once. It is already in the setup below.';

  @override
  String get caiScopeWrite => 'Can change';

  @override
  String get caiScopeRead => 'Read only';

  @override
  String get caiNoExpiry => 'no expiry';

  @override
  String caiUntil(String date) {
    return 'until $date';
  }

  @override
  String caiRevokeName(String name) {
    return 'Revoke $name';
  }

  @override
  String get caiRevokeTitle => 'Revoke this token?';

  @override
  String get caiRevokeBody => 'AI tools using it stop working at once.';

  @override
  String get caiRevoke => 'Revoke';

  @override
  String get caiRevokeFailed => 'Could not revoke the token';

  @override
  String get caiSetup => 'Setup';

  @override
  String get caiStepAssistant => '2. Your assistant';

  @override
  String get caiClaudeDesktop => 'Claude Desktop: add to claude_desktop_config.json';

  @override
  String get caiClaudeCode => 'Claude Code: run once';

  @override
  String get caiMcpAddress => 'MCP server address';

  @override
  String get caiMcpHint => 'Where the Easy MAM MCP server runs in HTTP mode (node server.mjs --http 8765).';

  @override
  String get caiTest => 'Test';

  @override
  String get caiMcpOk => 'The MCP server answers.';

  @override
  String get caiMcpFail => 'No answer from the MCP server at this address.';

  @override
  String get caiChatGpt => 'ChatGPT → Settings → Connectors → Add: server URL (bearer token: your MCP_HTTP_TOKEN)';

  @override
  String get caiCustomGpt => 'Custom GPT → Actions → Import from URL';

  @override
  String get caiGemini => 'Gemini CLI: add to ~/.gemini/settings.json';

  @override
  String get caiExample =>
      'Then ask, for example: “Find interviews with Osman from last month and make trims of only his parts.”';

  @override
  String get caiCopy => 'Copy';

  @override
  String get setThumbSize => 'Thumbnail size';

  @override
  String get setCardLabels => 'Names under thumbnails';

  @override
  String get setTypeTint => 'Colour by media type';

  @override
  String get setTypeTintHint =>
      'Cards and rows take a light tint of their type: video, photos, audio, documents. Change the colours under Colours.';

  @override
  String get setTintOff => 'Off';

  @override
  String get setTintSubtle => 'Subtle';

  @override
  String get setTintStrong => 'Strong';

  @override
  String get setGroupByType => 'Group results by media type';

  @override
  String get setGroupByTypeHint => 'Video, photos and documents under their own headings.';

  @override
  String get setBrowsing => 'Browsing';

  @override
  String get setHoverPlay => 'Play video on hover';

  @override
  String get setHoverPlayHint => 'Muted preview when the pointer rests on a video; move across the card to scrub.';

  @override
  String get setFilterPanel => 'Filter panel';

  @override
  String get setFilterPanelHint => 'Docked beside the results on wide screens.';

  @override
  String get setPaging => 'Loading results';

  @override
  String get setPagingScroll => 'Infinite scroll';

  @override
  String get setPagingButton => 'Load more button';

  @override
  String get setMediaMatch => 'Find by media: minimum match';

  @override
  String get setMediaMatchHint =>
      'Results must match at least this much: fingerprint matches and pictures that look alike. Lower finds more, higher finds closer matches.';

  @override
  String setMediaMatchDefault(int n) {
    return '$n% (default)';
  }

  @override
  String get setOnDeviceAi => 'On-device AI';

  @override
  String get setOnDeviceAiPrivacy =>
      'Runs on this computer with the app\'s own models. Media never leaves it, and it works offline once downloaded.';

  @override
  String get setUseOnDeviceAi => 'Use on-device AI';

  @override
  String setColours(String theme) {
    return 'Colours ($theme theme)';
  }

  @override
  String get setDark => 'dark';

  @override
  String get setLight => 'light';

  @override
  String get setResetColours => 'Reset colours';

  @override
  String get setLiveUpdates => 'Live updates';

  @override
  String get setNotAvailable => 'Not available';

  @override
  String get setResetSettings => 'Reset settings';

  @override
  String get setResetSettingsHint => 'Back to the defaults; the models you chose and developer mode stay.';

  @override
  String get setReset => 'Reset';

  @override
  String get mgIntegrations => 'Integrations';

  @override
  String get mgAi => 'AI & API';

  @override
  String get mgAiDesc => 'Connect ChatGPT, Claude or Gemini; API tokens for AI tools.';

  @override
  String mgFolders(String n) {
    return '$n folders';
  }

  @override
  String get mgFoldersLabel => 'Folders';

  @override
  String mgFiles(String n) {
    return '$n files';
  }

  @override
  String mgStoredFiles(String n) {
    return '$n stored files';
  }

  @override
  String get mgStorageUsed => 'Storage used';

  @override
  String get mgPreparing => 'Preparing';

  @override
  String get mgPreparingBody => 'Preparing statistics. The first figures appear within a few minutes.';

  @override
  String mgUpdated(String when) {
    return 'Updated $when';
  }

  @override
  String get mgTotals => 'Library totals';

  @override
  String get mgArchived => 'Archived';

  @override
  String get mgVideo => 'Video';

  @override
  String get mgAudio => 'Audio';

  @override
  String get mgImages => 'Images';

  @override
  String get mgInRecycleBin => 'In the recycle bin';

  @override
  String get mgSpaceUsed => 'Space used';

  @override
  String get mgOriginals => 'Originals';

  @override
  String get mgTranscodes => 'Transcodes';

  @override
  String get mgProxies => 'Proxies (HLS included)';

  @override
  String get mgThumbnails => 'Thumbnails';

  @override
  String get mgPendingDeletion => 'Waiting to be deleted';

  @override
  String mgOriginalsOutputs(String n, String m) {
    return '$n original files · $m transcoded outputs';
  }

  @override
  String get mgProcessingJobs => 'Processing jobs';

  @override
  String get mgLive => 'Live';

  @override
  String get mgNoJobs => 'No processing jobs yet.';

  @override
  String get mgJobName => 'Job name';

  @override
  String get mgWaiting => 'Waiting';

  @override
  String get mgCanceled => 'Canceled';

  @override
  String get mgFilesDone => 'Files done';

  @override
  String get setMobileData => 'Mobile data';

  @override
  String get setLegalPolicies => 'Legal policies';

  @override
  String get phoneInfoResults => 'Results';

  @override
  String get phoneInfoItems => 'Items';

  @override
  String get phoneInfoHidden => 'Hidden';

  @override
  String get phoneInfoLibrary => 'Library';

  @override
  String get phoneSearchVisual => 'Visual search';

  @override
  String get phoneSearchByMedia => 'Search by image or video';

  @override
  String get phoneSearchByClip => 'Search by video clip';

  @override
  String get phoneSearchEverywhere => 'Search all folders';

  @override
  String get phoneOptFacts => 'File facts';

  @override
  String get phoneOptBadges => 'Badges';

  @override
  String get phoneOptExtensions => 'Extensions';

  @override
  String get phoneOptSubfolders => 'Subfolders';

  @override
  String get phoneOptPerFolder => 'View per folder';

  @override
  String get phoneOptAll => 'All options';

  @override
  String get phonePeopleIntro => 'Name someone once to find every clip with them.';

  @override
  String get phonePeopleAnalyse => 'Analyse';

  @override
  String phoneViewLayout(String name) {
    return 'Layout: $name';
  }

  @override
  String get phoneViewGroup => 'Group by type';

  @override
  String get phoneViewActions => 'Actions';

  @override
  String get cshA4Landscape => 'A4 landscape';

  @override
  String get cshA4Portrait => 'A4 portrait';

  @override
  String get cshBack => 'Back';

  @override
  String get cshCouldNotPrint => 'Could not make the PDF';

  @override
  String get cshDateAdded => 'Date added';

  @override
  String get cshDescription => 'Description';

  @override
  String get cshDuration => 'Duration';

  @override
  String get cshFrameSize => 'Frame size and file';

  @override
  String cshItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count items', one: '1 items');
    return '$_temp0';
  }

  @override
  String get cshLetterLandscape => 'Letter landscape';

  @override
  String get cshLetterPortrait => 'Letter portrait';

  @override
  String get cshName => 'Name';

  @override
  String get cshNothingToPrint => 'Nothing to print';

  @override
  String get cshNothingToPrintBody =>
      'Open a contact sheet from a selection (its More menu), from the results, or from a folder\'s menu.';

  @override
  String cshOnlyFirst(int n) {
    return 'Only the first $n items are on the sheet.';
  }

  @override
  String get cshPaper => 'Paper';

  @override
  String cshPerRow(int n) {
    return '$n per row';
  }

  @override
  String get cshPrint => 'Print or save as PDF';

  @override
  String get cshRating => 'Rating';

  @override
  String get cshReadingTags => 'Reading tags…';

  @override
  String get cshSelection => 'Selection';

  @override
  String get cshShow => 'Show';

  @override
  String get cshTags => 'Tags';

  @override
  String get cshTitle => 'Contact sheet';

  @override
  String get dupAdded => 'Added';

  @override
  String get dupAlmostIdentical => 'Almost identical';

  @override
  String dupChecked(int n) {
    return 'Checked $n files.';
  }

  @override
  String get dupChoose => 'Choose';

  @override
  String get dupChooseKeep => 'Choose the one to keep.';

  @override
  String get dupCollection => 'Collection';

  @override
  String get dupCompare => 'Compare';

  @override
  String dupComparing(int done, int total) {
    return 'Comparing $done of $total…';
  }

  @override
  String dupCopiesAlike(int n, int p) {
    return '$n copies · $p% alike';
  }

  @override
  String get dupCouldNotMove => 'Could not move them to the recycle bin';

  @override
  String get dupDuration => 'Duration';

  @override
  String dupFailed(int n) {
    return '$n could not be checked.';
  }

  @override
  String get dupFile => 'File';

  @override
  String get dupFind => 'Find duplicates';

  @override
  String get dupFindIn => 'Find duplicates in';

  @override
  String get dupFolder => 'Folder';

  @override
  String get dupGroups => 'Groups of duplicates';

  @override
  String dupGroupsSoFar(int n) {
    return '$n groups so far';
  }

  @override
  String get dupHowSimilar => 'How similar';

  @override
  String dupIntroBoth(int n) {
    return 'Video and audio are compared by their fingerprints, photos by how they look. Choose a folder, or scan the newest $n files of the library.';
  }

  @override
  String dupIntroFingerprint(int n) {
    return 'Video and audio are compared by their fingerprints (photos can\'t be compared on this server). Choose a folder, or scan the newest $n files.';
  }

  @override
  String get dupIntroTitle => 'Find files that look the same';

  @override
  String dupIntroVisual(int n) {
    return 'Photos are compared by how they look (video can\'t be compared on this server). Choose a folder, or scan the newest $n files.';
  }

  @override
  String get dupKeep => 'Keep';

  @override
  String get dupKeepBinOther => 'Keep the chosen one, bin the other';

  @override
  String dupKeepBinOthers(int n) {
    return 'Keep the chosen one, bin $n others';
  }

  @override
  String dupKeepStays(String keep) {
    return '“$keep” stays. You can restore the others from the recycle bin.';
  }

  @override
  String get dupListing => 'Listing files…';

  @override
  String get dupLookIn => 'Look in';

  @override
  String get dupLookInWholeLibrary => 'Look in the whole library';

  @override
  String dupLookTheSame(int n) {
    return '$n files look the same';
  }

  @override
  String get dupLooking => 'Looking for look-alikes…';

  @override
  String get dupLookingBody => 'Groups appear here as they are found.';

  @override
  String get dupMarkedNot => 'Marked as not duplicates';

  @override
  String get dupMarkedNotBody => 'They will not be suggested again on this device.';

  @override
  String dupMoveMany(int n) {
    return 'Move $n copies to the recycle bin?';
  }

  @override
  String dupMoveOne(String name) {
    return 'Move “$name” to the recycle bin?';
  }

  @override
  String get dupMoveToBin => 'Move to recycle bin';

  @override
  String dupMovedMany(int n) {
    return 'Moved $n copies to the recycle bin';
  }

  @override
  String dupMovedOne(String name) {
    return 'Moved “$name” to the recycle bin';
  }

  @override
  String get dupNoneFound => 'No duplicates found';

  @override
  String dupNoneFoundBody(String level) {
    return 'Nothing in this scan is $level to another file. Try a looser setting or another folder.';
  }

  @override
  String get dupNotAvailable => 'Duplicate search is not available';

  @override
  String get dupNotAvailableBody =>
      'This server compares neither fingerprints nor pictures, so look-alike files cannot be found.';

  @override
  String get dupNotDuplicates => 'Not duplicates';

  @override
  String dupOnlyNewest(String all, int n) {
    return 'Only the newest $n of $all were included.';
  }

  @override
  String dupOpen(String name) {
    return 'Open $name';
  }

  @override
  String get dupPhotos => 'Photos';

  @override
  String get dupScanAgain => 'Scan again';

  @override
  String get dupScanStopped => 'The scan stopped';

  @override
  String get dupSimilar => 'Similar';

  @override
  String get dupSize => 'Size';

  @override
  String get dupSkip => 'Skip';

  @override
  String dupSkipped(int n) {
    return '$n could not be compared (documents, or no fingerprint yet).';
  }

  @override
  String get dupStop => 'Stop';

  @override
  String get dupStopped => 'Stopped.';

  @override
  String get dupSuggested => 'Suggested';

  @override
  String get dupSuggestedWhy => 'Suggested: the largest and earliest copy';

  @override
  String get dupVerySimilar => 'Very similar';

  @override
  String get dupVideoAudio => 'Video & audio';

  @override
  String get dupWholeLibrary => 'The whole library';

  @override
  String iedAsNewIn(String folder) {
    return 'As a new picture in “$folder”';
  }

  @override
  String get iedBlackWhite => 'Black and white';

  @override
  String get iedBrightness => 'Brightness';

  @override
  String get iedCannotAdd => 'You cannot add files to this folder.';

  @override
  String get iedContrast => 'Contrast';

  @override
  String get iedCopyInfo => 'Copy tags and metadata';

  @override
  String iedCouldNotOpen(String why) {
    return 'The original file could not be opened here: $why';
  }

  @override
  String get iedCouldNotSave => 'Could not save the edited picture';

  @override
  String get iedCrop => 'Crop';

  @override
  String get iedCropFrame => 'Crop frame';

  @override
  String get iedCropHint => 'Drag the frame or its corners. Arrow keys move it.';

  @override
  String iedCropValue(int h, int w) {
    return '$w% by $h% of the picture';
  }

  @override
  String get iedEditPreview => 'Edit the preview copy instead (lower resolution)';

  @override
  String get iedEditedPicture => 'Edited picture';

  @override
  String get iedFlip => 'Flip';

  @override
  String get iedFree => 'Free';

  @override
  String get iedHoldToCompare => 'Hold to compare';

  @override
  String get iedHoldToCompareHint => 'Hold to see the original (or hold \\)';

  @override
  String get iedInCollection => 'In this picture\'s collection';

  @override
  String iedInfoCopied(String name) {
    return 'Tags and metadata copied to “$name”';
  }

  @override
  String get iedInfoNotCopied => 'It did not appear in the library in time, so its tags and metadata were not copied.';

  @override
  String get iedKeys => 'Keys';

  @override
  String get iedKeysHint => 'R / Shift+R turn · H mirror · V flip · C crop to original shape · hold \\ to compare';

  @override
  String get iedLeft => 'Left';

  @override
  String get iedLightColour => 'Light and colour';

  @override
  String get iedMirror => 'Mirror';

  @override
  String get iedOriginal => 'Original';

  @override
  String get iedOriginalStays => 'The original stays as it is. Location data (EXIF) is not kept in the copy.';

  @override
  String get iedPreviewWarning => 'Editing the preview copy: the saved picture has its lower resolution.';

  @override
  String get iedReset => 'Reset';

  @override
  String get iedRight => 'Right';

  @override
  String get iedRotateMirror => 'Rotate and mirror';

  @override
  String get iedSameFolder => 'the same folder';

  @override
  String get iedSaturation => 'Saturation';

  @override
  String get iedSave => 'Save';

  @override
  String get iedSaveCopy => 'Save copy';

  @override
  String get iedSaved => 'The edited copy is saved';

  @override
  String get iedSavedInfoFailed => 'The edited copy is saved, but its tags and metadata could not be copied';

  @override
  String iedSaving(String name) {
    return 'Saving “$name”';
  }

  @override
  String get iedSavingCollection => 'Added to the original\'s collection; the original is unchanged.';

  @override
  String get iedSavingCopy => 'A new picture next to the original; the original is unchanged.';

  @override
  String iedTitle(String name) {
    return 'Edit “$name”';
  }

  @override
  String get iedTools => 'Edit tools';

  @override
  String get pplAClip => 'a clip';

  @override
  String pplAddTo(int n, String name) {
    return 'Add $n to $name';
  }

  @override
  String pplAddedTo(String name) {
    return 'Added to $name';
  }

  @override
  String get pplAllFaces => 'All faces';

  @override
  String pplAllOn(String name) {
    return 'All appearances are now on $name.';
  }

  @override
  String get pplAnalyseMedia => 'Analyse media';

  @override
  String get pplAnalyseThenRest => 'Analyse them, then select the rest.';

  @override
  String get pplAnalyseToFind => 'Analyse media to find the people in it.';

  @override
  String pplAnalysing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Analysing $count media',
      one: 'Analysing 1 media',
    );
    return '$_temp0';
  }

  @override
  String pplAppearanceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count appearances', one: '1 appearance');
    return '$_temp0';
  }

  @override
  String get pplAppearances => 'Appearances';

  @override
  String pplAtMostFaces(int n) {
    return 'At most $n faces at a time';
  }

  @override
  String pplAtMostMedia(int n) {
    return 'At most $n media at a time';
  }

  @override
  String get pplBalanced => 'Balanced';

  @override
  String get pplBalancedHint => 'The recommended balance';

  @override
  String get pplClear => 'Clear';

  @override
  String get pplCloseMatch => 'Close match';

  @override
  String get pplConfirmed => 'Confirmed';

  @override
  String get pplCouldNotAdd => 'Could not add them';

  @override
  String get pplCouldNotJoin => 'Could not join them';

  @override
  String get pplCouldNotRetry => 'Could not retry';

  @override
  String get pplCouldNotSave => 'Could not save';

  @override
  String get pplCouldNotSaveName => 'Could not save the name';

  @override
  String get pplCouldNotSelect => 'Could not select them';

  @override
  String get pplDropPhoto => 'Drop a photo to find the people in it';

  @override
  String get pplDropPhotoHint => 'Drop a JPEG, PNG or WebP photo to search with it';

  @override
  String get pplErrAlreadyAssigned =>
      'Some of these faces are already on another person. Take them off there first (Not this person), or merge the two people.';

  @override
  String get pplErrAlreadyCompleted => 'This media was already analysed.';

  @override
  String get pplErrFaceDisabled => 'Face recognition is off for this project.';

  @override
  String get pplErrJobExists => 'This media is already being analysed.';

  @override
  String get pplErrNotFailed => 'Only a failed analysis can be retried.';

  @override
  String get pplErrQueryExpired => 'This photo search expired. Upload the photo again.';

  @override
  String get pplErrQueryNotReady => 'The photo is still being read. Try again in a moment.';

  @override
  String get pplErrQueueUnavailable => 'Analysis is not available right now. Try again later.';

  @override
  String get pplErrRejectionConflict =>
      'Someone said earlier that some of these faces are not this person. Assign them one by one to override that.';

  @override
  String get pplEveryone => 'Everyone';

  @override
  String get pplEveryoneIdentified => 'Everyone is identified';

  @override
  String pplFaceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count faces', one: '1 face');
    return '$_temp0';
  }

  @override
  String pplFaceIn(String media, String tc) {
    return 'Face in $media at $tc';
  }

  @override
  String get pplFaceProgress => 'Face analysis progress';

  @override
  String pplFacesIn(String name) {
    return 'Faces in $name';
  }

  @override
  String get pplFacesLikeTheirs => 'Faces that look like them';

  @override
  String get pplFacesLikeThis => 'Faces like this one';

  @override
  String get pplFacesToIdentify => 'Faces to identify';

  @override
  String get pplFilterByMedia => 'Filter by media name';

  @override
  String get pplFindInArchive => 'Find in archive';

  @override
  String get pplFindLookalikes => 'Find faces that look like them';

  @override
  String get pplFindMedia => 'Find media by name';

  @override
  String get pplFindPeople => 'Find people';

  @override
  String get pplFindPerson => 'Find a person';

  @override
  String pplFindingFaces(int p) {
    return 'Finding faces… $p%';
  }

  @override
  String get pplFindingFacesFailed => 'Finding faces did not finish.';

  @override
  String pplFirstSelected(int n) {
    return 'The first $n were selected';
  }

  @override
  String get pplIntro => 'Found on screen across the archive. Name someone once and every clip with them can be found.';

  @override
  String get pplJoin => 'Join';

  @override
  String get pplJoined => 'Joined';

  @override
  String get pplLookMoreLoosely => 'Look more loosely';

  @override
  String get pplLooksLike => 'Looks like';

  @override
  String get pplLoose => 'Loose';

  @override
  String get pplLooseHint => 'More matches, more mistakes';

  @override
  String get pplMatching => 'Matching';

  @override
  String get pplMaybeAlsoThem => 'Maybe also them';

  @override
  String get pplMedia => 'Media';

  @override
  String pplMediaCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count media', one: '1 media');
    return '$_temp0';
  }

  @override
  String pplMediaId(int id) {
    return 'Media $id';
  }

  @override
  String pplMergeDescription(String name) {
    return 'Every appearance of $name moves to the person you choose, who keeps their name and picture.';
  }

  @override
  String get pplName => 'Name';

  @override
  String get pplNameShowsEverywhere => 'The name shows everywhere this person appears.';

  @override
  String pplNameThem(String name) {
    return 'Name them “$name”';
  }

  @override
  String pplNamed(String name) {
    return 'Named $name';
  }

  @override
  String get pplNewFacesAppear => 'New faces appear here after media is analysed.';

  @override
  String pplNewPerson(String name) {
    return 'New person “$name”';
  }

  @override
  String get pplNextPage => 'Next page';

  @override
  String get pplNoAppearances => 'No appearances';

  @override
  String pplNoFacesInMedia(String name) {
    return 'No faces to identify in media named “$name”';
  }

  @override
  String get pplNoFacesYouCanSee => 'This person has no faces you can see.';

  @override
  String pplNoMediaMatches(String q) {
    return 'No media matches “$q”';
  }

  @override
  String get pplNoMediaToAnalyse => 'No media to analyse';

  @override
  String get pplNoOtherFaces => 'No other faces like theirs';

  @override
  String pplNobodyMatches(String q) {
    return 'Nobody matches “$q”';
  }

  @override
  String get pplNobodyMatchesPlain => 'Nobody matches';

  @override
  String get pplNobodyYet => 'Nobody found yet';

  @override
  String get pplNotAvailable => 'Face recognition is not available in this project';

  @override
  String get pplNotAvailableBody =>
      'Ask your administrator to turn it on. Once it is, people found in your media appear here.';

  @override
  String get pplNotNamedYet => 'Not named yet';

  @override
  String get pplNotThem => 'Not them';

  @override
  String get pplNothingAnalysed => 'Nothing analysed yet.';

  @override
  String get pplNothingStarted => 'Nothing was started';

  @override
  String pplOpenName(String name) {
    return 'Open $name';
  }

  @override
  String pplPeopleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count people', one: '1 person');
    return '$_temp0';
  }

  @override
  String get pplPickTheOnes =>
      'Pick the ones that are them. Faces already on another person need “Not this person” there first.';

  @override
  String get pplPickThenSay => 'Pick the faces of one person, then say who it is.';

  @override
  String get pplPictureChanged => 'Picture changed';

  @override
  String get pplPlayFromHere => 'Play from here';

  @override
  String get pplPossibleMatch => 'Possible match';

  @override
  String get pplPreviousPage => 'Previous page';

  @override
  String get pplProgressBelow => 'Progress shows below.';

  @override
  String get pplRecentAnalysis => 'Recent analysis';

  @override
  String pplRemovedFrom(String name) {
    return 'Removed from $name';
  }

  @override
  String get pplRename => 'Rename';

  @override
  String get pplRenameMessage =>
      'The name shows everywhere this person appears. Two people with the same name stay two people: use “Same person as” to join them.';

  @override
  String get pplRenamePerson => 'Rename person';

  @override
  String get pplSameName => 'another file, same name';

  @override
  String get pplSameNameHint => 'Another file has the same name';

  @override
  String get pplSamePersonAs => 'Same person as';

  @override
  String get pplSave => 'Save';

  @override
  String get pplSaveName => 'Save name';

  @override
  String get pplSearchWithPhoto => 'Search with a photo';

  @override
  String get pplSearchWithPhotoHint => 'Find every clip with the people in a photo';

  @override
  String get pplSelectAllFromMedia => 'Select all from this media';

  @override
  String get pplSelectAllNotAnalysed => 'Select all not analysed';

  @override
  String get pplSelectAllNotAnalysedHere => 'Select all not analysed in these results';

  @override
  String get pplSelectAllShown => 'Select all shown';

  @override
  String get pplSelectFacesFirst => 'Select faces first';

  @override
  String pplSelectName(String name) {
    return 'Select $name';
  }

  @override
  String pplSelected(int n) {
    return '$n selected';
  }

  @override
  String get pplShowSimilar => 'Show similar';

  @override
  String get pplShownEverywhere => 'Shown everywhere they appear.';

  @override
  String get pplStateDone => 'Done';

  @override
  String get pplStateFailed => 'Failed';

  @override
  String get pplStateNone => 'Not analysed';

  @override
  String get pplStateRunning => 'Running';

  @override
  String get pplStateWaiting => 'Waiting';

  @override
  String get pplStrict => 'Strict';

  @override
  String get pplStrictHint => 'Fewer, surer matches';

  @override
  String get pplTheMostAtOnce => 'the most at once';

  @override
  String pplTheseFacesAre(String name) {
    return 'These faces are $name';
  }

  @override
  String get pplToIdentify => 'To identify';

  @override
  String get pplTryAnotherName => 'Try another name, or clear the filter.';

  @override
  String get pplTryPartOfName => 'Try part of the name.';

  @override
  String get pplTryingAgain => 'Trying again';

  @override
  String get pplUnknownPerson => 'Unknown person';

  @override
  String get pplUntitledMedia => 'Untitled media';

  @override
  String get pplUseAsPicture => 'Use as picture';

  @override
  String pplVideoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count videos', one: '1 video');
    return '$_temp0';
  }

  @override
  String get pplViews => 'People views';

  @override
  String get pplWaitingToFindFaces => 'Waiting to find faces…';

  @override
  String get pplWhatFacesToIdentify => 'the faces to identify';

  @override
  String get pplWhatJobs => 'the analysis jobs';

  @override
  String get pplWhatLookalikes => 'faces like theirs';

  @override
  String get pplWhatMedia => 'the media';

  @override
  String get pplWhatPeople => 'the people';

  @override
  String get pplWhatThisPerson => 'this person';

  @override
  String get pplWhoIsThis => 'Who is this?';

  @override
  String get pplYesThisIsThem => 'Yes, this is them';

  @override
  String get tmlAll => 'All';

  @override
  String get tmlAudio => 'Audio';

  @override
  String get tmlBackToToday => 'Back to today';

  @override
  String get tmlByDateAdded => 'By date added';

  @override
  String get tmlByDateAddedHint => 'Files are placed on the day they were added to the library.';

  @override
  String get tmlDays => 'Days';

  @override
  String get tmlDaysHint => 'A heading for every day';

  @override
  String get tmlDocuments => 'Documents';

  @override
  String tmlFromMonthBack(String month) {
    return 'From $month back';
  }

  @override
  String get tmlImages => 'Images';

  @override
  String tmlInFolder(String folder) {
    return 'In $folder';
  }

  @override
  String tmlItems(String num) {
    return '$num items';
  }

  @override
  String get tmlJumpToDate => 'Jump to a date';

  @override
  String get tmlMediaType => 'Media type';

  @override
  String tmlMonthItems(String month, String num) {
    return '$month · $num items';
  }

  @override
  String get tmlMonths => 'Months';

  @override
  String get tmlMonthsHint => 'A heading for every month';

  @override
  String get tmlNewestFirst => 'Newest first';

  @override
  String get tmlNoDate => 'No date';

  @override
  String tmlNothingBefore(String month) {
    return 'Nothing was added in or before $month.';
  }

  @override
  String get tmlNothingYet => 'Nothing here yet';

  @override
  String get tmlNothingYetBody => 'Files appear here on the day they are added to the library.';

  @override
  String get tmlOneItem => '1 item';

  @override
  String get tmlToday => 'Today';

  @override
  String get tmlVideo => 'Video';

  @override
  String get tmlWhat => 'the timeline';

  @override
  String get tmlWholeLibrary => 'Show the whole library';

  @override
  String tmlYearItems(String num, String year) {
    return '$year · $num items';
  }

  @override
  String get tmlYesterday => 'Yesterday';
}
