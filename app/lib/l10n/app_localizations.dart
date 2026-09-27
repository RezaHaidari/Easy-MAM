import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @aboutDescription.
  ///
  /// In en, this message translates to:
  /// **'Offline AI video tagging'**
  String get aboutDescription;

  /// No description provided for @active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get active;

  /// No description provided for @addFolderConfirm.
  ///
  /// In en, this message translates to:
  /// **'Add model'**
  String get addFolderConfirm;

  /// No description provided for @addFromFolder.
  ///
  /// In en, this message translates to:
  /// **'Add from folder'**
  String get addFromFolder;

  /// No description provided for @analysisFailed.
  ///
  /// In en, this message translates to:
  /// **'Analysis failed: {message}'**
  String analysisFailed(String message);

  /// No description provided for @analyze.
  ///
  /// In en, this message translates to:
  /// **'Analyze'**
  String get analyze;

  /// No description provided for @analyzeWith.
  ///
  /// In en, this message translates to:
  /// **'Write script · {depth}'**
  String analyzeWith(String depth);

  /// No description provided for @analyzedAtDepth.
  ///
  /// In en, this message translates to:
  /// **'Current script was written at {depth} depth'**
  String analyzedAtDepth(String depth);

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM AI'**
  String get appTitle;

  /// No description provided for @autoAnalyze.
  ///
  /// In en, this message translates to:
  /// **'Write the script automatically'**
  String get autoAnalyze;

  /// No description provided for @autoAnalyzeDescription.
  ///
  /// In en, this message translates to:
  /// **'Describe scenes, transcribe speech and tag objects right after a video is indexed.'**
  String get autoAnalyzeDescription;

  /// No description provided for @autoIndex.
  ///
  /// In en, this message translates to:
  /// **'Index new videos automatically'**
  String get autoIndex;

  /// No description provided for @autoIndexDescription.
  ///
  /// In en, this message translates to:
  /// **'Prepare videos for search as soon as they are imported.'**
  String get autoIndexDescription;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @cacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Analysis cache cleared'**
  String get cacheCleared;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @cancelAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Stop writing script'**
  String get cancelAnalysis;

  /// No description provided for @cancelIndexing.
  ///
  /// In en, this message translates to:
  /// **'Cancel indexing'**
  String get cancelIndexing;

  /// No description provided for @cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get cancelled;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @clearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear analysis cache'**
  String get clearCache;

  /// No description provided for @clearCacheBody.
  ///
  /// In en, this message translates to:
  /// **'Indexes are rebuilt the next time you search a video. Your searches are kept.'**
  String get clearCacheBody;

  /// No description provided for @clearCacheDescription.
  ///
  /// In en, this message translates to:
  /// **'Deletes frame indexes. Videos will be re-indexed when searched.'**
  String get clearCacheDescription;

  /// No description provided for @clearCacheTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear the analysis cache?'**
  String get clearCacheTitle;

  /// No description provided for @computeDevice.
  ///
  /// In en, this message translates to:
  /// **'Compute device'**
  String get computeDevice;

  /// No description provided for @computeDeviceDescription.
  ///
  /// In en, this message translates to:
  /// **'Used by the frame encoder and shot detector. Falls back to the CPU when unavailable.'**
  String get computeDeviceDescription;

  /// No description provided for @confidence.
  ///
  /// In en, this message translates to:
  /// **'Confidence {percent}'**
  String confidence(String percent);

  /// No description provided for @copyCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get copyCommand;

  /// No description provided for @dataFolder.
  ///
  /// In en, this message translates to:
  /// **'Data folder'**
  String get dataFolder;

  /// No description provided for @defaultDepth.
  ///
  /// In en, this message translates to:
  /// **'Default depth'**
  String get defaultDepth;

  /// No description provided for @defaultDepthDescription.
  ///
  /// In en, this message translates to:
  /// **'How finely new videos are described. Each video can be changed in its Script tab.'**
  String get defaultDepthDescription;

  /// No description provided for @defaultMode.
  ///
  /// In en, this message translates to:
  /// **'Default search mode'**
  String get defaultMode;

  /// No description provided for @defaultModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Accurate is slower but checks each result.'**
  String get defaultModeDescription;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @depthDeep.
  ///
  /// In en, this message translates to:
  /// **'Deep'**
  String get depthDeep;

  /// No description provided for @depthDeepHint.
  ///
  /// In en, this message translates to:
  /// **'Short windows and more frames: every detail, slowest'**
  String get depthDeepHint;

  /// No description provided for @depthQuick.
  ///
  /// In en, this message translates to:
  /// **'Quick'**
  String get depthQuick;

  /// No description provided for @depthQuickHint.
  ///
  /// In en, this message translates to:
  /// **'One description every ~10 s: fastest'**
  String get depthQuickHint;

  /// No description provided for @depthStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get depthStandard;

  /// No description provided for @depthStandardHint.
  ///
  /// In en, this message translates to:
  /// **'One description per shot: balanced'**
  String get depthStandardHint;

  /// No description provided for @deviceAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get deviceAuto;

  /// No description provided for @deviceCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU only'**
  String get deviceCpu;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @downloadProgress.
  ///
  /// In en, this message translates to:
  /// **'{received} of {total}'**
  String downloadProgress(String received, String total);

  /// No description provided for @downloadStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting download…'**
  String get downloadStarting;

  /// No description provided for @downloadWithSize.
  ///
  /// In en, this message translates to:
  /// **'Download · {size}'**
  String downloadWithSize(String size);

  /// No description provided for @dropHint.
  ///
  /// In en, this message translates to:
  /// **'Drop videos to add them'**
  String get dropHint;

  /// No description provided for @emptyLibrarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Drop video files here or browse. Search them with plain words like \"a red car\" or \"people cheering\" — all offline.'**
  String get emptyLibrarySubtitle;

  /// No description provided for @emptyLibraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Find any moment in your videos'**
  String get emptyLibraryTitle;

  /// No description provided for @engineUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The analysis engine could not be loaded: {reason}'**
  String engineUnavailable(String reason);

  /// No description provided for @example1.
  ///
  /// In en, this message translates to:
  /// **'a person riding a bicycle'**
  String get example1;

  /// No description provided for @example2.
  ///
  /// In en, this message translates to:
  /// **'a dog'**
  String get example2;

  /// No description provided for @example3.
  ///
  /// In en, this message translates to:
  /// **'crowd cheering'**
  String get example3;

  /// No description provided for @example4.
  ///
  /// In en, this message translates to:
  /// **'text on screen'**
  String get example4;

  /// No description provided for @example5.
  ///
  /// In en, this message translates to:
  /// **'a car driving at night'**
  String get example5;

  /// No description provided for @export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// No description provided for @exportAs.
  ///
  /// In en, this message translates to:
  /// **'Export as {format}'**
  String exportAs(String format);

  /// No description provided for @exportRequired.
  ///
  /// In en, this message translates to:
  /// **'Not available as a download. Export it with the command, then add the folder.'**
  String get exportRequired;

  /// No description provided for @exportScriptAs.
  ///
  /// In en, this message translates to:
  /// **'Script as {format}'**
  String exportScriptAs(String format);

  /// No description provided for @exportedTo.
  ///
  /// In en, this message translates to:
  /// **'Exported to {path}'**
  String exportedTo(String path);

  /// No description provided for @fileMissing.
  ///
  /// In en, this message translates to:
  /// **'The file was moved or deleted: {path}'**
  String fileMissing(String path);

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterScript.
  ///
  /// In en, this message translates to:
  /// **'Filter the script…'**
  String get filterScript;

  /// No description provided for @fpsShort.
  ///
  /// In en, this message translates to:
  /// **'{value} fps'**
  String fpsShort(String value);

  /// No description provided for @framesPerSegment.
  ///
  /// In en, this message translates to:
  /// **'Frames checked per moment'**
  String get framesPerSegment;

  /// No description provided for @framesPerSegmentDescription.
  ///
  /// In en, this message translates to:
  /// **'Accurate mode: more frames, better judgement, slower.'**
  String get framesPerSegmentDescription;

  /// No description provided for @freeMemory.
  ///
  /// In en, this message translates to:
  /// **'Free memory now'**
  String get freeMemory;

  /// No description provided for @hideOnTimeline.
  ///
  /// In en, this message translates to:
  /// **'Hide on timeline'**
  String get hideOnTimeline;

  /// No description provided for @hideRejected.
  ///
  /// In en, this message translates to:
  /// **'Hide rejected'**
  String get hideRejected;

  /// No description provided for @importDepth.
  ///
  /// In en, this message translates to:
  /// **'Depth: {depth}'**
  String importDepth(String depth);

  /// No description provided for @importDepthTooltip.
  ///
  /// In en, this message translates to:
  /// **'How finely newly added videos are described'**
  String get importDepthTooltip;

  /// No description provided for @importVideos.
  ///
  /// In en, this message translates to:
  /// **'Import videos'**
  String get importVideos;

  /// No description provided for @indexNow.
  ///
  /// In en, this message translates to:
  /// **'Index now'**
  String get indexNow;

  /// No description provided for @indexingVideo.
  ///
  /// In en, this message translates to:
  /// **'Indexing video… {percent}'**
  String indexingVideo(String percent);

  /// No description provided for @keepAlways.
  ///
  /// In en, this message translates to:
  /// **'Until the app closes'**
  String get keepAlways;

  /// No description provided for @keepMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{1 minute} other{{minutes} minutes}}'**
  String keepMinutes(int minutes);

  /// No description provided for @keepModelsReady.
  ///
  /// In en, this message translates to:
  /// **'Keep models ready'**
  String get keepModelsReady;

  /// No description provided for @keepModelsReadyDescription.
  ///
  /// In en, this message translates to:
  /// **'How long an unused model stays loaded. Its large working buffers are released after one idle minute either way.'**
  String get keepModelsReadyDescription;

  /// No description provided for @keywordsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Keywords appear here once the video\'s script has been written.'**
  String get keywordsEmpty;

  /// No description provided for @kindSafety.
  ///
  /// In en, this message translates to:
  /// **'Safety'**
  String get kindSafety;

  /// No description provided for @kindScene.
  ///
  /// In en, this message translates to:
  /// **'Scene'**
  String get kindScene;

  /// No description provided for @kindScenes.
  ///
  /// In en, this message translates to:
  /// **'Scenes'**
  String get kindScenes;

  /// No description provided for @kindSpeech.
  ///
  /// In en, this message translates to:
  /// **'Speech'**
  String get kindSpeech;

  /// No description provided for @kindTag.
  ///
  /// In en, this message translates to:
  /// **'Tag'**
  String get kindTag;

  /// No description provided for @kindTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get kindTags;

  /// No description provided for @kindVisual.
  ///
  /// In en, this message translates to:
  /// **'Visual'**
  String get kindVisual;

  /// No description provided for @kwActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get kwActions;

  /// No description provided for @kwAnimals.
  ///
  /// In en, this message translates to:
  /// **'Animals'**
  String get kwAnimals;

  /// No description provided for @kwDetected.
  ///
  /// In en, this message translates to:
  /// **'Detected concepts'**
  String get kwDetected;

  /// No description provided for @kwObjects.
  ///
  /// In en, this message translates to:
  /// **'Objects'**
  String get kwObjects;

  /// No description provided for @kwPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get kwPeople;

  /// No description provided for @kwPlaces.
  ///
  /// In en, this message translates to:
  /// **'Places'**
  String get kwPlaces;

  /// No description provided for @kwSafety.
  ///
  /// In en, this message translates to:
  /// **'Content flags'**
  String get kwSafety;

  /// No description provided for @kwSports.
  ///
  /// In en, this message translates to:
  /// **'Sports'**
  String get kwSports;

  /// No description provided for @kwTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get kwTags;

  /// No description provided for @kwTeams.
  ///
  /// In en, this message translates to:
  /// **'Teams'**
  String get kwTeams;

  /// No description provided for @labelFailed.
  ///
  /// In en, this message translates to:
  /// **'Search failed'**
  String get labelFailed;

  /// No description provided for @labelNeedsIndex.
  ///
  /// In en, this message translates to:
  /// **'The video must be indexed first'**
  String get labelNeedsIndex;

  /// No description provided for @labelSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get labelSearching;

  /// No description provided for @labelVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying… {percent}'**
  String labelVerifying(String percent);

  /// No description provided for @languageAuto.
  ///
  /// In en, this message translates to:
  /// **'Detect automatically'**
  String get languageAuto;

  /// No description provided for @librarySearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search every video… e.g. horse running, final score, someone drinking'**
  String get librarySearchHint;

  /// No description provided for @librarySearchIntro.
  ///
  /// In en, this message translates to:
  /// **'Search what happens, what is said and what is shown, across all videos. Try:'**
  String get librarySearchIntro;

  /// No description provided for @librarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 video} other{{count} videos}} · everything stays on this computer'**
  String librarySubtitle(int count);

  /// No description provided for @librarySubtitleEmpty.
  ///
  /// In en, this message translates to:
  /// **'Import a video to start finding moments in it.'**
  String get librarySubtitleEmpty;

  /// No description provided for @licenseReview.
  ///
  /// In en, this message translates to:
  /// **'Check this license before commercial use'**
  String get licenseReview;

  /// No description provided for @markCorrect.
  ///
  /// In en, this message translates to:
  /// **'Correct'**
  String get markCorrect;

  /// No description provided for @markWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong'**
  String get markWrong;

  /// No description provided for @maxVerified.
  ///
  /// In en, this message translates to:
  /// **'Moments verified per search'**
  String get maxVerified;

  /// No description provided for @memoryFreed.
  ///
  /// In en, this message translates to:
  /// **'Freed {amount}'**
  String memoryFreed(String amount);

  /// No description provided for @memoryInUse.
  ///
  /// In en, this message translates to:
  /// **'Memory in use'**
  String get memoryInUse;

  /// No description provided for @memoryLimit.
  ///
  /// In en, this message translates to:
  /// **'Memory limit for models'**
  String get memoryLimit;

  /// No description provided for @memoryLimitAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic (60% of RAM)'**
  String get memoryLimitAuto;

  /// No description provided for @memoryLimitDescription.
  ///
  /// In en, this message translates to:
  /// **'When loading a model would exceed this, idle models are unloaded first.'**
  String get memoryLimitDescription;

  /// No description provided for @memoryOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{used} of {total}'**
  String memoryOfTotal(String used, String total);

  /// No description provided for @mergeGap.
  ///
  /// In en, this message translates to:
  /// **'Merge moments closer than'**
  String get mergeGap;

  /// No description provided for @methodHysteresis.
  ///
  /// In en, this message translates to:
  /// **'Hysteresis'**
  String get methodHysteresis;

  /// No description provided for @methodThreshold.
  ///
  /// In en, this message translates to:
  /// **'Simple threshold'**
  String get methodThreshold;

  /// No description provided for @methodViterbi.
  ///
  /// In en, this message translates to:
  /// **'Viterbi (HMM)'**
  String get methodViterbi;

  /// No description provided for @minDuration.
  ///
  /// In en, this message translates to:
  /// **'Ignore moments shorter than'**
  String get minDuration;

  /// No description provided for @modeAccurate.
  ///
  /// In en, this message translates to:
  /// **'Accurate'**
  String get modeAccurate;

  /// No description provided for @modeAccurateTooltip.
  ///
  /// In en, this message translates to:
  /// **'Also checks every result with the vision-language model and writes a caption'**
  String get modeAccurateTooltip;

  /// No description provided for @modeAccurateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Install a verifier model to use Accurate mode'**
  String get modeAccurateUnavailable;

  /// No description provided for @modeFast.
  ///
  /// In en, this message translates to:
  /// **'Fast'**
  String get modeFast;

  /// No description provided for @modeFastTooltip.
  ///
  /// In en, this message translates to:
  /// **'Instant results from the frame encoder'**
  String get modeFastTooltip;

  /// No description provided for @modelActive.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get modelActive;

  /// No description provided for @modelAdded.
  ///
  /// In en, this message translates to:
  /// **'Added {name}'**
  String modelAdded(String name);

  /// No description provided for @modelLight.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get modelLight;

  /// No description provided for @modelReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get modelReady;

  /// No description provided for @modelsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Everything runs locally. Pick one model per role; swap them any time.'**
  String get modelsSubtitle;

  /// No description provided for @momentsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{no moments} =1{1 moment} other{{count} moments}}'**
  String momentsCount(int count);

  /// No description provided for @momentsFor.
  ///
  /// In en, this message translates to:
  /// **'Moments · {query}'**
  String momentsFor(String query);

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get moreActions;

  /// No description provided for @navLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get navLibrary;

  /// No description provided for @navModels.
  ///
  /// In en, this message translates to:
  /// **'Models'**
  String get navModels;

  /// No description provided for @navSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get navSearch;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @nextMoment.
  ///
  /// In en, this message translates to:
  /// **'Next moment (K)'**
  String get nextMoment;

  /// No description provided for @noEncoderBanner.
  ///
  /// In en, this message translates to:
  /// **'Install a frame encoder model to start analysing videos.'**
  String get noEncoderBanner;

  /// No description provided for @noMoments.
  ///
  /// In en, this message translates to:
  /// **'Nothing found. Try other words, or lower the detection threshold in Settings.'**
  String get noMoments;

  /// No description provided for @noScriptMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing in the script matches this filter.'**
  String get noScriptMatches;

  /// No description provided for @noSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No moments found for “{query}”.'**
  String noSearchResults(String query);

  /// No description provided for @noSearchesBody.
  ///
  /// In en, this message translates to:
  /// **'Describe people, objects, actions or scenes. Separate alternative phrasings with \"|\".'**
  String get noSearchesBody;

  /// No description provided for @noSearchesTitle.
  ///
  /// In en, this message translates to:
  /// **'What are you looking for?'**
  String get noSearchesTitle;

  /// No description provided for @onScreenText.
  ///
  /// In en, this message translates to:
  /// **'On-screen text'**
  String get onScreenText;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @openFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder'**
  String get openFolder;

  /// No description provided for @openModels.
  ///
  /// In en, this message translates to:
  /// **'Open Models'**
  String get openModels;

  /// No description provided for @platform.
  ///
  /// In en, this message translates to:
  /// **'Platform'**
  String get platform;

  /// No description provided for @playPause.
  ///
  /// In en, this message translates to:
  /// **'Play / pause (Space)'**
  String get playPause;

  /// No description provided for @previousMoment.
  ///
  /// In en, this message translates to:
  /// **'Previous moment (J)'**
  String get previousMoment;

  /// No description provided for @reanalyze.
  ///
  /// In en, this message translates to:
  /// **'Rewrite'**
  String get reanalyze;

  /// No description provided for @recommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get recommended;

  /// No description provided for @reindex.
  ///
  /// In en, this message translates to:
  /// **'Re-index'**
  String get reindex;

  /// No description provided for @relevance.
  ///
  /// In en, this message translates to:
  /// **'Relevance'**
  String get relevance;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @removeFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Remove from library'**
  String get removeFromLibrary;

  /// No description provided for @rerunAccurate.
  ///
  /// In en, this message translates to:
  /// **'Run again (Accurate)'**
  String get rerunAccurate;

  /// No description provided for @rerunFast.
  ///
  /// In en, this message translates to:
  /// **'Run again (Fast)'**
  String get rerunFast;

  /// No description provided for @resetDefaults.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get resetDefaults;

  /// No description provided for @roleEncoder.
  ///
  /// In en, this message translates to:
  /// **'Frame encoder'**
  String get roleEncoder;

  /// No description provided for @roleEncoderDescription.
  ///
  /// In en, this message translates to:
  /// **'Turns video frames and your search text into comparable vectors. Required.'**
  String get roleEncoderDescription;

  /// No description provided for @roleShots.
  ///
  /// In en, this message translates to:
  /// **'Shot detector'**
  String get roleShots;

  /// No description provided for @roleShotsDescription.
  ///
  /// In en, this message translates to:
  /// **'Finds scene cuts so results start and end on them.'**
  String get roleShotsDescription;

  /// No description provided for @roleTranscriber.
  ///
  /// In en, this message translates to:
  /// **'Speech transcriber'**
  String get roleTranscriber;

  /// No description provided for @roleTranscriberDescription.
  ///
  /// In en, this message translates to:
  /// **'Turns speech into searchable, time-coded text. Optional.'**
  String get roleTranscriberDescription;

  /// No description provided for @roleVerifier.
  ///
  /// In en, this message translates to:
  /// **'Verifier (vision-language model)'**
  String get roleVerifier;

  /// No description provided for @roleVerifierDescription.
  ///
  /// In en, this message translates to:
  /// **'Double-checks candidate moments in Accurate mode and writes a caption. Optional.'**
  String get roleVerifierDescription;

  /// No description provided for @samplingRate.
  ///
  /// In en, this message translates to:
  /// **'Frames analysed per second'**
  String get samplingRate;

  /// No description provided for @samplingRateDescription.
  ///
  /// In en, this message translates to:
  /// **'Higher catches short moments but takes longer. Requires re-indexing.'**
  String get samplingRateDescription;

  /// No description provided for @scriptBeingWritten.
  ///
  /// In en, this message translates to:
  /// **'Writing the script…'**
  String get scriptBeingWritten;

  /// No description provided for @scriptEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'The script describes every segment: actions, people, animals, objects, on-screen text, teams and scores, speech and content flags. It is searchable here and in Search.'**
  String get scriptEmptyBody;

  /// No description provided for @scriptEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No script yet'**
  String get scriptEmptyTitle;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Find a moment… e.g. a dog on the beach'**
  String get searchHint;

  /// No description provided for @searchResultCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 moment} other{{count} moments}}'**
  String searchResultCount(int count);

  /// No description provided for @searchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{videos, plural, =1{1 video} other{{videos} videos}} · {analyzed} with a script'**
  String searchSubtitle(int videos, int analyzed);

  /// No description provided for @searches.
  ///
  /// In en, this message translates to:
  /// **'Searches'**
  String get searches;

  /// No description provided for @secondsShort.
  ///
  /// In en, this message translates to:
  /// **'{value} s'**
  String secondsShort(String value);

  /// No description provided for @sectionAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get sectionAbout;

  /// No description provided for @sectionAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Video script'**
  String get sectionAnalysis;

  /// No description provided for @sectionAnalysisDescription.
  ///
  /// In en, this message translates to:
  /// **'What is extracted from each video and how finely.'**
  String get sectionAnalysisDescription;

  /// No description provided for @sectionGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get sectionGeneral;

  /// No description provided for @sectionIndexing.
  ///
  /// In en, this message translates to:
  /// **'Indexing'**
  String get sectionIndexing;

  /// No description provided for @sectionMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get sectionMemory;

  /// No description provided for @sectionMemoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Models stay loaded while you work so every task starts at once, and give memory back when idle.'**
  String get sectionMemoryDescription;

  /// No description provided for @sectionPerformance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get sectionPerformance;

  /// No description provided for @sectionPerformanceDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose the hardware the models run on.'**
  String get sectionPerformanceDescription;

  /// No description provided for @sectionResults.
  ///
  /// In en, this message translates to:
  /// **'Result tuning'**
  String get sectionResults;

  /// No description provided for @sectionResultsDescription.
  ///
  /// In en, this message translates to:
  /// **'How frame scores become time ranges.'**
  String get sectionResultsDescription;

  /// No description provided for @sectionStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get sectionStorage;

  /// No description provided for @segmentCandidate.
  ///
  /// In en, this message translates to:
  /// **'Not verified yet'**
  String get segmentCandidate;

  /// No description provided for @segmentRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected by the verifier'**
  String get segmentRejected;

  /// No description provided for @segmentVerified.
  ///
  /// In en, this message translates to:
  /// **'Confirmed by the verifier'**
  String get segmentVerified;

  /// No description provided for @settingsFile.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings file'**
  String get settingsFile;

  /// No description provided for @settingsFileDescription.
  ///
  /// In en, this message translates to:
  /// **'All options, including ones not shown here, live in settings.json.'**
  String get settingsFileDescription;

  /// No description provided for @settingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tune performance and how results are detected. Changes apply immediately.'**
  String get settingsSubtitle;

  /// No description provided for @shotsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shot} other{{count} shots}}'**
  String shotsCount(int count);

  /// No description provided for @showOnTimeline.
  ///
  /// In en, this message translates to:
  /// **'Show on timeline'**
  String get showOnTimeline;

  /// No description provided for @showRejected.
  ///
  /// In en, this message translates to:
  /// **'Show rejected'**
  String get showRejected;

  /// No description provided for @smoothingMethod.
  ///
  /// In en, this message translates to:
  /// **'Segmentation method'**
  String get smoothingMethod;

  /// No description provided for @smoothingMethodDescription.
  ///
  /// In en, this message translates to:
  /// **'Viterbi gives the most stable segments.'**
  String get smoothingMethodDescription;

  /// No description provided for @smoothingWindow.
  ///
  /// In en, this message translates to:
  /// **'Smoothing window'**
  String get smoothingWindow;

  /// No description provided for @snapToShots.
  ///
  /// In en, this message translates to:
  /// **'Snap to scene cuts'**
  String get snapToShots;

  /// No description provided for @snapToShotsDescription.
  ///
  /// In en, this message translates to:
  /// **'Align start and end with the nearest cut.'**
  String get snapToShotsDescription;

  /// No description provided for @someFilesSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file was skipped (already added or not a video).} other{{count} files were skipped (already added or not videos).}}'**
  String someFilesSkipped(int count);

  /// No description provided for @speechLanguage.
  ///
  /// In en, this message translates to:
  /// **'Speech language'**
  String get speechLanguage;

  /// No description provided for @speechLanguageDescription.
  ///
  /// In en, this message translates to:
  /// **'Language spoken in your videos, or automatic detection.'**
  String get speechLanguageDescription;

  /// No description provided for @stagePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get stagePreparing;

  /// No description provided for @stageScenes.
  ///
  /// In en, this message translates to:
  /// **'Describing scenes'**
  String get stageScenes;

  /// No description provided for @stageSpeech.
  ///
  /// In en, this message translates to:
  /// **'Transcribing speech'**
  String get stageSpeech;

  /// No description provided for @stageTags.
  ///
  /// In en, this message translates to:
  /// **'Tagging objects and actions'**
  String get stageTags;

  /// No description provided for @statusAnalysisFailed.
  ///
  /// In en, this message translates to:
  /// **'Script failed'**
  String get statusAnalysisFailed;

  /// No description provided for @statusAnalysisQueued.
  ///
  /// In en, this message translates to:
  /// **'Script queued'**
  String get statusAnalysisQueued;

  /// No description provided for @statusAnalyzing.
  ///
  /// In en, this message translates to:
  /// **'Writing script {percent}'**
  String statusAnalyzing(String percent);

  /// No description provided for @statusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get statusFailed;

  /// No description provided for @statusIndexing.
  ///
  /// In en, this message translates to:
  /// **'Indexing {percent}'**
  String statusIndexing(String percent);

  /// No description provided for @statusNotIndexed.
  ///
  /// In en, this message translates to:
  /// **'Not indexed'**
  String get statusNotIndexed;

  /// No description provided for @statusOutdated.
  ///
  /// In en, this message translates to:
  /// **'Needs re-index'**
  String get statusOutdated;

  /// No description provided for @statusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get statusQueued;

  /// No description provided for @statusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get statusReady;

  /// No description provided for @statusScript.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Script} =1{Script · 1 item} other{Script · {count} items}}'**
  String statusScript(int count);

  /// No description provided for @statusWaitingForModel.
  ///
  /// In en, this message translates to:
  /// **'Waiting for model'**
  String get statusWaitingForModel;

  /// No description provided for @tabKeywords.
  ///
  /// In en, this message translates to:
  /// **'Keywords'**
  String get tabKeywords;

  /// No description provided for @tabScript.
  ///
  /// In en, this message translates to:
  /// **'Script'**
  String get tabScript;

  /// No description provided for @tabSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get tabSearch;

  /// No description provided for @tagThreshold.
  ///
  /// In en, this message translates to:
  /// **'Tag sensitivity'**
  String get tagThreshold;

  /// No description provided for @tagThresholdDescription.
  ///
  /// In en, this message translates to:
  /// **'Confidence a detected object or action needs. Higher keeps fewer, surer tags.'**
  String get tagThresholdDescription;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @threads.
  ///
  /// In en, this message translates to:
  /// **'CPU threads'**
  String get threads;

  /// No description provided for @threadsAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get threadsAuto;

  /// No description provided for @threshold.
  ///
  /// In en, this message translates to:
  /// **'Detection threshold'**
  String get threshold;

  /// No description provided for @thresholdDescription.
  ///
  /// In en, this message translates to:
  /// **'Lower finds more moments, higher is stricter.'**
  String get thresholdDescription;

  /// No description provided for @timelineEmpty.
  ///
  /// In en, this message translates to:
  /// **'Search results appear here as coloured bars'**
  String get timelineEmpty;

  /// No description provided for @useModel.
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get useModel;

  /// No description provided for @validate.
  ///
  /// In en, this message translates to:
  /// **'Validate'**
  String get validate;

  /// No description provided for @verifierOnGpu.
  ///
  /// In en, this message translates to:
  /// **'Run the verifier on the GPU'**
  String get verifierOnGpu;

  /// No description provided for @verifierOnGpuDescription.
  ///
  /// In en, this message translates to:
  /// **'Turn off if the GPU runs out of memory.'**
  String get verifierOnGpuDescription;

  /// No description provided for @videoNotFound.
  ///
  /// In en, this message translates to:
  /// **'This video is no longer in the library.'**
  String get videoNotFound;

  /// No description provided for @videosTypeGroup.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get videosTypeGroup;

  /// No description provided for @visualMatch.
  ///
  /// In en, this message translates to:
  /// **'Visual match'**
  String get visualMatch;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
