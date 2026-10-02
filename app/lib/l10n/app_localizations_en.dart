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
  String get appTitle => 'Easy MAM AI';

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
  String get backgroundPaused => 'Paused — open Easy MAM AI to continue';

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
}
