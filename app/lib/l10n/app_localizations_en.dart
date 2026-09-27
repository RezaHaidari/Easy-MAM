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
  String get addFolderConfirm => 'Add model';

  @override
  String get addFromFolder => 'Add from folder';

  @override
  String analysisFailed(String message) {
    return 'Analysis failed: $message';
  }

  @override
  String get analyze => 'Analyze';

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
  String get autoAnalyze => 'Write the script automatically';

  @override
  String get autoAnalyzeDescription =>
      'Describe scenes, transcribe speech and tag objects right after a video is indexed.';

  @override
  String get autoIndex => 'Index new videos automatically';

  @override
  String get autoIndexDescription => 'Prepare videos for search as soon as they are imported.';

  @override
  String get back => 'Back';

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
  String get dropHint => 'Drop videos to add them';

  @override
  String get emptyLibrarySubtitle =>
      'Drop video files here or browse. Search them with plain words like \"a red car\" or \"people cheering\" — all offline.';

  @override
  String get emptyLibraryTitle => 'Find any moment in your videos';

  @override
  String engineUnavailable(String reason) {
    return 'The analysis engine could not be loaded: $reason';
  }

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
  String get filterScript => 'Filter the script…';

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
  String get keywordsEmpty => 'Keywords appear here once the video\'s script has been written.';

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
    return '$_temp0 · everything stays on this computer';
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
  String get maxVerified => 'Moments verified per search';

  @override
  String memoryFreed(String amount) {
    return 'Freed $amount';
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
  String get modeAccurateTooltip => 'Also checks every result with the vision-language model and writes a caption';

  @override
  String get modeAccurateUnavailable => 'Install a verifier model to use Accurate mode';

  @override
  String get modeFast => 'Fast';

  @override
  String get modeFastTooltip => 'Instant results from the frame encoder';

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
  String get navLibrary => 'Library';

  @override
  String get navModels => 'Models';

  @override
  String get navSearch => 'Search';

  @override
  String get navSettings => 'Settings';

  @override
  String get nextMoment => 'Next moment (K)';

  @override
  String get noEncoderBanner => 'Install a frame encoder model to start analysing videos.';

  @override
  String get noMoments => 'Nothing found. Try other words, or lower the detection threshold in Settings.';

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
  String get previousMoment => 'Previous moment (J)';

  @override
  String get reanalyze => 'Rewrite';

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
    String _temp0 = intl.Intl.pluralLogic(videos, locale: localeName, other: '$videos videos', one: '1 video');
    return '$_temp0 · $analyzed with a script';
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
      other: '$count files were skipped (already added or not videos).',
      one: '1 file was skipped (already added or not a video).',
    );
    return '$_temp0';
  }

  @override
  String get speechLanguage => 'Speech language';

  @override
  String get speechLanguageDescription => 'Language spoken in your videos, or automatic detection.';

  @override
  String get stagePreparing => 'Preparing';

  @override
  String get stageScenes => 'Describing scenes';

  @override
  String get stageSpeech => 'Transcribing speech';

  @override
  String get stageTags => 'Tagging objects and actions';

  @override
  String get statusAnalysisFailed => 'Script failed';

  @override
  String get statusAnalysisQueued => 'Script queued';

  @override
  String statusAnalyzing(String percent) {
    return 'Writing script $percent';
  }

  @override
  String get statusFailed => 'Failed';

  @override
  String statusIndexing(String percent) {
    return 'Indexing $percent';
  }

  @override
  String get statusNotIndexed => 'Not indexed';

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
  String get statusWaitingForModel => 'Waiting for model';

  @override
  String get tabKeywords => 'Keywords';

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
  String get videosTypeGroup => 'Videos';

  @override
  String get visualMatch => 'Visual match';
}
