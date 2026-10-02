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

  /// No description provided for @activityAllSteps.
  ///
  /// In en, this message translates to:
  /// **'All steps'**
  String get activityAllSteps;

  /// No description provided for @activityBack.
  ///
  /// In en, this message translates to:
  /// **'All processes'**
  String get activityBack;

  /// No description provided for @activityClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get activityClear;

  /// No description provided for @activityClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get activityClearHistory;

  /// No description provided for @activityClearHistoryBody.
  ///
  /// In en, this message translates to:
  /// **'Finished processes and their logs are removed. Running processes are kept.'**
  String get activityClearHistoryBody;

  /// No description provided for @activityClearHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear the activity history?'**
  String get activityClearHistoryTitle;

  /// No description provided for @activityCopyLog.
  ///
  /// In en, this message translates to:
  /// **'Copy log'**
  String get activityCopyLog;

  /// No description provided for @activityCopyReport.
  ///
  /// In en, this message translates to:
  /// **'Copy report'**
  String get activityCopyReport;

  /// No description provided for @activityDetailedLogs.
  ///
  /// In en, this message translates to:
  /// **'Detailed logs'**
  String get activityDetailedLogs;

  /// No description provided for @activityDetailedLogsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Also record the engine\'s debug messages. Turn on while investigating a problem.'**
  String get activityDetailedLogsTooltip;

  /// No description provided for @activityEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Add a photo or video, or search. Each task appears here with its steps and messages.'**
  String get activityEmptyBody;

  /// No description provided for @activityEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get activityEmptyTitle;

  /// No description provided for @activityEngineLogEmpty.
  ///
  /// In en, this message translates to:
  /// **'The engine has not logged anything yet.'**
  String get activityEngineLogEmpty;

  /// No description provided for @activityEngineLogSearch.
  ///
  /// In en, this message translates to:
  /// **'Filter messages'**
  String get activityEngineLogSearch;

  /// Error count
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 error} other{{count} errors}}'**
  String activityErrors(int count);

  /// No description provided for @activityFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get activityFilterAll;

  /// No description provided for @activityFilterIndexing.
  ///
  /// In en, this message translates to:
  /// **'Indexing'**
  String get activityFilterIndexing;

  /// No description provided for @activityFilterModels.
  ///
  /// In en, this message translates to:
  /// **'Models'**
  String get activityFilterModels;

  /// No description provided for @activityFilterProblems.
  ///
  /// In en, this message translates to:
  /// **'Problems'**
  String get activityFilterProblems;

  /// No description provided for @activityFilterRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get activityFilterRunning;

  /// No description provided for @activityFilterScript.
  ///
  /// In en, this message translates to:
  /// **'Script'**
  String get activityFilterScript;

  /// No description provided for @activityFilterSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get activityFilterSearch;

  /// No description provided for @activityFollow.
  ///
  /// In en, this message translates to:
  /// **'Follow new lines'**
  String get activityFollow;

  /// No description provided for @activityGroupEarlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get activityGroupEarlier;

  /// No description provided for @activityGroupRunning.
  ///
  /// In en, this message translates to:
  /// **'Running now'**
  String get activityGroupRunning;

  /// No description provided for @activityGroupToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get activityGroupToday;

  /// No description provided for @activityGroupYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get activityGroupYesterday;

  /// No description provided for @activityKindAnalyze.
  ///
  /// In en, this message translates to:
  /// **'Writing script'**
  String get activityKindAnalyze;

  /// No description provided for @activityKindDownload.
  ///
  /// In en, this message translates to:
  /// **'Model download'**
  String get activityKindDownload;

  /// No description provided for @activityKindImage.
  ///
  /// In en, this message translates to:
  /// **'Image analysis'**
  String get activityKindImage;

  /// No description provided for @activityKindIndex.
  ///
  /// In en, this message translates to:
  /// **'Indexing'**
  String get activityKindIndex;

  /// No description provided for @activityKindQuery.
  ///
  /// In en, this message translates to:
  /// **'Search in video'**
  String get activityKindQuery;

  /// No description provided for @activityKindSearch.
  ///
  /// In en, this message translates to:
  /// **'Library search'**
  String get activityKindSearch;

  /// No description provided for @activityKindValidate.
  ///
  /// In en, this message translates to:
  /// **'Model check'**
  String get activityKindValidate;

  /// No description provided for @activityLevelAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get activityLevelAll;

  /// No description provided for @activityLevelInfo.
  ///
  /// In en, this message translates to:
  /// **'Info and above'**
  String get activityLevelInfo;

  /// No description provided for @activityLevelProblems.
  ///
  /// In en, this message translates to:
  /// **'Warnings and errors'**
  String get activityLevelProblems;

  /// Number of log lines
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line} other{{count} lines}}'**
  String activityLines(int count);

  /// No description provided for @activityLogCopied.
  ///
  /// In en, this message translates to:
  /// **'Log copied'**
  String get activityLogCopied;

  /// No description provided for @activityLogTitle.
  ///
  /// In en, this message translates to:
  /// **'Log'**
  String get activityLogTitle;

  /// No description provided for @activityNoLogLines.
  ///
  /// In en, this message translates to:
  /// **'No messages for this filter.'**
  String get activityNoLogLines;

  /// No description provided for @activityNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No processes match this filter'**
  String get activityNoMatches;

  /// No description provided for @activityOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open log folder'**
  String get activityOpenFolder;

  /// No description provided for @activityReportCopied.
  ///
  /// In en, this message translates to:
  /// **'Report copied. Paste it when asking for help.'**
  String get activityReportCopied;

  /// Elapsed time of a running process
  ///
  /// In en, this message translates to:
  /// **'running for {duration}'**
  String activityRunningFor(String duration);

  /// No description provided for @activitySelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select a process to see its steps and log.'**
  String get activitySelectHint;

  /// No description provided for @activitySettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings used'**
  String get activitySettingsTitle;

  /// No description provided for @activityShowAllLog.
  ///
  /// In en, this message translates to:
  /// **'Show all messages'**
  String get activityShowAllLog;

  /// Filter the log to one step
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show its message} other{Show its {count} messages}}'**
  String activityShowStepLog(int count);

  /// Explains a stalled step
  ///
  /// In en, this message translates to:
  /// **'\"{step}\" has not reported progress for a while. It may simply be slow on this device; the log below shows what it is doing.'**
  String activityStalledBody(String step);

  /// A running step has not moved
  ///
  /// In en, this message translates to:
  /// **'No progress for {duration}'**
  String activityStalledTitle(String duration);

  /// When a process started
  ///
  /// In en, this message translates to:
  /// **'Started {time}'**
  String activityStartedAt(String time);

  /// No description provided for @activityStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get activityStatusCancelled;

  /// No description provided for @activityStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get activityStatusFailed;

  /// No description provided for @activityStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get activityStatusRunning;

  /// No description provided for @activityStatusSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get activityStatusSucceeded;

  /// No description provided for @activityStepsTitle.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get activityStepsTitle;

  /// No description provided for @activitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every task the app runs, step by step. Pick one to see what happened and why.'**
  String get activitySubtitle;

  /// No description provided for @activitySuggestion.
  ///
  /// In en, this message translates to:
  /// **'What to try'**
  String get activitySuggestion;

  /// No description provided for @activityTabEngineLog.
  ///
  /// In en, this message translates to:
  /// **'Engine log'**
  String get activityTabEngineLog;

  /// No description provided for @activityTabProcesses.
  ///
  /// In en, this message translates to:
  /// **'Processes'**
  String get activityTabProcesses;

  /// Duration of a finished process
  ///
  /// In en, this message translates to:
  /// **'took {duration}'**
  String activityTook(String duration);

  /// No description provided for @activityViewForVideo.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get activityViewForVideo;

  /// Warning count
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 warning} other{{count} warnings}}'**
  String activityWarnings(int count);

  /// No description provided for @activityWhatWentWrong.
  ///
  /// In en, this message translates to:
  /// **'What went wrong'**
  String get activityWhatWentWrong;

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

  /// No description provided for @addMedia.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addMedia;

  /// Import finished
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added 1 item} other{Added {count} items}}'**
  String addedItems(int count);

  /// Import progress
  ///
  /// In en, this message translates to:
  /// **'Adding {done} of {total}…'**
  String addingItems(int done, int total);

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

  /// No description provided for @analyzeImage.
  ///
  /// In en, this message translates to:
  /// **'Analyze image'**
  String get analyzeImage;

  /// Card menu
  ///
  /// In en, this message translates to:
  /// **'Analyze · {depth}'**
  String analyzeImageWith(String depth);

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

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @boxOnly.
  ///
  /// In en, this message translates to:
  /// **'box'**
  String get boxOnly;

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

  /// Clear selected objects
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Clear selection} other{Clear selection ({count})}}'**
  String clearSelection(int count);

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

  /// No description provided for @creatingProxy.
  ///
  /// In en, this message translates to:
  /// **'Creating proxy… {percent}'**
  String creatingProxy(String percent);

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

  /// No description provided for @deleteProxy.
  ///
  /// In en, this message translates to:
  /// **'Delete proxy'**
  String get deleteProxy;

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

  /// No description provided for @detailActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get detailActions;

  /// No description provided for @detailAnimals.
  ///
  /// In en, this message translates to:
  /// **'Animals'**
  String get detailAnimals;

  /// No description provided for @detailObjects.
  ///
  /// In en, this message translates to:
  /// **'Things'**
  String get detailObjects;

  /// No description provided for @detailPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get detailPeople;

  /// No description provided for @detailSetting.
  ///
  /// In en, this message translates to:
  /// **'Setting'**
  String get detailSetting;

  /// No description provided for @detailSport.
  ///
  /// In en, this message translates to:
  /// **'Sport'**
  String get detailSport;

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
  /// **'Drop videos, images or folders to add them'**
  String get dropHint;

  /// No description provided for @emptyLibrarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Drop video files here or browse. Search them with plain words like \"a red car\" or \"people cheering\" — all offline.'**
  String get emptyLibrarySubtitle;

  /// No description provided for @emptyLibrarySubtitleMedia.
  ///
  /// In en, this message translates to:
  /// **'Add videos, images or whole folders. Everything is analysed automatically: described, tagged and made searchable, privately on this device.'**
  String get emptyLibrarySubtitleMedia;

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

  /// No description provided for @exactResults.
  ///
  /// In en, this message translates to:
  /// **'Exact results'**
  String get exactResults;

  /// No description provided for @exactResultsDescription.
  ///
  /// In en, this message translates to:
  /// **'On Macs with 8 GB, the engine saves memory with near-lossless settings (8-bit model cache, reused prompt prefix). Turn on for bit-identical results at the cost of more memory and time.'**
  String get exactResultsDescription;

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

  /// Filter chip
  ///
  /// In en, this message translates to:
  /// **'All · {count}'**
  String filterAllMedia(int count);

  /// Filter chip
  ///
  /// In en, this message translates to:
  /// **'Images · {count}'**
  String filterImages(int count);

  /// No description provided for @filterScript.
  ///
  /// In en, this message translates to:
  /// **'Filter the script…'**
  String get filterScript;

  /// Filter chip
  ///
  /// In en, this message translates to:
  /// **'Videos · {count}'**
  String filterVideos(int count);

  /// No description provided for @fitImage.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get fitImage;

  /// No description provided for @folderHasNoMedia.
  ///
  /// In en, this message translates to:
  /// **'No videos or images in that folder.'**
  String get folderHasNoMedia;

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

  /// No description provided for @hintDecode.
  ///
  /// In en, this message translates to:
  /// **'The video could not be decoded. The file may be damaged or use a codec this build does not support.'**
  String get hintDecode;

  /// No description provided for @hintDiskFull.
  ///
  /// In en, this message translates to:
  /// **'The device is full. Free some space, then try again.'**
  String get hintDiskFull;

  /// No description provided for @hintDownload.
  ///
  /// In en, this message translates to:
  /// **'Check your internet connection and free disk space, then try the download again.'**
  String get hintDownload;

  /// No description provided for @hintInternal.
  ///
  /// In en, this message translates to:
  /// **'Something unexpected happened. Copy the report and include it when asking for help.'**
  String get hintInternal;

  /// No description provided for @hintInvalidArgument.
  ///
  /// In en, this message translates to:
  /// **'The request was not valid. Check the settings shown above; resetting a changed option usually helps.'**
  String get hintInvalidArgument;

  /// No description provided for @hintIo.
  ///
  /// In en, this message translates to:
  /// **'A file could not be read or written. Check free disk space and that the folders are accessible.'**
  String get hintIo;

  /// No description provided for @hintModel.
  ///
  /// In en, this message translates to:
  /// **'Part of the app\'s AI could not start. Try again; if it keeps failing, restart the app.'**
  String get hintModel;

  /// No description provided for @hintNotFound.
  ///
  /// In en, this message translates to:
  /// **'The file was moved or deleted.'**
  String get hintNotFound;

  /// No description provided for @hintNotIndexed.
  ///
  /// In en, this message translates to:
  /// **'This file has to be read again. Analyse it again from the Library.'**
  String get hintNotIndexed;

  /// No description provided for @hintUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The analysis engine could not be loaded. Reinstall the app, or copy the report and send it to support.'**
  String get hintUnavailable;

  /// No description provided for @hintUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This file type is not supported yet.'**
  String get hintUnsupported;

  /// No description provided for @hintValidation.
  ///
  /// In en, this message translates to:
  /// **'Some checks failed, so results may be wrong. Reinstall the model or export it again.'**
  String get hintValidation;

  /// Header while analyzing
  ///
  /// In en, this message translates to:
  /// **'Analyzing: {stage}'**
  String imageAnalyzingStage(String stage);

  /// No description provided for @imageDepthDeepHint.
  ///
  /// In en, this message translates to:
  /// **'More detail (larger image) and up to 60 objects. Slower.'**
  String get imageDepthDeepHint;

  /// No description provided for @imageDepthQuickHint.
  ///
  /// In en, this message translates to:
  /// **'Description and keywords, no object outlines. About 5 s per image.'**
  String get imageDepthQuickHint;

  /// No description provided for @imageDepthStandardHint.
  ///
  /// In en, this message translates to:
  /// **'Also finds up to 40 objects and cuts their outlines. About 15–20 s per image.'**
  String get imageDepthStandardHint;

  /// No description provided for @imageDepthTooltip.
  ///
  /// In en, this message translates to:
  /// **'How thoroughly the image is analysed'**
  String get imageDepthTooltip;

  /// No description provided for @imageHit.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get imageHit;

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

  /// No description provided for @keywordGroupObjects.
  ///
  /// In en, this message translates to:
  /// **'Objects'**
  String get keywordGroupObjects;

  /// No description provided for @keywordGroupTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get keywordGroupTags;

  /// No description provided for @keywordGroupThings.
  ///
  /// In en, this message translates to:
  /// **'Things and place'**
  String get keywordGroupThings;

  /// Keyword tooltip
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Highlights 1 object} other{Highlights {count} objects}}'**
  String keywordShowsObjects(int count);

  /// No description provided for @keywordsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Keywords appear here once the video\'s script has been written.'**
  String get keywordsEmpty;

  /// No description provided for @keywordsHint.
  ///
  /// In en, this message translates to:
  /// **'Select a keyword to highlight it on the image. To select several, ⌘/Ctrl-click or touch and hold.'**
  String get keywordsHint;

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
  /// **'{count, plural, =1{1 video} other{{count} videos}} · everything stays on this device'**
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

  /// No description provided for @maskOutlines.
  ///
  /// In en, this message translates to:
  /// **'Outlines'**
  String get maskOutlines;

  /// No description provided for @masksNeedModels.
  ///
  /// In en, this message translates to:
  /// **'Descriptions, objects and outlines appear as soon as the app has finished getting ready.'**
  String get masksNeedModels;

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

  /// GPU working set available to models
  ///
  /// In en, this message translates to:
  /// **'GPU can use {size}'**
  String memoryGpu(String size);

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

  /// Highest memory use since start
  ///
  /// In en, this message translates to:
  /// **'Peak {size}'**
  String memoryPeak(String size);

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
  /// **'Also double-checks every result and writes a caption'**
  String get modeAccurateTooltip;

  /// No description provided for @modeAccurateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Accurate mode is available once the app has finished getting ready'**
  String get modeAccurateUnavailable;

  /// No description provided for @modeFast.
  ///
  /// In en, this message translates to:
  /// **'Fast'**
  String get modeFast;

  /// No description provided for @modeFastTooltip.
  ///
  /// In en, this message translates to:
  /// **'Instant results'**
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

  /// No description provided for @navActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get navActivity;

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

  /// No description provided for @nextFrame.
  ///
  /// In en, this message translates to:
  /// **'Next frame'**
  String get nextFrame;

  /// No description provided for @nextImage.
  ///
  /// In en, this message translates to:
  /// **'Next image'**
  String get nextImage;

  /// No description provided for @nextMoment.
  ///
  /// In en, this message translates to:
  /// **'Next moment (K)'**
  String get nextMoment;

  /// No description provided for @noDescriptionYet.
  ///
  /// In en, this message translates to:
  /// **'Analyze the image to get its description.'**
  String get noDescriptionYet;

  /// No description provided for @noEncoderBanner.
  ///
  /// In en, this message translates to:
  /// **'The app is still getting ready. Your files are analysed as soon as it is.'**
  String get noEncoderBanner;

  /// No description provided for @noKeywordsYet.
  ///
  /// In en, this message translates to:
  /// **'Analyze the image to get its keywords.'**
  String get noKeywordsYet;

  /// No description provided for @noMoments.
  ///
  /// In en, this message translates to:
  /// **'Nothing found. Try other words, or lower the detection threshold in Settings.'**
  String get noMoments;

  /// No description provided for @noObjectsYet.
  ///
  /// In en, this message translates to:
  /// **'No objects yet'**
  String get noObjectsYet;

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

  /// Canvas status
  ///
  /// In en, this message translates to:
  /// **'{objects, plural, =1{1 object} other{{objects} objects}} · {masks} masks'**
  String objectsAndMasks(int objects, int masks);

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

  /// No description provided for @playbackSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get playbackSpeed;

  /// No description provided for @previewOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get previewOriginal;

  /// No description provided for @previewProxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy {height}p'**
  String previewProxy(int height);

  /// No description provided for @previewSourceTooltip.
  ///
  /// In en, this message translates to:
  /// **'Play the lightweight proxy or the original file'**
  String get previewSourceTooltip;

  /// No description provided for @previousFrame.
  ///
  /// In en, this message translates to:
  /// **'Previous frame'**
  String get previousFrame;

  /// No description provided for @previousImage.
  ///
  /// In en, this message translates to:
  /// **'Previous image'**
  String get previousImage;

  /// No description provided for @previousMoment.
  ///
  /// In en, this message translates to:
  /// **'Previous moment (J)'**
  String get previousMoment;

  /// No description provided for @proxyApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to all videos'**
  String get proxyApply;

  /// No description provided for @proxyApplyStarted.
  ///
  /// In en, this message translates to:
  /// **'Updating proxies in the background. Unchanged ones are kept.'**
  String get proxyApplyStarted;

  /// No description provided for @proxyAudio.
  ///
  /// In en, this message translates to:
  /// **'Include audio'**
  String get proxyAudio;

  /// No description provided for @proxyAudioDescription.
  ///
  /// In en, this message translates to:
  /// **'Needed to hear the preview; speech is transcribed from the original when the proxy is silent.'**
  String get proxyAudioDescription;

  /// No description provided for @proxyBadgeTooltip.
  ///
  /// In en, this message translates to:
  /// **'A lightweight proxy is used for preview and processing'**
  String get proxyBadgeTooltip;

  /// No description provided for @proxyDeleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get proxyDeleteAll;

  /// No description provided for @proxyEnabled.
  ///
  /// In en, this message translates to:
  /// **'Create proxies'**
  String get proxyEnabled;

  /// No description provided for @proxyEnabledDescription.
  ///
  /// In en, this message translates to:
  /// **'Made once while a video is indexed. Videos already as light as the proxy keep using the original.'**
  String get proxyEnabledDescription;

  /// No description provided for @proxyEncoder.
  ///
  /// In en, this message translates to:
  /// **'Encoder'**
  String get proxyEncoder;

  /// No description provided for @proxyEncoderAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get proxyEncoderAuto;

  /// No description provided for @proxyEncoderDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatic picks the best one this device has.'**
  String get proxyEncoderDescription;

  /// No description provided for @proxyForAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Use for AI processing'**
  String get proxyForAnalysis;

  /// No description provided for @proxyForAnalysisDescription.
  ///
  /// In en, this message translates to:
  /// **'Indexing, scene descriptions, speech and verification read the proxy instead of the original.'**
  String get proxyForAnalysisDescription;

  /// No description provided for @proxyForPreview.
  ///
  /// In en, this message translates to:
  /// **'Use for preview'**
  String get proxyForPreview;

  /// No description provided for @proxyForPreviewDescription.
  ///
  /// In en, this message translates to:
  /// **'Play the proxy in the video workspace. You can switch to the original there at any time.'**
  String get proxyForPreviewDescription;

  /// No description provided for @proxyFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Maximum frame rate'**
  String get proxyFrameRate;

  /// No description provided for @proxyFrameRateOriginal.
  ///
  /// In en, this message translates to:
  /// **'Same as original'**
  String get proxyFrameRateOriginal;

  /// No description provided for @proxyQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get proxyQuality;

  /// No description provided for @proxyQualityDescription.
  ///
  /// In en, this message translates to:
  /// **'Higher quality makes larger files.'**
  String get proxyQualityDescription;

  /// No description provided for @proxyResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get proxyResolution;

  /// No description provided for @proxyResolutionDescription.
  ///
  /// In en, this message translates to:
  /// **'Height of the proxy (the shorter side for portrait video). Never larger than the original.'**
  String get proxyResolutionDescription;

  /// No description provided for @proxyStorage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 proxy} other{{count} proxies}} · {size}'**
  String proxyStorage(int count, String size);

  /// No description provided for @proxyStorageNone.
  ///
  /// In en, this message translates to:
  /// **'No proxies yet.'**
  String get proxyStorageNone;

  /// No description provided for @qualityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get qualityHigh;

  /// No description provided for @qualityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get qualityLow;

  /// No description provided for @qualityStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get qualityStandard;

  /// No description provided for @reanalyze.
  ///
  /// In en, this message translates to:
  /// **'Rewrite'**
  String get reanalyze;

  /// No description provided for @reanalyzeImage.
  ///
  /// In en, this message translates to:
  /// **'Analyze again'**
  String get reanalyzeImage;

  /// No description provided for @rebuildProxy.
  ///
  /// In en, this message translates to:
  /// **'Rebuild proxy'**
  String get rebuildProxy;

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

  /// No description provided for @roleSegmenter.
  ///
  /// In en, this message translates to:
  /// **'Object masks (segmenter)'**
  String get roleSegmenter;

  /// No description provided for @roleSegmenterDescription.
  ///
  /// In en, this message translates to:
  /// **'Cuts the exact outline of each object found in an image, so selecting a keyword highlights it. Optional; needs the vision-language model.'**
  String get roleSegmenterDescription;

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

  /// No description provided for @scriptBackToPlayhead.
  ///
  /// In en, this message translates to:
  /// **'Back to playhead'**
  String get scriptBackToPlayhead;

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

  /// Search page subtitle (videos and images)
  ///
  /// In en, this message translates to:
  /// **'{videos, plural, =1{1 item} other{{videos} items}} · {analyzed} analysed'**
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

  /// No description provided for @sectionProxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get sectionProxy;

  /// No description provided for @sectionProxyDescription.
  ///
  /// In en, this message translates to:
  /// **'A lightweight MP4 copy of each video. Previews play smoothly and AI processing runs many times faster, especially for 4K. Originals are never changed.'**
  String get sectionProxyDescription;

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

  /// No description provided for @showAllMasks.
  ///
  /// In en, this message translates to:
  /// **'All masks'**
  String get showAllMasks;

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
  /// **'{count, plural, =1{1 file was skipped (not a supported video or image).} other{{count} files were skipped (not supported videos or images).}}'**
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

  /// No description provided for @stageAudio.
  ///
  /// In en, this message translates to:
  /// **'Extracting audio'**
  String get stageAudio;

  /// No description provided for @stageAudioHint.
  ///
  /// In en, this message translates to:
  /// **'Decodes the soundtrack for transcription.'**
  String get stageAudioHint;

  /// No description provided for @stageDecoding.
  ///
  /// In en, this message translates to:
  /// **'Reading the image'**
  String get stageDecoding;

  /// No description provided for @stageDecodingHint.
  ///
  /// In en, this message translates to:
  /// **'Opens the file and turns it upright (EXIF orientation).'**
  String get stageDecodingHint;

  /// No description provided for @stageDescribing.
  ///
  /// In en, this message translates to:
  /// **'Describing and finding objects'**
  String get stageDescribing;

  /// No description provided for @stageDescribingHint.
  ///
  /// In en, this message translates to:
  /// **'The vision-language model writes the full description, then lists every notable object with its position.'**
  String get stageDescribingHint;

  /// No description provided for @stageDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading files'**
  String get stageDownloading;

  /// No description provided for @stageDownloadingHint.
  ///
  /// In en, this message translates to:
  /// **'Fetches the model files and checks them.'**
  String get stageDownloadingHint;

  /// No description provided for @stageEmbedding.
  ///
  /// In en, this message translates to:
  /// **'Encoding for visual search'**
  String get stageEmbedding;

  /// No description provided for @stageEmbeddingHint.
  ///
  /// In en, this message translates to:
  /// **'The frame encoder turns the image into a vector, so visual search finds it.'**
  String get stageEmbeddingHint;

  /// No description provided for @stageIndexing.
  ///
  /// In en, this message translates to:
  /// **'Reading and encoding frames'**
  String get stageIndexing;

  /// No description provided for @stageIndexingHint.
  ///
  /// In en, this message translates to:
  /// **'Decodes frames and turns each one into a search vector with the frame encoder.'**
  String get stageIndexingHint;

  /// No description provided for @stageLoadingSegmenter.
  ///
  /// In en, this message translates to:
  /// **'Loading the mask model'**
  String get stageLoadingSegmenter;

  /// No description provided for @stageLoadingSegmenterHint.
  ///
  /// In en, this message translates to:
  /// **'Loads SAM 2.1 into memory.'**
  String get stageLoadingSegmenterHint;

  /// No description provided for @stageLoadingTranscriber.
  ///
  /// In en, this message translates to:
  /// **'Loading the speech model'**
  String get stageLoadingTranscriber;

  /// No description provided for @stageLoadingTranscriberHint.
  ///
  /// In en, this message translates to:
  /// **'Loads the Whisper speech model into memory.'**
  String get stageLoadingTranscriberHint;

  /// No description provided for @stageLoadingVlm.
  ///
  /// In en, this message translates to:
  /// **'Loading the vision-language model'**
  String get stageLoadingVlm;

  /// No description provided for @stageLoadingVlmHint.
  ///
  /// In en, this message translates to:
  /// **'Loads the vision-language model into memory.'**
  String get stageLoadingVlmHint;

  /// No description provided for @stageMasking.
  ///
  /// In en, this message translates to:
  /// **'Cutting out objects'**
  String get stageMasking;

  /// No description provided for @stageMaskingHint.
  ///
  /// In en, this message translates to:
  /// **'SAM 2.1 cuts the exact outline of each object, so it can be highlighted.'**
  String get stageMaskingHint;

  /// No description provided for @stagePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get stagePreparing;

  /// No description provided for @stagePreparingHint.
  ///
  /// In en, this message translates to:
  /// **'Opens the video and reads its format.'**
  String get stagePreparingHint;

  /// No description provided for @stageProxy.
  ///
  /// In en, this message translates to:
  /// **'Creating a proxy'**
  String get stageProxy;

  /// No description provided for @stageProxyHint.
  ///
  /// In en, this message translates to:
  /// **'Makes a small 480p copy of a heavy video (4K, high frame rate, HEVC/ProRes) once, so every later step decodes it quickly.'**
  String get stageProxyHint;

  /// No description provided for @stageSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving the index'**
  String get stageSaving;

  /// No description provided for @stageSavingHint.
  ///
  /// In en, this message translates to:
  /// **'Writes the index to the cache so later searches are instant.'**
  String get stageSavingHint;

  /// No description provided for @stageScenes.
  ///
  /// In en, this message translates to:
  /// **'Describing scenes'**
  String get stageScenes;

  /// No description provided for @stageScenesHint.
  ///
  /// In en, this message translates to:
  /// **'Describes each shot with the vision-language model.'**
  String get stageScenesHint;

  /// No description provided for @stageScoring.
  ///
  /// In en, this message translates to:
  /// **'Scoring frames'**
  String get stageScoring;

  /// No description provided for @stageScoringHint.
  ///
  /// In en, this message translates to:
  /// **'Compares your text with every indexed frame.'**
  String get stageScoringHint;

  /// No description provided for @stageSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching the library'**
  String get stageSearching;

  /// No description provided for @stageSearchingHint.
  ///
  /// In en, this message translates to:
  /// **'Looks through the scripts and frame vectors of your videos.'**
  String get stageSearchingHint;

  /// No description provided for @stageSpeech.
  ///
  /// In en, this message translates to:
  /// **'Transcribing speech'**
  String get stageSpeech;

  /// No description provided for @stageSpeechHint.
  ///
  /// In en, this message translates to:
  /// **'Turns speech into time-coded text.'**
  String get stageSpeechHint;

  /// No description provided for @stageStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting'**
  String get stageStarting;

  /// No description provided for @stageStartingHint.
  ///
  /// In en, this message translates to:
  /// **'Waits for earlier tasks to finish and loads the models it needs. The first run of a large model can take a while.'**
  String get stageStartingHint;

  /// No description provided for @stageTags.
  ///
  /// In en, this message translates to:
  /// **'Tagging objects and actions'**
  String get stageTags;

  /// No description provided for @stageTagsHint.
  ///
  /// In en, this message translates to:
  /// **'Matches every frame against about 300 known objects, actions and scenes using the frame encoder.'**
  String get stageTagsHint;

  /// No description provided for @stageValidating.
  ///
  /// In en, this message translates to:
  /// **'Running checks'**
  String get stageValidating;

  /// No description provided for @stageValidatingHint.
  ///
  /// In en, this message translates to:
  /// **'Runs the model on reference inputs and compares the output with known-good values.'**
  String get stageValidatingHint;

  /// No description provided for @stageVerifying.
  ///
  /// In en, this message translates to:
  /// **'Checking candidate moments'**
  String get stageVerifying;

  /// No description provided for @stageVerifyingHint.
  ///
  /// In en, this message translates to:
  /// **'The vision-language model looks at each candidate moment and confirms or rejects it.'**
  String get stageVerifyingHint;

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

  /// No description provided for @statusCreatingProxy.
  ///
  /// In en, this message translates to:
  /// **'Creating proxy {percent}'**
  String statusCreatingProxy(String percent);

  /// No description provided for @statusDescribed.
  ///
  /// In en, this message translates to:
  /// **'Described'**
  String get statusDescribed;

  /// No description provided for @statusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get statusFailed;

  /// Image status
  ///
  /// In en, this message translates to:
  /// **'Analyzing {percent}'**
  String statusImageAnalyzing(String percent);

  /// No description provided for @statusIndexing.
  ///
  /// In en, this message translates to:
  /// **'Indexing {percent}'**
  String statusIndexing(String percent);

  /// No description provided for @statusNotAnalyzed.
  ///
  /// In en, this message translates to:
  /// **'Not analyzed'**
  String get statusNotAnalyzed;

  /// No description provided for @statusNotIndexed.
  ///
  /// In en, this message translates to:
  /// **'Not indexed'**
  String get statusNotIndexed;

  /// Objects found
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 object} other{{count} objects}}'**
  String statusObjects(int count);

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
  /// **'Getting ready'**
  String get statusWaitingForModel;

  /// No description provided for @tabDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get tabDetails;

  /// No description provided for @tabKeywords.
  ///
  /// In en, this message translates to:
  /// **'Keywords'**
  String get tabKeywords;

  /// No description provided for @tabObjects.
  ///
  /// In en, this message translates to:
  /// **'Objects'**
  String get tabObjects;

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

  /// No description provided for @timelineFit.
  ///
  /// In en, this message translates to:
  /// **'Show the whole video'**
  String get timelineFit;

  /// No description provided for @timelineZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get timelineZoomIn;

  /// No description provided for @timelineZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get timelineZoomOut;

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

  /// No description provided for @visualMatch.
  ///
  /// In en, this message translates to:
  /// **'Visual match'**
  String get visualMatch;

  /// Open panel message
  ///
  /// In en, this message translates to:
  /// **'Choose videos, images or folders — folders are searched, including subfolders.'**
  String get importPanelMessage;

  /// Open panel confirm button
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get importPanelButton;

  /// File type filter in the open dialog
  ///
  /// In en, this message translates to:
  /// **'Videos and images'**
  String get mediaTypeGroup;

  /// Library add button tooltip
  ///
  /// In en, this message translates to:
  /// **'Add videos, images or folders (⌘O). You can also drop them anywhere.'**
  String get importTooltip;

  /// Library right-click menu
  ///
  /// In en, this message translates to:
  /// **'Add videos, images or folders…'**
  String get importMediaMenu;

  /// Library right-click menu
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Analyse 1 item not yet analysed} other{Analyse {count} items not yet analysed}}'**
  String analyzePending(int count);

  /// Import found nothing new
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{That item is already in the library.} other{All {count} items are already in the library.}}'**
  String alreadyInLibrary(int count);

  /// Import summary
  ///
  /// In en, this message translates to:
  /// **'Added {added}; skipped {skipped} (already in the library or not supported).'**
  String importedSomeSkipped(int added, int skipped);

  /// Card menu
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openItem;

  /// Card menu (macOS)
  ///
  /// In en, this message translates to:
  /// **'Show in Finder'**
  String get showInFinder;

  /// Card menu (Windows)
  ///
  /// In en, this message translates to:
  /// **'Show in File Explorer'**
  String get showInExplorer;

  /// Card menu (Linux)
  ///
  /// In en, this message translates to:
  /// **'Show in folder'**
  String get showInFolder;

  /// Mobile import source
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get importFromPhotos;

  /// Mobile import source
  ///
  /// In en, this message translates to:
  /// **'Videos and pictures from your photo library'**
  String get importFromPhotosHint;

  /// Mobile import source
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get importFromFiles;

  /// Mobile import source
  ///
  /// In en, this message translates to:
  /// **'Files and whole folders from iCloud Drive, this device or other apps'**
  String get importFromFilesHint;

  /// Mobile import: copying picked files into the app
  ///
  /// In en, this message translates to:
  /// **'Copying {done} of {total}…'**
  String copyingItems(int done, int total);

  /// Card menu on phones and tablets
  ///
  /// In en, this message translates to:
  /// **'Share…'**
  String get shareItem;

  /// System progress title while analysis continues in the background
  ///
  /// In en, this message translates to:
  /// **'Analysing your media'**
  String get backgroundTitle;

  /// System progress subtitle
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} done'**
  String backgroundProgress(int done, int total);

  /// System progress subtitle while paused in the background
  ///
  /// In en, this message translates to:
  /// **'Paused — open Easy MAM AI to continue'**
  String get backgroundPaused;

  /// Library banner
  ///
  /// In en, this message translates to:
  /// **'Analysis is paused while your device cools down. It continues by itself.'**
  String get pausedForHeat;

  /// Model card on a phone or tablet where the model does not fit
  ///
  /// In en, this message translates to:
  /// **'Needs a device that lets apps use {memory}.'**
  String modelTooLarge(String memory);

  /// Model card pill on phones and tablets
  ///
  /// In en, this message translates to:
  /// **'Runs on this device'**
  String get modelFitsDevice;

  /// Model card pill on phones and tablets
  ///
  /// In en, this message translates to:
  /// **'Needs more memory'**
  String get modelNeedsMoreMemory;

  /// Library subtitle part
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 video} other{{count} videos}}'**
  String videoCount(int count);

  /// Library subtitle part
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 image} other{{count} images}}'**
  String imageCount(int count);

  /// Image card: waiting to be analysed
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get statusImageQueued;

  /// Model card error
  ///
  /// In en, this message translates to:
  /// **'Not enough free space: this model needs about {needed} and {free} is free.'**
  String notEnoughSpace(String needed, String free);

  /// Setting (phones and tablets)
  ///
  /// In en, this message translates to:
  /// **'Download over mobile data'**
  String get cellularDownloads;

  /// Setting description
  ///
  /// In en, this message translates to:
  /// **'The app downloads its AI once (up to a few GB). Off: it waits for Wi-Fi, and continues in the background either way.'**
  String get cellularDownloadsDescription;

  /// Analysis failed because iOS kept stopping the app
  ///
  /// In en, this message translates to:
  /// **'The system closed the app twice while analysing this (the device ran out of memory), so it is not restarted automatically. Try again from the menu, or use smaller models.'**
  String get stoppedBySystem;

  /// No description provided for @objectsNeedVlm.
  ///
  /// In en, this message translates to:
  /// **'Descriptions and objects appear as soon as the app has finished getting ready.'**
  String get objectsNeedVlm;

  /// No description provided for @masksNeedSegmenter.
  ///
  /// In en, this message translates to:
  /// **'Object outlines appear as soon as the app has finished getting ready.'**
  String get masksNeedSegmenter;

  /// No description provided for @deviceTooSmallForVlm.
  ///
  /// In en, this message translates to:
  /// **'This device does not have enough memory to describe images, so they get tags and search only.'**
  String get deviceTooSmallForVlm;

  /// No description provided for @searchSettings.
  ///
  /// In en, this message translates to:
  /// **'Search settings'**
  String get searchSettings;

  /// No description provided for @developerModeOn.
  ///
  /// In en, this message translates to:
  /// **'Developer options are on: models, logs and advanced settings are shown.'**
  String get developerModeOn;

  /// No description provided for @storageUsed.
  ///
  /// In en, this message translates to:
  /// **'Space used by the app'**
  String get storageUsed;

  /// No description provided for @storageUsedDescription.
  ///
  /// In en, this message translates to:
  /// **'AI models, thumbnails and analysis results. Your photos and videos stay where they are.'**
  String get storageUsedDescription;

  /// No description provided for @sectionDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get sectionDeveloper;

  /// No description provided for @sectionDeveloperDescription.
  ///
  /// In en, this message translates to:
  /// **'Models, engine logs and advanced settings.'**
  String get sectionDeveloperDescription;

  /// No description provided for @developerMode.
  ///
  /// In en, this message translates to:
  /// **'Developer options'**
  String get developerMode;

  /// No description provided for @developerModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Turn off to hide the technical parts again.'**
  String get developerModeDescription;

  /// No description provided for @historySubtitle.
  ///
  /// In en, this message translates to:
  /// **'What was done to each file, step by step.'**
  String get historySubtitle;

  /// No description provided for @historyEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Add photos or videos. Each file shows here with what was done to it and how long it took.'**
  String get historyEmptyBody;

  /// No description provided for @historyOpen.
  ///
  /// In en, this message translates to:
  /// **'Opening the file'**
  String get historyOpen;

  /// No description provided for @historyPreview.
  ///
  /// In en, this message translates to:
  /// **'Making a smooth preview'**
  String get historyPreview;

  /// No description provided for @historyFrames.
  ///
  /// In en, this message translates to:
  /// **'Learning what it looks like'**
  String get historyFrames;

  /// No description provided for @historyTopics.
  ///
  /// In en, this message translates to:
  /// **'Spotting topics and objects'**
  String get historyTopics;

  /// No description provided for @historySpeech.
  ///
  /// In en, this message translates to:
  /// **'Listening to speech'**
  String get historySpeech;

  /// No description provided for @historyScenes.
  ///
  /// In en, this message translates to:
  /// **'Describing each scene'**
  String get historyScenes;

  /// No description provided for @historyImage.
  ///
  /// In en, this message translates to:
  /// **'Describing the image'**
  String get historyImage;

  /// No description provided for @historyOutlines.
  ///
  /// In en, this message translates to:
  /// **'Outlining objects'**
  String get historyOutlines;

  /// No description provided for @historyReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get historyReady;

  /// No description provided for @historyWorking.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get historyWorking;

  /// No description provided for @historyStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get historyStopped;

  /// No description provided for @historyFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t finish'**
  String get historyFailed;

  /// No description provided for @historyJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get historyJustNow;

  /// No description provided for @historyMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min ago'**
  String historyMinutesAgo(int minutes);

  /// No description provided for @historyReadyIn.
  ///
  /// In en, this message translates to:
  /// **'Ready · took {duration}'**
  String historyReadyIn(String duration);

  /// No description provided for @historyMenu.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyMenu;

  /// No description provided for @setupTitle.
  ///
  /// In en, this message translates to:
  /// **'Getting things ready'**
  String get setupTitle;

  /// No description provided for @setupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The app downloads its AI once. After that, everything runs privately on this device.'**
  String get setupSubtitle;

  /// No description provided for @setupProgress.
  ///
  /// In en, this message translates to:
  /// **'{received} of {total}'**
  String setupProgress(String received, String total);

  /// No description provided for @setupMinutesLeft.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{about 1 minute left} other{about {minutes} minutes left}}'**
  String setupMinutesLeft(int minutes);

  /// No description provided for @setupUnderAMinute.
  ///
  /// In en, this message translates to:
  /// **'less than a minute left'**
  String get setupUnderAMinute;

  /// No description provided for @setupPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get setupPreparing;

  /// No description provided for @setupPartVisual.
  ///
  /// In en, this message translates to:
  /// **'Visual search'**
  String get setupPartVisual;

  /// No description provided for @setupPartVisualHint.
  ///
  /// In en, this message translates to:
  /// **'Finds moments and photos by what they show'**
  String get setupPartVisualHint;

  /// No description provided for @setupPartScenes.
  ///
  /// In en, this message translates to:
  /// **'Scene understanding'**
  String get setupPartScenes;

  /// No description provided for @setupPartScenesHint.
  ///
  /// In en, this message translates to:
  /// **'Describes scenes and finds objects'**
  String get setupPartScenesHint;

  /// No description provided for @setupPartSpeech.
  ///
  /// In en, this message translates to:
  /// **'Speech'**
  String get setupPartSpeech;

  /// No description provided for @setupPartSpeechHint.
  ///
  /// In en, this message translates to:
  /// **'Turns what is said into searchable text'**
  String get setupPartSpeechHint;

  /// No description provided for @setupPartOutlines.
  ///
  /// In en, this message translates to:
  /// **'Object outlines'**
  String get setupPartOutlines;

  /// No description provided for @setupPartOutlinesHint.
  ///
  /// In en, this message translates to:
  /// **'Cuts out each object it finds'**
  String get setupPartOutlinesHint;

  /// No description provided for @setupOffline.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Setup continues as soon as you are online.'**
  String get setupOffline;

  /// No description provided for @setupWaitingForWifi.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Wi-Fi.'**
  String get setupWaitingForWifi;

  /// No description provided for @setupUseMobileData.
  ///
  /// In en, this message translates to:
  /// **'Use mobile data ({size})'**
  String setupUseMobileData(String size);

  /// No description provided for @setupNotEnoughSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough free space: about {needed} is needed and {free} is free. Free some space; setup continues by itself.'**
  String setupNotEnoughSpace(String needed, String free);

  /// No description provided for @setupFailed.
  ///
  /// In en, this message translates to:
  /// **'A download did not finish. Check the connection and try again.'**
  String get setupFailed;

  /// No description provided for @setupRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get setupRetry;

  /// No description provided for @setupContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get setupContinue;

  /// No description provided for @setupContinueHint.
  ///
  /// In en, this message translates to:
  /// **'Downloads continue in the background. New files are analysed as soon as they finish.'**
  String get setupContinueHint;

  /// No description provided for @setupDone.
  ///
  /// In en, this message translates to:
  /// **'All set'**
  String get setupDone;

  /// No description provided for @setupChip.
  ///
  /// In en, this message translates to:
  /// **'Getting ready · {percent}'**
  String setupChip(String percent);

  /// No description provided for @setupShowProgress.
  ///
  /// In en, this message translates to:
  /// **'Show progress'**
  String get setupShowProgress;

  /// No description provided for @sectionSources.
  ///
  /// In en, this message translates to:
  /// **'Library sources'**
  String get sectionSources;

  /// No description provided for @sectionSourcesDescription.
  ///
  /// In en, this message translates to:
  /// **'The library keeps up with these by itself: new photos and videos are added and analysed, deleted ones leave it. Files always stay where they are.'**
  String get sectionSourcesDescription;

  /// No description provided for @sourcePhotos.
  ///
  /// In en, this message translates to:
  /// **'All photos and videos'**
  String get sourcePhotos;

  /// No description provided for @sourcePhotosDescription.
  ///
  /// In en, this message translates to:
  /// **'Everything in Photos, and new photos and videos as you take them.'**
  String get sourcePhotosDescription;

  /// No description provided for @sourceEverything.
  ///
  /// In en, this message translates to:
  /// **'All photos and videos on this Mac'**
  String get sourceEverything;

  /// No description provided for @sourceEverythingDescription.
  ///
  /// In en, this message translates to:
  /// **'Every photo and video in your home folder; new ones are added as they appear.'**
  String get sourceEverythingDescription;

  /// No description provided for @sourceFolders.
  ///
  /// In en, this message translates to:
  /// **'Watched folders'**
  String get sourceFolders;

  /// No description provided for @sourceFoldersDescription.
  ///
  /// In en, this message translates to:
  /// **'New files in these folders (and their subfolders) are added and analysed.'**
  String get sourceFoldersDescription;

  /// No description provided for @sourceAddFolder.
  ///
  /// In en, this message translates to:
  /// **'Add folder'**
  String get sourceAddFolder;

  /// No description provided for @sourceRemove.
  ///
  /// In en, this message translates to:
  /// **'Stop watching'**
  String get sourceRemove;

  /// No description provided for @sourceScanning.
  ///
  /// In en, this message translates to:
  /// **'Checking for new files…'**
  String get sourceScanning;

  /// No description provided for @sourcePhotosDenied.
  ///
  /// In en, this message translates to:
  /// **'Allow access to all photos in the Settings app (Privacy & Security › Photos) to watch the library.'**
  String get sourcePhotosDenied;

  /// No description provided for @sourceStopTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop watching {name}?'**
  String sourceStopTitle(String name);

  /// No description provided for @sourceStopBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing from it is in the library.} =1{Its 1 item leaves the library.} other{Its {count} items leave the library.}} The files stay where they are.'**
  String sourceStopBody(int count);

  /// No description provided for @sourcePhotosName.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get sourcePhotosName;

  /// No description provided for @sourceEverythingName.
  ///
  /// In en, this message translates to:
  /// **'This Mac'**
  String get sourceEverythingName;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get viewAll;

  /// No description provided for @viewFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get viewFolders;

  /// No description provided for @viewAllTooltip.
  ///
  /// In en, this message translates to:
  /// **'Every photo and video'**
  String get viewAllTooltip;

  /// No description provided for @viewFoldersTooltip.
  ///
  /// In en, this message translates to:
  /// **'By the folders they are in'**
  String get viewFoldersTooltip;

  /// No description provided for @folderRoot.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get folderRoot;

  /// No description provided for @folderItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String folderItems(int count);

  /// No description provided for @folderAnalyzeAll.
  ///
  /// In en, this message translates to:
  /// **'Analyze all'**
  String get folderAnalyzeAll;

  /// No description provided for @folderWatched.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get folderWatched;

  /// No description provided for @folderUp.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get folderUp;

  /// No description provided for @skipBack.
  ///
  /// In en, this message translates to:
  /// **'Back 10 seconds'**
  String get skipBack;

  /// No description provided for @skipForward.
  ///
  /// In en, this message translates to:
  /// **'Forward 10 seconds'**
  String get skipForward;

  /// No description provided for @fullScreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get fullScreen;

  /// No description provided for @exitFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Exit full screen'**
  String get exitFullScreen;

  /// No description provided for @maskOptions.
  ///
  /// In en, this message translates to:
  /// **'Masks and outlines'**
  String get maskOptions;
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
