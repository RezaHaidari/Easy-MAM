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
  /// **'Easy MAM'**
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

  /// No description provided for @navFind.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get navFind;

  /// No description provided for @navBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get navBrowse;

  /// No description provided for @navTimeline.
  ///
  /// In en, this message translates to:
  /// **'Timeline'**
  String get navTimeline;

  /// No description provided for @navPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get navPeople;

  /// No description provided for @navMain.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get navMain;

  /// No description provided for @navRailTip.
  ///
  /// In en, this message translates to:
  /// **'{label} · {shortcut}'**
  String navRailTip(String label, String shortcut);

  /// No description provided for @connectAi.
  ///
  /// In en, this message translates to:
  /// **'Connect AI'**
  String get connectAi;

  /// No description provided for @navHelp.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get navHelp;

  /// No description provided for @contactSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Contact sheet'**
  String get contactSheetTitle;

  /// No description provided for @publicShareTitle.
  ///
  /// In en, this message translates to:
  /// **'Shared with you'**
  String get publicShareTitle;

  /// No description provided for @pageNotReady.
  ///
  /// In en, this message translates to:
  /// **'This page is being brought over from the web app.'**
  String get pageNotReady;

  /// No description provided for @findStartTitle.
  ///
  /// In en, this message translates to:
  /// **'What are you looking for?'**
  String get findStartTitle;

  /// No description provided for @workStartTitle.
  ///
  /// In en, this message translates to:
  /// **'What should we work on?'**
  String get workStartTitle;

  /// No description provided for @findTab.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get findTab;

  /// No description provided for @workTab.
  ///
  /// In en, this message translates to:
  /// **'Work'**
  String get workTab;

  /// No description provided for @findTabHint.
  ///
  /// In en, this message translates to:
  /// **'Search and explore your media'**
  String get findTabHint;

  /// No description provided for @workTabHint.
  ///
  /// In en, this message translates to:
  /// **'Tag, mark, trim, cut, move and more'**
  String get workTabHint;

  /// No description provided for @findOrWork.
  ///
  /// In en, this message translates to:
  /// **'Find or work'**
  String get findOrWork;

  /// No description provided for @connectAiTip.
  ///
  /// In en, this message translates to:
  /// **'Connect your AI assistant: ChatGPT, Claude, Gemini'**
  String get connectAiTip;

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
  /// **'Paused — open Easy MAM to continue'**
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

  /// No description provided for @navCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud'**
  String get navCloud;

  /// No description provided for @sectionCloud.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM Cloud'**
  String get sectionCloud;

  /// No description provided for @sectionCloudSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Keep your media in the cloud and share it with your team.'**
  String get sectionCloudSignedOut;

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @copyName.
  ///
  /// In en, this message translates to:
  /// **'Copy name'**
  String get copyName;

  /// No description provided for @copyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get copyPath;

  /// No description provided for @openWithDefaultApp.
  ///
  /// In en, this message translates to:
  /// **'Open with default app'**
  String get openWithDefaultApp;

  /// No description provided for @kindVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get kindVideo;

  /// No description provided for @kindImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get kindImage;

  /// No description provided for @kindAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get kindAudio;

  /// No description provided for @kindFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get kindFile;

  /// No description provided for @cloudWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM Cloud'**
  String get cloudWelcomeTitle;

  /// No description provided for @cloudWelcomeText.
  ///
  /// In en, this message translates to:
  /// **'Sign in to keep your media safe in the cloud, open it anywhere and work on it with your team.'**
  String get cloudWelcomeText;

  /// No description provided for @cloudBenefitUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload photos and videos with one click; they stay on this device too.'**
  String get cloudBenefitUpload;

  /// No description provided for @cloudBenefitAnywhere.
  ///
  /// In en, this message translates to:
  /// **'Browse and preview your cloud library from any device.'**
  String get cloudBenefitAnywhere;

  /// No description provided for @cloudBenefitTeam.
  ///
  /// In en, this message translates to:
  /// **'Share projects with your team.'**
  String get cloudBenefitTeam;

  /// No description provided for @cloudSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get cloudSignIn;

  /// No description provided for @cloudCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get cloudCreateAccount;

  /// No description provided for @cloudNewHere.
  ///
  /// In en, this message translates to:
  /// **'New to Easy MAM?'**
  String get cloudNewHere;

  /// No description provided for @cloudSecureNote.
  ///
  /// In en, this message translates to:
  /// **'You sign in on Easy MAM\'s secure page. The app never sees your password.'**
  String get cloudSecureNote;

  /// No description provided for @cloudServerTitle.
  ///
  /// In en, this message translates to:
  /// **'Cloud server'**
  String get cloudServerTitle;

  /// No description provided for @cloudServerText.
  ///
  /// In en, this message translates to:
  /// **'The address of your Easy MAM server. Change it only if your organization runs its own.'**
  String get cloudServerText;

  /// No description provided for @cloudSigningInTitle.
  ///
  /// In en, this message translates to:
  /// **'Continue in the sign-in window'**
  String get cloudSigningInTitle;

  /// No description provided for @cloudSigningInText.
  ///
  /// In en, this message translates to:
  /// **'Finish signing in on the secure page that opened. You\'ll come back here automatically.'**
  String get cloudSigningInText;

  /// No description provided for @cloudChooseProject.
  ///
  /// In en, this message translates to:
  /// **'Choose a project'**
  String get cloudChooseProject;

  /// No description provided for @cloudChooseProjectText.
  ///
  /// In en, this message translates to:
  /// **'Your account belongs to several projects. Which one do you want to open?'**
  String get cloudChooseProjectText;

  /// No description provided for @cloudCreateWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Create my workspace'**
  String get cloudCreateWorkspace;

  /// No description provided for @cloudJoinTeam.
  ///
  /// In en, this message translates to:
  /// **'Join the team'**
  String get cloudJoinTeam;

  /// No description provided for @cloudCreateWorkspaceText.
  ///
  /// In en, this message translates to:
  /// **'Welcome! {email} is new to Easy MAM Cloud. Create your workspace to start uploading. Storage is managed for you.'**
  String cloudCreateWorkspaceText(String email);

  /// No description provided for @cloudTakeOverTitle.
  ///
  /// In en, this message translates to:
  /// **'Continue on this device?'**
  String get cloudTakeOverTitle;

  /// No description provided for @cloudTakeOverText.
  ///
  /// In en, this message translates to:
  /// **'You\'re signed in to this project somewhere else. Continuing here signs that session out; unsaved work there may be lost.'**
  String get cloudTakeOverText;

  /// No description provided for @cloudTakeOverContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue here'**
  String get cloudTakeOverContinue;

  /// No description provided for @cloudUpgradeTitle.
  ///
  /// In en, this message translates to:
  /// **'Upgrade your plan'**
  String get cloudUpgradeTitle;

  /// No description provided for @cloudUpgradeText.
  ///
  /// In en, this message translates to:
  /// **'Your subscription may have ended. Choose a plan to get back to your project.'**
  String get cloudUpgradeText;

  /// No description provided for @cloudUpgradePlan.
  ///
  /// In en, this message translates to:
  /// **'Upgrade plan'**
  String get cloudUpgradePlan;

  /// No description provided for @cloudUpgradeActivated.
  ///
  /// In en, this message translates to:
  /// **'Already activated your subscription?'**
  String get cloudUpgradeActivated;

  /// No description provided for @cloudSignInAgain.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get cloudSignInAgain;

  /// No description provided for @cloudSignOutStore.
  ///
  /// In en, this message translates to:
  /// **'Sign out of Easy MAM and EMS Store'**
  String get cloudSignOutStore;

  /// No description provided for @cloudSigningOut.
  ///
  /// In en, this message translates to:
  /// **'Signing out…'**
  String get cloudSigningOut;

  /// No description provided for @cloudSignInToUpload.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Easy MAM Cloud to upload.'**
  String get cloudSignInToUpload;

  /// No description provided for @cloudSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get cloudSignOut;

  /// No description provided for @cloudSignOutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Sign out of Easy MAM Cloud?'**
  String get cloudSignOutConfirm;

  /// No description provided for @cloudSignOutText.
  ///
  /// In en, this message translates to:
  /// **'Uploads in progress stop. Your files stay in the cloud and on this device.'**
  String get cloudSignOutText;

  /// No description provided for @cloudProjectRole.
  ///
  /// In en, this message translates to:
  /// **'{project} · {role}'**
  String cloudProjectRole(String project, String role);

  /// No description provided for @cloudPlan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get cloudPlan;

  /// No description provided for @cloudPlanUnknown.
  ///
  /// In en, this message translates to:
  /// **'Plan details are not available right now.'**
  String get cloudPlanUnknown;

  /// No description provided for @cloudPlanTrial.
  ///
  /// In en, this message translates to:
  /// **'{plan} (free trial)'**
  String cloudPlanTrial(String plan);

  /// No description provided for @cloudPlanExpired.
  ///
  /// In en, this message translates to:
  /// **'expired'**
  String get cloudPlanExpired;

  /// No description provided for @cloudPlanRenews.
  ///
  /// In en, this message translates to:
  /// **'until {date}'**
  String cloudPlanRenews(String date);

  /// No description provided for @cloudLicenseStatus.
  ///
  /// In en, this message translates to:
  /// **'Project license: {status}'**
  String cloudLicenseStatus(String status);

  /// No description provided for @cloudManagePlan.
  ///
  /// In en, this message translates to:
  /// **'Manage plan'**
  String get cloudManagePlan;

  /// No description provided for @cloudStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get cloudStorage;

  /// No description provided for @cloudStorageUsed.
  ///
  /// In en, this message translates to:
  /// **'{used} of {total} used'**
  String cloudStorageUsed(String used, String total);

  /// No description provided for @cloudStorageUnlimited.
  ///
  /// In en, this message translates to:
  /// **'{used} used'**
  String cloudStorageUnlimited(String used);

  /// No description provided for @cloudCannotUpload.
  ///
  /// In en, this message translates to:
  /// **'Uploads are paused for this project (storage full or plan ended). Review your plan.'**
  String get cloudCannotUpload;

  /// No description provided for @cloudUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get cloudUpload;

  /// No description provided for @cloudUploadFiles.
  ///
  /// In en, this message translates to:
  /// **'Upload files'**
  String get cloudUploadFiles;

  /// No description provided for @cloudUploadFilesHere.
  ///
  /// In en, this message translates to:
  /// **'Upload files here'**
  String get cloudUploadFilesHere;

  /// No description provided for @cloudUploadHere.
  ///
  /// In en, this message translates to:
  /// **'Upload here'**
  String get cloudUploadHere;

  /// No description provided for @cloudUploadTo.
  ///
  /// In en, this message translates to:
  /// **'Upload to'**
  String get cloudUploadTo;

  /// No description provided for @cloudUploadFolder.
  ///
  /// In en, this message translates to:
  /// **'Upload folder to Cloud…'**
  String get cloudUploadFolder;

  /// No description provided for @cloudUploadToCloud.
  ///
  /// In en, this message translates to:
  /// **'Upload to Cloud'**
  String get cloudUploadToCloud;

  /// No description provided for @cloudUploadToCloudChoose.
  ///
  /// In en, this message translates to:
  /// **'Upload to Cloud…'**
  String get cloudUploadToCloudChoose;

  /// No description provided for @cloudShowInCloud.
  ///
  /// In en, this message translates to:
  /// **'Show in Cloud'**
  String get cloudShowInCloud;

  /// No description provided for @cloudDefaultFolderHint.
  ///
  /// In en, this message translates to:
  /// **'The folder for uploads from this app'**
  String get cloudDefaultFolderHint;

  /// No description provided for @cloudNoFolders.
  ///
  /// In en, this message translates to:
  /// **'No folders here'**
  String get cloudNoFolders;

  /// No description provided for @cloudNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get cloudNewFolder;

  /// No description provided for @cloudFolderName.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get cloudFolderName;

  /// No description provided for @cloudEmptyTop.
  ///
  /// In en, this message translates to:
  /// **'Your cloud library is empty. Upload photos and videos to get started.'**
  String get cloudEmptyTop;

  /// No description provided for @cloudEmptyFolder.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty.'**
  String get cloudEmptyFolder;

  /// No description provided for @cloudProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get cloudProcessing;

  /// No description provided for @cloudOnThisDevice.
  ///
  /// In en, this message translates to:
  /// **'Also on this device'**
  String get cloudOnThisDevice;

  /// No description provided for @cloudOnThisDeviceText.
  ///
  /// In en, this message translates to:
  /// **'This file is also in your library on this device.'**
  String get cloudOnThisDeviceText;

  /// No description provided for @cloudShowLocal.
  ///
  /// In en, this message translates to:
  /// **'Open on this device'**
  String get cloudShowLocal;

  /// No description provided for @cloudDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get cloudDownload;

  /// No description provided for @cloudDownloadToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Download to library'**
  String get cloudDownloadToLibrary;

  /// No description provided for @cloudDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {name}…'**
  String cloudDownloading(String name);

  /// No description provided for @cloudDownloaded.
  ///
  /// In en, this message translates to:
  /// **'{name} downloaded'**
  String cloudDownloaded(String name);

  /// No description provided for @cloudDownloadedToLibrary.
  ///
  /// In en, this message translates to:
  /// **'{name} added to your library'**
  String cloudDownloadedToLibrary(String name);

  /// No description provided for @cloudDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'The download failed. Please try again.'**
  String get cloudDownloadFailed;

  /// No description provided for @cloudDeleteFromCloud.
  ///
  /// In en, this message translates to:
  /// **'Delete from Cloud…'**
  String get cloudDeleteFromCloud;

  /// No description provided for @cloudDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name} from the cloud?'**
  String cloudDeleteTitle(String name);

  /// No description provided for @cloudDeleteText.
  ///
  /// In en, this message translates to:
  /// **'It moves to the project\'s recycle bin. A copy on this device is not touched.'**
  String get cloudDeleteText;

  /// No description provided for @cloudDetailType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get cloudDetailType;

  /// No description provided for @cloudDetailSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get cloudDetailSize;

  /// No description provided for @cloudDetailDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get cloudDetailDuration;

  /// No description provided for @cloudDetailResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get cloudDetailResolution;

  /// No description provided for @cloudDetailAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get cloudDetailAdded;

  /// No description provided for @cloudDetailStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get cloudDetailStatus;

  /// No description provided for @cloudUploadStarted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Uploading 1 file to {folder}} other{Uploading {count} files to {folder}}}'**
  String cloudUploadStarted(int count, String folder);

  /// No description provided for @cloudShowUploads.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get cloudShowUploads;

  /// No description provided for @cloudUploadsTitle.
  ///
  /// In en, this message translates to:
  /// **'Uploads'**
  String get cloudUploadsTitle;

  /// No description provided for @cloudUploadsIdle.
  ///
  /// In en, this message translates to:
  /// **'Nothing is uploading right now.'**
  String get cloudUploadsIdle;

  /// No description provided for @cloudUploadsSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}} · {sent} of {total}'**
  String cloudUploadsSummary(int count, String sent, String total);

  /// No description provided for @cloudUploadsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Files you upload appear here with their progress.'**
  String get cloudUploadsEmpty;

  /// No description provided for @cloudRetryFailed.
  ///
  /// In en, this message translates to:
  /// **'Retry {count} failed'**
  String cloudRetryFailed(int count);

  /// No description provided for @cloudClearFinished.
  ///
  /// In en, this message translates to:
  /// **'Clear finished'**
  String get cloudClearFinished;

  /// No description provided for @cloudDownloadsTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get cloudDownloadsTitle;

  /// No description provided for @cloudBadgeUploaded.
  ///
  /// In en, this message translates to:
  /// **'In Easy MAM Cloud'**
  String get cloudBadgeUploaded;

  /// No description provided for @cloudBadgeChecking.
  ///
  /// In en, this message translates to:
  /// **'Uploaded: the cloud is checking it'**
  String get cloudBadgeChecking;

  /// No description provided for @cloudBadgeUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading to Easy MAM Cloud ({percent})'**
  String cloudBadgeUploading(String percent);

  /// No description provided for @cloudBadgeFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed: see Uploads'**
  String get cloudBadgeFailed;

  /// No description provided for @uploadsActive.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Uploading · {percent}} other{Uploading {count} · {percent}}}'**
  String uploadsActive(int count, String percent);

  /// No description provided for @uploadsFailed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 upload failed} other{{count} uploads failed}}'**
  String uploadsFailed(int count);

  /// No description provided for @uploadWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get uploadWaiting;

  /// No description provided for @uploadPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get uploadPreparing;

  /// No description provided for @uploadProgress.
  ///
  /// In en, this message translates to:
  /// **'{sent} of {total}'**
  String uploadProgress(String sent, String total);

  /// No description provided for @uploadTimeLeft.
  ///
  /// In en, this message translates to:
  /// **'{time} left'**
  String uploadTimeLeft(String time);

  /// No description provided for @uploadPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused at {percent}'**
  String uploadPaused(String percent);

  /// No description provided for @uploadChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the file…'**
  String get uploadChecking;

  /// No description provided for @uploadCheckingType.
  ///
  /// In en, this message translates to:
  /// **'Checking the file type…'**
  String get uploadCheckingType;

  /// No description provided for @uploadScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning for malware…'**
  String get uploadScanning;

  /// No description provided for @uploadFinishing.
  ///
  /// In en, this message translates to:
  /// **'Finishing…'**
  String get uploadFinishing;

  /// No description provided for @uploadDone.
  ///
  /// In en, this message translates to:
  /// **'In the cloud · {folder}'**
  String uploadDone(String folder);

  /// No description provided for @uploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get uploadFailed;

  /// No description provided for @uploadCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get uploadCancelled;

  /// No description provided for @uploadPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get uploadPause;

  /// No description provided for @uploadResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get uploadResume;

  /// No description provided for @playFromHere.
  ///
  /// In en, this message translates to:
  /// **'Play from here'**
  String get playFromHere;

  /// No description provided for @copyText.
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get copyText;

  /// No description provided for @copyTimecode.
  ///
  /// In en, this message translates to:
  /// **'Copy timecode'**
  String get copyTimecode;

  /// No description provided for @findInVideo.
  ///
  /// In en, this message translates to:
  /// **'Find in this video'**
  String get findInVideo;

  /// No description provided for @layoutLarge.
  ///
  /// In en, this message translates to:
  /// **'Large icons'**
  String get layoutLarge;

  /// No description provided for @layoutSmall.
  ///
  /// In en, this message translates to:
  /// **'Small icons'**
  String get layoutSmall;

  /// No description provided for @layoutList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get layoutList;

  /// No description provided for @layoutTooltip.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get layoutTooltip;

  /// No description provided for @cloudFoldersUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Folders could not be read'**
  String get cloudFoldersUnavailable;

  /// No description provided for @flagThumbnailReady.
  ///
  /// In en, this message translates to:
  /// **'T · Thumbnail ready'**
  String get flagThumbnailReady;

  /// No description provided for @flagThumbnailMissing.
  ///
  /// In en, this message translates to:
  /// **'T · No thumbnail yet'**
  String get flagThumbnailMissing;

  /// No description provided for @flagProxyReady.
  ///
  /// In en, this message translates to:
  /// **'P · Proxy ready ({height}p)'**
  String flagProxyReady(int height);

  /// No description provided for @flagProxyMissing.
  ///
  /// In en, this message translates to:
  /// **'P · No proxy yet'**
  String get flagProxyMissing;

  /// No description provided for @flagPreviewReady.
  ///
  /// In en, this message translates to:
  /// **'P · Preview ready'**
  String get flagPreviewReady;

  /// No description provided for @flagPreviewMissing.
  ///
  /// In en, this message translates to:
  /// **'P · No preview yet'**
  String get flagPreviewMissing;

  /// No description provided for @flagDescribed.
  ///
  /// In en, this message translates to:
  /// **'D · Described by AI'**
  String get flagDescribed;

  /// No description provided for @flagNotDescribed.
  ///
  /// In en, this message translates to:
  /// **'D · Not described yet'**
  String get flagNotDescribed;

  /// No description provided for @settingsTabLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library & folders'**
  String get settingsTabLibrary;

  /// No description provided for @settingsTabAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get settingsTabAdvanced;

  /// No description provided for @cloudNoFilesHere.
  ///
  /// In en, this message translates to:
  /// **'No files here. Choose a folder on the left, or upload files into this one.'**
  String get cloudNoFilesHere;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @ratingNone.
  ///
  /// In en, this message translates to:
  /// **'Not rated'**
  String get ratingNone;

  /// No description provided for @ratingOf5.
  ///
  /// In en, this message translates to:
  /// **'Rated {n} of 5'**
  String ratingOf5(int n);

  /// No description provided for @ratingStars.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 star} other{{n} stars}}'**
  String ratingStars(int n);

  /// No description provided for @labelRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get labelRed;

  /// No description provided for @labelOrange.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get labelOrange;

  /// No description provided for @labelYellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get labelYellow;

  /// No description provided for @labelGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get labelGreen;

  /// No description provided for @labelBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get labelBlue;

  /// No description provided for @labelPurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get labelPurple;

  /// No description provided for @labelGrey.
  ///
  /// In en, this message translates to:
  /// **'Grey'**
  String get labelGrey;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @revert.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get revert;

  /// No description provided for @cloudReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get cloudReady;

  /// No description provided for @cloudDetailFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get cloudDetailFrameRate;

  /// No description provided for @cloudTabInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get cloudTabInfo;

  /// No description provided for @cloudTabTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get cloudTabTags;

  /// No description provided for @cloudTabMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get cloudTabMetadata;

  /// No description provided for @cloudTabMarks.
  ///
  /// In en, this message translates to:
  /// **'Markers & trims'**
  String get cloudTabMarks;

  /// No description provided for @downloadOriginal.
  ///
  /// In en, this message translates to:
  /// **'Download original'**
  String get downloadOriginal;

  /// No description provided for @downloadPreview.
  ///
  /// In en, this message translates to:
  /// **'Download preview (proxy)'**
  String get downloadPreview;

  /// No description provided for @markMarker.
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get markMarker;

  /// No description provided for @markIn.
  ///
  /// In en, this message translates to:
  /// **'Mark In'**
  String get markIn;

  /// No description provided for @markOut.
  ///
  /// In en, this message translates to:
  /// **'Mark Out'**
  String get markOut;

  /// No description provided for @markPending.
  ///
  /// In en, this message translates to:
  /// **'In {time} · go to the end, then Mark Out'**
  String markPending(String time);

  /// No description provided for @markOutAfterIn.
  ///
  /// In en, this message translates to:
  /// **'The Out point must be at least one frame after In.'**
  String get markOutAfterIn;

  /// No description provided for @markAt.
  ///
  /// In en, this message translates to:
  /// **'At'**
  String get markAt;

  /// No description provided for @markInPoint.
  ///
  /// In en, this message translates to:
  /// **'In'**
  String get markInPoint;

  /// No description provided for @markOutPoint.
  ///
  /// In en, this message translates to:
  /// **'Out'**
  String get markOutPoint;

  /// No description provided for @markEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get markEdit;

  /// No description provided for @markEditMarker.
  ///
  /// In en, this message translates to:
  /// **'Edit marker'**
  String get markEditMarker;

  /// No description provided for @markEditTrim.
  ///
  /// In en, this message translates to:
  /// **'Edit trim'**
  String get markEditTrim;

  /// No description provided for @markNewMarker.
  ///
  /// In en, this message translates to:
  /// **'New marker'**
  String get markNewMarker;

  /// No description provided for @markNewTrim.
  ///
  /// In en, this message translates to:
  /// **'New trim'**
  String get markNewTrim;

  /// No description provided for @markEmpty.
  ///
  /// In en, this message translates to:
  /// **'No markers or trims yet. Play the video and choose Marker, or Mark In and then Mark Out.'**
  String get markEmpty;

  /// No description provided for @markNoMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches.'**
  String get markNoMatches;

  /// No description provided for @markFrameBack.
  ///
  /// In en, this message translates to:
  /// **'One frame earlier'**
  String get markFrameBack;

  /// No description provided for @markFrameForward.
  ///
  /// In en, this message translates to:
  /// **'One frame later'**
  String get markFrameForward;

  /// No description provided for @markGoTo.
  ///
  /// In en, this message translates to:
  /// **'Go to'**
  String get markGoTo;

  /// No description provided for @markPlay.
  ///
  /// In en, this message translates to:
  /// **'Play the trim'**
  String get markPlay;

  /// No description provided for @markUsePlayhead.
  ///
  /// In en, this message translates to:
  /// **'Use the playhead'**
  String get markUsePlayhead;

  /// No description provided for @markName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get markName;

  /// No description provided for @markNameMarkerHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Goal replay'**
  String get markNameMarkerHint;

  /// No description provided for @markNameTrimHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Opening shot'**
  String get markNameTrimHint;

  /// No description provided for @markNameNeeded.
  ///
  /// In en, this message translates to:
  /// **'Enter a name before saving.'**
  String get markNameNeeded;

  /// No description provided for @markNewAsset.
  ///
  /// In en, this message translates to:
  /// **'New asset from this trim'**
  String get markNewAsset;

  /// No description provided for @markNote.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get markNote;

  /// No description provided for @markSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search name, note or timecode'**
  String get markSearchHint;

  /// No description provided for @markDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String markDeleteTitle(String name);

  /// No description provided for @markDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration {time}'**
  String markDuration(String time);

  /// No description provided for @markFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String markFilterAll(int count);

  /// No description provided for @markNewAssetStarted.
  ///
  /// In en, this message translates to:
  /// **'A new asset is being made from “{name}”.'**
  String markNewAssetStarted(String name);

  /// No description provided for @markOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Use a time between 00:00:00:00 and {end}.'**
  String markOutOfRange(String end);

  /// No description provided for @markTimecodeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter HH:MM:SS:FF (frames 00 to {last}).'**
  String markTimecodeInvalid(int last);

  /// No description provided for @metadataNone.
  ///
  /// In en, this message translates to:
  /// **'This file has no metadata fields.'**
  String get metadataNone;

  /// No description provided for @metadataSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get metadataSaved;

  /// No description provided for @tagAdd.
  ///
  /// In en, this message translates to:
  /// **'Add tag'**
  String get tagAdd;

  /// No description provided for @tagAddHint.
  ///
  /// In en, this message translates to:
  /// **'Add a tag and press Return'**
  String get tagAddHint;

  /// No description provided for @tagNone.
  ///
  /// In en, this message translates to:
  /// **'No tags yet.'**
  String get tagNone;

  /// No description provided for @tagRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove tag'**
  String get tagRemove;

  /// No description provided for @shareLink.
  ///
  /// In en, this message translates to:
  /// **'Share link'**
  String get shareLink;

  /// No description provided for @shareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share “{name}”'**
  String shareTitle(String name);

  /// No description provided for @shareAnyoneCanView.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link can view'**
  String get shareAnyoneCanView;

  /// No description provided for @shareNoSignIn.
  ///
  /// In en, this message translates to:
  /// **'No sign-in needed. Playback works once a preview is ready.'**
  String get shareNoSignIn;

  /// No description provided for @shareAllowDownloads.
  ///
  /// In en, this message translates to:
  /// **'Allow downloads of the originals'**
  String get shareAllowDownloads;

  /// No description provided for @shareAllowDownloadsText.
  ///
  /// In en, this message translates to:
  /// **'Let people save the original files.'**
  String get shareAllowDownloadsText;

  /// No description provided for @shareExpires.
  ///
  /// In en, this message translates to:
  /// **'Link expires in'**
  String get shareExpires;

  /// No description provided for @share24Hours.
  ///
  /// In en, this message translates to:
  /// **'24 hours'**
  String get share24Hours;

  /// No description provided for @shareDays.
  ///
  /// In en, this message translates to:
  /// **'{count} days'**
  String shareDays(int count);

  /// No description provided for @shareExpiryNote.
  ///
  /// In en, this message translates to:
  /// **'Every link expires within 30 days.'**
  String get shareExpiryNote;

  /// No description provided for @shareAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get shareAdvanced;

  /// No description provided for @shareLabel.
  ///
  /// In en, this message translates to:
  /// **'Link label (optional)'**
  String get shareLabel;

  /// No description provided for @shareLabelHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Customer preview'**
  String get shareLabelHint;

  /// No description provided for @sharePlayLimit.
  ///
  /// In en, this message translates to:
  /// **'Playback limit'**
  String get sharePlayLimit;

  /// No description provided for @shareDownloadLimit.
  ///
  /// In en, this message translates to:
  /// **'Download limit'**
  String get shareDownloadLimit;

  /// No description provided for @shareUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get shareUnlimited;

  /// No description provided for @shareFolderLimits.
  ///
  /// In en, this message translates to:
  /// **'Limits are shared by every file in this folder and its folders.'**
  String get shareFolderLimits;

  /// No description provided for @shareLimitInvalid.
  ///
  /// In en, this message translates to:
  /// **'Limits must be whole numbers above zero, or left empty.'**
  String get shareLimitInvalid;

  /// No description provided for @shareCreate.
  ///
  /// In en, this message translates to:
  /// **'Create link'**
  String get shareCreate;

  /// No description provided for @shareCreated.
  ///
  /// In en, this message translates to:
  /// **'Link created. It works until {date}.'**
  String shareCreated(String date);

  /// No description provided for @shareNoUrl.
  ///
  /// In en, this message translates to:
  /// **'The link was created; open Manage links to copy it.'**
  String get shareNoUrl;

  /// No description provided for @shareCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get shareCopy;

  /// No description provided for @shareCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get shareCopied;

  /// No description provided for @shareOpen.
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get shareOpen;

  /// No description provided for @shareManage.
  ///
  /// In en, this message translates to:
  /// **'Manage links'**
  String get shareManage;

  /// No description provided for @shareActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get shareActive;

  /// No description provided for @shareRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get shareRevoked;

  /// No description provided for @shareExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get shareExpired;

  /// No description provided for @shareNone.
  ///
  /// In en, this message translates to:
  /// **'No links here.'**
  String get shareNone;

  /// No description provided for @shareNewAddress.
  ///
  /// In en, this message translates to:
  /// **'New address (the old one stops working)'**
  String get shareNewAddress;

  /// No description provided for @shareRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get shareRevoke;

  /// No description provided for @shareExpiresOn.
  ///
  /// In en, this message translates to:
  /// **'expires {date}'**
  String shareExpiresOn(String date);

  /// No description provided for @sharePlays.
  ///
  /// In en, this message translates to:
  /// **'{count}{limit} plays'**
  String sharePlays(int count, String limit);

  /// No description provided for @shareDownloads.
  ///
  /// In en, this message translates to:
  /// **'{count}{limit} downloads'**
  String shareDownloads(int count, String limit);

  /// No description provided for @cloudSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search the cloud'**
  String get cloudSearchHint;

  /// No description provided for @cloudSearchVisualHint.
  ///
  /// In en, this message translates to:
  /// **'Describe what you see'**
  String get cloudSearchVisualHint;

  /// No description provided for @cloudSearchMode.
  ///
  /// In en, this message translates to:
  /// **'Search by'**
  String get cloudSearchMode;

  /// No description provided for @cloudSearchWords.
  ///
  /// In en, this message translates to:
  /// **'Words (names, tags, metadata)'**
  String get cloudSearchWords;

  /// No description provided for @cloudSearchVisual.
  ///
  /// In en, this message translates to:
  /// **'Pictures (visual search)'**
  String get cloudSearchVisual;

  /// No description provided for @cloudFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get cloudFilters;

  /// No description provided for @cloudEditFilters.
  ///
  /// In en, this message translates to:
  /// **'Edit filters'**
  String get cloudEditFilters;

  /// No description provided for @cloudClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get cloudClearSearch;

  /// No description provided for @cloudSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get cloudSearching;

  /// No description provided for @cloudSearchingVisual.
  ///
  /// In en, this message translates to:
  /// **'Looking through the pictures…'**
  String get cloudSearchingVisual;

  /// No description provided for @cloudNoResults.
  ///
  /// In en, this message translates to:
  /// **'Nothing found. Try other words or fewer filters.'**
  String get cloudNoResults;

  /// No description provided for @cloudResultsFiltered.
  ///
  /// In en, this message translates to:
  /// **'Filtered results'**
  String get cloudResultsFiltered;

  /// No description provided for @cloudResultsFor.
  ///
  /// In en, this message translates to:
  /// **'“{query}”'**
  String cloudResultsFor(String query);

  /// No description provided for @cloudResultsVisual.
  ///
  /// In en, this message translates to:
  /// **'Looks like “{query}”'**
  String cloudResultsVisual(String query);

  /// No description provided for @cloudResultCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}'**
  String cloudResultCount(int count);

  /// No description provided for @filterAny.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get filterAny;

  /// No description provided for @filterApply.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get filterApply;

  /// No description provided for @filterReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get filterReset;

  /// No description provided for @filterName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get filterName;

  /// No description provided for @filterType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get filterType;

  /// No description provided for @filterDocument.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get filterDocument;

  /// No description provided for @filterAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get filterAdded;

  /// No description provided for @filterToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get filterToday;

  /// No description provided for @filter7Days.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get filter7Days;

  /// No description provided for @filter30Days.
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get filter30Days;

  /// No description provided for @filterLength.
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get filterLength;

  /// No description provided for @filterUnder1Min.
  ///
  /// In en, this message translates to:
  /// **'< 1 min'**
  String get filterUnder1Min;

  /// No description provided for @filter1To10Min.
  ///
  /// In en, this message translates to:
  /// **'1–10 min'**
  String get filter1To10Min;

  /// No description provided for @filter10To60Min.
  ///
  /// In en, this message translates to:
  /// **'10–60 min'**
  String get filter10To60Min;

  /// No description provided for @filterOver1Hour.
  ///
  /// In en, this message translates to:
  /// **'> 1 hour'**
  String get filterOver1Hour;

  /// No description provided for @filterTag.
  ///
  /// In en, this message translates to:
  /// **'Tag'**
  String get filterTag;

  /// No description provided for @filterDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get filterDescription;

  /// No description provided for @filterMinWidth.
  ///
  /// In en, this message translates to:
  /// **'Width at least'**
  String get filterMinWidth;

  /// No description provided for @filterMinHeight.
  ///
  /// In en, this message translates to:
  /// **'Height at least'**
  String get filterMinHeight;

  /// No description provided for @filterHasProxy.
  ///
  /// In en, this message translates to:
  /// **'Preview copy (proxy)'**
  String get filterHasProxy;

  /// No description provided for @filterHasThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail'**
  String get filterHasThumbnail;

  /// No description provided for @filterYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get filterYes;

  /// No description provided for @filterNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get filterNo;

  /// No description provided for @cloudUploadsSection.
  ///
  /// In en, this message translates to:
  /// **'Uploads'**
  String get cloudUploadsSection;

  /// No description provided for @cloudUploadsSectionDescription.
  ///
  /// In en, this message translates to:
  /// **'Where files go when you upload without choosing a folder, and which watched folders follow into the cloud.'**
  String get cloudUploadsSectionDescription;

  /// No description provided for @cloudUploadFolderTitle.
  ///
  /// In en, this message translates to:
  /// **'Default upload folder'**
  String get cloudUploadFolderTitle;

  /// No description provided for @cloudUploadFolderChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a cloud folder…'**
  String get cloudUploadFolderChoose;

  /// No description provided for @cloudUploadFolderName.
  ///
  /// In en, this message translates to:
  /// **'Name a new folder…'**
  String get cloudUploadFolderName;

  /// No description provided for @cloudUploadFolderNameHelp.
  ///
  /// In en, this message translates to:
  /// **'Created at the top of the project with the first upload.'**
  String get cloudUploadFolderNameHelp;

  /// No description provided for @cloudUploadFolderReset.
  ///
  /// In en, this message translates to:
  /// **'Use the standard folder'**
  String get cloudUploadFolderReset;

  /// No description provided for @cloudAutoUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload watched folders'**
  String get cloudAutoUpload;

  /// No description provided for @cloudAutoUploadNone.
  ///
  /// In en, this message translates to:
  /// **'Add a watched folder in Library to upload it automatically.'**
  String get cloudAutoUploadNone;

  /// No description provided for @cloudAutoUploadFolder.
  ///
  /// In en, this message translates to:
  /// **'Upload “{name}” automatically'**
  String cloudAutoUploadFolder(String name);

  /// No description provided for @cloudAutoUploadInto.
  ///
  /// In en, this message translates to:
  /// **'New files go to {path}'**
  String cloudAutoUploadInto(String path);

  /// No description provided for @sourceAutoUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload to cloud'**
  String get sourceAutoUpload;

  /// No description provided for @sourceAutoUploadHint.
  ///
  /// In en, this message translates to:
  /// **'New files in this folder are uploaded to Easy MAM Cloud, into a folder of the same name.'**
  String get sourceAutoUploadHint;

  /// No description provided for @cloudLicenseSection.
  ///
  /// In en, this message translates to:
  /// **'Plan & license'**
  String get cloudLicenseSection;

  /// No description provided for @cloudLicenseStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'License'**
  String get cloudLicenseStatusTitle;

  /// No description provided for @cloudLicenseLoading.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get cloudLicenseLoading;

  /// No description provided for @cloudLicenseUntil.
  ///
  /// In en, this message translates to:
  /// **'until {date}'**
  String cloudLicenseUntil(String date);

  /// No description provided for @cloudLicenseActions.
  ///
  /// In en, this message translates to:
  /// **'Plan actions'**
  String get cloudLicenseActions;

  /// No description provided for @cloudLicenseRenew.
  ///
  /// In en, this message translates to:
  /// **'Check for renewed license'**
  String get cloudLicenseRenew;

  /// No description provided for @cloudLicenseSync.
  ///
  /// In en, this message translates to:
  /// **'Synchronize'**
  String get cloudLicenseSync;

  /// No description provided for @cloudMembersSection.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get cloudMembersSection;

  /// No description provided for @cloudMembersSectionDescription.
  ///
  /// In en, this message translates to:
  /// **'People in this project and the invitations not yet accepted.'**
  String get cloudMembersSectionDescription;

  /// No description provided for @cloudMembersCount.
  ///
  /// In en, this message translates to:
  /// **'Members ({count})'**
  String cloudMembersCount(int count);

  /// No description provided for @cloudInvitationsCount.
  ///
  /// In en, this message translates to:
  /// **'Invitations ({count})'**
  String cloudInvitationsCount(int count);

  /// No description provided for @cloudInvite.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get cloudInvite;

  /// No description provided for @cloudInviteTitle.
  ///
  /// In en, this message translates to:
  /// **'Invite to this project'**
  String get cloudInviteTitle;

  /// No description provided for @cloudInviteEmail.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get cloudInviteEmail;

  /// No description provided for @cloudInviteRole.
  ///
  /// In en, this message translates to:
  /// **'Project role'**
  String get cloudInviteRole;

  /// No description provided for @cloudRoleUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get cloudRoleUser;

  /// No description provided for @cloudRoleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get cloudRoleAdmin;

  /// No description provided for @cloudRoleUserText.
  ///
  /// In en, this message translates to:
  /// **'Can browse, upload and work with files.'**
  String get cloudRoleUserText;

  /// No description provided for @cloudRoleAdminText.
  ///
  /// In en, this message translates to:
  /// **'Can also invite people and manage members.'**
  String get cloudRoleAdminText;

  /// No description provided for @cloudInviteExpires.
  ///
  /// In en, this message translates to:
  /// **'Invitation expires in'**
  String get cloudInviteExpires;

  /// No description provided for @cloudInviteDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String cloudInviteDays(int count);

  /// No description provided for @cloudInviteSend.
  ///
  /// In en, this message translates to:
  /// **'Send invitation'**
  String get cloudInviteSend;

  /// No description provided for @cloudInviteSent.
  ///
  /// In en, this message translates to:
  /// **'Invitation sent to {email}'**
  String cloudInviteSent(String email);

  /// No description provided for @cloudInviteNoMail.
  ///
  /// In en, this message translates to:
  /// **'No email went out to {email}. The invitation link is copied — send it yourself.'**
  String cloudInviteNoMail(String email);

  /// No description provided for @cloudMemberYou.
  ///
  /// In en, this message translates to:
  /// **'{name} (you)'**
  String cloudMemberYou(String name);

  /// No description provided for @cloudMemberManage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get cloudMemberManage;

  /// No description provided for @cloudMakeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Make Admin'**
  String get cloudMakeAdmin;

  /// No description provided for @cloudMakeUser.
  ///
  /// In en, this message translates to:
  /// **'Make User'**
  String get cloudMakeUser;

  /// No description provided for @cloudRemoveMember.
  ///
  /// In en, this message translates to:
  /// **'Remove member'**
  String get cloudRemoveMember;

  /// No description provided for @cloudChangeRoleTitle.
  ///
  /// In en, this message translates to:
  /// **'Change member role?'**
  String get cloudChangeRoleTitle;

  /// No description provided for @cloudChangeRoleBody.
  ///
  /// In en, this message translates to:
  /// **'{email} will become {role} in this project.'**
  String cloudChangeRoleBody(String email, String role);

  /// No description provided for @cloudRemoveMemberTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove member?'**
  String get cloudRemoveMemberTitle;

  /// No description provided for @cloudRemoveMemberBody.
  ///
  /// In en, this message translates to:
  /// **'{email} will lose access to this project.'**
  String cloudRemoveMemberBody(String email);

  /// No description provided for @cloudNoInvitations.
  ///
  /// In en, this message translates to:
  /// **'No open invitations.'**
  String get cloudNoInvitations;

  /// No description provided for @cloudInvitationExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get cloudInvitationExpired;

  /// No description provided for @cloudInvitationExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires {date}'**
  String cloudInvitationExpires(String date);

  /// No description provided for @cloudInvitationNoMail.
  ///
  /// In en, this message translates to:
  /// **'Email not sent'**
  String get cloudInvitationNoMail;

  /// No description provided for @cloudCancelInvitation.
  ///
  /// In en, this message translates to:
  /// **'Cancel invitation'**
  String get cloudCancelInvitation;

  /// No description provided for @cloudCancelInvitationTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel invitation?'**
  String get cloudCancelInvitationTitle;

  /// No description provided for @cloudCancelInvitationBody.
  ///
  /// In en, this message translates to:
  /// **'The link sent to {email} will stop working.'**
  String cloudCancelInvitationBody(String email);

  /// No description provided for @activityTabOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get activityTabOverview;

  /// No description provided for @activityTabHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get activityTabHistory;

  /// No description provided for @overviewFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get overviewFiles;

  /// No description provided for @overviewFilesDetail.
  ///
  /// In en, this message translates to:
  /// **'{videos, plural, =1{1 video} other{{videos} videos}} · {images, plural, =1{1 image} other{{images} images}}'**
  String overviewFilesDetail(int videos, int images);

  /// No description provided for @overviewDescribed.
  ///
  /// In en, this message translates to:
  /// **'Described by AI'**
  String get overviewDescribed;

  /// No description provided for @overviewOfFiles.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} files'**
  String overviewOfFiles(String done, String total);

  /// No description provided for @overviewVideoAnalysed.
  ///
  /// In en, this message translates to:
  /// **'Video analysed'**
  String get overviewVideoAnalysed;

  /// No description provided for @overviewOfVideo.
  ///
  /// In en, this message translates to:
  /// **'of {total} of video'**
  String overviewOfVideo(String total);

  /// No description provided for @overviewInCloud.
  ///
  /// In en, this message translates to:
  /// **'In the cloud'**
  String get overviewInCloud;

  /// No description provided for @overviewOfLibrary.
  ///
  /// In en, this message translates to:
  /// **'{percent} of the library'**
  String overviewOfLibrary(String percent);

  /// No description provided for @overviewCloudSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get overviewCloudSignedOut;

  /// No description provided for @overviewAnalysis.
  ///
  /// In en, this message translates to:
  /// **'AI analysis'**
  String get overviewAnalysis;

  /// No description provided for @overviewRingDescribed.
  ///
  /// In en, this message translates to:
  /// **'Described'**
  String get overviewRingDescribed;

  /// No description provided for @overviewRingDescribedHint.
  ///
  /// In en, this message translates to:
  /// **'Scenes, speech and objects described by the AI'**
  String get overviewRingDescribedHint;

  /// No description provided for @overviewRingSearchable.
  ///
  /// In en, this message translates to:
  /// **'Searchable'**
  String get overviewRingSearchable;

  /// No description provided for @overviewRingSearchableHint.
  ///
  /// In en, this message translates to:
  /// **'Indexed for visual search'**
  String get overviewRingSearchableHint;

  /// No description provided for @overviewRingThumbnails.
  ///
  /// In en, this message translates to:
  /// **'Thumbnails'**
  String get overviewRingThumbnails;

  /// No description provided for @overviewRingThumbnailsHint.
  ///
  /// In en, this message translates to:
  /// **'Files with a thumbnail'**
  String get overviewRingThumbnailsHint;

  /// No description provided for @overviewRingProxies.
  ///
  /// In en, this message translates to:
  /// **'Proxies'**
  String get overviewRingProxies;

  /// No description provided for @overviewRingProxiesHint.
  ///
  /// In en, this message translates to:
  /// **'Videos with a smaller copy for smooth playback'**
  String get overviewRingProxiesHint;

  /// No description provided for @overviewVideoAnalysedOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} of video described'**
  String overviewVideoAnalysedOf(String done, String total);

  /// No description provided for @overviewDescribedPart.
  ///
  /// In en, this message translates to:
  /// **'Described'**
  String get overviewDescribedPart;

  /// No description provided for @overviewNotYet.
  ///
  /// In en, this message translates to:
  /// **'Not yet'**
  String get overviewNotYet;

  /// No description provided for @overviewDescribedSplit.
  ///
  /// In en, this message translates to:
  /// **'{videos, plural, =1{1 video} other{{videos} videos}} and {images, plural, =1{1 image} other{{images} images}} described'**
  String overviewDescribedSplit(int videos, int images);

  /// No description provided for @overviewDays.
  ///
  /// In en, this message translates to:
  /// **'Last {days} days'**
  String overviewDays(int days);

  /// No description provided for @overviewSeriesAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get overviewSeriesAdded;

  /// No description provided for @overviewSeriesAnalysed.
  ///
  /// In en, this message translates to:
  /// **'Analysed'**
  String get overviewSeriesAnalysed;

  /// No description provided for @overviewDayAdded.
  ///
  /// In en, this message translates to:
  /// **'{count} added'**
  String overviewDayAdded(int count);

  /// No description provided for @overviewDayAnalysed.
  ///
  /// In en, this message translates to:
  /// **'{count} analysed'**
  String overviewDayAnalysed(int count);

  /// No description provided for @overviewDaySpent.
  ///
  /// In en, this message translates to:
  /// **'{time} of work'**
  String overviewDaySpent(String time);

  /// No description provided for @overviewRuns.
  ///
  /// In en, this message translates to:
  /// **'Files analysed'**
  String get overviewRuns;

  /// No description provided for @overviewTimeSpent.
  ///
  /// In en, this message translates to:
  /// **'Time spent'**
  String get overviewTimeSpent;

  /// No description provided for @overviewPerFile.
  ///
  /// In en, this message translates to:
  /// **'Per file'**
  String get overviewPerFile;

  /// No description provided for @overviewLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get overviewLibrary;

  /// No description provided for @overviewKinds.
  ///
  /// In en, this message translates to:
  /// **'Kinds'**
  String get overviewKinds;

  /// No description provided for @overviewVideos.
  ///
  /// In en, this message translates to:
  /// **'Videos {count}'**
  String overviewVideos(String count);

  /// No description provided for @overviewImages.
  ///
  /// In en, this message translates to:
  /// **'Images {count}'**
  String overviewImages(String count);

  /// No description provided for @overviewStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get overviewStorage;

  /// No description provided for @overviewOriginals.
  ///
  /// In en, this message translates to:
  /// **'Originals {size}'**
  String overviewOriginals(String size);

  /// No description provided for @overviewProxies.
  ///
  /// In en, this message translates to:
  /// **'Proxies {size}'**
  String overviewProxies(String size);

  /// No description provided for @overviewQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get overviewQueue;

  /// No description provided for @overviewWorking.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get overviewWorking;

  /// No description provided for @overviewWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get overviewWaiting;

  /// No description provided for @overviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get overviewFailed;

  /// No description provided for @overviewCloud.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM Cloud'**
  String get overviewCloud;

  /// No description provided for @overviewCloudSignedOutText.
  ///
  /// In en, this message translates to:
  /// **'Sign in to back up your library and share files with your team.'**
  String get overviewCloudSignedOutText;

  /// No description provided for @overviewUploadsOpen.
  ///
  /// In en, this message translates to:
  /// **'Uploads'**
  String get overviewUploadsOpen;

  /// No description provided for @overviewInCloudOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} files uploaded'**
  String overviewInCloudOf(String done, String total);

  /// No description provided for @overviewUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading {count} · {sent} of {size}'**
  String overviewUploading(int count, String sent, String size);

  /// No description provided for @overviewNoUploads.
  ///
  /// In en, this message translates to:
  /// **'Nothing uploading right now.'**
  String get overviewNoUploads;

  /// No description provided for @overviewUploadsActive.
  ///
  /// In en, this message translates to:
  /// **'Uploading'**
  String get overviewUploadsActive;

  /// No description provided for @overviewUploadsDone.
  ///
  /// In en, this message translates to:
  /// **'Uploaded'**
  String get overviewUploadsDone;

  /// No description provided for @cloudRetryingSoon.
  ///
  /// In en, this message translates to:
  /// **'Trying again automatically…'**
  String get cloudRetryingSoon;

  /// No description provided for @cloudCheckConnection.
  ///
  /// In en, this message translates to:
  /// **'Check connection'**
  String get cloudCheckConnection;

  /// No description provided for @cloudCheckTitle.
  ///
  /// In en, this message translates to:
  /// **'Cloud connection'**
  String get cloudCheckTitle;

  /// No description provided for @cloudCheckServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get cloudCheckServer;

  /// No description provided for @cloudCheckAccount.
  ///
  /// In en, this message translates to:
  /// **'Account and project'**
  String get cloudCheckAccount;

  /// No description provided for @cloudCheckFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get cloudCheckFolders;

  /// No description provided for @cloudCheckFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get cloudCheckFiles;

  /// No description provided for @cloudCheckSharing.
  ///
  /// In en, this message translates to:
  /// **'Sharing'**
  String get cloudCheckSharing;

  /// No description provided for @cloudCheckMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get cloudCheckMembers;

  /// No description provided for @cloudCheckNoAnswer.
  ///
  /// In en, this message translates to:
  /// **'no answer'**
  String get cloudCheckNoAnswer;

  /// No description provided for @cloudCheckAllGood.
  ///
  /// In en, this message translates to:
  /// **'Everything answers normally.'**
  String get cloudCheckAllGood;

  /// No description provided for @cloudCheckServerDown.
  ///
  /// In en, this message translates to:
  /// **'The server can\'t be reached. Check your internet connection or the server address.'**
  String get cloudCheckServerDown;

  /// No description provided for @cloudCheckAccountProblem.
  ///
  /// In en, this message translates to:
  /// **'The server answers, but not for this account. Try signing out and in again.'**
  String get cloudCheckAccountProblem;

  /// No description provided for @cloudCheckSomeDown.
  ///
  /// In en, this message translates to:
  /// **'The server answers, but some of its services are failing. This is on the server\'s side: try again later or tell your administrator.'**
  String get cloudCheckSomeDown;

  /// No description provided for @cloudCheckCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy report'**
  String get cloudCheckCopy;

  /// No description provided for @cloudCheckCopied.
  ///
  /// In en, this message translates to:
  /// **'Report copied'**
  String get cloudCheckCopied;

  /// No description provided for @cloudCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get cloudCheckAgain;

  /// No description provided for @cloudDriveTitleFinder.
  ///
  /// In en, this message translates to:
  /// **'Show in Finder'**
  String get cloudDriveTitleFinder;

  /// No description provided for @cloudDriveTitleFiles.
  ///
  /// In en, this message translates to:
  /// **'Show in the Files app'**
  String get cloudDriveTitleFiles;

  /// No description provided for @cloudDriveDescription.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM appears under Locations, like Dropbox: files download when you open them, and files you add there upload.'**
  String get cloudDriveDescription;

  /// No description provided for @cloudDriveOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get cloudDriveOpen;

  /// No description provided for @cloudDriveShowFinder.
  ///
  /// In en, this message translates to:
  /// **'Show in Finder'**
  String get cloudDriveShowFinder;

  /// No description provided for @cloudDriveShowFiles.
  ///
  /// In en, this message translates to:
  /// **'Show in Files'**
  String get cloudDriveShowFiles;

  /// No description provided for @cloudDriveOffFinder.
  ///
  /// In en, this message translates to:
  /// **'Turn it on in System Settings → General → Login Items & Extensions → File Providers.'**
  String get cloudDriveOffFinder;

  /// No description provided for @cloudDriveOffFiles.
  ///
  /// In en, this message translates to:
  /// **'In Files, tap ⋯ › Edit and switch on Easy MAM.'**
  String get cloudDriveOffFiles;

  /// No description provided for @cloudDriveOffFinderTitle.
  ///
  /// In en, this message translates to:
  /// **'Show your library in Finder'**
  String get cloudDriveOffFinderTitle;

  /// No description provided for @cloudDriveOffFilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Show your library in the Files app'**
  String get cloudDriveOffFilesTitle;

  /// No description provided for @cloudDriveOpenFiles.
  ///
  /// In en, this message translates to:
  /// **'Open Files'**
  String get cloudDriveOpenFiles;

  /// No description provided for @cloudDriveTurnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on…'**
  String get cloudDriveTurnOn;

  /// No description provided for @markTimeline.
  ///
  /// In en, this message translates to:
  /// **'Timeline'**
  String get markTimeline;

  /// No description provided for @markGoToOut.
  ///
  /// In en, this message translates to:
  /// **'Go to Out'**
  String get markGoToOut;

  /// No description provided for @markGoHere.
  ///
  /// In en, this message translates to:
  /// **'Go to {time}'**
  String markGoHere(String time);

  /// No description provided for @markMarkerHere.
  ///
  /// In en, this message translates to:
  /// **'Add marker here'**
  String get markMarkerHere;

  /// No description provided for @markInHere.
  ///
  /// In en, this message translates to:
  /// **'Mark In here'**
  String get markInHere;

  /// No description provided for @markOutHere.
  ///
  /// In en, this message translates to:
  /// **'Mark Out here'**
  String get markOutHere;

  /// No description provided for @markHintMove.
  ///
  /// In en, this message translates to:
  /// **'Drag to move · right-click for more'**
  String get markHintMove;

  /// No description provided for @markHintResize.
  ///
  /// In en, this message translates to:
  /// **'Drag to change the In or Out'**
  String get markHintResize;

  /// No description provided for @forward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get forward;

  /// No description provided for @toggleSidebar.
  ///
  /// In en, this message translates to:
  /// **'Show or hide the sidebar'**
  String get toggleSidebar;

  /// No description provided for @toolbarSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get toolbarSearchHint;

  /// No description provided for @navSectionCloud.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM Cloud'**
  String get navSectionCloud;

  /// No description provided for @navSectionApp.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get navSectionApp;

  /// No description provided for @menuFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get menuFile;

  /// No description provided for @menuView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get menuView;

  /// No description provided for @menuGo.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get menuGo;

  /// No description provided for @menuWindow.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get menuWindow;

  /// No description provided for @menuHelp.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get menuHelp;

  /// No description provided for @menuImport.
  ///
  /// In en, this message translates to:
  /// **'Import…'**
  String get menuImport;

  /// No description provided for @menuSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings…'**
  String get menuSettings;

  /// No description provided for @menuShowSidebar.
  ///
  /// In en, this message translates to:
  /// **'Show Sidebar'**
  String get menuShowSidebar;

  /// No description provided for @menuHideSidebar.
  ///
  /// In en, this message translates to:
  /// **'Hide Sidebar'**
  String get menuHideSidebar;

  /// No description provided for @menuFind.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get menuFind;

  /// No description provided for @statusItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No items} =1{1 item} other{{count} items}}'**
  String statusItems(int count);

  /// No description provided for @statusUploading.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Uploading 1 file} other{Uploading {count} files}}'**
  String statusUploading(int count);

  /// No description provided for @statusRunning.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 task running} other{{count} tasks running}}'**
  String statusRunning(int count);

  /// No description provided for @selectionClear.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get selectionClear;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @selectItems.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get selectItems;

  /// No description provided for @sortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sortBy;

  /// No description provided for @sortNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get sortNewest;

  /// No description provided for @sortOldest.
  ///
  /// In en, this message translates to:
  /// **'Oldest'**
  String get sortOldest;

  /// No description provided for @sortNameAz.
  ///
  /// In en, this message translates to:
  /// **'Name A–Z'**
  String get sortNameAz;

  /// No description provided for @sortNameZa.
  ///
  /// In en, this message translates to:
  /// **'Name Z–A'**
  String get sortNameZa;

  /// No description provided for @sortLongest.
  ///
  /// In en, this message translates to:
  /// **'Longest'**
  String get sortLongest;

  /// No description provided for @sortShortest.
  ///
  /// In en, this message translates to:
  /// **'Shortest'**
  String get sortShortest;

  /// No description provided for @sortLargest.
  ///
  /// In en, this message translates to:
  /// **'Largest'**
  String get sortLargest;

  /// No description provided for @navFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get navFavorites;

  /// No description provided for @navRecent.
  ///
  /// In en, this message translates to:
  /// **'Recently opened'**
  String get navRecent;

  /// No description provided for @favoritesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Mark videos and images as favorites to find them here.'**
  String get favoritesEmpty;

  /// No description provided for @recentEmpty.
  ///
  /// In en, this message translates to:
  /// **'Videos and images you open appear here.'**
  String get recentEmpty;

  /// No description provided for @addToFavorites.
  ///
  /// In en, this message translates to:
  /// **'Add to Favorites'**
  String get addToFavorites;

  /// No description provided for @removeFromFavorites.
  ///
  /// In en, this message translates to:
  /// **'Remove from Favorites'**
  String get removeFromFavorites;

  /// No description provided for @quickLook.
  ///
  /// In en, this message translates to:
  /// **'Quick Look'**
  String get quickLook;

  /// No description provided for @showPreviewPanel.
  ///
  /// In en, this message translates to:
  /// **'Show preview'**
  String get showPreviewPanel;

  /// No description provided for @hidePreviewPanel.
  ///
  /// In en, this message translates to:
  /// **'Hide preview'**
  String get hidePreviewPanel;

  /// No description provided for @removeItemsTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove 1 item from the library?} other{Remove {count} items from the library?}}'**
  String removeItemsTitle(int count);

  /// No description provided for @removeItemsBody.
  ///
  /// In en, this message translates to:
  /// **'The files stay where they are; only their analysis is removed from the app.'**
  String get removeItemsBody;

  /// No description provided for @previewNothing.
  ///
  /// In en, this message translates to:
  /// **'Select a video or image to see it here.'**
  String get previewNothing;

  /// No description provided for @infoPath.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get infoPath;

  /// No description provided for @infoDuration.
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get infoDuration;

  /// No description provided for @infoResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get infoResolution;

  /// No description provided for @infoSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get infoSize;

  /// No description provided for @infoAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get infoAdded;

  /// No description provided for @infoModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get infoModified;

  /// No description provided for @infoFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get infoFormat;

  /// No description provided for @infoScript.
  ///
  /// In en, this message translates to:
  /// **'Script'**
  String get infoScript;

  /// No description provided for @searchTypeVideos.
  ///
  /// In en, this message translates to:
  /// **'Videos'**
  String get searchTypeVideos;

  /// No description provided for @searchTypeImages.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get searchTypeImages;

  /// No description provided for @saveSearch.
  ///
  /// In en, this message translates to:
  /// **'Save search'**
  String get saveSearch;

  /// No description provided for @unsaveSearch.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get unsaveSearch;

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clearFilters;

  /// No description provided for @savedSearches.
  ///
  /// In en, this message translates to:
  /// **'Saved searches'**
  String get savedSearches;

  /// No description provided for @recentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get recentSearches;

  /// No description provided for @clearRecentSearches.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearRecentSearches;

  /// No description provided for @searchTips.
  ///
  /// In en, this message translates to:
  /// **'Search tips'**
  String get searchTips;

  /// No description provided for @searchTipsBody.
  ///
  /// In en, this message translates to:
  /// **'Add filters to the words: type:, dur:, res:, aspect:, said:, tag:, has:, added:, is:favorite.'**
  String get searchTipsBody;

  /// No description provided for @removeFilter.
  ///
  /// In en, this message translates to:
  /// **'Remove filter'**
  String get removeFilter;

  /// No description provided for @scopeEverything.
  ///
  /// In en, this message translates to:
  /// **'Everything'**
  String get scopeEverything;

  /// No description provided for @navRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'Recycle bin'**
  String get navRecycleBin;

  /// No description provided for @recycleTitle.
  ///
  /// In en, this message translates to:
  /// **'Recycle Bin'**
  String get recycleTitle;

  /// No description provided for @recycleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Deleted files stay here until they are restored or deleted for good.'**
  String get recycleSubtitle;

  /// No description provided for @recycleEmpty.
  ///
  /// In en, this message translates to:
  /// **'The Recycle Bin is empty.'**
  String get recycleEmpty;

  /// No description provided for @recycleRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get recycleRestore;

  /// No description provided for @recycleDeleteForever.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get recycleDeleteForever;

  /// No description provided for @recycleDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete 1 file permanently?} other{Delete {count} files permanently?}}'**
  String recycleDeleteTitle(int count);

  /// No description provided for @recycleDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get recycleDeleteBody;

  /// No description provided for @recycleRestored.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file restored} other{{count} files restored}}'**
  String recycleRestored(int count);

  /// No description provided for @recycleDeleted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file deleted permanently} other{{count} files deleted permanently}}'**
  String recycleDeleted(int count);

  /// No description provided for @mfaTitle.
  ///
  /// In en, this message translates to:
  /// **'Approve with your authenticator'**
  String get mfaTitle;

  /// No description provided for @mfaSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up an authenticator'**
  String get mfaSetupTitle;

  /// No description provided for @mfaSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Permanent deletion needs approval. Add Easy MAM to an authenticator app (scan the link or type the key), then enter the 6-digit code it shows.'**
  String get mfaSetupBody;

  /// No description provided for @mfaVerifyBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app to approve this deletion.'**
  String get mfaVerifyBody;

  /// No description provided for @mfaKey.
  ///
  /// In en, this message translates to:
  /// **'Key'**
  String get mfaKey;

  /// No description provided for @mfaOpenApp.
  ///
  /// In en, this message translates to:
  /// **'Open in authenticator'**
  String get mfaOpenApp;

  /// No description provided for @mfaCode.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get mfaCode;

  /// No description provided for @mfaApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get mfaApprove;

  /// No description provided for @versionsTab.
  ///
  /// In en, this message translates to:
  /// **'Versions'**
  String get versionsTab;

  /// No description provided for @versionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'This file has no other versions.'**
  String get versionsEmpty;

  /// No description provided for @versionCurrent.
  ///
  /// In en, this message translates to:
  /// **'This version'**
  String get versionCurrent;

  /// No description provided for @collectionTab.
  ///
  /// In en, this message translates to:
  /// **'Collection & CC'**
  String get collectionTab;

  /// No description provided for @collectionEmpty.
  ///
  /// In en, this message translates to:
  /// **'No files belong with this one yet. Add captions or other parts.'**
  String get collectionEmpty;

  /// No description provided for @collectionCaptions.
  ///
  /// In en, this message translates to:
  /// **'Caption lines'**
  String get collectionCaptions;

  /// No description provided for @collectionMakeCC.
  ///
  /// In en, this message translates to:
  /// **'Make Closed Caption'**
  String get collectionMakeCC;

  /// No description provided for @collectionMakeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Make subtitle'**
  String get collectionMakeSubtitle;

  /// No description provided for @collectionClosedCaption.
  ///
  /// In en, this message translates to:
  /// **'Closed Caption'**
  String get collectionClosedCaption;

  /// No description provided for @collectionAddCaptions.
  ///
  /// In en, this message translates to:
  /// **'Add captions…'**
  String get collectionAddCaptions;

  /// No description provided for @collectionUploadCaptionsFromScript.
  ///
  /// In en, this message translates to:
  /// **'Add the transcript as captions'**
  String get collectionUploadCaptionsFromScript;

  /// No description provided for @jobsTab.
  ///
  /// In en, this message translates to:
  /// **'Cloud jobs'**
  String get jobsTab;

  /// No description provided for @jobsRunning.
  ///
  /// In en, this message translates to:
  /// **'Waiting and running'**
  String get jobsRunning;

  /// No description provided for @jobsFinished.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get jobsFinished;

  /// No description provided for @jobsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No jobs.'**
  String get jobsEmpty;

  /// No description provided for @jobsPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get jobsPause;

  /// No description provided for @jobsResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get jobsResume;

  /// No description provided for @jobsRetry.
  ///
  /// In en, this message translates to:
  /// **'Run again'**
  String get jobsRetry;

  /// No description provided for @jobsProcess.
  ///
  /// In en, this message translates to:
  /// **'Process…'**
  String get jobsProcess;

  /// No description provided for @jobsProcessTitle.
  ///
  /// In en, this message translates to:
  /// **'Process on the server'**
  String get jobsProcessTitle;

  /// No description provided for @jobsQueued.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 job queued} other{{count} jobs queued}}'**
  String jobsQueued(int count);

  /// No description provided for @jobThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Thumbnails'**
  String get jobThumbnail;

  /// No description provided for @jobProxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get jobProxy;

  /// No description provided for @jobTranscode.
  ///
  /// In en, this message translates to:
  /// **'Transcode'**
  String get jobTranscode;

  /// No description provided for @jobQualityCheck.
  ///
  /// In en, this message translates to:
  /// **'Quality check'**
  String get jobQualityCheck;

  /// No description provided for @jobVisualIndex.
  ///
  /// In en, this message translates to:
  /// **'Visual search index'**
  String get jobVisualIndex;

  /// No description provided for @jobSpeechToText.
  ///
  /// In en, this message translates to:
  /// **'Speech to text'**
  String get jobSpeechToText;

  /// No description provided for @jobFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint'**
  String get jobFingerprint;

  /// No description provided for @historyTab.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyTab;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been logged yet.'**
  String get historyEmpty;

  /// No description provided for @historyMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get historyMore;

  /// No description provided for @exportAsFile.
  ///
  /// In en, this message translates to:
  /// **'Export as file'**
  String get exportAsFile;

  /// No description provided for @exportAsAsset.
  ///
  /// In en, this message translates to:
  /// **'Export as new asset'**
  String get exportAsAsset;

  /// No description provided for @exportStarted.
  ///
  /// In en, this message translates to:
  /// **'Rendering {name}…'**
  String exportStarted(String name);

  /// No description provided for @exportReady.
  ///
  /// In en, this message translates to:
  /// **'{name} is ready'**
  String exportReady(String name);

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'The export failed: {error}'**
  String exportFailed(String error);

  /// No description provided for @cloudCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get cloudCut;

  /// No description provided for @cloudCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get cloudCopy;

  /// No description provided for @cloudPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get cloudPaste;

  /// No description provided for @cloudPasteCount.
  ///
  /// In en, this message translates to:
  /// **'Paste {count, plural, =1{1 item} other{{count} items}}'**
  String cloudPasteCount(int count);

  /// No description provided for @cloudMoveTo.
  ///
  /// In en, this message translates to:
  /// **'Move to…'**
  String get cloudMoveTo;

  /// No description provided for @cloudCopyTo.
  ///
  /// In en, this message translates to:
  /// **'Copy to…'**
  String get cloudCopyTo;

  /// No description provided for @cloudColor.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get cloudColor;

  /// No description provided for @cloudColorNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get cloudColorNone;

  /// No description provided for @cloudRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get cloudRename;

  /// No description provided for @cloudDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get cloudDescription;

  /// No description provided for @cloudSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get cloudSaved;

  /// No description provided for @cloudCopied.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item copied} other{{count} items copied}}'**
  String cloudCopied(int count);

  /// No description provided for @cloudMoved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item moved} other{{count} items moved}}'**
  String cloudMoved(int count);

  /// No description provided for @tabMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get tabMore;

  /// No description provided for @tabTranscript.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get tabTranscript;

  /// No description provided for @tabOnScreen.
  ///
  /// In en, this message translates to:
  /// **'On screen'**
  String get tabOnScreen;

  /// No description provided for @tabPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get tabPeople;

  /// No description provided for @transcriptEmpty.
  ///
  /// In en, this message translates to:
  /// **'No speech has been transcribed yet. Analyse the video to write its transcript.'**
  String get transcriptEmpty;

  /// No description provided for @transcriptFind.
  ///
  /// In en, this message translates to:
  /// **'Find in transcript'**
  String get transcriptFind;

  /// No description provided for @transcriptMatches.
  ///
  /// In en, this message translates to:
  /// **'{index} of {count}'**
  String transcriptMatches(int index, int count);

  /// No description provided for @transcriptFollow.
  ///
  /// In en, this message translates to:
  /// **'Follow playback'**
  String get transcriptFollow;

  /// No description provided for @transcriptCopyAll.
  ///
  /// In en, this message translates to:
  /// **'Copy all'**
  String get transcriptCopyAll;

  /// No description provided for @transcriptExport.
  ///
  /// In en, this message translates to:
  /// **'Export transcript as {format}'**
  String transcriptExport(String format);

  /// No description provided for @onScreenEmpty.
  ///
  /// In en, this message translates to:
  /// **'No text was read on screen. Analysing at Standard or Deep depth reads the text in the picture.'**
  String get onScreenEmpty;

  /// No description provided for @onScreenSearch.
  ///
  /// In en, this message translates to:
  /// **'Find in the library'**
  String get onScreenSearch;

  /// No description provided for @peopleEmpty.
  ///
  /// In en, this message translates to:
  /// **'No people were described yet. Analysing at Standard or Deep depth describes who appears.'**
  String get peopleEmpty;

  /// No description provided for @appearances.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 appearance} other{{count} appearances}}'**
  String appearances(int count);

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @notificationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing new. Finished analyses and uploads appear here.'**
  String get notificationsEmpty;

  /// No description provided for @notificationsMarkRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all as read'**
  String get notificationsMarkRead;

  /// No description provided for @notificationsClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get notificationsClear;

  /// No description provided for @notifyAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get notifyAll;

  /// No description provided for @notifyJobs.
  ///
  /// In en, this message translates to:
  /// **'Jobs'**
  String get notifyJobs;

  /// No description provided for @notifyUploads.
  ///
  /// In en, this message translates to:
  /// **'Uploads'**
  String get notifyUploads;

  /// No description provided for @notifyAnalysed.
  ///
  /// In en, this message translates to:
  /// **'{name} analysed'**
  String notifyAnalysed(String name);

  /// No description provided for @notifyIndexed.
  ///
  /// In en, this message translates to:
  /// **'{name} indexed'**
  String notifyIndexed(String name);

  /// No description provided for @notifyFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} failed'**
  String notifyFailed(String name);

  /// No description provided for @notifyUploaded.
  ///
  /// In en, this message translates to:
  /// **'{name} uploaded'**
  String notifyUploaded(String name);

  /// No description provided for @notifyUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} did not upload'**
  String notifyUploadFailed(String name);

  /// No description provided for @notifyDownloaded.
  ///
  /// In en, this message translates to:
  /// **'{name} downloaded'**
  String notifyDownloaded(String name);

  /// No description provided for @planTrialLeft.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =0{Trial ends today} =1{1 day left} other{{days} days left}}'**
  String planTrialLeft(int days);

  /// No description provided for @planExpired.
  ///
  /// In en, this message translates to:
  /// **'Plan expired'**
  String get planExpired;

  /// No description provided for @planUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get planUpgrade;

  /// No description provided for @cloudFindByMedia.
  ///
  /// In en, this message translates to:
  /// **'Find by picture or clip…'**
  String get cloudFindByMedia;

  /// No description provided for @shareSystem.
  ///
  /// In en, this message translates to:
  /// **'Share…'**
  String get shareSystem;

  /// No description provided for @shareOn.
  ///
  /// In en, this message translates to:
  /// **'Share on {network}'**
  String shareOn(String network);

  /// No description provided for @publishTitle.
  ///
  /// In en, this message translates to:
  /// **'Publish to social media'**
  String get publishTitle;

  /// No description provided for @publishMenu.
  ///
  /// In en, this message translates to:
  /// **'Publish to social media…'**
  String get publishMenu;

  /// No description provided for @publishAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get publishAccount;

  /// No description provided for @publishNoAccounts.
  ///
  /// In en, this message translates to:
  /// **'No social accounts are connected to this project yet.'**
  String get publishNoAccounts;

  /// No description provided for @publishConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect {network}'**
  String publishConnect(String network);

  /// No description provided for @publishConnectHint.
  ///
  /// In en, this message translates to:
  /// **'Finish connecting in the browser, then refresh.'**
  String get publishConnectHint;

  /// No description provided for @publishType.
  ///
  /// In en, this message translates to:
  /// **'Post as'**
  String get publishType;

  /// No description provided for @publishVisibility.
  ///
  /// In en, this message translates to:
  /// **'Visibility'**
  String get publishVisibility;

  /// No description provided for @publishPart.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get publishPart;

  /// No description provided for @publishWhole.
  ///
  /// In en, this message translates to:
  /// **'Whole video'**
  String get publishWhole;

  /// No description provided for @publishTrim.
  ///
  /// In en, this message translates to:
  /// **'Trim · {name}'**
  String publishTrim(String name);

  /// No description provided for @publishCaptionTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get publishCaptionTitle;

  /// No description provided for @publishDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get publishDescription;

  /// No description provided for @publishWhen.
  ///
  /// In en, this message translates to:
  /// **'When'**
  String get publishWhen;

  /// No description provided for @publishNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get publishNow;

  /// No description provided for @publishLater.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get publishLater;

  /// No description provided for @publishMusic.
  ///
  /// In en, this message translates to:
  /// **'I confirm the music in this video may be used on TikTok.'**
  String get publishMusic;

  /// No description provided for @publishButton.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get publishButton;

  /// No description provided for @publishStarted.
  ///
  /// In en, this message translates to:
  /// **'Publishing to {network}…'**
  String publishStarted(String network);

  /// No description provided for @publishDone.
  ///
  /// In en, this message translates to:
  /// **'Published on {network}'**
  String publishDone(String network);

  /// No description provided for @publishScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled on {network}'**
  String publishScheduled(String network);

  /// No description provided for @publishFailed.
  ///
  /// In en, this message translates to:
  /// **'Publishing failed: {error}'**
  String publishFailed(String error);

  /// No description provided for @publishedSection.
  ///
  /// In en, this message translates to:
  /// **'Published on social media'**
  String get publishedSection;

  /// No description provided for @publishOpen.
  ///
  /// In en, this message translates to:
  /// **'Open post'**
  String get publishOpen;

  /// No description provided for @privacyPublic.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get privacyPublic;

  /// No description provided for @privacyUnlisted.
  ///
  /// In en, this message translates to:
  /// **'Unlisted'**
  String get privacyUnlisted;

  /// No description provided for @privacyPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get privacyPrivate;

  /// No description provided for @privacyFriends.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get privacyFriends;

  /// No description provided for @privacyFollowers.
  ///
  /// In en, this message translates to:
  /// **'Followers'**
  String get privacyFollowers;

  /// No description provided for @typeVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get typeVideo;

  /// No description provided for @typeShort.
  ///
  /// In en, this message translates to:
  /// **'Short'**
  String get typeShort;

  /// No description provided for @typeReel.
  ///
  /// In en, this message translates to:
  /// **'Reel'**
  String get typeReel;

  /// No description provided for @cloudDragCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String cloudDragCount(int count);

  /// No description provided for @cloudDeleteItemsTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete 1 item from the cloud?} other{Delete {count} items from the cloud?}}'**
  String cloudDeleteItemsTitle(int count);

  /// No description provided for @cloudDownloadingCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Downloading 1 file…} other{Downloading {count} files…}}'**
  String cloudDownloadingCount(int count);

  /// No description provided for @cloudDownloadedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file downloaded} other{{count} files downloaded}}'**
  String cloudDownloadedCount(int count);

  /// No description provided for @cloudMoveHere.
  ///
  /// In en, this message translates to:
  /// **'Move here'**
  String get cloudMoveHere;

  /// No description provided for @cloudCopyHere.
  ///
  /// In en, this message translates to:
  /// **'Copy here'**
  String get cloudCopyHere;

  /// No description provided for @layoutWall.
  ///
  /// In en, this message translates to:
  /// **'Photo wall'**
  String get layoutWall;

  /// No description provided for @layoutFilmstrip.
  ///
  /// In en, this message translates to:
  /// **'Filmstrip'**
  String get layoutFilmstrip;

  /// No description provided for @markMakeTrim.
  ///
  /// In en, this message translates to:
  /// **'Make trim'**
  String get markMakeTrim;

  /// No description provided for @markClearInOut.
  ///
  /// In en, this message translates to:
  /// **'Clear In and Out'**
  String get markClearInOut;

  /// No description provided for @playerVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get playerVolume;

  /// No description provided for @playerMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get playerMute;

  /// No description provided for @playerUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get playerUnmute;

  /// No description provided for @tabMarkers.
  ///
  /// In en, this message translates to:
  /// **'Markers'**
  String get tabMarkers;

  /// No description provided for @markInAt.
  ///
  /// In en, this message translates to:
  /// **'In {time}'**
  String markInAt(String time);

  /// No description provided for @markOutAt.
  ///
  /// In en, this message translates to:
  /// **'Out {time}'**
  String markOutAt(String time);

  /// No description provided for @cloudQuickLookHint.
  ///
  /// In en, this message translates to:
  /// **'Word, Excel, PowerPoint, PDF and text files open in Quick Look.'**
  String get cloudQuickLookHint;

  /// No description provided for @cloudPreparingPreview.
  ///
  /// In en, this message translates to:
  /// **'Getting {name} ready…'**
  String cloudPreparingPreview(String name);

  /// No description provided for @navManage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get navManage;

  /// No description provided for @manageTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage project'**
  String get manageTitle;

  /// No description provided for @manageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Users, groups, permissions, metadata and outputs of {project}.'**
  String manageSubtitle(String project);

  /// No description provided for @manageUsers.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get manageUsers;

  /// No description provided for @manageUsersText.
  ///
  /// In en, this message translates to:
  /// **'People with access to this project. Cloud accounts join by invitation.'**
  String get manageUsersText;

  /// No description provided for @manageInviteMembers.
  ///
  /// In en, this message translates to:
  /// **'Invite members'**
  String get manageInviteMembers;

  /// No description provided for @manageGroups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get manageGroups;

  /// No description provided for @manageGroupsText.
  ///
  /// In en, this message translates to:
  /// **'Groups grant permissions to several people at once.'**
  String get manageGroupsText;

  /// No description provided for @managePermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get managePermissions;

  /// No description provided for @managePermissionsText.
  ///
  /// In en, this message translates to:
  /// **'What each user or group may do across the project, unless a folder grants its own access.'**
  String get managePermissionsText;

  /// No description provided for @manageMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get manageMetadata;

  /// No description provided for @manageMetadataFieldsText.
  ///
  /// In en, this message translates to:
  /// **'The fields people fill in to describe assets and filter searches by.'**
  String get manageMetadataFieldsText;

  /// No description provided for @manageMetadataGroupsText.
  ///
  /// In en, this message translates to:
  /// **'Fields are shown in groups, one page each on an asset\'s Metadata tab.'**
  String get manageMetadataGroupsText;

  /// No description provided for @manageFormats.
  ///
  /// In en, this message translates to:
  /// **'Formats'**
  String get manageFormats;

  /// No description provided for @manageFormatsText.
  ///
  /// In en, this message translates to:
  /// **'The file types the project takes in, and as what.'**
  String get manageFormatsText;

  /// No description provided for @managePresets.
  ///
  /// In en, this message translates to:
  /// **'Transcode presets'**
  String get managePresets;

  /// No description provided for @managePresetsText.
  ///
  /// In en, this message translates to:
  /// **'Outputs for transcoding and exports.'**
  String get managePresetsText;

  /// No description provided for @manageAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get manageAdmin;

  /// No description provided for @manageDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get manageDisabled;

  /// No description provided for @manageActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get manageActive;

  /// No description provided for @manageNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get manageNew;

  /// No description provided for @manageNewGroup.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get manageNewGroup;

  /// No description provided for @manageNewField.
  ///
  /// In en, this message translates to:
  /// **'New field'**
  String get manageNewField;

  /// No description provided for @manageNewMetadataGroup.
  ///
  /// In en, this message translates to:
  /// **'New metadata group'**
  String get manageNewMetadataGroup;

  /// No description provided for @manageNewFormat.
  ///
  /// In en, this message translates to:
  /// **'New format'**
  String get manageNewFormat;

  /// No description provided for @manageNewPreset.
  ///
  /// In en, this message translates to:
  /// **'New preset'**
  String get manageNewPreset;

  /// No description provided for @manageEditPreset.
  ///
  /// In en, this message translates to:
  /// **'Edit preset'**
  String get manageEditPreset;

  /// No description provided for @manageName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get manageName;

  /// No description provided for @manageType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get manageType;

  /// No description provided for @manageExtension.
  ///
  /// In en, this message translates to:
  /// **'Extension'**
  String get manageExtension;

  /// No description provided for @manageDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get manageDescription;

  /// No description provided for @manageTitleField.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get manageTitleField;

  /// No description provided for @managePresetXml.
  ///
  /// In en, this message translates to:
  /// **'Preset (XML)'**
  String get managePresetXml;

  /// No description provided for @manageRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get manageRename;

  /// No description provided for @manageEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get manageEnable;

  /// No description provided for @manageDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get manageDisable;

  /// No description provided for @manageDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String manageDeleteTitle(String name);

  /// No description provided for @manageDeleteText.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get manageDeleteText;

  /// No description provided for @manageMembersOf.
  ///
  /// In en, this message translates to:
  /// **'Members of {group}'**
  String manageMembersOf(String group);

  /// No description provided for @manageAddMember.
  ///
  /// In en, this message translates to:
  /// **'Add a member'**
  String get manageAddMember;

  /// No description provided for @manageNoMembers.
  ///
  /// In en, this message translates to:
  /// **'No members yet.'**
  String get manageNoMembers;

  /// No description provided for @manageRemoveFromGroup.
  ///
  /// In en, this message translates to:
  /// **'Remove from the group'**
  String get manageRemoveFromGroup;

  /// No description provided for @manageGrantAccess.
  ///
  /// In en, this message translates to:
  /// **'Grant access to'**
  String get manageGrantAccess;

  /// No description provided for @manageGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get manageGroup;

  /// No description provided for @manageUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get manageUser;

  /// No description provided for @manageListItems.
  ///
  /// In en, this message translates to:
  /// **'List items'**
  String get manageListItems;

  /// No description provided for @manageAddItem.
  ///
  /// In en, this message translates to:
  /// **'Add an item'**
  String get manageAddItem;

  /// No description provided for @manageAddField.
  ///
  /// In en, this message translates to:
  /// **'Add a field'**
  String get manageAddField;

  /// No description provided for @manageNoFields.
  ///
  /// In en, this message translates to:
  /// **'No fields in this group.'**
  String get manageNoFields;

  /// No description provided for @manageEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
  String get manageEmpty;

  /// No description provided for @manageNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Only the project\'s owner and administrators can manage it.'**
  String get manageNotAllowed;

  /// No description provided for @manageSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get manageSaved;

  /// No description provided for @manageOpen.
  ///
  /// In en, this message translates to:
  /// **'Open Manage'**
  String get manageOpen;

  /// No description provided for @manageCardText.
  ///
  /// In en, this message translates to:
  /// **'Users, groups and permissions, the metadata schema, formats and transcode presets.'**
  String get manageCardText;

  /// No description provided for @permRead.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get permRead;

  /// No description provided for @permWrite.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get permWrite;

  /// No description provided for @permEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get permEdit;

  /// No description provided for @permDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get permDelete;

  /// No description provided for @permDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get permDownload;

  /// No description provided for @permDownloadProxy.
  ///
  /// In en, this message translates to:
  /// **'Download proxy'**
  String get permDownloadProxy;

  /// No description provided for @permDownloadWatermark.
  ///
  /// In en, this message translates to:
  /// **'Download with watermark'**
  String get permDownloadWatermark;

  /// No description provided for @permRequest.
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get permRequest;

  /// No description provided for @permArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get permArchive;

  /// No description provided for @permBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Broadcast'**
  String get permBroadcast;

  /// No description provided for @permAuthorize.
  ///
  /// In en, this message translates to:
  /// **'Manage access'**
  String get permAuthorize;

  /// No description provided for @metaInteger.
  ///
  /// In en, this message translates to:
  /// **'Whole number'**
  String get metaInteger;

  /// No description provided for @metaDecimal.
  ///
  /// In en, this message translates to:
  /// **'Decimal number'**
  String get metaDecimal;

  /// No description provided for @metaCheck.
  ///
  /// In en, this message translates to:
  /// **'Check box'**
  String get metaCheck;

  /// No description provided for @metaText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get metaText;

  /// No description provided for @metaDateTime.
  ///
  /// In en, this message translates to:
  /// **'Date and time'**
  String get metaDateTime;

  /// No description provided for @metaList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get metaList;

  /// No description provided for @metaMultiline.
  ///
  /// In en, this message translates to:
  /// **'Text (several lines)'**
  String get metaMultiline;

  /// No description provided for @metaDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get metaDate;

  /// No description provided for @metaTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get metaTime;

  /// No description provided for @cloudResendInvitation.
  ///
  /// In en, this message translates to:
  /// **'Resend invitation'**
  String get cloudResendInvitation;

  /// No description provided for @cloudInvitationResent.
  ///
  /// In en, this message translates to:
  /// **'Invitation sent again to {email}.'**
  String cloudInvitationResent(String email);

  /// No description provided for @cloudMailTitle.
  ///
  /// In en, this message translates to:
  /// **'Send invitations from your own mail server'**
  String get cloudMailTitle;

  /// No description provided for @cloudMailText.
  ///
  /// In en, this message translates to:
  /// **'Optional. Invitations are sent for you; set this only if they must come from your organisation\'s address.'**
  String get cloudMailText;

  /// No description provided for @cloudMailHost.
  ///
  /// In en, this message translates to:
  /// **'SMTP host'**
  String get cloudMailHost;

  /// No description provided for @cloudMailPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get cloudMailPort;

  /// No description provided for @cloudMailEmail.
  ///
  /// In en, this message translates to:
  /// **'Sender email'**
  String get cloudMailEmail;

  /// No description provided for @cloudMailPassword.
  ///
  /// In en, this message translates to:
  /// **'SMTP password'**
  String get cloudMailPassword;

  /// No description provided for @cloudMailPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'The stored password is never shown.'**
  String get cloudMailPasswordHint;

  /// No description provided for @cloudMailSave.
  ///
  /// In en, this message translates to:
  /// **'Save mail settings'**
  String get cloudMailSave;

  /// No description provided for @cloudMailSaved.
  ///
  /// In en, this message translates to:
  /// **'Mail settings saved'**
  String get cloudMailSaved;

  /// No description provided for @cloudMailStored.
  ///
  /// In en, this message translates to:
  /// **'A password is stored.'**
  String get cloudMailStored;

  /// No description provided for @cloudMailNotStored.
  ///
  /// In en, this message translates to:
  /// **'No password is stored.'**
  String get cloudMailNotStored;

  /// No description provided for @cloudMailSetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up a mail server'**
  String get cloudMailSetUp;

  /// No description provided for @searchFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get searchFilters;

  /// No description provided for @searchFiltersReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get searchFiltersReset;

  /// No description provided for @searchFiltersShowHide.
  ///
  /// In en, this message translates to:
  /// **'Show or hide the filters'**
  String get searchFiltersShowHide;

  /// No description provided for @searchShowResults.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Show 1 result} other{Show {count} results}}'**
  String searchShowResults(int count);

  /// No description provided for @filterSearchIn.
  ///
  /// In en, this message translates to:
  /// **'Search in'**
  String get filterSearchIn;

  /// No description provided for @filterDateAdded.
  ///
  /// In en, this message translates to:
  /// **'Date added'**
  String get filterDateAdded;

  /// No description provided for @filterThisWeek.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get filterThisWeek;

  /// No description provided for @filterThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get filterThisMonth;

  /// No description provided for @filterThisYear.
  ///
  /// In en, this message translates to:
  /// **'This year'**
  String get filterThisYear;

  /// No description provided for @filterDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get filterDuration;

  /// No description provided for @filterUnder30s.
  ///
  /// In en, this message translates to:
  /// **'Under 30 s'**
  String get filterUnder30s;

  /// No description provided for @filter30sTo2m.
  ///
  /// In en, this message translates to:
  /// **'30 s – 2 min'**
  String get filter30sTo2m;

  /// No description provided for @filter2mTo10m.
  ///
  /// In en, this message translates to:
  /// **'2 – 10 min'**
  String get filter2mTo10m;

  /// No description provided for @filterOver10m.
  ///
  /// In en, this message translates to:
  /// **'Over 10 min'**
  String get filterOver10m;

  /// No description provided for @filterFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get filterFrom;

  /// No description provided for @filterTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get filterTo;

  /// No description provided for @filterDurationHint.
  ///
  /// In en, this message translates to:
  /// **'Seconds, or m:ss. Press Enter to apply.'**
  String get filterDurationHint;

  /// No description provided for @filterResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get filterResolution;

  /// No description provided for @filterAspect.
  ///
  /// In en, this message translates to:
  /// **'Aspect ratio'**
  String get filterAspect;

  /// No description provided for @filterLandscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get filterLandscape;

  /// No description provided for @filterPortrait.
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get filterPortrait;

  /// No description provided for @filterSquare.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get filterSquare;

  /// No description provided for @filterMediaState.
  ///
  /// In en, this message translates to:
  /// **'Media state'**
  String get filterMediaState;

  /// No description provided for @filterHasScript.
  ///
  /// In en, this message translates to:
  /// **'Script (described)'**
  String get filterHasScript;

  /// No description provided for @filterHasPoster.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail'**
  String get filterHasPoster;

  /// No description provided for @filterCollection.
  ///
  /// In en, this message translates to:
  /// **'Collection'**
  String get filterCollection;

  /// No description provided for @filterFavoritesOnly.
  ///
  /// In en, this message translates to:
  /// **'Favorites only'**
  String get filterFavoritesOnly;

  /// No description provided for @filterWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get filterWords;

  /// No description provided for @filterFileName.
  ///
  /// In en, this message translates to:
  /// **'File name'**
  String get filterFileName;

  /// No description provided for @filterSpoken.
  ///
  /// In en, this message translates to:
  /// **'Spoken words'**
  String get filterSpoken;

  /// No description provided for @filterWordsHint.
  ///
  /// In en, this message translates to:
  /// **'Press Enter to apply.'**
  String get filterWordsHint;

  /// No description provided for @filterLabelType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get filterLabelType;

  /// No description provided for @filterDateCreated.
  ///
  /// In en, this message translates to:
  /// **'Date created'**
  String get filterDateCreated;

  /// No description provided for @filterLast7Days.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get filterLast7Days;

  /// No description provided for @filterLast30Days.
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get filterLast30Days;

  /// No description provided for @filterThisYearShort.
  ///
  /// In en, this message translates to:
  /// **'This year'**
  String get filterThisYearShort;

  /// No description provided for @searchTypeAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get searchTypeAudio;

  /// No description provided for @searchTypeDocuments.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get searchTypeDocuments;

  /// No description provided for @cloudSearchStartTitle.
  ///
  /// In en, this message translates to:
  /// **'What are you looking for?'**
  String get cloudSearchStartTitle;

  /// No description provided for @cloudSearchStartText.
  ///
  /// In en, this message translates to:
  /// **'Type in the search box, pick a media type, or add filters.'**
  String get cloudSearchStartText;

  /// No description provided for @cloudSearchTextNames.
  ///
  /// In en, this message translates to:
  /// **'Text matches names'**
  String get cloudSearchTextNames;

  /// No description provided for @cloudSearchTextNamesTip.
  ///
  /// In en, this message translates to:
  /// **'With filters active, the search text is matched against file names. Remove the filters to search everything.'**
  String get cloudSearchTextNamesTip;

  /// No description provided for @cloudSearchSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Easy MAM Cloud to search it.'**
  String get cloudSearchSignIn;

  /// No description provided for @filterMinWidthLabel.
  ///
  /// In en, this message translates to:
  /// **'Minimum width'**
  String get filterMinWidthLabel;

  /// No description provided for @localSection.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get localSection;

  /// No description provided for @localSectionText.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM works fully in the cloud, as the web app does. Turn these on to also work with files on this device.'**
  String get localSectionText;

  /// No description provided for @localAiTitle.
  ///
  /// In en, this message translates to:
  /// **'On-device AI'**
  String get localAiTitle;

  /// No description provided for @localAiText.
  ///
  /// In en, this message translates to:
  /// **'Downloads AI models and describes, transcribes and indexes videos on this device, so they can be searched here. Adds the Library of files on this device.'**
  String get localAiText;

  /// No description provided for @localProcessingTitle.
  ///
  /// In en, this message translates to:
  /// **'On-device processing'**
  String get localProcessingTitle;

  /// No description provided for @localProcessingText.
  ///
  /// In en, this message translates to:
  /// **'Makes thumbnails and preview copies (proxies) of files on this device. Proxies are made while videos are indexed, so they also need on-device AI.'**
  String get localProcessingText;

  /// No description provided for @cloudSignInTagline.
  ///
  /// In en, this message translates to:
  /// **'Your media library, everywhere.'**
  String get cloudSignInTagline;

  /// No description provided for @cloudFavoritesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Star files in the cloud to find them here.'**
  String get cloudFavoritesEmpty;

  /// No description provided for @navSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get navSaved;

  /// No description provided for @navLocalFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get navLocalFiles;

  /// No description provided for @navSectionLocal.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get navSectionLocal;

  /// No description provided for @homeLabel.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM home'**
  String get homeLabel;

  /// No description provided for @uploadFiles.
  ///
  /// In en, this message translates to:
  /// **'Upload files'**
  String get uploadFiles;

  /// No description provided for @uploadFolder.
  ///
  /// In en, this message translates to:
  /// **'Upload a folder'**
  String get uploadFolder;

  /// No description provided for @uploadToAnotherFolder.
  ///
  /// In en, this message translates to:
  /// **'Upload to another folder'**
  String get uploadToAnotherFolder;

  /// No description provided for @uploadMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'More upload options'**
  String get uploadMoreOptions;

  /// No description provided for @uploadFilesTo.
  ///
  /// In en, this message translates to:
  /// **'Upload files to {folder}'**
  String uploadFilesTo(Object folder);

  /// No description provided for @themeLightTip.
  ///
  /// In en, this message translates to:
  /// **'Light theme'**
  String get themeLightTip;

  /// No description provided for @themeDarkTip.
  ///
  /// In en, this message translates to:
  /// **'Dark theme'**
  String get themeDarkTip;

  /// No description provided for @planTrialEnded.
  ///
  /// In en, this message translates to:
  /// **'Trial ended'**
  String get planTrialEnded;

  /// No description provided for @planExpiredShort.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get planExpiredShort;

  /// No description provided for @planTrial.
  ///
  /// In en, this message translates to:
  /// **'Trial'**
  String get planTrial;

  /// No description provided for @planEndsToday.
  ///
  /// In en, this message translates to:
  /// **'Ends today'**
  String get planEndsToday;

  /// No description provided for @planDaysLeftShort.
  ///
  /// In en, this message translates to:
  /// **'{days}d left'**
  String planDaysLeftShort(Object days);

  /// No description provided for @planDaysLeft.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day left} other{{days} days left}}'**
  String planDaysLeft(num days);

  /// No description provided for @planFreeTrial.
  ///
  /// In en, this message translates to:
  /// **'Free trial'**
  String get planFreeTrial;

  /// No description provided for @planProjectLicense.
  ///
  /// In en, this message translates to:
  /// **'Project license'**
  String get planProjectLicense;

  /// No description provided for @planRenewsOrEnds.
  ///
  /// In en, this message translates to:
  /// **'Renews or ends {date}'**
  String planRenewsOrEnds(Object date);

  /// No description provided for @planTrialEnds.
  ///
  /// In en, this message translates to:
  /// **'Trial ends {date}'**
  String planTrialEnds(Object date);

  /// No description provided for @planActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get planActive;

  /// No description provided for @planExpiring.
  ///
  /// In en, this message translates to:
  /// **'Expiring soon'**
  String get planExpiring;

  /// No description provided for @planInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid'**
  String get planInvalid;

  /// No description provided for @planSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get planSuspended;

  /// No description provided for @planRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get planRevoked;

  /// No description provided for @planInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get planInactive;

  /// No description provided for @planUnknown.
  ///
  /// In en, this message translates to:
  /// **'Status unavailable'**
  String get planUnknown;

  /// No description provided for @planLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading plan…'**
  String get planLoading;

  /// No description provided for @planAndBilling.
  ///
  /// In en, this message translates to:
  /// **'Plan & billing'**
  String get planAndBilling;

  /// No description provided for @storageLabel.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get storageLabel;

  /// No description provided for @storageNoLimit.
  ///
  /// In en, this message translates to:
  /// **'no limit'**
  String get storageNoLimit;

  /// No description provided for @storageMeterLabel.
  ///
  /// In en, this message translates to:
  /// **'Storage used'**
  String get storageMeterLabel;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @accountMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get accountMembers;

  /// No description provided for @deploymentCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud'**
  String get deploymentCloud;

  /// No description provided for @keyboardShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get keyboardShortcuts;

  /// No description provided for @notificationsUnread.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unread notification} other{{count} unread notifications}}'**
  String notificationsUnread(num count);

  /// No description provided for @notifyClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get notifyClearAll;

  /// No description provided for @notifyClearThese.
  ///
  /// In en, this message translates to:
  /// **'Clear these'**
  String get notifyClearThese;

  /// No description provided for @notifyAssets.
  ///
  /// In en, this message translates to:
  /// **'Assets'**
  String get notifyAssets;

  /// No description provided for @notifySystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get notifySystem;

  /// No description provided for @notificationsNone.
  ///
  /// In en, this message translates to:
  /// **'No notifications'**
  String get notificationsNone;

  /// No description provided for @notificationsNoneText.
  ///
  /// In en, this message translates to:
  /// **'Finished jobs, uploads and changes made by others appear here.'**
  String get notificationsNoneText;

  /// No description provided for @notificationUnread.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get notificationUnread;

  /// No description provided for @notificationDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get notificationDismiss;

  /// No description provided for @notifyUploadedTo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Uploaded 1 file to {folder}} other{Uploaded {count} files to {folder}}}'**
  String notifyUploadedTo(num count, Object folder);

  /// No description provided for @notifyUploadedFiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Uploaded 1 file} other{Uploaded {count} files}}'**
  String notifyUploadedFiles(num count);

  /// No description provided for @notifyUploadsFailed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 upload failed} other{{count} uploads failed}}'**
  String notifyUploadsFailed(num count);

  /// No description provided for @commandPalette.
  ///
  /// In en, this message translates to:
  /// **'Command palette'**
  String get commandPalette;

  /// No description provided for @paletteHint.
  ///
  /// In en, this message translates to:
  /// **'Type a command or a saved search'**
  String get paletteHint;

  /// No description provided for @paletteEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching command.'**
  String get paletteEmpty;

  /// No description provided for @paletteGoTo.
  ///
  /// In en, this message translates to:
  /// **'Go to'**
  String get paletteGoTo;

  /// No description provided for @paletteAsset.
  ///
  /// In en, this message translates to:
  /// **'Asset'**
  String get paletteAsset;

  /// No description provided for @paletteView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get paletteView;

  /// No description provided for @paletteApplication.
  ///
  /// In en, this message translates to:
  /// **'Application'**
  String get paletteApplication;

  /// No description provided for @paletteSavedSearches.
  ///
  /// In en, this message translates to:
  /// **'Saved searches'**
  String get paletteSavedSearches;

  /// No description provided for @paletteFocusSearch.
  ///
  /// In en, this message translates to:
  /// **'Focus search'**
  String get paletteFocusSearch;

  /// No description provided for @paletteNewSearch.
  ///
  /// In en, this message translates to:
  /// **'New search'**
  String get paletteNewSearch;

  /// No description provided for @commandOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get commandOn;

  /// No description provided for @shortcutsFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter shortcuts'**
  String get shortcutsFilter;

  /// No description provided for @shortcutsAnywhere.
  ///
  /// In en, this message translates to:
  /// **'Anywhere'**
  String get shortcutsAnywhere;

  /// No description provided for @shortcutsGoTo.
  ///
  /// In en, this message translates to:
  /// **'Search, Library, Saved, Uploads, Activity, Recycle bin'**
  String get shortcutsGoTo;

  /// No description provided for @shortcutsResults.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get shortcutsResults;

  /// No description provided for @shortcutsMove.
  ///
  /// In en, this message translates to:
  /// **'Move between results'**
  String get shortcutsMove;

  /// No description provided for @shortcutsExtend.
  ///
  /// In en, this message translates to:
  /// **'Extend the selection'**
  String get shortcutsExtend;

  /// No description provided for @shortcutsSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all loaded results'**
  String get shortcutsSelectAll;

  /// No description provided for @shortcutsQuickLook.
  ///
  /// In en, this message translates to:
  /// **'Quick look'**
  String get shortcutsQuickLook;

  /// No description provided for @shortcutsOpenAsset.
  ///
  /// In en, this message translates to:
  /// **'Open asset'**
  String get shortcutsOpenAsset;

  /// No description provided for @shortcutsPreview.
  ///
  /// In en, this message translates to:
  /// **'Toggle the preview panel'**
  String get shortcutsPreview;

  /// No description provided for @shortcutsCopyIds.
  ///
  /// In en, this message translates to:
  /// **'Copy asset IDs'**
  String get shortcutsCopyIds;

  /// No description provided for @shortcutsClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear the selection'**
  String get shortcutsClearSelection;

  /// No description provided for @shortcutsViews.
  ///
  /// In en, this message translates to:
  /// **'Grid, photo, list, filmstrip view'**
  String get shortcutsViews;

  /// No description provided for @shortcutsSizes.
  ///
  /// In en, this message translates to:
  /// **'Bigger / smaller thumbnails'**
  String get shortcutsSizes;

  /// No description provided for @shortcutsPlayer.
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get shortcutsPlayer;

  /// No description provided for @shortcutsPlayPause.
  ///
  /// In en, this message translates to:
  /// **'Play / pause'**
  String get shortcutsPlayPause;

  /// No description provided for @shortcutsShuttle.
  ///
  /// In en, this message translates to:
  /// **'Play backwards / forwards (press again to go faster)'**
  String get shortcutsShuttle;

  /// No description provided for @shortcutsFrame.
  ///
  /// In en, this message translates to:
  /// **'Previous / next frame'**
  String get shortcutsFrame;

  /// No description provided for @shortcutsSecond.
  ///
  /// In en, this message translates to:
  /// **'Back / forward 1 second'**
  String get shortcutsSecond;

  /// No description provided for @shortcutsStartEnd.
  ///
  /// In en, this message translates to:
  /// **'Start / end'**
  String get shortcutsStartEnd;

  /// No description provided for @shortcutsInOut.
  ///
  /// In en, this message translates to:
  /// **'Mark in / out'**
  String get shortcutsInOut;

  /// No description provided for @shortcutsMarker.
  ///
  /// In en, this message translates to:
  /// **'Add marker at the playhead'**
  String get shortcutsMarker;

  /// No description provided for @shortcutsFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get shortcutsFullScreen;

  /// No description provided for @shortcutsJump.
  ///
  /// In en, this message translates to:
  /// **'Jump to 0% … 90%'**
  String get shortcutsJump;

  /// No description provided for @shortcutsQuickLookGroup.
  ///
  /// In en, this message translates to:
  /// **'Quick look'**
  String get shortcutsQuickLookGroup;

  /// No description provided for @shortcutsPrevNext.
  ///
  /// In en, this message translates to:
  /// **'Previous / next result'**
  String get shortcutsPrevNext;

  /// No description provided for @shortcutsClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get shortcutsClose;

  /// No description provided for @statusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusLabel;

  /// No description provided for @statusLinkTip.
  ///
  /// In en, this message translates to:
  /// **'Live updates from the MAM server'**
  String get statusLinkTip;

  /// No description provided for @statusNoLiveUpdates.
  ///
  /// In en, this message translates to:
  /// **'No live updates'**
  String get statusNoLiveUpdates;

  /// No description provided for @statusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get statusOffline;

  /// No description provided for @statusUploadingCount.
  ///
  /// In en, this message translates to:
  /// **'Uploading {count}'**
  String statusUploadingCount(Object count);

  /// No description provided for @statusFailedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} failed'**
  String statusFailedCount(Object count);

  /// No description provided for @menuUploadFiles.
  ///
  /// In en, this message translates to:
  /// **'Upload Files…'**
  String get menuUploadFiles;

  /// No description provided for @menuUploadFolder.
  ///
  /// In en, this message translates to:
  /// **'Upload a Folder…'**
  String get menuUploadFolder;

  /// No description provided for @menuCommandPalette.
  ///
  /// In en, this message translates to:
  /// **'Command Palette…'**
  String get menuCommandPalette;

  /// No description provided for @menuNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get menuNotifications;

  /// No description provided for @playerAudioLevel.
  ///
  /// In en, this message translates to:
  /// **'Audio level'**
  String get playerAudioLevel;

  /// No description provided for @playerWaitingForLevels.
  ///
  /// In en, this message translates to:
  /// **'Waiting for audio samples'**
  String get playerWaitingForLevels;

  /// No description provided for @playerClip.
  ///
  /// In en, this message translates to:
  /// **'Clip'**
  String get playerClip;

  /// No description provided for @playerCouldNotPlay.
  ///
  /// In en, this message translates to:
  /// **'The preview could not be played.'**
  String get playerCouldNotPlay;

  /// No description provided for @playerNoPicture.
  ///
  /// In en, this message translates to:
  /// **'No picture to capture yet.'**
  String get playerNoPicture;

  /// No description provided for @playerFrameCopied.
  ///
  /// In en, this message translates to:
  /// **'Frame copied as an image'**
  String get playerFrameCopied;

  /// No description provided for @playerCouldNotCopyFrame.
  ///
  /// In en, this message translates to:
  /// **'Could not copy the frame'**
  String get playerCouldNotCopyFrame;

  /// No description provided for @playerCouldNotSaveFrame.
  ///
  /// In en, this message translates to:
  /// **'Could not save the frame'**
  String get playerCouldNotSaveFrame;

  /// No description provided for @playerPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get playerPlay;

  /// No description provided for @playerPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get playerPause;

  /// No description provided for @playerMarkInHere.
  ///
  /// In en, this message translates to:
  /// **'Mark in here'**
  String get playerMarkInHere;

  /// No description provided for @playerMarkOutHere.
  ///
  /// In en, this message translates to:
  /// **'Mark out here'**
  String get playerMarkOutHere;

  /// No description provided for @playerAddMarkerHere.
  ///
  /// In en, this message translates to:
  /// **'Add marker here'**
  String get playerAddMarkerHere;

  /// No description provided for @playerMakeTrim.
  ///
  /// In en, this message translates to:
  /// **'Make a trim from in to out'**
  String get playerMakeTrim;

  /// No description provided for @playerClearInOut.
  ///
  /// In en, this message translates to:
  /// **'Clear in and out'**
  String get playerClearInOut;

  /// No description provided for @playerCopiedTimecode.
  ///
  /// In en, this message translates to:
  /// **'Copied {tc}'**
  String playerCopiedTimecode(String tc);

  /// No description provided for @playerCopyFrame.
  ///
  /// In en, this message translates to:
  /// **'Copy frame as image'**
  String get playerCopyFrame;

  /// No description provided for @playerSaveFrame.
  ///
  /// In en, this message translates to:
  /// **'Save frame as PNG'**
  String get playerSaveFrame;

  /// No description provided for @playerSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get playerSpeed;

  /// No description provided for @playerAudioTrack.
  ///
  /// In en, this message translates to:
  /// **'Audio track'**
  String get playerAudioTrack;

  /// No description provided for @playerShowCaptions.
  ///
  /// In en, this message translates to:
  /// **'Show captions'**
  String get playerShowCaptions;

  /// No description provided for @playerHideCaptions.
  ///
  /// In en, this message translates to:
  /// **'Hide captions'**
  String get playerHideCaptions;

  /// No description provided for @playerLabel.
  ///
  /// In en, this message translates to:
  /// **'Media player'**
  String get playerLabel;

  /// No description provided for @playerPauseKey.
  ///
  /// In en, this message translates to:
  /// **'Pause (K)'**
  String get playerPauseKey;

  /// No description provided for @playerPlayKey.
  ///
  /// In en, this message translates to:
  /// **'Play (K)'**
  String get playerPlayKey;

  /// No description provided for @playerPreviousFrame.
  ///
  /// In en, this message translates to:
  /// **'Previous frame (←)'**
  String get playerPreviousFrame;

  /// No description provided for @playerNextFrame.
  ///
  /// In en, this message translates to:
  /// **'Next frame (→)'**
  String get playerNextFrame;

  /// No description provided for @playerAddTrimKey.
  ///
  /// In en, this message translates to:
  /// **'Add trim from in to out (T)'**
  String get playerAddTrimKey;

  /// No description provided for @playerTrim.
  ///
  /// In en, this message translates to:
  /// **'Trim'**
  String get playerTrim;

  /// No description provided for @playerAddMarkerKey.
  ///
  /// In en, this message translates to:
  /// **'Add marker here (M)'**
  String get playerAddMarkerKey;

  /// No description provided for @playerMarker.
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get playerMarker;

  /// No description provided for @playerClearInOutKey.
  ///
  /// In en, this message translates to:
  /// **'Clear in and out (X)'**
  String get playerClearInOutKey;

  /// No description provided for @playerFullScreenKey.
  ///
  /// In en, this message translates to:
  /// **'Full screen (F)'**
  String get playerFullScreenKey;

  /// No description provided for @playerMarkInKey.
  ///
  /// In en, this message translates to:
  /// **'Mark in (I)'**
  String get playerMarkInKey;

  /// No description provided for @playerMarkOutKey.
  ///
  /// In en, this message translates to:
  /// **'Mark out (O)'**
  String get playerMarkOutKey;

  /// No description provided for @playerGoToIn.
  ///
  /// In en, this message translates to:
  /// **'Go to in (Shift+I)'**
  String get playerGoToIn;

  /// No description provided for @playerGoToOut.
  ///
  /// In en, this message translates to:
  /// **'Go to out (Shift+O)'**
  String get playerGoToOut;

  /// No description provided for @playerPosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get playerPosition;

  /// No description provided for @timelineTitle.
  ///
  /// In en, this message translates to:
  /// **'Timeline'**
  String get timelineTitle;

  /// No description provided for @timelineCounts.
  ///
  /// In en, this message translates to:
  /// **'{n} markers · {m} trims'**
  String timelineCounts(String n, String m);

  /// No description provided for @timelinePlayFromHere.
  ///
  /// In en, this message translates to:
  /// **'Play from here'**
  String get timelinePlayFromHere;

  /// No description provided for @timelineZoomInHere.
  ///
  /// In en, this message translates to:
  /// **'Zoom in here'**
  String get timelineZoomInHere;

  /// No description provided for @timelineUseAsInOut.
  ///
  /// In en, this message translates to:
  /// **'Use as in / out (then name a trim)'**
  String get timelineUseAsInOut;

  /// No description provided for @timelineZoomHint.
  ///
  /// In en, this message translates to:
  /// **'Ctrl + wheel to zoom'**
  String get timelineZoomHint;

  /// No description provided for @timelineZoom.
  ///
  /// In en, this message translates to:
  /// **'Timeline zoom'**
  String get timelineZoom;

  /// No description provided for @timelineMarkers.
  ///
  /// In en, this message translates to:
  /// **'Markers'**
  String get timelineMarkers;

  /// No description provided for @timelineTrims.
  ///
  /// In en, this message translates to:
  /// **'Trims'**
  String get timelineTrims;

  /// No description provided for @timelineDragIn.
  ///
  /// In en, this message translates to:
  /// **'Drag to move the in point'**
  String get timelineDragIn;

  /// No description provided for @timelineDragOut.
  ///
  /// In en, this message translates to:
  /// **'Drag to move the out point'**
  String get timelineDragOut;

  /// No description provided for @timelineFitClip.
  ///
  /// In en, this message translates to:
  /// **'Fit the whole clip'**
  String get timelineFitClip;

  /// No description provided for @loggingOutAfterIn.
  ///
  /// In en, this message translates to:
  /// **'Out must be after in'**
  String get loggingOutAfterIn;

  /// No description provided for @loggingTrimN.
  ///
  /// In en, this message translates to:
  /// **'Trim {n}'**
  String loggingTrimN(String n);

  /// No description provided for @loggingMarkerN.
  ///
  /// In en, this message translates to:
  /// **'Marker {n}'**
  String loggingMarkerN(String n);

  /// No description provided for @loggingTrimAdded.
  ///
  /// In en, this message translates to:
  /// **'Trim “{name}” added'**
  String loggingTrimAdded(String name);

  /// No description provided for @loggingMarkerAdded.
  ///
  /// In en, this message translates to:
  /// **'Marker “{name}” added'**
  String loggingMarkerAdded(String name);

  /// No description provided for @loggingNameTrim.
  ///
  /// In en, this message translates to:
  /// **'Name this trim, then Enter'**
  String get loggingNameTrim;

  /// No description provided for @loggingNameMarker.
  ///
  /// In en, this message translates to:
  /// **'Name this marker, then Enter'**
  String get loggingNameMarker;

  /// No description provided for @loggingCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel (Esc)'**
  String get loggingCancel;

  /// No description provided for @gridFilterRows.
  ///
  /// In en, this message translates to:
  /// **'Filter rows'**
  String get gridFilterRows;

  /// No description provided for @gridRows.
  ///
  /// In en, this message translates to:
  /// **'{n} rows'**
  String gridRows(String n);

  /// No description provided for @gridRowsOf.
  ///
  /// In en, this message translates to:
  /// **'{n} of {total}'**
  String gridRowsOf(String n, String total);

  /// No description provided for @gridName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get gridName;

  /// No description provided for @gridIn.
  ///
  /// In en, this message translates to:
  /// **'In'**
  String get gridIn;

  /// No description provided for @gridOut.
  ///
  /// In en, this message translates to:
  /// **'Out'**
  String get gridOut;

  /// No description provided for @gridDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get gridDuration;

  /// No description provided for @gridNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get gridNotes;

  /// No description provided for @markRenameMarker.
  ///
  /// In en, this message translates to:
  /// **'Rename marker'**
  String get markRenameMarker;

  /// No description provided for @markRenameTrim.
  ///
  /// In en, this message translates to:
  /// **'Rename trim'**
  String get markRenameTrim;

  /// No description provided for @markRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get markRename;

  /// No description provided for @markEditShort.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get markEditShort;

  /// No description provided for @markExportFile.
  ///
  /// In en, this message translates to:
  /// **'Export as file'**
  String get markExportFile;

  /// No description provided for @markExportAsset.
  ///
  /// In en, this message translates to:
  /// **'Export as a new asset'**
  String get markExportAsset;

  /// No description provided for @markSubClip.
  ///
  /// In en, this message translates to:
  /// **'Make a sub-clip asset'**
  String get markSubClip;

  /// No description provided for @markSubClipMade.
  ///
  /// In en, this message translates to:
  /// **'New asset created from “{name}”'**
  String markSubClipMade(String name);

  /// No description provided for @markAddAtPlayhead.
  ///
  /// In en, this message translates to:
  /// **'Add marker at playhead (M)'**
  String get markAddAtPlayhead;

  /// No description provided for @markTrimHint.
  ///
  /// In en, this message translates to:
  /// **'Mark in (I), then out (O): the trim is named over the picture'**
  String get markTrimHint;

  /// No description provided for @markNoneYet.
  ///
  /// In en, this message translates to:
  /// **'No markers yet'**
  String get markNoneYet;

  /// No description provided for @markNoneYetHint.
  ///
  /// In en, this message translates to:
  /// **'Press M while playing to drop a marker, or I and O to mark a range.'**
  String get markNoneYetHint;

  /// No description provided for @markFormEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get markFormEdit;

  /// No description provided for @markFormNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get markFormNew;

  /// No description provided for @markFormMarker.
  ///
  /// In en, this message translates to:
  /// **'marker'**
  String get markFormMarker;

  /// No description provided for @markFormTrim.
  ///
  /// In en, this message translates to:
  /// **'trim'**
  String get markFormTrim;

  /// No description provided for @markFormTrimRange.
  ///
  /// In en, this message translates to:
  /// **'Trim (range)'**
  String get markFormTrimRange;

  /// No description provided for @markFormNameHint.
  ///
  /// In en, this message translates to:
  /// **'Name (e.g. Goal, Interview start)'**
  String get markFormNameHint;

  /// No description provided for @markFormAt.
  ///
  /// In en, this message translates to:
  /// **'At'**
  String get markFormAt;

  /// No description provided for @markFormNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes (optional)'**
  String get markFormNotes;

  /// No description provided for @markSetToPlayhead.
  ///
  /// In en, this message translates to:
  /// **'Set to playhead'**
  String get markSetToPlayhead;

  /// No description provided for @infoNameAndDescription.
  ///
  /// In en, this message translates to:
  /// **'Name & description'**
  String get infoNameAndDescription;

  /// No description provided for @infoNoDescription.
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get infoNoDescription;

  /// No description provided for @infoTechnical.
  ///
  /// In en, this message translates to:
  /// **'Technical'**
  String get infoTechnical;

  /// No description provided for @infoMediaId.
  ///
  /// In en, this message translates to:
  /// **'Media ID'**
  String get infoMediaId;

  /// No description provided for @infoType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get infoType;

  /// No description provided for @infoFrameSize.
  ///
  /// In en, this message translates to:
  /// **'Frame size'**
  String get infoFrameSize;

  /// No description provided for @infoAspect.
  ///
  /// In en, this message translates to:
  /// **'Aspect'**
  String get infoAspect;

  /// No description provided for @infoFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get infoFrameRate;

  /// No description provided for @infoAudioChannels.
  ///
  /// In en, this message translates to:
  /// **'Audio channels'**
  String get infoAudioChannels;

  /// No description provided for @infoBitrate.
  ///
  /// In en, this message translates to:
  /// **'Bitrate'**
  String get infoBitrate;

  /// No description provided for @infoFileSize.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get infoFileSize;

  /// No description provided for @infoVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get infoVersion;

  /// No description provided for @infoHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get infoHistory;

  /// No description provided for @infoCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get infoCreated;

  /// No description provided for @infoUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get infoUpdated;

  /// No description provided for @tagCouldNotAdd.
  ///
  /// In en, this message translates to:
  /// **'Could not add the tag.'**
  String get tagCouldNotAdd;

  /// No description provided for @tagAddEnter.
  ///
  /// In en, this message translates to:
  /// **'Add a tag and press Enter'**
  String get tagAddEnter;

  /// No description provided for @tagNoneYet.
  ///
  /// In en, this message translates to:
  /// **'No tags yet.'**
  String get tagNoneYet;

  /// No description provided for @tagAddShort.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get tagAddShort;

  /// No description provided for @assetBackEsc.
  ///
  /// In en, this message translates to:
  /// **'Back (Esc)'**
  String get assetBackEsc;

  /// No description provided for @assetMore.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get assetMore;

  /// No description provided for @assetShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get assetShare;

  /// No description provided for @assetDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get assetDownload;

  /// No description provided for @assetOriginalFile.
  ///
  /// In en, this message translates to:
  /// **'Original file'**
  String get assetOriginalFile;

  /// No description provided for @assetProxyFile.
  ///
  /// In en, this message translates to:
  /// **'Proxy (preview quality)'**
  String get assetProxyFile;

  /// No description provided for @assetNoProxy.
  ///
  /// In en, this message translates to:
  /// **'No proxy yet'**
  String get assetNoProxy;

  /// No description provided for @assetDownloadOriginal.
  ///
  /// In en, this message translates to:
  /// **'Download original'**
  String get assetDownloadOriginal;

  /// No description provided for @assetDownloadProxy.
  ///
  /// In en, this message translates to:
  /// **'Download proxy'**
  String get assetDownloadProxy;

  /// No description provided for @assetCopyMediaId.
  ///
  /// In en, this message translates to:
  /// **'Copy media ID'**
  String get assetCopyMediaId;

  /// No description provided for @assetCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get assetCopyLink;

  /// No description provided for @assetMoveTo.
  ///
  /// In en, this message translates to:
  /// **'Move to'**
  String get assetMoveTo;

  /// No description provided for @assetCopyTo.
  ///
  /// In en, this message translates to:
  /// **'Copy to'**
  String get assetCopyTo;

  /// No description provided for @assetMoveToBin.
  ///
  /// In en, this message translates to:
  /// **'Move to recycle bin'**
  String get assetMoveToBin;

  /// No description provided for @assetPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish to social media'**
  String get assetPublish;

  /// No description provided for @assetShareLink.
  ///
  /// In en, this message translates to:
  /// **'Share link'**
  String get assetShareLink;

  /// No description provided for @assetStateReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get assetStateReady;

  /// No description provided for @assetStateProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing'**
  String get assetStateProcessing;

  /// No description provided for @assetStateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get assetStateAvailable;

  /// No description provided for @assetFactsTip.
  ///
  /// In en, this message translates to:
  /// **'Frame size · frame rate · audio · format · duration'**
  String get assetFactsTip;

  /// No description provided for @assetTabCollection.
  ///
  /// In en, this message translates to:
  /// **'Collection & CC'**
  String get assetTabCollection;

  /// No description provided for @assetTabVersions.
  ///
  /// In en, this message translates to:
  /// **'Versions'**
  String get assetTabVersions;

  /// No description provided for @assetTabMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get assetTabMetadata;

  /// No description provided for @assetTabInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get assetTabInfo;

  /// No description provided for @assetTabMarkers.
  ///
  /// In en, this message translates to:
  /// **'Markers'**
  String get assetTabMarkers;

  /// No description provided for @assetNoProxyYet.
  ///
  /// In en, this message translates to:
  /// **'No playable proxy yet — the file may still be processing.'**
  String get assetNoProxyYet;

  /// No description provided for @assetGoToFrame.
  ///
  /// In en, this message translates to:
  /// **'Go to this frame'**
  String get assetGoToFrame;

  /// No description provided for @assetSetInHere.
  ///
  /// In en, this message translates to:
  /// **'Set in point here'**
  String get assetSetInHere;

  /// No description provided for @assetSetOutHere.
  ///
  /// In en, this message translates to:
  /// **'Set out point here'**
  String get assetSetOutHere;

  /// No description provided for @assetSetOutAndName.
  ///
  /// In en, this message translates to:
  /// **'Set out point here and name the trim'**
  String get assetSetOutAndName;

  /// No description provided for @assetOpenLocal.
  ///
  /// In en, this message translates to:
  /// **'Open the copy on this device'**
  String get assetOpenLocal;

  /// No description provided for @assetFavorite.
  ///
  /// In en, this message translates to:
  /// **'Add to Favorites'**
  String get assetFavorite;

  /// No description provided for @assetUnfavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove from Favorites'**
  String get assetUnfavorite;

  /// No description provided for @assetCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get assetCopied;

  /// No description provided for @playerPreviousMoment.
  ///
  /// In en, this message translates to:
  /// **'Previous moment'**
  String get playerPreviousMoment;

  /// No description provided for @playerNextMoment.
  ///
  /// In en, this message translates to:
  /// **'Next moment'**
  String get playerNextMoment;

  /// No description provided for @timelineShowInScript.
  ///
  /// In en, this message translates to:
  /// **'Show in the script'**
  String get timelineShowInScript;

  /// No description provided for @playerPreviewSource.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get playerPreviewSource;

  /// No description provided for @libShowColumns.
  ///
  /// In en, this message translates to:
  /// **'Show columns'**
  String get libShowColumns;

  /// No description provided for @libResetColumns.
  ///
  /// In en, this message translates to:
  /// **'Reset columns'**
  String get libResetColumns;

  /// No description provided for @libSortAscending.
  ///
  /// In en, this message translates to:
  /// **'Sort ascending'**
  String get libSortAscending;

  /// No description provided for @libSortDescending.
  ///
  /// In en, this message translates to:
  /// **'Sort descending'**
  String get libSortDescending;

  /// No description provided for @libClearSort.
  ///
  /// In en, this message translates to:
  /// **'Clear sort'**
  String get libClearSort;

  /// No description provided for @libMoveLeft.
  ///
  /// In en, this message translates to:
  /// **'Move left'**
  String get libMoveLeft;

  /// No description provided for @libMoveRight.
  ///
  /// In en, this message translates to:
  /// **'Move right'**
  String get libMoveRight;

  /// No description provided for @libHideN.
  ///
  /// In en, this message translates to:
  /// **'Hide {cName}'**
  String libHideN(Object cName);

  /// No description provided for @libAtLeastOneColumnStaysVisible.
  ///
  /// In en, this message translates to:
  /// **'At least one column stays visible'**
  String get libAtLeastOneColumnStaysVisible;

  /// No description provided for @libCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get libCopy;

  /// No description provided for @libCopyCell.
  ///
  /// In en, this message translates to:
  /// **'Copy cell'**
  String get libCopyCell;

  /// No description provided for @libCopyNRows.
  ///
  /// In en, this message translates to:
  /// **'Copy {count} rows'**
  String libCopyNRows(Object count);

  /// No description provided for @libCopyRow.
  ///
  /// In en, this message translates to:
  /// **'Copy row'**
  String get libCopyRow;

  /// No description provided for @libTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get libTable;

  /// No description provided for @libClickToSortRightClickFor.
  ///
  /// In en, this message translates to:
  /// **'Click to sort · right-click for columns'**
  String get libClickToSortRightClickFor;

  /// No description provided for @libRightClickForColumns.
  ///
  /// In en, this message translates to:
  /// **'Right-click for columns'**
  String get libRightClickForColumns;

  /// No description provided for @libFolderName.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get libFolderName;

  /// No description provided for @libView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get libView;

  /// No description provided for @libGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get libGrid;

  /// No description provided for @libPhotoWall.
  ///
  /// In en, this message translates to:
  /// **'Photo wall'**
  String get libPhotoWall;

  /// No description provided for @libList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get libList;

  /// No description provided for @libSortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get libSortBy;

  /// No description provided for @libThumbnailSize.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail size'**
  String get libThumbnailSize;

  /// No description provided for @libShowNamesUnderThumbnails.
  ///
  /// In en, this message translates to:
  /// **'Show names under thumbnails'**
  String get libShowNamesUnderThumbnails;

  /// No description provided for @libSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get libSelectAll;

  /// No description provided for @libClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get libClearSelection;

  /// No description provided for @libHidePreviewPanel.
  ///
  /// In en, this message translates to:
  /// **'Hide preview panel'**
  String get libHidePreviewPanel;

  /// No description provided for @libShowPreviewPanel.
  ///
  /// In en, this message translates to:
  /// **'Show preview panel'**
  String get libShowPreviewPanel;

  /// No description provided for @libDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get libDownload;

  /// No description provided for @libFavorite.
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get libFavorite;

  /// No description provided for @libMove.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get libMove;

  /// No description provided for @libCopyTo.
  ///
  /// In en, this message translates to:
  /// **'Copy to'**
  String get libCopyTo;

  /// No description provided for @libDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get libDelete;

  /// No description provided for @libLoadingMore.
  ///
  /// In en, this message translates to:
  /// **'Loading more…'**
  String get libLoadingMore;

  /// No description provided for @libLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get libLoadMore;

  /// No description provided for @libAllNResultsShown.
  ///
  /// In en, this message translates to:
  /// **'All {loaded} results shown'**
  String libAllNResultsShown(Object loaded);

  /// No description provided for @libThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail'**
  String get libThumbnail;

  /// No description provided for @libName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get libName;

  /// No description provided for @libMediaId.
  ///
  /// In en, this message translates to:
  /// **'Media ID'**
  String get libMediaId;

  /// No description provided for @libType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get libType;

  /// No description provided for @libDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get libDuration;

  /// No description provided for @libResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get libResolution;

  /// No description provided for @libFps.
  ///
  /// In en, this message translates to:
  /// **'FPS'**
  String get libFps;

  /// No description provided for @libFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get libFormat;

  /// No description provided for @libSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get libSize;

  /// No description provided for @libCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get libCreated;

  /// No description provided for @libCreatedBy.
  ///
  /// In en, this message translates to:
  /// **'Created by'**
  String get libCreatedBy;

  /// No description provided for @libBestMatch.
  ///
  /// In en, this message translates to:
  /// **'Best match'**
  String get libBestMatch;

  /// No description provided for @libDefaultOrder.
  ///
  /// In en, this message translates to:
  /// **'Default order'**
  String get libDefaultOrder;

  /// No description provided for @libNewestFirst.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get libNewestFirst;

  /// No description provided for @libOldestFirst.
  ///
  /// In en, this message translates to:
  /// **'Oldest first'**
  String get libOldestFirst;

  /// No description provided for @libNameAZ.
  ///
  /// In en, this message translates to:
  /// **'Name A–Z'**
  String get libNameAZ;

  /// No description provided for @libNameZA.
  ///
  /// In en, this message translates to:
  /// **'Name Z–A'**
  String get libNameZA;

  /// No description provided for @libLongestFirst.
  ///
  /// In en, this message translates to:
  /// **'Longest first'**
  String get libLongestFirst;

  /// No description provided for @libShortestFirst.
  ///
  /// In en, this message translates to:
  /// **'Shortest first'**
  String get libShortestFirst;

  /// No description provided for @libLargestFileFirst.
  ///
  /// In en, this message translates to:
  /// **'Largest file first'**
  String get libLargestFileFirst;

  /// No description provided for @libSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get libSearching;

  /// No description provided for @libNResults.
  ///
  /// In en, this message translates to:
  /// **'{_thousandsTotal} results'**
  String libNResults(Object _thousandsTotal);

  /// No description provided for @libNResults2.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, =1{1 result} other{{total} results}}'**
  String libNResults2(int total);

  /// No description provided for @libSort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get libSort;

  /// No description provided for @libTheServerRanksSearchResultsSorting.
  ///
  /// In en, this message translates to:
  /// **'The server ranks search results; sorting applies to the {loaded} results loaded so far.'**
  String libTheServerRanksSearchResultsSorting(Object loaded);

  /// No description provided for @libGrid2.
  ///
  /// In en, this message translates to:
  /// **'Grid (1)'**
  String get libGrid2;

  /// No description provided for @libPhotoWall2.
  ///
  /// In en, this message translates to:
  /// **'Photo wall (2)'**
  String get libPhotoWall2;

  /// No description provided for @libList2.
  ///
  /// In en, this message translates to:
  /// **'List (3)'**
  String get libList2;

  /// No description provided for @libFilmstrip.
  ///
  /// In en, this message translates to:
  /// **'Filmstrip (4)'**
  String get libFilmstrip;

  /// No description provided for @libHidePreviewI.
  ///
  /// In en, this message translates to:
  /// **'Hide preview (I)'**
  String get libHidePreviewI;

  /// No description provided for @libShowPreviewI.
  ///
  /// In en, this message translates to:
  /// **'Show preview (I)'**
  String get libShowPreviewI;

  /// No description provided for @libThumbnailSize2.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail size (+ / −)'**
  String get libThumbnailSize2;

  /// No description provided for @libNSelected.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String libNSelected(Object count);

  /// No description provided for @libQuickLook.
  ///
  /// In en, this message translates to:
  /// **'Quick look'**
  String get libQuickLook;

  /// No description provided for @libShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get libShare;

  /// No description provided for @libDeselect.
  ///
  /// In en, this message translates to:
  /// **'Deselect'**
  String get libDeselect;

  /// No description provided for @libSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get libSelect;

  /// No description provided for @libPlayFromHere.
  ///
  /// In en, this message translates to:
  /// **'Play from here'**
  String get libPlayFromHere;

  /// No description provided for @libFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get libFolder;

  /// No description provided for @libInfo.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get libInfo;

  /// No description provided for @libPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get libPreview;

  /// No description provided for @libNSelected2.
  ///
  /// In en, this message translates to:
  /// **'+{count1} selected'**
  String libNSelected2(Object count1);

  /// No description provided for @libOpenEnter.
  ///
  /// In en, this message translates to:
  /// **'Open (Enter)'**
  String get libOpenEnter;

  /// No description provided for @libFindAssetsContainingThisMedia.
  ///
  /// In en, this message translates to:
  /// **'Find assets containing this media'**
  String get libFindAssetsContainingThisMedia;

  /// No description provided for @libQuickLookSpace.
  ///
  /// In en, this message translates to:
  /// **'Quick look (Space)'**
  String get libQuickLookSpace;

  /// No description provided for @libClosePreviewI.
  ///
  /// In en, this message translates to:
  /// **'Close preview (I)'**
  String get libClosePreviewI;

  /// No description provided for @libFrame.
  ///
  /// In en, this message translates to:
  /// **'Frame'**
  String get libFrame;

  /// No description provided for @libFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get libFrameRate;

  /// No description provided for @libAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get libAudio;

  /// No description provided for @libBitrate.
  ///
  /// In en, this message translates to:
  /// **'Bitrate'**
  String get libBitrate;

  /// No description provided for @libFileSize.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get libFileSize;

  /// No description provided for @libUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get libUpdated;

  /// No description provided for @libArchived.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get libArchived;

  /// No description provided for @libDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get libDescription;

  /// No description provided for @libNoDescription.
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get libNoDescription;

  /// No description provided for @libTechnical.
  ///
  /// In en, this message translates to:
  /// **'Technical'**
  String get libTechnical;

  /// No description provided for @libQuickLookN.
  ///
  /// In en, this message translates to:
  /// **'Quick look: {aName}'**
  String libQuickLookN(Object aName);

  /// No description provided for @libOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get libOpen;

  /// No description provided for @libClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get libClose;

  /// No description provided for @libPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get libPrevious;

  /// No description provided for @libNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get libNext;

  /// No description provided for @libAltOrPageUpDownPrevious.
  ///
  /// In en, this message translates to:
  /// **'Alt+← / → or Page Up / Down: previous / next'**
  String get libAltOrPageUpDownPrevious;

  /// No description provided for @libPreviousNext.
  ///
  /// In en, this message translates to:
  /// **'← / →: previous / next'**
  String get libPreviousNext;

  /// No description provided for @libEnterOpen.
  ///
  /// In en, this message translates to:
  /// **'Enter: open'**
  String get libEnterOpen;

  /// No description provided for @libEscClose.
  ///
  /// In en, this message translates to:
  /// **'Esc: close'**
  String get libEscClose;

  /// No description provided for @libFolderN.
  ///
  /// In en, this message translates to:
  /// **'Folder {fName}'**
  String libFolderN(Object fName);

  /// No description provided for @libVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get libVideo;

  /// No description provided for @libImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get libImage;

  /// No description provided for @libDocument.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get libDocument;

  /// No description provided for @libGraphics.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get libGraphics;

  /// No description provided for @libSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Subtitle'**
  String get libSubtitle;

  /// No description provided for @libCaptions.
  ///
  /// In en, this message translates to:
  /// **'Captions'**
  String get libCaptions;

  /// No description provided for @libFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get libFile;

  /// No description provided for @libMediaError.
  ///
  /// In en, this message translates to:
  /// **'Media error'**
  String get libMediaError;

  /// No description provided for @libProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing'**
  String get libProcessing;

  /// No description provided for @libReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get libReady;

  /// No description provided for @libProxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get libProxy;

  /// No description provided for @libFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint'**
  String get libFingerprint;

  /// No description provided for @libPasteMetadataOntoNAssets.
  ///
  /// In en, this message translates to:
  /// **'Paste metadata onto {count} assets'**
  String libPasteMetadataOntoNAssets(Object count);

  /// No description provided for @libPasteMetadata.
  ///
  /// In en, this message translates to:
  /// **'Paste metadata'**
  String get libPasteMetadata;

  /// No description provided for @libCopyMetadataFromAnAssetFirst.
  ///
  /// In en, this message translates to:
  /// **'Copy metadata from an asset first'**
  String get libCopyMetadataFromAnAssetFirst;

  /// No description provided for @libFromN.
  ///
  /// In en, this message translates to:
  /// **'From “{source}”'**
  String libFromN(Object source);

  /// No description provided for @libAllMetadataNFields.
  ///
  /// In en, this message translates to:
  /// **'All metadata ({all} fields)'**
  String libAllMetadataNFields(Object all);

  /// No description provided for @libNoProxyToDownloadProxiesAre.
  ///
  /// In en, this message translates to:
  /// **'No proxy to download — proxies are made after upload; this asset has none yet.'**
  String get libNoProxyToDownloadProxiesAre;

  /// No description provided for @libDownloadFailedN.
  ///
  /// In en, this message translates to:
  /// **'Download failed: {aName}'**
  String libDownloadFailedN(Object aName);

  /// No description provided for @libNOriginals.
  ///
  /// In en, this message translates to:
  /// **'{itemsLength} originals'**
  String libNOriginals(Object itemsLength);

  /// No description provided for @libOriginalFile.
  ///
  /// In en, this message translates to:
  /// **'Original file'**
  String get libOriginalFile;

  /// No description provided for @libNProxies.
  ///
  /// In en, this message translates to:
  /// **'{itemsLength} proxies'**
  String libNProxies(Object itemsLength);

  /// No description provided for @libProxyPreviewQuality.
  ///
  /// In en, this message translates to:
  /// **'Proxy (preview quality)'**
  String get libProxyPreviewQuality;

  /// No description provided for @libNoProxyYet.
  ///
  /// In en, this message translates to:
  /// **'No proxy yet'**
  String get libNoProxyYet;

  /// No description provided for @libRemovedFromFavorites.
  ///
  /// In en, this message translates to:
  /// **'Removed from favorites'**
  String get libRemovedFromFavorites;

  /// No description provided for @libAddedToFavorites.
  ///
  /// In en, this message translates to:
  /// **'Added to favorites'**
  String get libAddedToFavorites;

  /// No description provided for @libNAssetsAddedToFavorites.
  ///
  /// In en, this message translates to:
  /// **'{itemsLength} assets added to favorites'**
  String libNAssetsAddedToFavorites(Object itemsLength);

  /// No description provided for @libRenameAsset.
  ///
  /// In en, this message translates to:
  /// **'Rename asset'**
  String get libRenameAsset;

  /// No description provided for @libRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get libRename;

  /// No description provided for @libCouldNotRename.
  ///
  /// In en, this message translates to:
  /// **'Could not rename'**
  String get libCouldNotRename;

  /// No description provided for @libRenamed.
  ///
  /// In en, this message translates to:
  /// **'Renamed'**
  String get libRenamed;

  /// No description provided for @libCutN.
  ///
  /// In en, this message translates to:
  /// **'Cut “{singleName}”'**
  String libCutN(Object singleName);

  /// No description provided for @libCutNAssets.
  ///
  /// In en, this message translates to:
  /// **'Cut {itemsLength} assets'**
  String libCutNAssets(Object itemsLength);

  /// No description provided for @libCopiedN.
  ///
  /// In en, this message translates to:
  /// **'Copied “{singleName}”'**
  String libCopiedN(Object singleName);

  /// No description provided for @libCopiedNAssets.
  ///
  /// In en, this message translates to:
  /// **'Copied {itemsLength} assets'**
  String libCopiedNAssets(Object itemsLength);

  /// No description provided for @libCopyNAssetsTo.
  ///
  /// In en, this message translates to:
  /// **'Copy {n} assets to'**
  String libCopyNAssetsTo(Object n);

  /// No description provided for @libMoveNAssetsTo.
  ///
  /// In en, this message translates to:
  /// **'Move {n} assets to'**
  String libMoveNAssetsTo(Object n);

  /// No description provided for @libCopyHere.
  ///
  /// In en, this message translates to:
  /// **'Copy here'**
  String get libCopyHere;

  /// No description provided for @libMoveHere.
  ///
  /// In en, this message translates to:
  /// **'Move here'**
  String get libMoveHere;

  /// No description provided for @libCouldNotCopy.
  ///
  /// In en, this message translates to:
  /// **'Could not copy'**
  String get libCouldNotCopy;

  /// No description provided for @libCouldNotMove.
  ///
  /// In en, this message translates to:
  /// **'Could not move'**
  String get libCouldNotMove;

  /// No description provided for @libCouldNotStartTheTransfer.
  ///
  /// In en, this message translates to:
  /// **'Could not start the transfer'**
  String get libCouldNotStartTheTransfer;

  /// No description provided for @libSendingToN.
  ///
  /// In en, this message translates to:
  /// **'Sending to {targetName}'**
  String libSendingToN(Object targetName);

  /// No description provided for @libCouldNotCreateTheJobs.
  ///
  /// In en, this message translates to:
  /// **'Could not create the jobs'**
  String get libCouldNotCreateTheJobs;

  /// No description provided for @libMetadataOfNCopied.
  ///
  /// In en, this message translates to:
  /// **'Metadata of “{aName}” copied'**
  String libMetadataOfNCopied(Object aName);

  /// No description provided for @libCouldNotCopyTheMetadataN.
  ///
  /// In en, this message translates to:
  /// **'Could not copy the metadata: {eMessage}'**
  String libCouldNotCopyTheMetadataN(Object eMessage);

  /// No description provided for @libCouldNotPasteMetadata.
  ///
  /// In en, this message translates to:
  /// **'Could not paste metadata'**
  String get libCouldNotPasteMetadata;

  /// No description provided for @libMetadataPasted.
  ///
  /// In en, this message translates to:
  /// **'Metadata pasted'**
  String get libMetadataPasted;

  /// No description provided for @libMetadataPastedOntoNAssets.
  ///
  /// In en, this message translates to:
  /// **'Metadata pasted onto {targetsLength} assets'**
  String libMetadataPastedOntoNAssets(Object targetsLength);

  /// No description provided for @libMoveNToTheRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'Move “{singleName}” to the recycle bin?'**
  String libMoveNToTheRecycleBin(Object singleName);

  /// No description provided for @libMoveNAssetsToTheRecycle.
  ///
  /// In en, this message translates to:
  /// **'Move {itemsLength} assets to the recycle bin?'**
  String libMoveNAssetsToTheRecycle(Object itemsLength);

  /// No description provided for @libYouCanRestoreThemFromThe.
  ///
  /// In en, this message translates to:
  /// **'You can restore them from the recycle bin.'**
  String get libYouCanRestoreThemFromThe;

  /// No description provided for @libMoveToRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'Move to recycle bin'**
  String get libMoveToRecycleBin;

  /// No description provided for @libCouldNotDelete.
  ///
  /// In en, this message translates to:
  /// **'Could not delete'**
  String get libCouldNotDelete;

  /// No description provided for @libMovedToTheRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'Moved to the recycle bin'**
  String get libMovedToTheRecycleBin;

  /// No description provided for @libNAssetsMovedToTheRecycle.
  ///
  /// In en, this message translates to:
  /// **'{itemsLength} assets moved to the recycle bin'**
  String libNAssetsMovedToTheRecycle(Object itemsLength);

  /// No description provided for @libShareLink.
  ///
  /// In en, this message translates to:
  /// **'Share link'**
  String get libShareLink;

  /// No description provided for @libPublishToSocialMedia.
  ///
  /// In en, this message translates to:
  /// **'Publish to social media'**
  String get libPublishToSocialMedia;

  /// No description provided for @libYoutubeInstagramFacebookLinkedinOrTiktok.
  ///
  /// In en, this message translates to:
  /// **'YouTube, Instagram, Facebook, LinkedIn or TikTok'**
  String get libYoutubeInstagramFacebookLinkedinOrTiktok;

  /// No description provided for @libNAssetsSelected.
  ///
  /// In en, this message translates to:
  /// **'{listLength} assets selected'**
  String libNAssetsSelected(Object listLength);

  /// No description provided for @libShowInFolder.
  ///
  /// In en, this message translates to:
  /// **'Show in folder'**
  String get libShowInFolder;

  /// No description provided for @libCollectionCc.
  ///
  /// In en, this message translates to:
  /// **'Collection & CC'**
  String get libCollectionCc;

  /// No description provided for @libRemoveFromFavorites.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get libRemoveFromFavorites;

  /// No description provided for @libAddToFavorites.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get libAddToFavorites;

  /// No description provided for @libNOriginals2.
  ///
  /// In en, this message translates to:
  /// **'{listLength} originals'**
  String libNOriginals2(Object listLength);

  /// No description provided for @libNProxies2.
  ///
  /// In en, this message translates to:
  /// **'{listLength} proxies'**
  String libNProxies2(Object listLength);

  /// No description provided for @libMediaIds.
  ///
  /// In en, this message translates to:
  /// **'Media IDs'**
  String get libMediaIds;

  /// No description provided for @libNMediaIdsCopied.
  ///
  /// In en, this message translates to:
  /// **'{listLength} media IDs copied'**
  String libNMediaIdsCopied(Object listLength);

  /// No description provided for @libMediaIdCopied.
  ///
  /// In en, this message translates to:
  /// **'Media ID copied'**
  String get libMediaIdCopied;

  /// No description provided for @libNames.
  ///
  /// In en, this message translates to:
  /// **'Names'**
  String get libNames;

  /// No description provided for @libNamesCopied.
  ///
  /// In en, this message translates to:
  /// **'Names copied'**
  String get libNamesCopied;

  /// No description provided for @libLink.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get libLink;

  /// No description provided for @libLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get libLinkCopied;

  /// No description provided for @libCopyMetadata.
  ///
  /// In en, this message translates to:
  /// **'Copy metadata'**
  String get libCopyMetadata;

  /// No description provided for @libCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get libCut;

  /// No description provided for @libCopyForPasting.
  ///
  /// In en, this message translates to:
  /// **'Copy for pasting'**
  String get libCopyForPasting;

  /// No description provided for @libMoveTo.
  ///
  /// In en, this message translates to:
  /// **'Move to'**
  String get libMoveTo;

  /// No description provided for @libSendTo.
  ///
  /// In en, this message translates to:
  /// **'Send to'**
  String get libSendTo;

  /// No description provided for @libProcess.
  ///
  /// In en, this message translates to:
  /// **'Process'**
  String get libProcess;

  /// No description provided for @libMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get libMetadata;

  /// No description provided for @libTrims.
  ///
  /// In en, this message translates to:
  /// **'Trims'**
  String get libTrims;

  /// No description provided for @libQuickLook2.
  ///
  /// In en, this message translates to:
  /// **'Quick Look'**
  String get libQuickLook2;

  /// No description provided for @libAddMarker.
  ///
  /// In en, this message translates to:
  /// **'Add marker'**
  String get libAddMarker;

  /// No description provided for @libNameTheTrim.
  ///
  /// In en, this message translates to:
  /// **'Name the trim'**
  String get libNameTheTrim;

  /// No description provided for @libAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get libAdd;

  /// No description provided for @libMarker.
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get libMarker;

  /// No description provided for @libTrim.
  ///
  /// In en, this message translates to:
  /// **'Trim'**
  String get libTrim;

  /// No description provided for @libCopyTimecode.
  ///
  /// In en, this message translates to:
  /// **'Copy timecode'**
  String get libCopyTimecode;

  /// No description provided for @libAddAMarkerAtThePlayhead.
  ///
  /// In en, this message translates to:
  /// **'Add a marker at the playhead (M)'**
  String get libAddAMarkerAtThePlayhead;

  /// No description provided for @libSetTheInPointHereI.
  ///
  /// In en, this message translates to:
  /// **'Set the in point here (I); then set the out point (O)'**
  String get libSetTheInPointHereI;

  /// No description provided for @libSetTheOutPointHereAnd.
  ///
  /// In en, this message translates to:
  /// **'Set the out point here and name the trim (O)'**
  String get libSetTheOutPointHereAnd;

  /// No description provided for @libStartTrim.
  ///
  /// In en, this message translates to:
  /// **'Start trim'**
  String get libStartTrim;

  /// No description provided for @libEndTrim.
  ///
  /// In en, this message translates to:
  /// **'End trim'**
  String get libEndTrim;

  /// No description provided for @libNoMarkersOrTrimsYetUse.
  ///
  /// In en, this message translates to:
  /// **'No markers or trims yet. Use the buttons above or I, O and M in the player.'**
  String get libNoMarkersOrTrimsYetUse;

  /// No description provided for @libCouldNotCreateTheFolder.
  ///
  /// In en, this message translates to:
  /// **'Could not create the folder'**
  String get libCouldNotCreateTheFolder;

  /// No description provided for @libCouldNotRenameTheFolder.
  ///
  /// In en, this message translates to:
  /// **'Could not rename the folder'**
  String get libCouldNotRenameTheFolder;

  /// No description provided for @libDeleteFolderN.
  ///
  /// In en, this message translates to:
  /// **'Delete folder “{bName}”?'**
  String libDeleteFolderN(Object bName);

  /// No description provided for @libTheFolderAndEverythingInIt.
  ///
  /// In en, this message translates to:
  /// **'The folder and everything in it move to the recycle bin.'**
  String get libTheFolderAndEverythingInIt;

  /// No description provided for @libDeleteFolder.
  ///
  /// In en, this message translates to:
  /// **'Delete folder'**
  String get libDeleteFolder;

  /// No description provided for @libCouldNotDeleteTheFolder.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the folder'**
  String get libCouldNotDeleteTheFolder;

  /// No description provided for @libFolderMovedToTheRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'Folder moved to the recycle bin'**
  String get libFolderMovedToTheRecycleBin;

  /// No description provided for @libDeleteNFolders.
  ///
  /// In en, this message translates to:
  /// **'Delete {binsLength} folders?'**
  String libDeleteNFolders(Object binsLength);

  /// No description provided for @libTheFoldersAndEverythingInThem.
  ///
  /// In en, this message translates to:
  /// **'The folders and everything in them move to the recycle bin.'**
  String get libTheFoldersAndEverythingInThem;

  /// No description provided for @libDeleteFolders.
  ///
  /// In en, this message translates to:
  /// **'Delete folders'**
  String get libDeleteFolders;

  /// No description provided for @libCouldNotDeleteTheFolders.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the folders'**
  String get libCouldNotDeleteTheFolders;

  /// No description provided for @libNFoldersMovedToTheRecycle.
  ///
  /// In en, this message translates to:
  /// **'{binsLength} folders moved to the recycle bin'**
  String libNFoldersMovedToTheRecycle(Object binsLength);

  /// No description provided for @libCutFolderN.
  ///
  /// In en, this message translates to:
  /// **'Cut folder “{bName}”'**
  String libCutFolderN(Object bName);

  /// No description provided for @libCopiedFolderN.
  ///
  /// In en, this message translates to:
  /// **'Copied folder “{bName}”'**
  String libCopiedFolderN(Object bName);

  /// No description provided for @libCopyNTo.
  ///
  /// In en, this message translates to:
  /// **'Copy “{bName}” to'**
  String libCopyNTo(Object bName);

  /// No description provided for @libMoveNTo.
  ///
  /// In en, this message translates to:
  /// **'Move “{bName}” to'**
  String libMoveNTo(Object bName);

  /// No description provided for @libCouldNotCopyTheFolder.
  ///
  /// In en, this message translates to:
  /// **'Could not copy the folder'**
  String get libCouldNotCopyTheFolder;

  /// No description provided for @libCouldNotMoveTheFolder.
  ///
  /// In en, this message translates to:
  /// **'Could not move the folder'**
  String get libCouldNotMoveTheFolder;

  /// No description provided for @libAFolderCannotBePastedInto.
  ///
  /// In en, this message translates to:
  /// **'A folder cannot be pasted into itself'**
  String get libAFolderCannotBePastedInto;

  /// No description provided for @libNHasNoAssets.
  ///
  /// In en, this message translates to:
  /// **'“{bName}” has no assets'**
  String libNHasNoAssets(Object bName);

  /// No description provided for @libPasteMetadataOntoNAssetsIn.
  ///
  /// In en, this message translates to:
  /// **'Paste metadata onto {targetsLength} assets in “{bName}”?'**
  String libPasteMetadataOntoNAssetsIn(Object targetsLength, Object bName);

  /// No description provided for @libFieldsThatHaveAValueIn.
  ///
  /// In en, this message translates to:
  /// **'Fields that have a value in the copied metadata are filled in; other fields are kept. Subfolders are not changed.'**
  String get libFieldsThatHaveAValueIn;

  /// No description provided for @libCouldNotPasteMetadataN.
  ///
  /// In en, this message translates to:
  /// **'Could not paste metadata: {eMessage}'**
  String libCouldNotPasteMetadataN(Object eMessage);

  /// No description provided for @libCouldNotChangeTheColour.
  ///
  /// In en, this message translates to:
  /// **'Could not change the colour'**
  String get libCouldNotChangeTheColour;

  /// No description provided for @libNPinnedToTheStartPage.
  ///
  /// In en, this message translates to:
  /// **'“{bName}” pinned to the start page'**
  String libNPinnedToTheStartPage(Object bName);

  /// No description provided for @libNUnpinned.
  ///
  /// In en, this message translates to:
  /// **'“{bName}” unpinned'**
  String libNUnpinned(Object bName);

  /// No description provided for @libFolderLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Folder link copied'**
  String get libFolderLinkCopied;

  /// No description provided for @libPasteN.
  ///
  /// In en, this message translates to:
  /// **'Paste {cLabel}'**
  String libPasteN(Object cLabel);

  /// No description provided for @libGeneralOptions.
  ///
  /// In en, this message translates to:
  /// **'General options'**
  String get libGeneralOptions;

  /// No description provided for @libFileProcessing.
  ///
  /// In en, this message translates to:
  /// **'File processing'**
  String get libFileProcessing;

  /// No description provided for @libTranscode.
  ///
  /// In en, this message translates to:
  /// **'Transcode'**
  String get libTranscode;

  /// No description provided for @libPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get libPermissions;

  /// No description provided for @libSearchInThisFolder.
  ///
  /// In en, this message translates to:
  /// **'Search in this folder'**
  String get libSearchInThisFolder;

  /// No description provided for @libUnpinFromStartPage.
  ///
  /// In en, this message translates to:
  /// **'Unpin from start page'**
  String get libUnpinFromStartPage;

  /// No description provided for @libPinToStartPage.
  ///
  /// In en, this message translates to:
  /// **'Pin to start page'**
  String get libPinToStartPage;

  /// No description provided for @libNewFolderInside.
  ///
  /// In en, this message translates to:
  /// **'New folder inside'**
  String get libNewFolderInside;

  /// No description provided for @libUploadHere.
  ///
  /// In en, this message translates to:
  /// **'Upload here'**
  String get libUploadHere;

  /// No description provided for @libPasteMetadataOntoItsAssets.
  ///
  /// In en, this message translates to:
  /// **'Paste metadata onto its assets'**
  String get libPasteMetadataOntoItsAssets;

  /// No description provided for @libColour.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get libColour;

  /// No description provided for @libFolderSettings.
  ///
  /// In en, this message translates to:
  /// **'Folder settings'**
  String get libFolderSettings;

  /// No description provided for @libNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get libNewFolder;

  /// No description provided for @libNewTopLevelFolder.
  ///
  /// In en, this message translates to:
  /// **'New top-level folder'**
  String get libNewTopLevelFolder;

  /// No description provided for @libUploadFilesHere.
  ///
  /// In en, this message translates to:
  /// **'Upload files here'**
  String get libUploadFilesHere;

  /// No description provided for @libRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get libRefresh;

  /// No description provided for @libCopyFolderLink.
  ///
  /// In en, this message translates to:
  /// **'Copy folder link'**
  String get libCopyFolderLink;

  /// No description provided for @libFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get libFolders;

  /// No description provided for @libFolderTree.
  ///
  /// In en, this message translates to:
  /// **'Folder tree'**
  String get libFolderTree;

  /// No description provided for @libLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get libLibrary;

  /// No description provided for @libDoubleClickToRename.
  ///
  /// In en, this message translates to:
  /// **'Double-click to rename'**
  String get libDoubleClickToRename;

  /// No description provided for @libMoveNHere.
  ///
  /// In en, this message translates to:
  /// **'Move {clipLabel} here'**
  String libMoveNHere(Object clipLabel);

  /// No description provided for @libPasteN2.
  ///
  /// In en, this message translates to:
  /// **'Paste {clipLabel}'**
  String libPasteN2(Object clipLabel);

  /// No description provided for @libClearTheClipboard.
  ///
  /// In en, this message translates to:
  /// **'Clear the clipboard'**
  String get libClearTheClipboard;

  /// No description provided for @libSearchHere.
  ///
  /// In en, this message translates to:
  /// **'Search here'**
  String get libSearchHere;

  /// No description provided for @libFolderActions.
  ///
  /// In en, this message translates to:
  /// **'Folder actions'**
  String get libFolderActions;

  /// No description provided for @libUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get libUpload;

  /// No description provided for @libCouldNotLoadTheFolders.
  ///
  /// In en, this message translates to:
  /// **'Could not load the folders'**
  String get libCouldNotLoadTheFolders;

  /// No description provided for @libRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get libRetry;

  /// No description provided for @libTopLevelFolders.
  ///
  /// In en, this message translates to:
  /// **'Top-level folders'**
  String get libTopLevelFolders;

  /// No description provided for @libNoFolders.
  ///
  /// In en, this message translates to:
  /// **'No folders'**
  String get libNoFolders;

  /// No description provided for @libCouldNotLoadFoldersRetry.
  ///
  /// In en, this message translates to:
  /// **'Could not load folders — retry'**
  String get libCouldNotLoadFoldersRetry;

  /// No description provided for @libLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get libLoading;

  /// No description provided for @libDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get libDefault;

  /// No description provided for @libRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get libRed;

  /// No description provided for @libAmber.
  ///
  /// In en, this message translates to:
  /// **'Amber'**
  String get libAmber;

  /// No description provided for @libGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get libGreen;

  /// No description provided for @libTeal.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get libTeal;

  /// No description provided for @libBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get libBlue;

  /// No description provided for @libPurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get libPurple;

  /// No description provided for @libPink.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get libPink;

  /// No description provided for @libGrey.
  ///
  /// In en, this message translates to:
  /// **'Grey'**
  String get libGrey;

  /// No description provided for @libSendFileTo.
  ///
  /// In en, this message translates to:
  /// **'Send 1 file to'**
  String get libSendFileTo;

  /// No description provided for @libSendNFilesTo.
  ///
  /// In en, this message translates to:
  /// **'Send {count} files to'**
  String libSendNFilesTo(Object count);

  /// No description provided for @libCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get libCancel;

  /// No description provided for @libStartTransfer.
  ///
  /// In en, this message translates to:
  /// **'Start transfer'**
  String get libStartTransfer;

  /// No description provided for @libNoDestinationsConfigured.
  ///
  /// In en, this message translates to:
  /// **'No destinations configured'**
  String get libNoDestinationsConfigured;

  /// No description provided for @libAnAdministratorCanAddTargetLocations.
  ///
  /// In en, this message translates to:
  /// **'An administrator can add target locations and file servers in Manage.'**
  String get libAnAdministratorCanAddTargetLocations;

  /// No description provided for @libTargetLocations.
  ///
  /// In en, this message translates to:
  /// **'Target locations'**
  String get libTargetLocations;

  /// No description provided for @libFileServers.
  ///
  /// In en, this message translates to:
  /// **'File servers'**
  String get libFileServers;

  /// No description provided for @libFollowProgressUnderActivityTransfers.
  ///
  /// In en, this message translates to:
  /// **'Follow progress under Activity › Transfers.'**
  String get libFollowProgressUnderActivityTransfers;

  /// No description provided for @libFolderSettingsN.
  ///
  /// In en, this message translates to:
  /// **'Folder settings · {widgetName}'**
  String libFolderSettingsN(Object widgetName);

  /// No description provided for @libFolderSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Folder settings saved'**
  String get libFolderSettingsSaved;

  /// No description provided for @libCouldNotSaveTheFolderSettings.
  ///
  /// In en, this message translates to:
  /// **'Could not save the folder settings: {eMessage}'**
  String libCouldNotSaveTheFolderSettings(Object eMessage);

  /// No description provided for @libUnsavedChanges.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get libUnsavedChanges;

  /// No description provided for @libRevert.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get libRevert;

  /// No description provided for @libSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get libSave;

  /// No description provided for @libPlayout.
  ///
  /// In en, this message translates to:
  /// **'Playout'**
  String get libPlayout;

  /// No description provided for @libPlaylistFolder.
  ///
  /// In en, this message translates to:
  /// **'Playlist folder'**
  String get libPlaylistFolder;

  /// No description provided for @libUseAsPlaylistCategory.
  ///
  /// In en, this message translates to:
  /// **'Use as playlist category'**
  String get libUseAsPlaylistCategory;

  /// No description provided for @libBlockFileTransfers.
  ///
  /// In en, this message translates to:
  /// **'Block file transfers'**
  String get libBlockFileTransfers;

  /// No description provided for @libMediaInThisFolderCannotBe.
  ///
  /// In en, this message translates to:
  /// **'Media in this folder cannot be sent to target locations.'**
  String get libMediaInThisFolderCannotBe;

  /// No description provided for @libAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get libAppearance;

  /// No description provided for @libFolderColour.
  ///
  /// In en, this message translates to:
  /// **'Folder colour'**
  String get libFolderColour;

  /// No description provided for @libWhenNewFilesArrive.
  ///
  /// In en, this message translates to:
  /// **'When new files arrive'**
  String get libWhenNewFilesArrive;

  /// No description provided for @libProcessImmediately.
  ///
  /// In en, this message translates to:
  /// **'Process immediately'**
  String get libProcessImmediately;

  /// No description provided for @libProcessInATimeWindow.
  ///
  /// In en, this message translates to:
  /// **'Process in a time window'**
  String get libProcessInATimeWindow;

  /// No description provided for @libProcessManually.
  ///
  /// In en, this message translates to:
  /// **'Process manually'**
  String get libProcessManually;

  /// No description provided for @libTimeWindow.
  ///
  /// In en, this message translates to:
  /// **'Time window'**
  String get libTimeWindow;

  /// No description provided for @libProxiesThumbnailsAndFingerprintsRunBetween.
  ///
  /// In en, this message translates to:
  /// **'Proxies, thumbnails and fingerprints run between these times.'**
  String get libProxiesThumbnailsAndFingerprintsRunBetween;

  /// No description provided for @libPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get libPriority;

  /// No description provided for @libHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get libHigh;

  /// No description provided for @libNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get libNormal;

  /// No description provided for @libLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get libLow;

  /// No description provided for @libManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get libManual;

  /// No description provided for @libSameFileAgain.
  ///
  /// In en, this message translates to:
  /// **'Same file again'**
  String get libSameFileAgain;

  /// No description provided for @libWhatHappensWhenAFileWith.
  ///
  /// In en, this message translates to:
  /// **'What happens when a file with the same name is uploaded.'**
  String get libWhatHappensWhenAFileWith;

  /// No description provided for @libSkipTheNewFile.
  ///
  /// In en, this message translates to:
  /// **'Skip the new file'**
  String get libSkipTheNewFile;

  /// No description provided for @libOverwriteTheExistingAsset.
  ///
  /// In en, this message translates to:
  /// **'Overwrite the existing asset'**
  String get libOverwriteTheExistingAsset;

  /// No description provided for @libCreateANewVersion.
  ///
  /// In en, this message translates to:
  /// **'Create a new version'**
  String get libCreateANewVersion;

  /// No description provided for @libQualityCheck.
  ///
  /// In en, this message translates to:
  /// **'Quality check'**
  String get libQualityCheck;

  /// No description provided for @libRunAutomaticQc.
  ///
  /// In en, this message translates to:
  /// **'Run automatic QC'**
  String get libRunAutomaticQc;

  /// No description provided for @libTranscoding.
  ///
  /// In en, this message translates to:
  /// **'Transcoding'**
  String get libTranscoding;

  /// No description provided for @libTranscodePreset.
  ///
  /// In en, this message translates to:
  /// **'Transcode preset'**
  String get libTranscodePreset;

  /// No description provided for @libDoNotTranscode.
  ///
  /// In en, this message translates to:
  /// **'Do not transcode'**
  String get libDoNotTranscode;

  /// No description provided for @libWhileUploading.
  ///
  /// In en, this message translates to:
  /// **'While uploading'**
  String get libWhileUploading;

  /// No description provided for @libStartTranscodingBeforeTheUploadFinishes.
  ///
  /// In en, this message translates to:
  /// **'Start transcoding before the upload finishes'**
  String get libStartTranscodingBeforeTheUploadFinishes;

  /// No description provided for @libEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get libEdit;

  /// No description provided for @libDownloadProxy.
  ///
  /// In en, this message translates to:
  /// **'Download proxy'**
  String get libDownloadProxy;

  /// No description provided for @libArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get libArchive;

  /// No description provided for @libBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Broadcast'**
  String get libBroadcast;

  /// No description provided for @libCouldNotSaveThePermissionN.
  ///
  /// In en, this message translates to:
  /// **'Could not save the permission: {eMessage}'**
  String libCouldNotSaveThePermissionN(Object eMessage);

  /// No description provided for @libGroupN.
  ///
  /// In en, this message translates to:
  /// **'Group: {gName}'**
  String libGroupN(Object gName);

  /// No description provided for @libUserN.
  ///
  /// In en, this message translates to:
  /// **'User: {displayName}'**
  String libUserN(Object displayName);

  /// No description provided for @libFolderPermissionsReplaceTheProjectPermissions.
  ///
  /// In en, this message translates to:
  /// **'Folder permissions replace the project permissions for this folder and the folders inside it.'**
  String get libFolderPermissionsReplaceTheProjectPermissions;

  /// No description provided for @libGrantAccessTo.
  ///
  /// In en, this message translates to:
  /// **'Grant access to'**
  String get libGrantAccessTo;

  /// No description provided for @libThisFolderUsesTheProjectPermissions.
  ///
  /// In en, this message translates to:
  /// **'This folder uses the project permissions'**
  String get libThisFolderUsesTheProjectPermissions;

  /// No description provided for @libGrantAccessToAUserOr.
  ///
  /// In en, this message translates to:
  /// **'Grant access to a user or group to give this folder its own rules.'**
  String get libGrantAccessToAUserOr;

  /// No description provided for @libUserOrGroup.
  ///
  /// In en, this message translates to:
  /// **'User or group'**
  String get libUserOrGroup;

  /// No description provided for @libUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get libUser;

  /// No description provided for @libGrantEverything.
  ///
  /// In en, this message translates to:
  /// **'Grant everything'**
  String get libGrantEverything;

  /// No description provided for @libViewOnly.
  ///
  /// In en, this message translates to:
  /// **'View only'**
  String get libViewOnly;

  /// No description provided for @libViewAndDownload.
  ///
  /// In en, this message translates to:
  /// **'View and download'**
  String get libViewAndDownload;

  /// No description provided for @libRevokeEverything.
  ///
  /// In en, this message translates to:
  /// **'Revoke everything'**
  String get libRevokeEverything;

  /// No description provided for @libYourLibraryIsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Your library is empty'**
  String get libYourLibraryIsEmpty;

  /// No description provided for @libThisFolderIsEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get libThisFolderIsEmpty;

  /// No description provided for @libStartWithAFolderForA.
  ///
  /// In en, this message translates to:
  /// **'Start with a folder — for a show, a project or a source — then upload video, photos, audio and documents into it.'**
  String get libStartWithAFolderForA;

  /// No description provided for @libUploadVideoPhotosAudioAndDocuments.
  ///
  /// In en, this message translates to:
  /// **'Upload video, photos, audio and documents here, or make sub-folders to organise them.'**
  String get libUploadVideoPhotosAudioAndDocuments;

  /// No description provided for @libCreateYourFirstFolder.
  ///
  /// In en, this message translates to:
  /// **'Create your first folder'**
  String get libCreateYourFirstFolder;

  /// No description provided for @libUploadFiles.
  ///
  /// In en, this message translates to:
  /// **'Upload files'**
  String get libUploadFiles;

  /// No description provided for @libTipYouCanAlsoDragFiles.
  ///
  /// In en, this message translates to:
  /// **'Tip: you can also drag files anywhere onto this window.'**
  String get libTipYouCanAlsoDragFiles;

  /// No description provided for @libTipDropFilesOrWholeFolders.
  ///
  /// In en, this message translates to:
  /// **'Tip: drop files or whole folders anywhere on this window to upload them here.'**
  String get libTipDropFilesOrWholeFolders;

  /// No description provided for @libNoFavoritesYet.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet'**
  String get libNoFavoritesYet;

  /// No description provided for @libFilmstripMenu.
  ///
  /// In en, this message translates to:
  /// **'Filmstrip'**
  String get libFilmstripMenu;

  /// No description provided for @libAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get libAvailable;

  /// No description provided for @libGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get libGroup;

  /// No description provided for @libCopiedToN.
  ///
  /// In en, this message translates to:
  /// **'Copied to {folder}'**
  String libCopiedToN(Object folder);

  /// No description provided for @libMovedToN.
  ///
  /// In en, this message translates to:
  /// **'Moved to {folder}'**
  String libMovedToN(Object folder);

  /// No description provided for @libCopiedWhatTo.
  ///
  /// In en, this message translates to:
  /// **'Copied {what} to {folder}'**
  String libCopiedWhatTo(Object what, Object folder);

  /// No description provided for @libMovedWhatTo.
  ///
  /// In en, this message translates to:
  /// **'Moved {what} to {folder}'**
  String libMovedWhatTo(Object what, Object folder);

  /// No description provided for @libGroupFields.
  ///
  /// In en, this message translates to:
  /// **'{group} ({n} fields)'**
  String libGroupFields(Object group, Object n);

  /// No description provided for @libPasteHereShortcut.
  ///
  /// In en, this message translates to:
  /// **'Paste here ({shortcut})'**
  String libPasteHereShortcut(Object shortcut);

  /// No description provided for @libFlagState.
  ///
  /// In en, this message translates to:
  /// **'{label}: {state}'**
  String libFlagState(Object label, Object state);

  /// No description provided for @libFlagReady.
  ///
  /// In en, this message translates to:
  /// **'ready'**
  String get libFlagReady;

  /// No description provided for @libFlagMissing.
  ///
  /// In en, this message translates to:
  /// **'missing'**
  String get libFlagMissing;

  /// No description provided for @searchTabVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get searchTabVideo;

  /// No description provided for @searchTabImages.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get searchTabImages;

  /// No description provided for @searchTabAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get searchTabAudio;

  /// No description provided for @searchTabDocuments.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get searchTabDocuments;

  /// No description provided for @searchTabGraphics.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get searchTabGraphics;

  /// No description provided for @searchTabCaptions.
  ///
  /// In en, this message translates to:
  /// **'Captions'**
  String get searchTabCaptions;

  /// No description provided for @searchDurUnder30s.
  ///
  /// In en, this message translates to:
  /// **'Under 30 s'**
  String get searchDurUnder30s;

  /// No description provided for @searchDur30sTo2m.
  ///
  /// In en, this message translates to:
  /// **'30 s – 2 min'**
  String get searchDur30sTo2m;

  /// No description provided for @searchDur2mTo10m.
  ///
  /// In en, this message translates to:
  /// **'2 – 10 min'**
  String get searchDur2mTo10m;

  /// No description provided for @searchDur10mTo60m.
  ///
  /// In en, this message translates to:
  /// **'10 – 60 min'**
  String get searchDur10mTo60m;

  /// No description provided for @searchDurOver1h.
  ///
  /// In en, this message translates to:
  /// **'Over 1 hour'**
  String get searchDurOver1h;

  /// No description provided for @searchResSdHint.
  ///
  /// In en, this message translates to:
  /// **'below 720p'**
  String get searchResSdHint;

  /// No description provided for @searchResUhdHint.
  ///
  /// In en, this message translates to:
  /// **'2160p and above'**
  String get searchResUhdHint;

  /// No description provided for @searchLast90Days.
  ///
  /// In en, this message translates to:
  /// **'Last 90 days'**
  String get searchLast90Days;

  /// No description provided for @searchLast12Months.
  ///
  /// In en, this message translates to:
  /// **'Last 12 months'**
  String get searchLast12Months;

  /// No description provided for @searchHasProxy.
  ///
  /// In en, this message translates to:
  /// **'Has proxy'**
  String get searchHasProxy;

  /// No description provided for @searchNoProxy.
  ///
  /// In en, this message translates to:
  /// **'No proxy'**
  String get searchNoProxy;

  /// No description provided for @searchHasThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Has thumbnail'**
  String get searchHasThumbnail;

  /// No description provided for @searchNoThumbnail.
  ///
  /// In en, this message translates to:
  /// **'No thumbnail'**
  String get searchNoThumbnail;

  /// No description provided for @searchQcPassed.
  ///
  /// In en, this message translates to:
  /// **'QC passed'**
  String get searchQcPassed;

  /// No description provided for @searchQcNotPassed.
  ///
  /// In en, this message translates to:
  /// **'QC not passed'**
  String get searchQcNotPassed;

  /// No description provided for @searchCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get searchCompleted;

  /// No description provided for @searchNotCompleted.
  ///
  /// In en, this message translates to:
  /// **'Not completed'**
  String get searchNotCompleted;

  /// No description provided for @searchHours.
  ///
  /// In en, this message translates to:
  /// **'{n} h'**
  String searchHours(String n);

  /// No description provided for @searchMinutes.
  ///
  /// In en, this message translates to:
  /// **'{n} min'**
  String searchMinutes(String n);

  /// No description provided for @searchSeconds.
  ///
  /// In en, this message translates to:
  /// **'{n} s'**
  String searchSeconds(String n);

  /// No description provided for @searchOverDuration.
  ///
  /// In en, this message translates to:
  /// **'over {duration}'**
  String searchOverDuration(String duration);

  /// No description provided for @searchUnderDuration.
  ///
  /// In en, this message translates to:
  /// **'under {duration}'**
  String searchUnderDuration(String duration);

  /// No description provided for @searchFromDate.
  ///
  /// In en, this message translates to:
  /// **'from {date}'**
  String searchFromDate(String date);

  /// No description provided for @searchUntilDate.
  ///
  /// In en, this message translates to:
  /// **'until {date}'**
  String searchUntilDate(String date);

  /// No description provided for @searchChipInFolder.
  ///
  /// In en, this message translates to:
  /// **'In folder'**
  String get searchChipInFolder;

  /// No description provided for @searchChipWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get searchChipWidth;

  /// No description provided for @searchFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get searchFrameRate;

  /// No description provided for @searchChipAspect.
  ///
  /// In en, this message translates to:
  /// **'Aspect'**
  String get searchChipAspect;

  /// No description provided for @searchChipAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get searchChipAudio;

  /// No description provided for @searchChipCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get searchChipCreated;

  /// No description provided for @searchChipUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get searchChipUpdated;

  /// No description provided for @searchCreatedBy.
  ///
  /// In en, this message translates to:
  /// **'Created by'**
  String get searchCreatedBy;

  /// No description provided for @searchChipName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get searchChipName;

  /// No description provided for @searchChipMarker.
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get searchChipMarker;

  /// No description provided for @searchChipFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get searchChipFormat;

  /// No description provided for @searchChipPerson.
  ///
  /// In en, this message translates to:
  /// **'Person'**
  String get searchChipPerson;

  /// No description provided for @searchUnknownPerson.
  ///
  /// In en, this message translates to:
  /// **'Unknown person'**
  String get searchUnknownPerson;

  /// No description provided for @searchTextInPicture.
  ///
  /// In en, this message translates to:
  /// **'Text in picture'**
  String get searchTextInPicture;

  /// No description provided for @searchSpokenWords.
  ///
  /// In en, this message translates to:
  /// **'Spoken words'**
  String get searchSpokenWords;

  /// No description provided for @searchChipState.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get searchChipState;

  /// No description provided for @searchMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get searchMetadata;

  /// No description provided for @searchEverything.
  ///
  /// In en, this message translates to:
  /// **'Everything'**
  String get searchEverything;

  /// No description provided for @searchActive.
  ///
  /// In en, this message translates to:
  /// **'active'**
  String get searchActive;

  /// No description provided for @searchAddFilter.
  ///
  /// In en, this message translates to:
  /// **'Add filter'**
  String get searchAddFilter;

  /// No description provided for @searchAddedToday.
  ///
  /// In en, this message translates to:
  /// **'{count} added today'**
  String searchAddedToday(int count);

  /// No description provided for @searchAddedTodayLabel.
  ///
  /// In en, this message translates to:
  /// **'Added today'**
  String get searchAddedTodayLabel;

  /// No description provided for @searchAdvancedSearch.
  ///
  /// In en, this message translates to:
  /// **'Advanced search'**
  String get searchAdvancedSearch;

  /// No description provided for @searchAgainAt.
  ///
  /// In en, this message translates to:
  /// **'Search again at {percent}%'**
  String searchAgainAt(int percent);

  /// No description provided for @searchAllFavorites.
  ///
  /// In en, this message translates to:
  /// **'All favorites'**
  String get searchAllFavorites;

  /// No description provided for @searchAnyone.
  ///
  /// In en, this message translates to:
  /// **'Anyone'**
  String get searchAnyone;

  /// No description provided for @searchApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get searchApply;

  /// No description provided for @searchAspectRatio.
  ///
  /// In en, this message translates to:
  /// **'Aspect ratio'**
  String get searchAspectRatio;

  /// No description provided for @searchAssetName.
  ///
  /// In en, this message translates to:
  /// **'Asset name'**
  String get searchAssetName;

  /// No description provided for @searchAssets.
  ///
  /// In en, this message translates to:
  /// **'Assets'**
  String get searchAssets;

  /// No description provided for @searchAssetsContaining.
  ///
  /// In en, this message translates to:
  /// **'Assets containing “{name}”'**
  String searchAssetsContaining(String name);

  /// No description provided for @searchAudioChannels.
  ///
  /// In en, this message translates to:
  /// **'Audio channels'**
  String get searchAudioChannels;

  /// No description provided for @searchAverageMatch.
  ///
  /// In en, this message translates to:
  /// **'Average match'**
  String get searchAverageMatch;

  /// No description provided for @searchAverageSimilarity.
  ///
  /// In en, this message translates to:
  /// **'Average similarity'**
  String get searchAverageSimilarity;

  /// No description provided for @searchButton.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchButton;

  /// No description provided for @searchByType.
  ///
  /// In en, this message translates to:
  /// **'Search by type'**
  String get searchByType;

  /// No description provided for @searchCheckSpelling.
  ///
  /// In en, this message translates to:
  /// **'Check the spelling, or try a shorter word.'**
  String get searchCheckSpelling;

  /// No description provided for @searchClear.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get searchClear;

  /// No description provided for @searchClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get searchClearFilters;

  /// No description provided for @searchClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get searchClearHistory;

  /// No description provided for @searchClearRecent.
  ///
  /// In en, this message translates to:
  /// **'Clear recent searches'**
  String get searchClearRecent;

  /// No description provided for @searchClickToCompare.
  ///
  /// In en, this message translates to:
  /// **'Click to compare · double-click to open'**
  String get searchClickToCompare;

  /// No description provided for @searchClipsWithAll.
  ///
  /// In en, this message translates to:
  /// **'Clips with all of them'**
  String get searchClipsWithAll;

  /// No description provided for @searchCompareHelp.
  ///
  /// In en, this message translates to:
  /// **'Both pictures move together · Space play · ← → frame (Shift: 1 s) · [ ] previous / next match · O loop · Z zoom · click or drag a track to scrub'**
  String get searchCompareHelp;

  /// No description provided for @searchCompareTimeline.
  ///
  /// In en, this message translates to:
  /// **'Compare timeline'**
  String get searchCompareTimeline;

  /// No description provided for @searchComparingPictures.
  ///
  /// In en, this message translates to:
  /// **'Comparing pictures across the library…'**
  String get searchComparingPictures;

  /// No description provided for @searchContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue where you left off'**
  String get searchContinue;

  /// No description provided for @searchCopyTimecodes.
  ///
  /// In en, this message translates to:
  /// **'Copy timecodes'**
  String get searchCopyTimecodes;

  /// No description provided for @searchCouldNotAddMarker.
  ///
  /// In en, this message translates to:
  /// **'Could not add the marker.'**
  String get searchCouldNotAddMarker;

  /// No description provided for @searchCouldNotLoad.
  ///
  /// In en, this message translates to:
  /// **'The search results could not be loaded'**
  String get searchCouldNotLoad;

  /// No description provided for @searchCsv.
  ///
  /// In en, this message translates to:
  /// **'CSV (spreadsheet)'**
  String get searchCsv;

  /// No description provided for @searchCustomDuration.
  ///
  /// In en, this message translates to:
  /// **'Custom duration'**
  String get searchCustomDuration;

  /// No description provided for @searchCustomizeFilters.
  ///
  /// In en, this message translates to:
  /// **'Customize filters'**
  String get searchCustomizeFilters;

  /// No description provided for @searchCustomizeHint.
  ///
  /// In en, this message translates to:
  /// **'Drag a handle to reorder (or ⌥↑ / ⌥↓). The eye shows or hides a filter. Your layout is saved.'**
  String get searchCustomizeHint;

  /// No description provided for @searchDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day ago} other{{count} days ago}}'**
  String searchDaysAgo(int count);

  /// No description provided for @searchDescribeScene.
  ///
  /// In en, this message translates to:
  /// **'Describe a scene, e.g. “goal celebration at night”'**
  String get searchDescribeScene;

  /// No description provided for @searchDragOrAltArrows.
  ///
  /// In en, this message translates to:
  /// **'Drag, or ⌥↑ / ⌥↓'**
  String get searchDragOrAltArrows;

  /// No description provided for @searchDropAClip.
  ///
  /// In en, this message translates to:
  /// **'Use the paperclip in the search box to search with a clip or picture.'**
  String get searchDropAClip;

  /// No description provided for @searchDurAtLeast.
  ///
  /// In en, this message translates to:
  /// **'At least {duration}'**
  String searchDurAtLeast(String duration);

  /// No description provided for @searchDurAtMost.
  ///
  /// In en, this message translates to:
  /// **'At most {duration}'**
  String searchDurAtMost(String duration);

  /// No description provided for @searchDurBetween.
  ///
  /// In en, this message translates to:
  /// **'Between {min} and {max}'**
  String searchDurBetween(String min, String max);

  /// No description provided for @searchDurMaxBeforeMin.
  ///
  /// In en, this message translates to:
  /// **'The maximum must be longer than the minimum'**
  String get searchDurMaxBeforeMin;

  /// No description provided for @searchDurOwnRange.
  ///
  /// In en, this message translates to:
  /// **'Or set your own range'**
  String get searchDurOwnRange;

  /// No description provided for @searchDurCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get searchDurCustom;

  /// No description provided for @searchExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get searchExport;

  /// No description provided for @searchFavoritesTab.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get searchFavoritesTab;

  /// No description provided for @searchFileFormat.
  ///
  /// In en, this message translates to:
  /// **'File format'**
  String get searchFileFormat;

  /// No description provided for @searchFindByMedia.
  ///
  /// In en, this message translates to:
  /// **'Find by media'**
  String get searchFindByMedia;

  /// No description provided for @searchFindByMediaFingerprintTip.
  ///
  /// In en, this message translates to:
  /// **'Find by media: upload a clip to find assets that contain it'**
  String get searchFindByMediaFingerprintTip;

  /// No description provided for @searchFindByMediaVisualTip.
  ///
  /// In en, this message translates to:
  /// **'Find by media: upload an image or short clip to find scenes that look like it'**
  String get searchFindByMediaVisualTip;

  /// No description provided for @searchFindPerson.
  ///
  /// In en, this message translates to:
  /// **'Find a person'**
  String get searchFindPerson;

  /// No description provided for @searchFingerprintMatch.
  ///
  /// In en, this message translates to:
  /// **'Audio/video fingerprint match'**
  String get searchFingerprintMatch;

  /// No description provided for @searchFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get searchFolders;

  /// No description provided for @searchGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get searchGood;

  /// No description provided for @searchHaveAClip.
  ///
  /// In en, this message translates to:
  /// **'Have a clip? Use the paperclip in the search box to find where it is used.'**
  String get searchHaveAClip;

  /// No description provided for @searchHeroPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search names, tags, markers and metadata'**
  String get searchHeroPlaceholder;

  /// No description provided for @searchHiddenCount.
  ///
  /// In en, this message translates to:
  /// **'{count} hidden'**
  String searchHiddenCount(int count);

  /// No description provided for @searchHiddenFilters.
  ///
  /// In en, this message translates to:
  /// **'Hidden filters'**
  String get searchHiddenFilters;

  /// No description provided for @searchHideFilter.
  ///
  /// In en, this message translates to:
  /// **'Hide this filter'**
  String get searchHideFilter;

  /// No description provided for @searchHideFilterNamed.
  ///
  /// In en, this message translates to:
  /// **'Hide {name}'**
  String searchHideFilterNamed(String name);

  /// No description provided for @searchHomeAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced search'**
  String get searchHomeAdvanced;

  /// No description provided for @searchHomeAdvancedHint.
  ///
  /// In en, this message translates to:
  /// **'Opens straight on the search page: filters beside the results, everything listed newest first until you narrow it.'**
  String get searchHomeAdvancedHint;

  /// No description provided for @searchHomeClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get searchHomeClassic;

  /// No description provided for @searchHomeClassicHint.
  ///
  /// In en, this message translates to:
  /// **'A large search box with advanced search, then your folders and saved searches, recent work and new arrivals.'**
  String get searchHomeClassicHint;

  /// No description provided for @searchHomeDesk.
  ///
  /// In en, this message translates to:
  /// **'Desk'**
  String get searchHomeDesk;

  /// No description provided for @searchHomeDeskHint.
  ///
  /// In en, this message translates to:
  /// **'Three panes like a desktop app: shortcuts and searches, the latest media, and your recent assets.'**
  String get searchHomeDeskHint;

  /// No description provided for @searchHomeFocus.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get searchHomeFocus;

  /// No description provided for @searchHomeFocusHint.
  ///
  /// In en, this message translates to:
  /// **'A large search box first, with recent and saved searches under it. Clean and quiet.'**
  String get searchHomeFocusHint;

  /// No description provided for @searchHomeNewsroom.
  ///
  /// In en, this message translates to:
  /// **'Newsroom'**
  String get searchHomeNewsroom;

  /// No description provided for @searchHomeNewsroomHint.
  ///
  /// In en, this message translates to:
  /// **'Today\'s numbers and a dense list of the latest ingest, like a rundown.'**
  String get searchHomeNewsroomHint;

  /// No description provided for @searchHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String searchHoursAgo(int count);

  /// No description provided for @searchInFolder.
  ///
  /// In en, this message translates to:
  /// **'in {folder}'**
  String searchInFolder(String folder);

  /// No description provided for @searchInSync.
  ///
  /// In en, this message translates to:
  /// **'in sync'**
  String get searchInSync;

  /// No description provided for @searchInTheLibrary.
  ///
  /// In en, this message translates to:
  /// **'In the library'**
  String get searchInTheLibrary;

  /// No description provided for @searchJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get searchJustNow;

  /// No description provided for @searchKeepWorking.
  ///
  /// In en, this message translates to:
  /// **'You can keep working; the results stay here.'**
  String get searchKeepWorking;

  /// No description provided for @searchLastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated'**
  String get searchLastUpdated;

  /// No description provided for @searchLatestInLibrary.
  ///
  /// In en, this message translates to:
  /// **'Latest in the library'**
  String get searchLatestInLibrary;

  /// No description provided for @searchLatestIngest.
  ///
  /// In en, this message translates to:
  /// **'Latest ingest · last 7 days'**
  String get searchLatestIngest;

  /// No description provided for @searchLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get searchLibrary;

  /// No description provided for @searchLibraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'The library is empty'**
  String get searchLibraryEmpty;

  /// No description provided for @searchLibraryEmptyText.
  ///
  /// In en, this message translates to:
  /// **'Upload video, photos, audio or documents, or drop files anywhere on this page.'**
  String get searchLibraryEmptyText;

  /// No description provided for @searchLibraryInOut.
  ///
  /// In en, this message translates to:
  /// **'Library in → out'**
  String get searchLibraryInOut;

  /// No description provided for @searchLibraryPosition.
  ///
  /// In en, this message translates to:
  /// **'Library position'**
  String get searchLibraryPosition;

  /// No description provided for @searchListeningLooking.
  ///
  /// In en, this message translates to:
  /// **'Listening and looking across the library…'**
  String get searchListeningLooking;

  /// No description provided for @searchLoadingMetadata.
  ///
  /// In en, this message translates to:
  /// **'Loading metadata fields…'**
  String get searchLoadingMetadata;

  /// No description provided for @searchLoadingPeople.
  ///
  /// In en, this message translates to:
  /// **'Loading people…'**
  String get searchLoadingPeople;

  /// No description provided for @searchLogMatch.
  ///
  /// In en, this message translates to:
  /// **'Log match'**
  String get searchLogMatch;

  /// No description provided for @searchLogMatchTip.
  ///
  /// In en, this message translates to:
  /// **'Log the match as a trim on the asset'**
  String get searchLogMatchTip;

  /// No description provided for @searchLoop.
  ///
  /// In en, this message translates to:
  /// **'Loop'**
  String get searchLoop;

  /// No description provided for @searchLoopTip.
  ///
  /// In en, this message translates to:
  /// **'Loop the match (O)'**
  String get searchLoopTip;

  /// No description provided for @searchLowerMinimum.
  ///
  /// In en, this message translates to:
  /// **'Lower the minimum match, or try a longer clip.'**
  String get searchLowerMinimum;

  /// No description provided for @searchMarkerOrTrimName.
  ///
  /// In en, this message translates to:
  /// **'Marker / trim name'**
  String get searchMarkerOrTrimName;

  /// No description provided for @searchMatch.
  ///
  /// In en, this message translates to:
  /// **'Match'**
  String get searchMatch;

  /// No description provided for @searchMatchIOfN.
  ///
  /// In en, this message translates to:
  /// **'Match {index} of {count}'**
  String searchMatchIOfN(int index, int count);

  /// No description provided for @searchMatchLogged.
  ///
  /// In en, this message translates to:
  /// **'Match logged on “{name}”'**
  String searchMatchLogged(String name);

  /// No description provided for @searchMatchMarkName.
  ///
  /// In en, this message translates to:
  /// **'Match: {source}'**
  String searchMatchMarkName(String source);

  /// No description provided for @searchMatchPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}% match'**
  String searchMatchPercent(int percent);

  /// No description provided for @searchMatchedTime.
  ///
  /// In en, this message translates to:
  /// **'Matched time'**
  String get searchMatchedTime;

  /// No description provided for @searchMatches.
  ///
  /// In en, this message translates to:
  /// **'Matches'**
  String get searchMatches;

  /// No description provided for @searchMatchesInAsset.
  ///
  /// In en, this message translates to:
  /// **'Matches in this asset'**
  String get searchMatchesInAsset;

  /// No description provided for @searchMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get searchMax;

  /// No description provided for @searchMediaSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'The media search failed'**
  String get searchMediaSearchFailed;

  /// No description provided for @searchMediaType.
  ///
  /// In en, this message translates to:
  /// **'Media type'**
  String get searchMediaType;

  /// No description provided for @searchMetadataFailed.
  ///
  /// In en, this message translates to:
  /// **'The metadata fields could not be loaded: {reason}'**
  String searchMetadataFailed(String reason);

  /// No description provided for @searchMin.
  ///
  /// In en, this message translates to:
  /// **'Min'**
  String get searchMin;

  /// No description provided for @searchMinimumMatch.
  ///
  /// In en, this message translates to:
  /// **'Minimum match'**
  String get searchMinimumMatch;

  /// No description provided for @searchMinimumWidth.
  ///
  /// In en, this message translates to:
  /// **'Minimum width'**
  String get searchMinimumWidth;

  /// No description provided for @searchMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute ago} other{{count} minutes ago}}'**
  String searchMinutesAgo(int count);

  /// No description provided for @searchMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get searchMoveDown;

  /// No description provided for @searchMoveToTop.
  ///
  /// In en, this message translates to:
  /// **'Move to top'**
  String get searchMoveToTop;

  /// No description provided for @searchMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get searchMoveUp;

  /// No description provided for @searchNAssets.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 asset} other{{count} assets}}'**
  String searchNAssets(int count);

  /// No description provided for @searchNMatches.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 match} other{{count} matches}}'**
  String searchNMatches(int count);

  /// No description provided for @searchNameDescriptionFormat.
  ///
  /// In en, this message translates to:
  /// **'Name, description & format'**
  String get searchNameDescriptionFormat;

  /// No description provided for @searchNeedsAttention.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get searchNeedsAttention;

  /// No description provided for @searchNewArrivals.
  ///
  /// In en, this message translates to:
  /// **'New arrivals'**
  String get searchNewArrivals;

  /// No description provided for @searchNewSearch.
  ///
  /// In en, this message translates to:
  /// **'New search'**
  String get searchNewSearch;

  /// No description provided for @searchNextFrameTip.
  ///
  /// In en, this message translates to:
  /// **'Next frame (→)'**
  String get searchNextFrameTip;

  /// No description provided for @searchNextMatchTip.
  ///
  /// In en, this message translates to:
  /// **'Next match (])'**
  String get searchNextMatchTip;

  /// No description provided for @searchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches in the library'**
  String get searchNoMatches;

  /// No description provided for @searchNoMetadataYet.
  ///
  /// In en, this message translates to:
  /// **'This project has no metadata fields yet. When an administrator adds metadata groups (Manage → Metadata), each group appears here as a filter.'**
  String get searchNoMetadataYet;

  /// No description provided for @searchNoTypeYet.
  ///
  /// In en, this message translates to:
  /// **'No {type} yet.'**
  String searchNoTypeYet(String type);

  /// No description provided for @searchNobodyRecognised.
  ///
  /// In en, this message translates to:
  /// **'Nobody recognised yet. Analyse clips from their People tab.'**
  String get searchNobodyRecognised;

  /// No description provided for @searchNothingHereYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
  String get searchNothingHereYet;

  /// No description provided for @searchNothingIngested.
  ///
  /// In en, this message translates to:
  /// **'Nothing was ingested in the last 7 days.'**
  String get searchNothingIngested;

  /// No description provided for @searchNothingMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches this search'**
  String get searchNothingMatches;

  /// No description provided for @searchNothingSearchedYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing searched yet'**
  String get searchNothingSearchedYet;

  /// No description provided for @searchOffset.
  ///
  /// In en, this message translates to:
  /// **'Offset'**
  String get searchOffset;

  /// No description provided for @searchOmniboxPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search video, photos, audio, markers'**
  String get searchOmniboxPlaceholder;

  /// No description provided for @searchOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get searchOpen;

  /// No description provided for @searchOpenAsSearch.
  ///
  /// In en, this message translates to:
  /// **'Open as search'**
  String get searchOpenAsSearch;

  /// No description provided for @searchOpenAtMoment.
  ///
  /// In en, this message translates to:
  /// **'Open the asset at this moment'**
  String get searchOpenAtMoment;

  /// No description provided for @searchOpenLibrary.
  ///
  /// In en, this message translates to:
  /// **'Open library'**
  String get searchOpenLibrary;

  /// No description provided for @searchOpenedHint.
  ///
  /// In en, this message translates to:
  /// **'Assets you open appear here.'**
  String get searchOpenedHint;

  /// No description provided for @searchOpenedWhen.
  ///
  /// In en, this message translates to:
  /// **'Opened {when}'**
  String searchOpenedWhen(String when);

  /// No description provided for @searchPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get searchPause;

  /// No description provided for @searchPauseBothTip.
  ///
  /// In en, this message translates to:
  /// **'Pause both (Space)'**
  String get searchPauseBothTip;

  /// No description provided for @searchPeopleOnScreen.
  ///
  /// In en, this message translates to:
  /// **'People on screen'**
  String get searchPeopleOnScreen;

  /// No description provided for @searchPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get searchPhotos;

  /// No description provided for @searchPhotosToday.
  ///
  /// In en, this message translates to:
  /// **'Photos today'**
  String get searchPhotosToday;

  /// No description provided for @searchPinAFolder.
  ///
  /// In en, this message translates to:
  /// **'Pin a folder'**
  String get searchPinAFolder;

  /// No description provided for @searchPinFolder.
  ///
  /// In en, this message translates to:
  /// **'Pin folder'**
  String get searchPinFolder;

  /// No description provided for @searchPinFolderTitle.
  ///
  /// In en, this message translates to:
  /// **'Pin a folder to the start page'**
  String get searchPinFolderTitle;

  /// No description provided for @searchPinFoldersHint.
  ///
  /// In en, this message translates to:
  /// **'Pin the folders you use most to keep them first: use the pin, or right-click any folder in the Library.'**
  String get searchPinFoldersHint;

  /// No description provided for @searchPinToStart.
  ///
  /// In en, this message translates to:
  /// **'Pin to the start page'**
  String get searchPinToStart;

  /// No description provided for @searchPlayBoth.
  ///
  /// In en, this message translates to:
  /// **'Play both'**
  String get searchPlayBoth;

  /// No description provided for @searchPlayBothTip.
  ///
  /// In en, this message translates to:
  /// **'Play both from the match (Space)'**
  String get searchPlayBothTip;

  /// No description provided for @searchPrevFrameTip.
  ///
  /// In en, this message translates to:
  /// **'Previous frame (←)'**
  String get searchPrevFrameTip;

  /// No description provided for @searchPrevMatchTip.
  ///
  /// In en, this message translates to:
  /// **'Previous match ([)'**
  String get searchPrevMatchTip;

  /// No description provided for @searchRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get searchRecent;

  /// No description provided for @searchRecentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get searchRecentSearches;

  /// No description provided for @searchRecentlyOpened.
  ///
  /// In en, this message translates to:
  /// **'Recently opened'**
  String get searchRecentlyOpened;

  /// No description provided for @searchRemoveAFilter.
  ///
  /// In en, this message translates to:
  /// **'Remove a filter or two — every filter must match.'**
  String get searchRemoveAFilter;

  /// No description provided for @searchRemoveFilterNamed.
  ///
  /// In en, this message translates to:
  /// **'Remove filter {name}'**
  String searchRemoveFilterNamed(String name);

  /// No description provided for @searchRemoveRecent.
  ///
  /// In en, this message translates to:
  /// **'Remove “{search}” from recent searches'**
  String searchRemoveRecent(String search);

  /// No description provided for @searchReorderFiltersTip.
  ///
  /// In en, this message translates to:
  /// **'Reorder, hide or show filters'**
  String get searchReorderFiltersTip;

  /// No description provided for @searchResetLayout.
  ///
  /// In en, this message translates to:
  /// **'Reset layout'**
  String get searchResetLayout;

  /// No description provided for @searchSaidInClip.
  ///
  /// In en, this message translates to:
  /// **'Said in the clip'**
  String get searchSaidInClip;

  /// No description provided for @searchSaidInClipExample.
  ///
  /// In en, this message translates to:
  /// **'e.g. welcome back, city hall'**
  String get searchSaidInClipExample;

  /// No description provided for @searchSaveFromResults.
  ///
  /// In en, this message translates to:
  /// **'Save a search from the results to keep it here.'**
  String get searchSaveFromResults;

  /// No description provided for @searchSaveSearch.
  ///
  /// In en, this message translates to:
  /// **'Save search'**
  String get searchSaveSearch;

  /// No description provided for @searchSaveSearchExample.
  ///
  /// In en, this message translates to:
  /// **'e.g. UHD drone shots this month'**
  String get searchSaveSearchExample;

  /// No description provided for @searchSaved.
  ///
  /// In en, this message translates to:
  /// **'Search saved.'**
  String get searchSaved;

  /// No description provided for @searchSavedHint.
  ///
  /// In en, this message translates to:
  /// **'Run a search and choose Save search above the results. It then waits here, one click away.'**
  String get searchSavedHint;

  /// No description provided for @searchSavedSearches.
  ///
  /// In en, this message translates to:
  /// **'Saved searches'**
  String get searchSavedSearches;

  /// No description provided for @searchSavedText.
  ///
  /// In en, this message translates to:
  /// **'Find it on the start page and in the search box.'**
  String get searchSavedText;

  /// No description provided for @searchScenesLike.
  ///
  /// In en, this message translates to:
  /// **'Scenes that look like “{name}”'**
  String searchScenesLike(String name);

  /// No description provided for @searchScopeTip.
  ///
  /// In en, this message translates to:
  /// **'Searching this folder — click to search everywhere'**
  String get searchScopeTip;

  /// No description provided for @searchSearchedWith.
  ///
  /// In en, this message translates to:
  /// **'Searched with'**
  String get searchSearchedWith;

  /// No description provided for @searchSearchingProject.
  ///
  /// In en, this message translates to:
  /// **'Searching {project}'**
  String searchSearchingProject(String project);

  /// No description provided for @searchSectionOptions.
  ///
  /// In en, this message translates to:
  /// **'{name} options'**
  String searchSectionOptions(String name);

  /// No description provided for @searchSeeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get searchSeeAll;

  /// No description provided for @searchSeeAllType.
  ///
  /// In en, this message translates to:
  /// **'See all {type}'**
  String searchSeeAllType(String type);

  /// No description provided for @searchShowAllN.
  ///
  /// In en, this message translates to:
  /// **'Show all {count}'**
  String searchShowAllN(int count);

  /// No description provided for @searchShowFewer.
  ///
  /// In en, this message translates to:
  /// **'Show fewer'**
  String get searchShowFewer;

  /// No description provided for @searchShowFilter.
  ///
  /// In en, this message translates to:
  /// **'Show {name}'**
  String searchShowFilter(String name);

  /// No description provided for @searchShowInFolder.
  ///
  /// In en, this message translates to:
  /// **'Show in folder'**
  String get searchShowInFolder;

  /// No description provided for @searchSimilarity.
  ///
  /// In en, this message translates to:
  /// **'Similarity'**
  String get searchSimilarity;

  /// No description provided for @searchSort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get searchSort;

  /// No description provided for @searchSortBestMatch.
  ///
  /// In en, this message translates to:
  /// **'Best match'**
  String get searchSortBestMatch;

  /// No description provided for @searchSortLargest.
  ///
  /// In en, this message translates to:
  /// **'Largest file first'**
  String get searchSortLargest;

  /// No description provided for @searchSortLongest.
  ///
  /// In en, this message translates to:
  /// **'Longest first'**
  String get searchSortLongest;

  /// No description provided for @searchSortNameAz.
  ///
  /// In en, this message translates to:
  /// **'Name A–Z'**
  String get searchSortNameAz;

  /// No description provided for @searchSortNameZa.
  ///
  /// In en, this message translates to:
  /// **'Name Z–A'**
  String get searchSortNameZa;

  /// No description provided for @searchSortNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get searchSortNewest;

  /// No description provided for @searchSortOldest.
  ///
  /// In en, this message translates to:
  /// **'Oldest first'**
  String get searchSortOldest;

  /// No description provided for @searchSortShortest.
  ///
  /// In en, this message translates to:
  /// **'Shortest first'**
  String get searchSortShortest;

  /// No description provided for @searchSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get searchSource;

  /// No description provided for @searchSourceIn.
  ///
  /// In en, this message translates to:
  /// **'Source in'**
  String get searchSourceIn;

  /// No description provided for @searchSourcePosition.
  ///
  /// In en, this message translates to:
  /// **'Source position'**
  String get searchSourcePosition;

  /// No description provided for @searchSourceWord.
  ///
  /// In en, this message translates to:
  /// **'source'**
  String get searchSourceWord;

  /// No description provided for @searchStarHint.
  ///
  /// In en, this message translates to:
  /// **'Star an asset (press S, or use its menu) to keep it here.'**
  String get searchStarHint;

  /// No description provided for @searchStarred.
  ///
  /// In en, this message translates to:
  /// **'Starred'**
  String get searchStarred;

  /// No description provided for @searchStartPageLayout.
  ///
  /// In en, this message translates to:
  /// **'Start page layout'**
  String get searchStartPageLayout;

  /// No description provided for @searchStartTyping.
  ///
  /// In en, this message translates to:
  /// **'Start typing'**
  String get searchStartTyping;

  /// No description provided for @searchStartTypingText.
  ///
  /// In en, this message translates to:
  /// **'Type in the search box above, pick a media type, or add filters. Press / from anywhere to start typing.'**
  String get searchStartTypingText;

  /// No description provided for @searchStrong.
  ///
  /// In en, this message translates to:
  /// **'Strong'**
  String get searchStrong;

  /// No description provided for @searchStrongMatches.
  ///
  /// In en, this message translates to:
  /// **'Strong matches'**
  String get searchStrongMatches;

  /// No description provided for @searchTagsAndMarkers.
  ///
  /// In en, this message translates to:
  /// **'Tags & markers'**
  String get searchTagsAndMarkers;

  /// No description provided for @searchTextMatchesNamesTip.
  ///
  /// In en, this message translates to:
  /// **'With filters active, the search text is matched against asset names. Use tag:, marker: or desc: to search other fields, or remove the filters to search everything.'**
  String get searchTextMatchesNamesTip;

  /// No description provided for @searchTheMediaLibrary.
  ///
  /// In en, this message translates to:
  /// **'Search the media library'**
  String get searchTheMediaLibrary;

  /// No description provided for @searchThisFolder.
  ///
  /// In en, this message translates to:
  /// **'This folder'**
  String get searchThisFolder;

  /// No description provided for @searchTimecodesCopied.
  ///
  /// In en, this message translates to:
  /// **'Timecodes copied'**
  String get searchTimecodesCopied;

  /// No description provided for @searchTodaysDesk.
  ///
  /// In en, this message translates to:
  /// **'Today\'s desk'**
  String get searchTodaysDesk;

  /// No description provided for @searchTryAnotherPicture.
  ///
  /// In en, this message translates to:
  /// **'Try another picture or a clearer frame.'**
  String get searchTryAnotherPicture;

  /// No description provided for @searchUnitH.
  ///
  /// In en, this message translates to:
  /// **'h'**
  String get searchUnitH;

  /// No description provided for @searchUnitHours.
  ///
  /// In en, this message translates to:
  /// **'hours'**
  String get searchUnitHours;

  /// No description provided for @searchUnitMin.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get searchUnitMin;

  /// No description provided for @searchUnitMinutes.
  ///
  /// In en, this message translates to:
  /// **'minutes'**
  String get searchUnitMinutes;

  /// No description provided for @searchUnitS.
  ///
  /// In en, this message translates to:
  /// **'s'**
  String get searchUnitS;

  /// No description provided for @searchUnitSeconds.
  ///
  /// In en, this message translates to:
  /// **'seconds'**
  String get searchUnitSeconds;

  /// No description provided for @searchUnpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get searchUnpin;

  /// No description provided for @searchUploadFiles.
  ///
  /// In en, this message translates to:
  /// **'Upload files'**
  String get searchUploadFiles;

  /// No description provided for @searchUploadingClip.
  ///
  /// In en, this message translates to:
  /// **'Uploading the clip…'**
  String get searchUploadingClip;

  /// No description provided for @searchUserName.
  ///
  /// In en, this message translates to:
  /// **'User name'**
  String get searchUserName;

  /// No description provided for @searchVideoToday.
  ///
  /// In en, this message translates to:
  /// **'Video today'**
  String get searchVideoToday;

  /// No description provided for @searchVideoWithoutProxy.
  ///
  /// In en, this message translates to:
  /// **'Video without a proxy'**
  String get searchVideoWithoutProxy;

  /// No description provided for @searchVisualOnTip.
  ///
  /// In en, this message translates to:
  /// **'Visual search is on: describe what is in the picture'**
  String get searchVisualOnTip;

  /// No description provided for @searchVisualSimilarity.
  ///
  /// In en, this message translates to:
  /// **'Visual similarity (vector search)'**
  String get searchVisualSimilarity;

  /// No description provided for @searchVisualTip.
  ///
  /// In en, this message translates to:
  /// **'Visual search: find scenes by describing them'**
  String get searchVisualTip;

  /// No description provided for @searchWeak.
  ///
  /// In en, this message translates to:
  /// **'Weak'**
  String get searchWeak;

  /// No description provided for @searchWhatLookingFor.
  ///
  /// In en, this message translates to:
  /// **'What are you looking for?'**
  String get searchWhatLookingFor;

  /// No description provided for @searchWordsOnScreen.
  ///
  /// In en, this message translates to:
  /// **'Words on screen'**
  String get searchWordsOnScreen;

  /// No description provided for @searchWordsOnScreenExample.
  ///
  /// In en, this message translates to:
  /// **'e.g. breaking, platform 9'**
  String get searchWordsOnScreenExample;

  /// No description provided for @searchYourSearchesHere.
  ///
  /// In en, this message translates to:
  /// **'Your searches appear here.'**
  String get searchYourSearchesHere;

  /// No description provided for @searchZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get searchZoom;

  /// No description provided for @searchZoomOutTip.
  ///
  /// In en, this message translates to:
  /// **'Show the whole clip (Z)'**
  String get searchZoomOutTip;

  /// No description provided for @searchZoomTip.
  ///
  /// In en, this message translates to:
  /// **'Zoom the library track to the match (Z)'**
  String get searchZoomTip;

  /// No description provided for @pgLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get pgLoading;

  /// No description provided for @pgNotPermitted.
  ///
  /// In en, this message translates to:
  /// **'Not permitted'**
  String get pgNotPermitted;

  /// No description provided for @pgNotPermittedBody.
  ///
  /// In en, this message translates to:
  /// **'Your account cannot view {what}. Ask an administrator for the required permission.'**
  String pgNotPermittedBody(Object what);

  /// No description provided for @pgCouldNotLoad.
  ///
  /// In en, this message translates to:
  /// **'Could not load {what}'**
  String pgCouldNotLoad(Object what);

  /// No description provided for @pgGridFilterRows.
  ///
  /// In en, this message translates to:
  /// **'Filter rows'**
  String get pgGridFilterRows;

  /// No description provided for @pgGridRowCount.
  ///
  /// In en, this message translates to:
  /// **'{n} rows'**
  String pgGridRowCount(Object n);

  /// No description provided for @pgGridRowsOf.
  ///
  /// In en, this message translates to:
  /// **'{shown} of {total}'**
  String pgGridRowsOf(Object shown, Object total);

  /// No description provided for @pgGridSelected.
  ///
  /// In en, this message translates to:
  /// **'{n} selected'**
  String pgGridSelected(Object n);

  /// No description provided for @pgGridColumns.
  ///
  /// In en, this message translates to:
  /// **'Columns'**
  String get pgGridColumns;

  /// No description provided for @pgGridColumnsTip.
  ///
  /// In en, this message translates to:
  /// **'Show, hide and order columns'**
  String get pgGridColumnsTip;

  /// No description provided for @pgGridCsv.
  ///
  /// In en, this message translates to:
  /// **'CSV'**
  String get pgGridCsv;

  /// No description provided for @pgGridCsvTip.
  ///
  /// In en, this message translates to:
  /// **'Export the visible columns as CSV'**
  String get pgGridCsvTip;

  /// No description provided for @pgGridNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to show'**
  String get pgGridNothing;

  /// No description provided for @pgGridSortAsc.
  ///
  /// In en, this message translates to:
  /// **'Sort ascending'**
  String get pgGridSortAsc;

  /// No description provided for @pgGridSortDesc.
  ///
  /// In en, this message translates to:
  /// **'Sort descending'**
  String get pgGridSortDesc;

  /// No description provided for @pgGridClearSort.
  ///
  /// In en, this message translates to:
  /// **'Clear sort'**
  String get pgGridClearSort;

  /// No description provided for @pgGridMoveLeft.
  ///
  /// In en, this message translates to:
  /// **'Move left'**
  String get pgGridMoveLeft;

  /// No description provided for @pgGridMoveRight.
  ///
  /// In en, this message translates to:
  /// **'Move right'**
  String get pgGridMoveRight;

  /// No description provided for @pgGridHide.
  ///
  /// In en, this message translates to:
  /// **'Hide {column}'**
  String pgGridHide(Object column);

  /// No description provided for @pgGridShowColumns.
  ///
  /// In en, this message translates to:
  /// **'Show columns'**
  String get pgGridShowColumns;

  /// No description provided for @pgGridArrange.
  ///
  /// In en, this message translates to:
  /// **'Arrange columns'**
  String get pgGridArrange;

  /// No description provided for @pgGridReset.
  ///
  /// In en, this message translates to:
  /// **'Reset columns'**
  String get pgGridReset;

  /// No description provided for @pgGridExport.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get pgGridExport;

  /// No description provided for @pgGridCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get pgGridCopy;

  /// No description provided for @pgGridCopyCell.
  ///
  /// In en, this message translates to:
  /// **'Copy cell'**
  String get pgGridCopyCell;

  /// No description provided for @pgGridCopyRow.
  ///
  /// In en, this message translates to:
  /// **'Copy row'**
  String get pgGridCopyRow;

  /// No description provided for @pgGridCopyRows.
  ///
  /// In en, this message translates to:
  /// **'Copy {n} rows'**
  String pgGridCopyRows(Object n);

  /// No description provided for @pgGridTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get pgGridTable;

  /// No description provided for @pgGridResetDefault.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get pgGridResetDefault;

  /// No description provided for @pgGridDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get pgGridDone;

  /// No description provided for @pgGridHeaderTip.
  ///
  /// In en, this message translates to:
  /// **'Click to sort · right-click for columns'**
  String get pgGridHeaderTip;

  /// No description provided for @pgTypeToConfirm.
  ///
  /// In en, this message translates to:
  /// **'Type {word} to confirm'**
  String pgTypeToConfirm(Object word);

  /// No description provided for @pgUploadTitle.
  ///
  /// In en, this message translates to:
  /// **'Upload files'**
  String get pgUploadTitle;

  /// No description provided for @pgUploadDestination.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get pgUploadDestination;

  /// No description provided for @pgUploadDrop.
  ///
  /// In en, this message translates to:
  /// **'Drop files or folders here'**
  String get pgUploadDrop;

  /// No description provided for @pgUploadReading.
  ///
  /// In en, this message translates to:
  /// **'Reading folder…'**
  String get pgUploadReading;

  /// No description provided for @pgUploadChooseFiles.
  ///
  /// In en, this message translates to:
  /// **'Choose files'**
  String get pgUploadChooseFiles;

  /// No description provided for @pgUploadChooseFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get pgUploadChooseFolder;

  /// No description provided for @pgUploadHint.
  ///
  /// In en, this message translates to:
  /// **'Video, photos, audio, documents and caption files · resumable 10 MB chunks'**
  String get pgUploadHint;

  /// No description provided for @pgUploadKeepStructure.
  ///
  /// In en, this message translates to:
  /// **'Keep the folder structure ({m} folders)'**
  String pgUploadKeepStructure(Object m);

  /// No description provided for @pgUploadReused.
  ///
  /// In en, this message translates to:
  /// **'Existing folders with the same name are reused'**
  String get pgUploadReused;

  /// No description provided for @pgUploadAllInto.
  ///
  /// In en, this message translates to:
  /// **'All files go into {folder}'**
  String pgUploadAllInto(Object folder);

  /// No description provided for @pgUploadTheDestination.
  ///
  /// In en, this message translates to:
  /// **'the destination'**
  String get pgUploadTheDestination;

  /// No description provided for @pgUploadFilesCount.
  ///
  /// In en, this message translates to:
  /// **'{n} files'**
  String pgUploadFilesCount(Object n);

  /// No description provided for @pgUploadRemoveFolder.
  ///
  /// In en, this message translates to:
  /// **'Remove folder {name}'**
  String pgUploadRemoveFolder(Object name);

  /// No description provided for @pgUploadRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String pgUploadRemove(Object name);

  /// No description provided for @pgUploadMore.
  ///
  /// In en, this message translates to:
  /// **'… and {n} more files'**
  String pgUploadMore(Object n);

  /// No description provided for @pgUploadSummaryFolders.
  ///
  /// In en, this message translates to:
  /// **'{n} files in {m} folders · {size}'**
  String pgUploadSummaryFolders(Object n, Object m, Object size);

  /// No description provided for @pgUploadSummary.
  ///
  /// In en, this message translates to:
  /// **'{n} files · {size}'**
  String pgUploadSummary(Object n, Object size);

  /// No description provided for @pgUploadNoFiles.
  ///
  /// In en, this message translates to:
  /// **'No files chosen'**
  String get pgUploadNoFiles;

  /// No description provided for @pgUploadTo.
  ///
  /// In en, this message translates to:
  /// **'to'**
  String get pgUploadTo;

  /// No description provided for @pgUploadStart.
  ///
  /// In en, this message translates to:
  /// **'Start upload'**
  String get pgUploadStart;

  /// No description provided for @pgUploadChooseDestination.
  ///
  /// In en, this message translates to:
  /// **'Choose a destination folder'**
  String get pgUploadChooseDestination;

  /// No description provided for @pgUploadAddFirst.
  ///
  /// In en, this message translates to:
  /// **'Add files first'**
  String get pgUploadAddFirst;

  /// No description provided for @pgUploadCreatingFolders.
  ///
  /// In en, this message translates to:
  /// **'Creating folders…'**
  String get pgUploadCreatingFolders;

  /// No description provided for @pgUploadCreatingFoldersN.
  ///
  /// In en, this message translates to:
  /// **'Creating folders {done} / {all}'**
  String pgUploadCreatingFoldersN(Object done, Object all);

  /// No description provided for @pgUploadStarted.
  ///
  /// In en, this message translates to:
  /// **'Uploading {n} files'**
  String pgUploadStarted(Object n);

  /// No description provided for @pgUploadStartedTo.
  ///
  /// In en, this message translates to:
  /// **'to {folder}'**
  String pgUploadStartedTo(Object folder);

  /// No description provided for @pgUploadStartedToFolders.
  ///
  /// In en, this message translates to:
  /// **'to {folder}, in {m} folders'**
  String pgUploadStartedToFolders(Object folder, Object m);

  /// No description provided for @pgUploadShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get pgUploadShow;

  /// No description provided for @pgUploadNotStarted.
  ///
  /// In en, this message translates to:
  /// **'Upload not started'**
  String get pgUploadNotStarted;

  /// No description provided for @pgUpWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting…'**
  String get pgUpWaiting;

  /// No description provided for @pgUpPreparing.
  ///
  /// In en, this message translates to:
  /// **'Checking for duplicates…'**
  String get pgUpPreparing;

  /// No description provided for @pgUpPercentLeft.
  ///
  /// In en, this message translates to:
  /// **'{p}% · {left} left'**
  String pgUpPercentLeft(Object p, Object left);

  /// No description provided for @pgUpPausedAt.
  ///
  /// In en, this message translates to:
  /// **'Paused at {p}%'**
  String pgUpPausedAt(Object p);

  /// No description provided for @pgUpUploaded.
  ///
  /// In en, this message translates to:
  /// **'Uploaded'**
  String get pgUpUploaded;

  /// No description provided for @pgUpFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pgUpFailed;

  /// No description provided for @pgUpCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get pgUpCancelled;

  /// No description provided for @pgUpCheckingFile.
  ///
  /// In en, this message translates to:
  /// **'Checking file…'**
  String get pgUpCheckingFile;

  /// No description provided for @pgUpUploadingOne.
  ///
  /// In en, this message translates to:
  /// **'Uploading 1 file'**
  String get pgUpUploadingOne;

  /// No description provided for @pgUpUploadingN.
  ///
  /// In en, this message translates to:
  /// **'Uploading {n} files'**
  String pgUpUploadingN(Object n);

  /// No description provided for @pgUpFailedOne.
  ///
  /// In en, this message translates to:
  /// **'1 upload failed'**
  String get pgUpFailedOne;

  /// No description provided for @pgUpFailedN.
  ///
  /// In en, this message translates to:
  /// **'{n} uploads failed'**
  String pgUpFailedN(Object n);

  /// No description provided for @pgUpCompleteOne.
  ///
  /// In en, this message translates to:
  /// **'1 upload complete'**
  String get pgUpCompleteOne;

  /// No description provided for @pgUpCompleteN.
  ///
  /// In en, this message translates to:
  /// **'{n} uploads complete'**
  String pgUpCompleteN(Object n);

  /// No description provided for @pgUpShowList.
  ///
  /// In en, this message translates to:
  /// **'Show the uploads'**
  String get pgUpShowList;

  /// No description provided for @pgUpHideList.
  ///
  /// In en, this message translates to:
  /// **'Hide the list'**
  String get pgUpHideList;

  /// No description provided for @pgUpHideContinue.
  ///
  /// In en, this message translates to:
  /// **'Hide (uploads continue)'**
  String get pgUpHideContinue;

  /// No description provided for @pgUpClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get pgUpClose;

  /// No description provided for @pgUpViewAll.
  ///
  /// In en, this message translates to:
  /// **'View all uploads'**
  String get pgUpViewAll;

  /// No description provided for @pgUpClearFinished.
  ///
  /// In en, this message translates to:
  /// **'Clear finished'**
  String get pgUpClearFinished;

  /// No description provided for @pgUpPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pgUpPause;

  /// No description provided for @pgUpResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get pgUpResume;

  /// No description provided for @pgUpRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get pgUpRetry;

  /// No description provided for @pgUpCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get pgUpCancel;

  /// No description provided for @pgUpRemoveFromList.
  ///
  /// In en, this message translates to:
  /// **'Remove from the list'**
  String get pgUpRemoveFromList;

  /// No description provided for @pgUpOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open {folder}'**
  String pgUpOpenFolder(Object folder);

  /// No description provided for @pgUpHereOne.
  ///
  /// In en, this message translates to:
  /// **'Uploading 1 file here'**
  String get pgUpHereOne;

  /// No description provided for @pgUpHereN.
  ///
  /// In en, this message translates to:
  /// **'Uploading {n} files here'**
  String pgUpHereN(Object n);

  /// No description provided for @pgUpAll.
  ///
  /// In en, this message translates to:
  /// **'All uploads'**
  String get pgUpAll;

  /// No description provided for @pgUpShowFewer.
  ///
  /// In en, this message translates to:
  /// **'Show fewer'**
  String get pgUpShowFewer;

  /// No description provided for @pgUpShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all {n}'**
  String pgUpShowAll(Object n);

  /// No description provided for @pgUpSeconds.
  ///
  /// In en, this message translates to:
  /// **'{n} s'**
  String pgUpSeconds(Object n);

  /// No description provided for @pgUpMinutes.
  ///
  /// In en, this message translates to:
  /// **'{n} min'**
  String pgUpMinutes(Object n);

  /// No description provided for @pgUpHours.
  ///
  /// In en, this message translates to:
  /// **'{h} h {m} min'**
  String pgUpHours(Object h, Object m);

  /// No description provided for @pgUploadsTitle.
  ///
  /// In en, this message translates to:
  /// **'Uploads'**
  String get pgUploadsTitle;

  /// No description provided for @pgUploadsUploadingN.
  ///
  /// In en, this message translates to:
  /// **'Uploading {n}'**
  String pgUploadsUploadingN(Object n);

  /// No description provided for @pgUploadsKeepOpen.
  ///
  /// In en, this message translates to:
  /// **'Keep the app open until uploads finish. Paused and failed uploads resume from the last completed part.'**
  String get pgUploadsKeepOpen;

  /// No description provided for @pgUploadsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No uploads in this session'**
  String get pgUploadsEmptyTitle;

  /// No description provided for @pgUploadsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Drop files anywhere in the app, or use the Upload button.'**
  String get pgUploadsEmptyBody;

  /// No description provided for @pgColFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get pgColFile;

  /// No description provided for @pgColStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get pgColStatus;

  /// No description provided for @pgColProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get pgColProgress;

  /// No description provided for @pgColSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get pgColSize;

  /// No description provided for @pgColSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get pgColSpeed;

  /// No description provided for @pgColDestination.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get pgColDestination;

  /// No description provided for @pgColStarted.
  ///
  /// In en, this message translates to:
  /// **'Started'**
  String get pgColStarted;

  /// No description provided for @pgColDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get pgColDetails;

  /// No description provided for @pgStQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get pgStQueued;

  /// No description provided for @pgStChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking'**
  String get pgStChecking;

  /// No description provided for @pgStUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading'**
  String get pgStUploading;

  /// No description provided for @pgStPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get pgStPaused;

  /// No description provided for @pgStCheckingFile.
  ///
  /// In en, this message translates to:
  /// **'Checking file'**
  String get pgStCheckingFile;

  /// No description provided for @pgStDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get pgStDone;

  /// No description provided for @pgStFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pgStFailed;

  /// No description provided for @pgStCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get pgStCancelled;

  /// No description provided for @pgUpResumeRetry.
  ///
  /// In en, this message translates to:
  /// **'Resume / retry'**
  String get pgUpResumeRetry;

  /// No description provided for @pgUpAnyway.
  ///
  /// In en, this message translates to:
  /// **'Upload anyway'**
  String get pgUpAnyway;

  /// No description provided for @pgUpRemoveList.
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get pgUpRemoveList;

  /// No description provided for @pgDownloadsTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get pgDownloadsTitle;

  /// No description provided for @pgMfaSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up an authenticator'**
  String get pgMfaSetupTitle;

  /// No description provided for @pgMfaApproveTitle.
  ///
  /// In en, this message translates to:
  /// **'Approve permanent deletion'**
  String get pgMfaApproveTitle;

  /// No description provided for @pgMfaDescription.
  ///
  /// In en, this message translates to:
  /// **'Permanently deleting {n} items cannot be undone. Approve it with a code from your authenticator app.'**
  String pgMfaDescription(Object n);

  /// No description provided for @pgMfaConfirmSetup.
  ///
  /// In en, this message translates to:
  /// **'Confirm setup'**
  String get pgMfaConfirmSetup;

  /// No description provided for @pgMfaDeletePermanently.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get pgMfaDeletePermanently;

  /// No description provided for @pgMfaTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get pgMfaTryAgain;

  /// No description provided for @pgMfaChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking your authenticator…'**
  String get pgMfaChecking;

  /// No description provided for @pgMfaScan.
  ///
  /// In en, this message translates to:
  /// **'Scan this code in your authenticator app, or enter the setup key, then type the six-digit code it shows.'**
  String get pgMfaScan;

  /// No description provided for @pgMfaQrLabel.
  ///
  /// In en, this message translates to:
  /// **'Authenticator setup QR code'**
  String get pgMfaQrLabel;

  /// No description provided for @pgMfaCopyKey.
  ///
  /// In en, this message translates to:
  /// **'Copy setup key'**
  String get pgMfaCopyKey;

  /// No description provided for @pgMfaCode.
  ///
  /// In en, this message translates to:
  /// **'Authenticator code'**
  String get pgMfaCode;

  /// No description provided for @pgMfaNextCode.
  ///
  /// In en, this message translates to:
  /// **'Next code in {s} s'**
  String pgMfaNextCode(Object s);

  /// No description provided for @pgMfaWaitNext.
  ///
  /// In en, this message translates to:
  /// **'Wait for the next authenticator code. The previous code has already been used.'**
  String get pgMfaWaitNext;

  /// No description provided for @pgMfaSixDigits.
  ///
  /// In en, this message translates to:
  /// **'Enter the six-digit authenticator code.'**
  String get pgMfaSixDigits;

  /// No description provided for @pgRecycleTitle.
  ///
  /// In en, this message translates to:
  /// **'Recycle bin'**
  String get pgRecycleTitle;

  /// No description provided for @pgRecycleRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get pgRecycleRestore;

  /// No description provided for @pgRecycleDeletePermanently.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get pgRecycleDeletePermanently;

  /// No description provided for @pgRecycleWhat.
  ///
  /// In en, this message translates to:
  /// **'the recycle bin'**
  String get pgRecycleWhat;

  /// No description provided for @pgRecycleEmpty.
  ///
  /// In en, this message translates to:
  /// **'The recycle bin is empty'**
  String get pgRecycleEmpty;

  /// No description provided for @pgRecycleRestored.
  ///
  /// In en, this message translates to:
  /// **'{n} items restored'**
  String pgRecycleRestored(Object n);

  /// No description provided for @pgRecycleDeleted.
  ///
  /// In en, this message translates to:
  /// **'{n} items deleted permanently'**
  String pgRecycleDeleted(Object n);

  /// No description provided for @pgRecycleCouldNotRestore.
  ///
  /// In en, this message translates to:
  /// **'Could not restore'**
  String get pgRecycleCouldNotRestore;

  /// No description provided for @pgRecycleCouldNotDelete.
  ///
  /// In en, this message translates to:
  /// **'Could not delete'**
  String get pgRecycleCouldNotDelete;

  /// No description provided for @pgRecycleAskTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {n} items permanently?'**
  String pgRecycleAskTitle(Object n);

  /// No description provided for @pgRecycleAskBody.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone. The files are removed from storage.'**
  String get pgRecycleAskBody;

  /// No description provided for @pgColName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get pgColName;

  /// No description provided for @pgColType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get pgColType;

  /// No description provided for @pgColDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get pgColDeleted;

  /// No description provided for @pgColBy.
  ///
  /// In en, this message translates to:
  /// **'By'**
  String get pgColBy;

  /// No description provided for @pgTypeVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get pgTypeVideo;

  /// No description provided for @pgTypeImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get pgTypeImage;

  /// No description provided for @pgTypeAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get pgTypeAudio;

  /// No description provided for @pgTypeDocument.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get pgTypeDocument;

  /// No description provided for @pgTypeGraphics.
  ///
  /// In en, this message translates to:
  /// **'Graphics'**
  String get pgTypeGraphics;

  /// No description provided for @pgTypeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Subtitle'**
  String get pgTypeSubtitle;

  /// No description provided for @pgTypeCaptions.
  ///
  /// In en, this message translates to:
  /// **'Captions'**
  String get pgTypeCaptions;

  /// No description provided for @pgTypeFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get pgTypeFile;

  /// No description provided for @pgTypeFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get pgTypeFolder;

  /// No description provided for @pgFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get pgFrom;

  /// No description provided for @pgTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get pgTo;

  /// No description provided for @pgLastSpan.
  ///
  /// In en, this message translates to:
  /// **'Last {span}'**
  String pgLastSpan(Object span);

  /// No description provided for @pgSpan1h.
  ///
  /// In en, this message translates to:
  /// **'1 h'**
  String get pgSpan1h;

  /// No description provided for @pgSpan24h.
  ///
  /// In en, this message translates to:
  /// **'24 h'**
  String get pgSpan24h;

  /// No description provided for @pgSpan7d.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get pgSpan7d;

  /// No description provided for @pgSpan30d.
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get pgSpan30d;

  /// No description provided for @pgUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'Updated {time}'**
  String pgUpdatedAt(Object time);

  /// No description provided for @pgAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get pgAll;

  /// No description provided for @pgPageRange.
  ///
  /// In en, this message translates to:
  /// **'{from}–{to} of {total}'**
  String pgPageRange(Object from, Object to, Object total);

  /// No description provided for @pgPageOf.
  ///
  /// In en, this message translates to:
  /// **'· page {page}/{pages}'**
  String pgPageOf(Object page, Object pages);

  /// No description provided for @pgFirstPage.
  ///
  /// In en, this message translates to:
  /// **'First page'**
  String get pgFirstPage;

  /// No description provided for @pgPrevPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get pgPrevPage;

  /// No description provided for @pgNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get pgNextPage;

  /// No description provided for @pgLastPage.
  ///
  /// In en, this message translates to:
  /// **'Last page'**
  String get pgLastPage;

  /// No description provided for @pgActivityTitle.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get pgActivityTitle;

  /// No description provided for @pgTabProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing'**
  String get pgTabProcessing;

  /// No description provided for @pgTabExports.
  ///
  /// In en, this message translates to:
  /// **'Exports'**
  String get pgTabExports;

  /// No description provided for @pgTabHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get pgTabHistory;

  /// No description provided for @pgTabDevice.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get pgTabDevice;

  /// No description provided for @pgJobsInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get pgJobsInProgress;

  /// No description provided for @pgJobsCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get pgJobsCompleted;

  /// No description provided for @pgJobRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get pgJobRunning;

  /// No description provided for @pgJobQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get pgJobQueued;

  /// No description provided for @pgJobDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get pgJobDone;

  /// No description provided for @pgJobFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pgJobFailed;

  /// No description provided for @pgJobPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get pgJobPaused;

  /// No description provided for @pgJobFilter.
  ///
  /// In en, this message translates to:
  /// **'File, job or server'**
  String get pgJobFilter;

  /// No description provided for @pgJobsSelected.
  ///
  /// In en, this message translates to:
  /// **'{n} selected'**
  String pgJobsSelected(Object n);

  /// No description provided for @pgSelectJobsFirst.
  ///
  /// In en, this message translates to:
  /// **'Select jobs first'**
  String get pgSelectJobsFirst;

  /// No description provided for @pgSelectFailedFirst.
  ///
  /// In en, this message translates to:
  /// **'Select failed jobs first'**
  String get pgSelectFailedFirst;

  /// No description provided for @pgJobPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pgJobPause;

  /// No description provided for @pgJobResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get pgJobResume;

  /// No description provided for @pgJobRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get pgJobRetry;

  /// No description provided for @pgJobRunAgain.
  ///
  /// In en, this message translates to:
  /// **'Run again'**
  String get pgJobRunAgain;

  /// No description provided for @pgJobCopyFile.
  ///
  /// In en, this message translates to:
  /// **'Copy file name'**
  String get pgJobCopyFile;

  /// No description provided for @pgJobsResumed.
  ///
  /// In en, this message translates to:
  /// **'{n} jobs resumed'**
  String pgJobsResumed(Object n);

  /// No description provided for @pgJobsPaused.
  ///
  /// In en, this message translates to:
  /// **'{n} jobs paused'**
  String pgJobsPaused(Object n);

  /// No description provided for @pgJobsChangeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not change the jobs'**
  String get pgJobsChangeFailed;

  /// No description provided for @pgJobsQueuedAgain.
  ///
  /// In en, this message translates to:
  /// **'{n} jobs queued again'**
  String pgJobsQueuedAgain(Object n);

  /// No description provided for @pgJobsRetryFailed.
  ///
  /// In en, this message translates to:
  /// **'{n} jobs could not be retried'**
  String pgJobsRetryFailed(Object n);

  /// No description provided for @pgJobsNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No jobs match these filters'**
  String get pgJobsNoMatch;

  /// No description provided for @pgJobsNothingRunning.
  ///
  /// In en, this message translates to:
  /// **'Nothing is processing right now'**
  String get pgJobsNothingRunning;

  /// No description provided for @pgJobsNoneCompleted.
  ///
  /// In en, this message translates to:
  /// **'No completed jobs in this period'**
  String get pgJobsNoneCompleted;

  /// No description provided for @pgJobsCount.
  ///
  /// In en, this message translates to:
  /// **'{n} jobs'**
  String pgJobsCount(Object n);

  /// No description provided for @pgJobsWhat.
  ///
  /// In en, this message translates to:
  /// **'the job list'**
  String get pgJobsWhat;

  /// No description provided for @pgColJob.
  ///
  /// In en, this message translates to:
  /// **'Job'**
  String get pgColJob;

  /// No description provided for @pgColServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get pgColServer;

  /// No description provided for @pgColCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get pgColCreated;

  /// No description provided for @pgColElapsed.
  ///
  /// In en, this message translates to:
  /// **'Elapsed'**
  String get pgColElapsed;

  /// No description provided for @pgColResult.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get pgColResult;

  /// No description provided for @pgColPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get pgColPriority;

  /// No description provided for @pgColActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get pgColActivity;

  /// No description provided for @pgColUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get pgColUser;

  /// No description provided for @pgColReference.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get pgColReference;

  /// No description provided for @pgColTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get pgColTime;

  /// No description provided for @pgColExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get pgColExport;

  /// No description provided for @pgHistAllActions.
  ///
  /// In en, this message translates to:
  /// **'All actions'**
  String get pgHistAllActions;

  /// No description provided for @pgHistAllResults.
  ///
  /// In en, this message translates to:
  /// **'All results'**
  String get pgHistAllResults;

  /// No description provided for @pgHistSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Succeeded'**
  String get pgHistSucceeded;

  /// No description provided for @pgHistFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pgHistFailed;

  /// No description provided for @pgHistFilter.
  ///
  /// In en, this message translates to:
  /// **'User, object or details'**
  String get pgHistFilter;

  /// No description provided for @pgHistOpenAsset.
  ///
  /// In en, this message translates to:
  /// **'Open asset'**
  String get pgHistOpenAsset;

  /// No description provided for @pgHistCopyDetails.
  ///
  /// In en, this message translates to:
  /// **'Copy details'**
  String get pgHistCopyDetails;

  /// No description provided for @pgHistEmpty.
  ///
  /// In en, this message translates to:
  /// **'No activity in this period'**
  String get pgHistEmpty;

  /// No description provided for @pgHistEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Widen the date range or clear the filters.'**
  String get pgHistEmptyBody;

  /// No description provided for @pgHistWhat.
  ///
  /// In en, this message translates to:
  /// **'the activity log'**
  String get pgHistWhat;

  /// No description provided for @pgExpQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get pgExpQueued;

  /// No description provided for @pgExpReading.
  ///
  /// In en, this message translates to:
  /// **'Reading source'**
  String get pgExpReading;

  /// No description provided for @pgExpRendering.
  ///
  /// In en, this message translates to:
  /// **'Rendering'**
  String get pgExpRendering;

  /// No description provided for @pgExpSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get pgExpSaving;

  /// No description provided for @pgExpReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get pgExpReady;

  /// No description provided for @pgExpFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pgExpFailed;

  /// No description provided for @pgExpExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get pgExpExpired;

  /// No description provided for @pgExpNewAsset.
  ///
  /// In en, this message translates to:
  /// **'New asset'**
  String get pgExpNewAsset;

  /// No description provided for @pgExpFile.
  ///
  /// In en, this message translates to:
  /// **'File download'**
  String get pgExpFile;

  /// No description provided for @pgExpDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get pgExpDownload;

  /// No description provided for @pgExpOpenAsset.
  ///
  /// In en, this message translates to:
  /// **'Open the new asset'**
  String get pgExpOpenAsset;

  /// No description provided for @pgExpRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh status'**
  String get pgExpRefresh;

  /// No description provided for @pgExpRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get pgExpRemove;

  /// No description provided for @pgExpEmpty.
  ///
  /// In en, this message translates to:
  /// **'No exports in this session'**
  String get pgExpEmpty;

  /// No description provided for @pgExpEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Exports of trims and markers appear here while they render.'**
  String get pgExpEmptyBody;

  /// No description provided for @pgPriorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get pgPriorityHigh;

  /// No description provided for @pgPriorityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get pgPriorityNormal;

  /// No description provided for @pgPriorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get pgPriorityLow;

  /// No description provided for @pgPriorityManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get pgPriorityManual;

  /// No description provided for @pgLicInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid'**
  String get pgLicInvalid;

  /// No description provided for @pgLicInvalidSummary.
  ///
  /// In en, this message translates to:
  /// **'We couldn’t validate this license.'**
  String get pgLicInvalidSummary;

  /// No description provided for @pgLicSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get pgLicSuspended;

  /// No description provided for @pgLicRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get pgLicRevoked;

  /// No description provided for @pgLicSuspendedSummary.
  ///
  /// In en, this message translates to:
  /// **'Your project license is suspended.'**
  String get pgLicSuspendedSummary;

  /// No description provided for @pgLicRevokedSummary.
  ///
  /// In en, this message translates to:
  /// **'Your project license is revoked.'**
  String get pgLicRevokedSummary;

  /// No description provided for @pgLicInactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get pgLicInactive;

  /// No description provided for @pgLicInactiveSummary.
  ///
  /// In en, this message translates to:
  /// **'No active project license.'**
  String get pgLicInactiveSummary;

  /// No description provided for @pgLicExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get pgLicExpired;

  /// No description provided for @pgLicTrialEnded.
  ///
  /// In en, this message translates to:
  /// **'Your free trial has ended.'**
  String get pgLicTrialEnded;

  /// No description provided for @pgLicExpiredSummary.
  ///
  /// In en, this message translates to:
  /// **'Your project license has expired.'**
  String get pgLicExpiredSummary;

  /// No description provided for @pgLicUnknown.
  ///
  /// In en, this message translates to:
  /// **'Status unavailable'**
  String get pgLicUnknown;

  /// No description provided for @pgLicUnknownSummary.
  ///
  /// In en, this message translates to:
  /// **'License status needs to be checked.'**
  String get pgLicUnknownSummary;

  /// No description provided for @pgLicExpiring.
  ///
  /// In en, this message translates to:
  /// **'Expiring soon'**
  String get pgLicExpiring;

  /// No description provided for @pgLicTrialEndsIn.
  ///
  /// In en, this message translates to:
  /// **'Your free trial ends {when}.'**
  String pgLicTrialEndsIn(Object when);

  /// No description provided for @pgLicExpiresIn.
  ///
  /// In en, this message translates to:
  /// **'Your project license expires {when}.'**
  String pgLicExpiresIn(Object when);

  /// No description provided for @pgLicLessThanDay.
  ///
  /// In en, this message translates to:
  /// **'in less than a day'**
  String get pgLicLessThanDay;

  /// No description provided for @pgLicInDays.
  ///
  /// In en, this message translates to:
  /// **'in {n} days'**
  String pgLicInDays(Object n);

  /// No description provided for @pgLicActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get pgLicActive;

  /// No description provided for @pgLicTrialActive.
  ///
  /// In en, this message translates to:
  /// **'Your free trial is active.'**
  String get pgLicTrialActive;

  /// No description provided for @pgLicActiveSummary.
  ///
  /// In en, this message translates to:
  /// **'Your project license is active.'**
  String get pgLicActiveSummary;

  /// No description provided for @pgLicGuideOwnerActive.
  ///
  /// In en, this message translates to:
  /// **'Your project owner manages this license.'**
  String get pgLicGuideOwnerActive;

  /// No description provided for @pgLicGuideContactOwner.
  ///
  /// In en, this message translates to:
  /// **'Contact your project owner for help.'**
  String get pgLicGuideContactOwner;

  /// No description provided for @pgLicGuidePurchase.
  ///
  /// In en, this message translates to:
  /// **'Purchase a license in EMS Store, then check for updates below.'**
  String get pgLicGuidePurchase;

  /// No description provided for @pgLicGuideRenew.
  ///
  /// In en, this message translates to:
  /// **'Renew in EMS Store, then check for your renewed license below.'**
  String get pgLicGuideRenew;

  /// No description provided for @pgLicGuideSync.
  ///
  /// In en, this message translates to:
  /// **'Synchronize to check the latest license status.'**
  String get pgLicGuideSync;

  /// No description provided for @pgLicGuideReview.
  ///
  /// In en, this message translates to:
  /// **'Review your license in EMS Store or contact your administrator.'**
  String get pgLicGuideReview;

  /// No description provided for @pgLicGuideAfter.
  ///
  /// In en, this message translates to:
  /// **'After purchasing or renewing, check for updates to apply your license.'**
  String get pgLicGuideAfter;

  /// No description provided for @pgLicFreeTrial.
  ///
  /// In en, this message translates to:
  /// **'Free trial'**
  String get pgLicFreeTrial;

  /// No description provided for @pgLicProjectLicense.
  ///
  /// In en, this message translates to:
  /// **'Project license'**
  String get pgLicProjectLicense;

  /// No description provided for @pgLicCurrentPlan.
  ///
  /// In en, this message translates to:
  /// **'Current plan'**
  String get pgLicCurrentPlan;

  /// No description provided for @pgLicDayLeft.
  ///
  /// In en, this message translates to:
  /// **'day left'**
  String get pgLicDayLeft;

  /// No description provided for @pgLicDaysLeft.
  ///
  /// In en, this message translates to:
  /// **'days left'**
  String get pgLicDaysLeft;

  /// No description provided for @pgLicTrialEnds.
  ///
  /// In en, this message translates to:
  /// **'Trial ends {date}'**
  String pgLicTrialEnds(Object date);

  /// No description provided for @pgLicValidUntil.
  ///
  /// In en, this message translates to:
  /// **'Valid until {date}'**
  String pgLicValidUntil(Object date);

  /// No description provided for @pgLicNoEndDate.
  ///
  /// In en, this message translates to:
  /// **'No end date'**
  String get pgLicNoEndDate;

  /// No description provided for @pgLicChoosePlan.
  ///
  /// In en, this message translates to:
  /// **'Choose a plan'**
  String get pgLicChoosePlan;

  /// No description provided for @pgLicUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get pgLicUpgrade;

  /// No description provided for @pgLicManageSubscription.
  ///
  /// In en, this message translates to:
  /// **'Manage subscription'**
  String get pgLicManageSubscription;

  /// No description provided for @pgLicSyncFailedBanner.
  ///
  /// In en, this message translates to:
  /// **'The last synchronization was unsuccessful. Your current license information is shown above.'**
  String get pgLicSyncFailedBanner;

  /// No description provided for @pgLicDetails.
  ///
  /// In en, this message translates to:
  /// **'License details'**
  String get pgLicDetails;

  /// No description provided for @pgLicTrialEndsLabel.
  ///
  /// In en, this message translates to:
  /// **'Trial ends'**
  String get pgLicTrialEndsLabel;

  /// No description provided for @pgLicExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get pgLicExpires;

  /// No description provided for @pgLicLastSynced.
  ///
  /// In en, this message translates to:
  /// **'Last synchronized'**
  String get pgLicLastSynced;

  /// No description provided for @pgLicAccount.
  ///
  /// In en, this message translates to:
  /// **'License account'**
  String get pgLicAccount;

  /// No description provided for @pgLicConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get pgLicConnected;

  /// No description provided for @pgLicNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get pgLicNotConnected;

  /// No description provided for @pgLicLicense.
  ///
  /// In en, this message translates to:
  /// **'License'**
  String get pgLicLicense;

  /// No description provided for @pgLicAfterPurchase.
  ///
  /// In en, this message translates to:
  /// **'After purchasing or renewing a license, check for updates to apply it to this project.'**
  String get pgLicAfterPurchase;

  /// No description provided for @pgLicCheckRenewed.
  ///
  /// In en, this message translates to:
  /// **'Check for renewed license'**
  String get pgLicCheckRenewed;

  /// No description provided for @pgLicSynchronize.
  ///
  /// In en, this message translates to:
  /// **'Synchronize'**
  String get pgLicSynchronize;

  /// No description provided for @pgLicReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect EMS Store / License Manager'**
  String get pgLicReconnect;

  /// No description provided for @pgLicConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect EMS Store / License Manager'**
  String get pgLicConnect;

  /// No description provided for @pgLicOwnerOnly.
  ///
  /// In en, this message translates to:
  /// **'Only the project owner can renew or synchronize the license.'**
  String get pgLicOwnerOnly;

  /// No description provided for @pgLicLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your plan…'**
  String get pgLicLoading;

  /// No description provided for @pgLicWhat.
  ///
  /// In en, this message translates to:
  /// **'the project license'**
  String get pgLicWhat;

  /// No description provided for @pgLicChecked.
  ///
  /// In en, this message translates to:
  /// **'Checked for a renewed license'**
  String get pgLicChecked;

  /// No description provided for @pgLicSynced.
  ///
  /// In en, this message translates to:
  /// **'License synchronized'**
  String get pgLicSynced;

  /// No description provided for @pgLicUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the license'**
  String get pgLicUpdateFailed;

  /// No description provided for @pgUsageLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading usage…'**
  String get pgUsageLoading;

  /// No description provided for @pgUsageWhat.
  ///
  /// In en, this message translates to:
  /// **'the project usage'**
  String get pgUsageWhat;

  /// No description provided for @pgUsageStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get pgUsageStorage;

  /// No description provided for @pgUsageOf.
  ///
  /// In en, this message translates to:
  /// **'of {total}'**
  String pgUsageOf(Object total);

  /// No description provided for @pgUsageNoLimit.
  ///
  /// In en, this message translates to:
  /// **'· no limit'**
  String get pgUsageNoLimit;

  /// No description provided for @pgUsageUnlimited.
  ///
  /// In en, this message translates to:
  /// **'Unlimited storage'**
  String get pgUsageUnlimited;

  /// No description provided for @pgUsageAvailable.
  ///
  /// In en, this message translates to:
  /// **'{size} available'**
  String pgUsageAvailable(Object size);

  /// No description provided for @pgUsageReserved.
  ///
  /// In en, this message translates to:
  /// **'{size} reserved for uploads in progress'**
  String pgUsageReserved(Object size);

  /// No description provided for @pgUsageUploadsPaused.
  ///
  /// In en, this message translates to:
  /// **'Uploads are paused: storage or license limit reached.'**
  String get pgUsageUploadsPaused;

  /// No description provided for @pgUsageMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get pgUsageMembers;

  /// No description provided for @pgUsageOfSeats.
  ///
  /// In en, this message translates to:
  /// **'of {total} seats'**
  String pgUsageOfSeats(Object total);

  /// No description provided for @pgUsageUnlimitedSeats.
  ///
  /// In en, this message translates to:
  /// **'· unlimited seats'**
  String get pgUsageUnlimitedSeats;

  /// No description provided for @pgUsageActivePending.
  ///
  /// In en, this message translates to:
  /// **'{a} active · {p} pending invitations'**
  String pgUsageActivePending(Object a, Object p);

  /// No description provided for @pgUsageSeatLimit.
  ///
  /// In en, this message translates to:
  /// **'Seat limit reached: new invitations are paused.'**
  String get pgUsageSeatLimit;

  /// No description provided for @pgMemInvite.
  ///
  /// In en, this message translates to:
  /// **'Invite member'**
  String get pgMemInvite;

  /// No description provided for @pgMemChangeFailed.
  ///
  /// In en, this message translates to:
  /// **'The change was not saved'**
  String get pgMemChangeFailed;

  /// No description provided for @pgMemMailFailed.
  ///
  /// In en, this message translates to:
  /// **'Invitation created, but the email could not be delivered. Copy the invitation link or check your mail settings.'**
  String get pgMemMailFailed;

  /// No description provided for @pgMemUpdatedResent.
  ///
  /// In en, this message translates to:
  /// **'Invitation updated and resent.'**
  String get pgMemUpdatedResent;

  /// No description provided for @pgMemSent.
  ///
  /// In en, this message translates to:
  /// **'Invitation sent.'**
  String get pgMemSent;

  /// No description provided for @pgMemLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Invitation link copied'**
  String get pgMemLinkCopied;

  /// No description provided for @pgMemOwnerFixed.
  ///
  /// In en, this message translates to:
  /// **'The owner cannot be changed'**
  String get pgMemOwnerFixed;

  /// No description provided for @pgMemMakeUser.
  ///
  /// In en, this message translates to:
  /// **'Make User'**
  String get pgMemMakeUser;

  /// No description provided for @pgMemMakeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Make Admin'**
  String get pgMemMakeAdmin;

  /// No description provided for @pgMemChangeRoleTitle.
  ///
  /// In en, this message translates to:
  /// **'Change member role?'**
  String get pgMemChangeRoleTitle;

  /// No description provided for @pgMemChangeRoleBody.
  ///
  /// In en, this message translates to:
  /// **'{who} will become {role} in this project.'**
  String pgMemChangeRoleBody(Object who, Object role);

  /// No description provided for @pgMemChangeRole.
  ///
  /// In en, this message translates to:
  /// **'Change role'**
  String get pgMemChangeRole;

  /// No description provided for @pgMemRoleChanged.
  ///
  /// In en, this message translates to:
  /// **'Role changed'**
  String get pgMemRoleChanged;

  /// No description provided for @pgMemRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove member'**
  String get pgMemRemove;

  /// No description provided for @pgMemRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove member?'**
  String get pgMemRemoveTitle;

  /// No description provided for @pgMemRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'{who} will lose access to this project.'**
  String pgMemRemoveBody(Object who);

  /// No description provided for @pgMemRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get pgMemRemoveConfirm;

  /// No description provided for @pgMemRemoved.
  ///
  /// In en, this message translates to:
  /// **'Member removed'**
  String get pgMemRemoved;

  /// No description provided for @pgMemResend.
  ///
  /// In en, this message translates to:
  /// **'Resend invitation'**
  String get pgMemResend;

  /// No description provided for @pgMemCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy invitation link'**
  String get pgMemCopyLink;

  /// No description provided for @pgMemCancelInvite.
  ///
  /// In en, this message translates to:
  /// **'Cancel invitation'**
  String get pgMemCancelInvite;

  /// No description provided for @pgMemCancelTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel invitation?'**
  String get pgMemCancelTitle;

  /// No description provided for @pgMemCancelBody.
  ///
  /// In en, this message translates to:
  /// **'{who} will no longer be able to use this invitation.'**
  String pgMemCancelBody(Object who);

  /// No description provided for @pgMemCancelled.
  ///
  /// In en, this message translates to:
  /// **'Invitation cancelled'**
  String get pgMemCancelled;

  /// No description provided for @pgMemManage.
  ///
  /// In en, this message translates to:
  /// **'Manage {who}'**
  String pgMemManage(Object who);

  /// No description provided for @pgMemManageInvite.
  ///
  /// In en, this message translates to:
  /// **'Manage invitation for {who}'**
  String pgMemManageInvite(Object who);

  /// No description provided for @pgMemColMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get pgMemColMember;

  /// No description provided for @pgMemColRole.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get pgMemColRole;

  /// No description provided for @pgMemColAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get pgMemColAccount;

  /// No description provided for @pgMemColEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get pgMemColEmail;

  /// No description provided for @pgMemColExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get pgMemColExpires;

  /// No description provided for @pgMemMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get pgMemMembers;

  /// No description provided for @pgMemInvitations.
  ///
  /// In en, this message translates to:
  /// **'Invitations'**
  String get pgMemInvitations;

  /// No description provided for @pgMemSearch.
  ///
  /// In en, this message translates to:
  /// **'Search by name or email'**
  String get pgMemSearch;

  /// No description provided for @pgMemRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh members'**
  String get pgMemRefresh;

  /// No description provided for @pgMemWhat.
  ///
  /// In en, this message translates to:
  /// **'the project members'**
  String get pgMemWhat;

  /// No description provided for @pgMemNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No matching results'**
  String get pgMemNoMatch;

  /// No description provided for @pgMemNoMatchBody.
  ///
  /// In en, this message translates to:
  /// **'Try a different name or email.'**
  String get pgMemNoMatchBody;

  /// No description provided for @pgMemNoMatchEmail.
  ///
  /// In en, this message translates to:
  /// **'Try a different email.'**
  String get pgMemNoMatchEmail;

  /// No description provided for @pgMemNone.
  ///
  /// In en, this message translates to:
  /// **'No members to show'**
  String get pgMemNone;

  /// No description provided for @pgMemStart.
  ///
  /// In en, this message translates to:
  /// **'Invite someone to start collaborating.'**
  String get pgMemStart;

  /// No description provided for @pgMemNoInvites.
  ///
  /// In en, this message translates to:
  /// **'No invitations yet'**
  String get pgMemNoInvites;

  /// No description provided for @pgMemDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get pgMemDismiss;

  /// No description provided for @pgMemInviteTitle.
  ///
  /// In en, this message translates to:
  /// **'Invite a member'**
  String get pgMemInviteTitle;

  /// No description provided for @pgMemInviteDesc.
  ///
  /// In en, this message translates to:
  /// **'They’ll receive a secure link to join this project. Invitations expire after 7 days.'**
  String get pgMemInviteDesc;

  /// No description provided for @pgMemSending.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get pgMemSending;

  /// No description provided for @pgMemSend.
  ///
  /// In en, this message translates to:
  /// **'Send invitation'**
  String get pgMemSend;

  /// No description provided for @pgMemEmailAddress.
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get pgMemEmailAddress;

  /// No description provided for @pgMemProjectRole.
  ///
  /// In en, this message translates to:
  /// **'Project role'**
  String get pgMemProjectRole;

  /// No description provided for @pgMemAdminHint.
  ///
  /// In en, this message translates to:
  /// **'Administrators can manage project members and settings.'**
  String get pgMemAdminHint;

  /// No description provided for @pgMemUserHint.
  ///
  /// In en, this message translates to:
  /// **'Members work with media according to their project permissions.'**
  String get pgMemUserHint;

  /// No description provided for @pgMemRoleUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get pgMemRoleUser;

  /// No description provided for @pgMemRoleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get pgMemRoleAdmin;

  /// No description provided for @pgMemRoleOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get pgMemRoleOwner;

  /// No description provided for @pgMemPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get pgMemPending;

  /// No description provided for @pgMemExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get pgMemExpired;

  /// No description provided for @pgMailTitle.
  ///
  /// In en, this message translates to:
  /// **'Send invitations from your own mail server'**
  String get pgMailTitle;

  /// No description provided for @pgMailBody.
  ///
  /// In en, this message translates to:
  /// **'Optional. Invitations are sent for you; set this only if they must come from your organisation\'s address.'**
  String get pgMailBody;

  /// No description provided for @pgMailHost.
  ///
  /// In en, this message translates to:
  /// **'SMTP host'**
  String get pgMailHost;

  /// No description provided for @pgMailPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get pgMailPort;

  /// No description provided for @pgMailSender.
  ///
  /// In en, this message translates to:
  /// **'Sender email'**
  String get pgMailSender;

  /// No description provided for @pgMailPassword.
  ///
  /// In en, this message translates to:
  /// **'SMTP password'**
  String get pgMailPassword;

  /// No description provided for @pgMailPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'The stored password is never displayed.'**
  String get pgMailPasswordHint;

  /// No description provided for @pgMailSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get pgMailSaving;

  /// No description provided for @pgMailSave.
  ///
  /// In en, this message translates to:
  /// **'Save mail settings'**
  String get pgMailSave;

  /// No description provided for @pgMailStored.
  ///
  /// In en, this message translates to:
  /// **'A password is stored.'**
  String get pgMailStored;

  /// No description provided for @pgMailNotStored.
  ///
  /// In en, this message translates to:
  /// **'No password is stored.'**
  String get pgMailNotStored;

  /// No description provided for @pgMailSaved.
  ///
  /// In en, this message translates to:
  /// **'Mail settings saved'**
  String get pgMailSaved;

  /// No description provided for @pgMailFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the mail settings'**
  String get pgMailFailed;

  /// No description provided for @pgMemOnlyAdmins.
  ///
  /// In en, this message translates to:
  /// **'Only project owners and administrators can manage members'**
  String get pgMemOnlyAdmins;

  /// No description provided for @pgSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get pgSettings;

  /// No description provided for @pgSettingsSections.
  ///
  /// In en, this message translates to:
  /// **'Settings sections'**
  String get pgSettingsSections;

  /// No description provided for @pgSecPlan.
  ///
  /// In en, this message translates to:
  /// **'Plan & billing'**
  String get pgSecPlan;

  /// No description provided for @pgSecPlanDesc.
  ///
  /// In en, this message translates to:
  /// **'Your plan, what it includes, and how much of it is in use.'**
  String get pgSecPlanDesc;

  /// No description provided for @pgSecPreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get pgSecPreferences;

  /// No description provided for @pgSecPreferencesDesc.
  ///
  /// In en, this message translates to:
  /// **'How Easy MAM looks and behaves on this device.'**
  String get pgSecPreferencesDesc;

  /// No description provided for @pgSecMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get pgSecMembers;

  /// No description provided for @pgSecMembersDesc.
  ///
  /// In en, this message translates to:
  /// **'Invite your team and manage access to this project.'**
  String get pgSecMembersDesc;

  /// No description provided for @pgSecLibraryDesc.
  ///
  /// In en, this message translates to:
  /// **'Folders and Photos the library on this device watches.'**
  String get pgSecLibraryDesc;

  /// No description provided for @pgSecAnalysisDesc.
  ///
  /// In en, this message translates to:
  /// **'How videos are described and searched on this device.'**
  String get pgSecAnalysisDesc;

  /// No description provided for @pgSecStorageDesc.
  ///
  /// In en, this message translates to:
  /// **'Space the app uses on this device.'**
  String get pgSecStorageDesc;

  /// No description provided for @pgSecAdvancedDesc.
  ///
  /// In en, this message translates to:
  /// **'Options for developers.'**
  String get pgSecAdvancedDesc;

  /// No description provided for @pgSecAboutDesc.
  ///
  /// In en, this message translates to:
  /// **'Easy MAM version, deployment and legal policies.'**
  String get pgSecAboutDesc;

  /// No description provided for @pgManageProject.
  ///
  /// In en, this message translates to:
  /// **'Manage project'**
  String get pgManageProject;

  /// No description provided for @pgAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get pgAppearance;

  /// No description provided for @pgTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get pgTheme;

  /// No description provided for @pgSecurityTitle.
  ///
  /// In en, this message translates to:
  /// **'Authenticator approval'**
  String get pgSecurityTitle;

  /// No description provided for @pgSecurityBody.
  ///
  /// In en, this message translates to:
  /// **'Permanently deleting from the Recycle Bin is approved with a six-digit code from an authenticator app (Google Authenticator, Microsoft Authenticator, 1Password …).'**
  String get pgSecurityBody;

  /// No description provided for @pgSecurityChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get pgSecurityChecking;

  /// No description provided for @pgSecurityOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get pgSecurityOn;

  /// No description provided for @pgSecurityOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get pgSecurityOff;

  /// No description provided for @pgSecuritySetUpOn.
  ///
  /// In en, this message translates to:
  /// **'Set up {date}'**
  String pgSecuritySetUpOn(Object date);

  /// No description provided for @pgSecuritySetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get pgSecuritySetUp;

  /// No description provided for @pgSecurityFirstTime.
  ///
  /// In en, this message translates to:
  /// **'You set it up the first time you permanently delete something.'**
  String get pgSecurityFirstTime;

  /// No description provided for @pgSecurityTurnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get pgSecurityTurnOff;

  /// No description provided for @pgSecurityCurrentCode.
  ///
  /// In en, this message translates to:
  /// **'Current authenticator code'**
  String get pgSecurityCurrentCode;

  /// No description provided for @pgSecurityTurnedOff.
  ///
  /// In en, this message translates to:
  /// **'Authenticator turned off'**
  String get pgSecurityTurnedOff;

  /// No description provided for @pgConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get pgConnection;

  /// No description provided for @pgConnDeployment.
  ///
  /// In en, this message translates to:
  /// **'Deployment'**
  String get pgConnDeployment;

  /// No description provided for @pgConnApi.
  ///
  /// In en, this message translates to:
  /// **'API'**
  String get pgConnApi;

  /// No description provided for @pgConnProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get pgConnProject;

  /// No description provided for @pgConnSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as'**
  String get pgConnSignedInAs;

  /// No description provided for @pgConnRole.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get pgConnRole;

  /// No description provided for @pgConnVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get pgConnVersion;

  /// No description provided for @pgSearchSettings.
  ///
  /// In en, this message translates to:
  /// **'Search settings'**
  String get pgSearchSettings;

  /// No description provided for @pgMgOnlyAdmins.
  ///
  /// In en, this message translates to:
  /// **'Only project administrators can manage the project'**
  String get pgMgOnlyAdmins;

  /// No description provided for @pgMgBack.
  ///
  /// In en, this message translates to:
  /// **'Back to search'**
  String get pgMgBack;

  /// No description provided for @pgMgOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get pgMgOverview;

  /// No description provided for @pgMgOverviewDesc.
  ///
  /// In en, this message translates to:
  /// **'Library, jobs, servers and storage at a glance.'**
  String get pgMgOverviewDesc;

  /// No description provided for @pgMgPeople.
  ///
  /// In en, this message translates to:
  /// **'People & access'**
  String get pgMgPeople;

  /// No description provided for @pgMgUsers.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get pgMgUsers;

  /// No description provided for @pgMgUsersDesc.
  ///
  /// In en, this message translates to:
  /// **'Who can sign in to this project.'**
  String get pgMgUsersDesc;

  /// No description provided for @pgMgGroups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get pgMgGroups;

  /// No description provided for @pgMgGroupsDesc.
  ///
  /// In en, this message translates to:
  /// **'Teams that share the same access.'**
  String get pgMgGroupsDesc;

  /// No description provided for @pgMgPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get pgMgPermissions;

  /// No description provided for @pgMgPermissionsDesc.
  ///
  /// In en, this message translates to:
  /// **'What users and groups may do across the project.'**
  String get pgMgPermissionsDesc;

  /// No description provided for @pgMgContent.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get pgMgContent;

  /// No description provided for @pgMgMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get pgMgMetadata;

  /// No description provided for @pgMgMetadataDesc.
  ///
  /// In en, this message translates to:
  /// **'Fields people fill in on assets, and the groups that show them.'**
  String get pgMgMetadataDesc;

  /// No description provided for @pgMgFormats.
  ///
  /// In en, this message translates to:
  /// **'Formats'**
  String get pgMgFormats;

  /// No description provided for @pgMgFormatsDesc.
  ///
  /// In en, this message translates to:
  /// **'File types the project accepts and how each is processed.'**
  String get pgMgFormatsDesc;

  /// No description provided for @pgMgTranscode.
  ///
  /// In en, this message translates to:
  /// **'Transcode presets'**
  String get pgMgTranscode;

  /// No description provided for @pgMgTranscodeDesc.
  ///
  /// In en, this message translates to:
  /// **'Output formats for transcoding and exports.'**
  String get pgMgTranscodeDesc;

  /// No description provided for @pgMgSocial.
  ///
  /// In en, this message translates to:
  /// **'Social accounts'**
  String get pgMgSocial;

  /// No description provided for @pgMgSocialDesc.
  ///
  /// In en, this message translates to:
  /// **'YouTube, Instagram, Facebook, LinkedIn and TikTok accounts videos are published to.'**
  String get pgMgSocialDesc;

  /// No description provided for @pgMgShares.
  ///
  /// In en, this message translates to:
  /// **'Shared links'**
  String get pgMgShares;

  /// No description provided for @pgMgSharesDesc.
  ///
  /// In en, this message translates to:
  /// **'Public links to assets and folders: who can open them, and until when.'**
  String get pgMgSharesDesc;

  /// No description provided for @pgRsFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get pgRsFilter;

  /// No description provided for @pgRsFilterWhat.
  ///
  /// In en, this message translates to:
  /// **'Filter {what}'**
  String pgRsFilterWhat(Object what);

  /// No description provided for @pgRsNew.
  ///
  /// In en, this message translates to:
  /// **'New {what}'**
  String pgRsNew(Object what);

  /// No description provided for @pgRsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get pgRsEdit;

  /// No description provided for @pgRsEditName.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String pgRsEditName(Object name);

  /// No description provided for @pgRsDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get pgRsDuplicate;

  /// No description provided for @pgRsCopyName.
  ///
  /// In en, this message translates to:
  /// **'Copy name'**
  String get pgRsCopyName;

  /// No description provided for @pgRsCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get pgRsCopied;

  /// No description provided for @pgRsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get pgRsDelete;

  /// No description provided for @pgRsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {what} “{name}”?'**
  String pgRsDeleteTitle(Object what, Object name);

  /// No description provided for @pgRsCannotUndo.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get pgRsCannotUndo;

  /// No description provided for @pgRsDeleted.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted'**
  String pgRsDeleted(Object name);

  /// No description provided for @pgRsCouldNotDelete.
  ///
  /// In en, this message translates to:
  /// **'Could not delete'**
  String get pgRsCouldNotDelete;

  /// No description provided for @pgRsCreated.
  ///
  /// In en, this message translates to:
  /// **'{name} created'**
  String pgRsCreated(Object name);

  /// No description provided for @pgRsSaved.
  ///
  /// In en, this message translates to:
  /// **'{name} saved'**
  String pgRsSaved(Object name);

  /// No description provided for @pgRsNothingMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches the filter'**
  String get pgRsNothingMatches;

  /// No description provided for @pgRsNoneYet.
  ///
  /// In en, this message translates to:
  /// **'No {what} yet'**
  String pgRsNoneYet(Object what);

  /// No description provided for @pgRsRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get pgRsRefresh;

  /// No description provided for @pgRsSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get pgRsSaving;

  /// No description provided for @pgRsCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get pgRsCreate;

  /// No description provided for @pgRsSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get pgRsSave;

  /// No description provided for @pgRsCopyOf.
  ///
  /// In en, this message translates to:
  /// **'{name} copy'**
  String pgRsCopyOf(Object name);

  /// No description provided for @pgRsKeepEmpty.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to keep the current value.'**
  String get pgRsKeepEmpty;

  /// No description provided for @pgRsYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get pgRsYes;

  /// No description provided for @pgRsNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get pgRsNo;

  /// No description provided for @pgUsersCloudDesc.
  ///
  /// In en, this message translates to:
  /// **'People with access to this project.'**
  String get pgUsersCloudDesc;

  /// No description provided for @pgUsersInviteNote.
  ///
  /// In en, this message translates to:
  /// **'Cloud accounts join by invitation.'**
  String get pgUsersInviteNote;

  /// No description provided for @pgUsersInviteLink.
  ///
  /// In en, this message translates to:
  /// **'Invite members'**
  String get pgUsersInviteLink;

  /// No description provided for @pgColUserName.
  ///
  /// In en, this message translates to:
  /// **'User name'**
  String get pgColUserName;

  /// No description provided for @pgColEmailShort.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get pgColEmailShort;

  /// No description provided for @pgColDomain.
  ///
  /// In en, this message translates to:
  /// **'Domain'**
  String get pgColDomain;

  /// No description provided for @pgColAdministrator.
  ///
  /// In en, this message translates to:
  /// **'Administrator'**
  String get pgColAdministrator;

  /// No description provided for @pgAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get pgAdmin;

  /// No description provided for @pgActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get pgActive;

  /// No description provided for @pgDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get pgDisabled;

  /// No description provided for @pgGroupsDescLong.
  ///
  /// In en, this message translates to:
  /// **'Groups grant permissions to several users at once. Select a group to manage its members.'**
  String get pgGroupsDescLong;

  /// No description provided for @pgColGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get pgColGroup;

  /// No description provided for @pgColDirectoryGroup.
  ///
  /// In en, this message translates to:
  /// **'Directory group'**
  String get pgColDirectoryGroup;

  /// No description provided for @pgFieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get pgFieldName;

  /// No description provided for @pgFieldActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get pgFieldActive;

  /// No description provided for @pgSingGroup.
  ///
  /// In en, this message translates to:
  /// **'group'**
  String get pgSingGroup;

  /// No description provided for @pgSingField.
  ///
  /// In en, this message translates to:
  /// **'field'**
  String get pgSingField;

  /// No description provided for @pgSingFormat.
  ///
  /// In en, this message translates to:
  /// **'format'**
  String get pgSingFormat;

  /// No description provided for @pgSingPreset.
  ///
  /// In en, this message translates to:
  /// **'preset'**
  String get pgSingPreset;

  /// No description provided for @pgSingUser.
  ///
  /// In en, this message translates to:
  /// **'user'**
  String get pgSingUser;

  /// No description provided for @pgMembersOf.
  ///
  /// In en, this message translates to:
  /// **'Members of {group}'**
  String pgMembersOf(Object group);

  /// No description provided for @pgAddMember.
  ///
  /// In en, this message translates to:
  /// **'Add a member'**
  String get pgAddMember;

  /// No description provided for @pgRemoveFromGroup.
  ///
  /// In en, this message translates to:
  /// **'Remove from the group'**
  String get pgRemoveFromGroup;

  /// No description provided for @pgRemoveNMembers.
  ///
  /// In en, this message translates to:
  /// **'Remove {n} members'**
  String pgRemoveNMembers(Object n);

  /// No description provided for @pgRemoveWho.
  ///
  /// In en, this message translates to:
  /// **'Remove {who} from the group'**
  String pgRemoveWho(Object who);

  /// No description provided for @pgNoMembersYet.
  ///
  /// In en, this message translates to:
  /// **'No members yet.'**
  String get pgNoMembersYet;

  /// No description provided for @pgCouldNotAddMember.
  ///
  /// In en, this message translates to:
  /// **'Could not add the member'**
  String get pgCouldNotAddMember;

  /// No description provided for @pgCouldNotRemoveMember.
  ///
  /// In en, this message translates to:
  /// **'Could not remove the member'**
  String get pgCouldNotRemoveMember;

  /// No description provided for @pgPermProject.
  ///
  /// In en, this message translates to:
  /// **'Project permissions'**
  String get pgPermProject;

  /// No description provided for @pgPermProjectDesc.
  ///
  /// In en, this message translates to:
  /// **'Applies everywhere in the project unless a folder grants its own access.'**
  String get pgPermProjectDesc;

  /// No description provided for @pgPermGrantTo.
  ///
  /// In en, this message translates to:
  /// **'Grant access to'**
  String get pgPermGrantTo;

  /// No description provided for @pgPermWho.
  ///
  /// In en, this message translates to:
  /// **'User or group'**
  String get pgPermWho;

  /// No description provided for @pgPermGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get pgPermGroup;

  /// No description provided for @pgPermUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get pgPermUser;

  /// No description provided for @pgPermEverything.
  ///
  /// In en, this message translates to:
  /// **'Grant everything'**
  String get pgPermEverything;

  /// No description provided for @pgPermViewOnly.
  ///
  /// In en, this message translates to:
  /// **'View only'**
  String get pgPermViewOnly;

  /// No description provided for @pgPermViewDownload.
  ///
  /// In en, this message translates to:
  /// **'View and download'**
  String get pgPermViewDownload;

  /// No description provided for @pgPermRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke everything'**
  String get pgPermRevoke;

  /// No description provided for @pgPermNone.
  ///
  /// In en, this message translates to:
  /// **'No project permissions yet'**
  String get pgPermNone;

  /// No description provided for @pgPermNoneBody.
  ///
  /// In en, this message translates to:
  /// **'Grant access to a user or group to start.'**
  String get pgPermNoneBody;

  /// No description provided for @pgPermWhat.
  ///
  /// In en, this message translates to:
  /// **'the permissions'**
  String get pgPermWhat;

  /// No description provided for @pgPermCouldNotSave.
  ///
  /// In en, this message translates to:
  /// **'Could not save the permission'**
  String get pgPermCouldNotSave;

  /// No description provided for @pgPermView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get pgPermView;

  /// No description provided for @pgPermAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get pgPermAdd;

  /// No description provided for @pgPermEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get pgPermEdit;

  /// No description provided for @pgPermDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get pgPermDelete;

  /// No description provided for @pgPermDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get pgPermDownload;

  /// No description provided for @pgPermDownloadProxy.
  ///
  /// In en, this message translates to:
  /// **'Download proxy'**
  String get pgPermDownloadProxy;

  /// No description provided for @pgPermDownloadWm.
  ///
  /// In en, this message translates to:
  /// **'Download with watermark'**
  String get pgPermDownloadWm;

  /// No description provided for @pgPermRequest.
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get pgPermRequest;

  /// No description provided for @pgPermArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get pgPermArchive;

  /// No description provided for @pgPermBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Broadcast'**
  String get pgPermBroadcast;

  /// No description provided for @pgPermManageAccess.
  ///
  /// In en, this message translates to:
  /// **'Manage access'**
  String get pgPermManageAccess;

  /// No description provided for @pgMetaFields.
  ///
  /// In en, this message translates to:
  /// **'Metadata fields'**
  String get pgMetaFields;

  /// No description provided for @pgMetaFieldsDesc.
  ///
  /// In en, this message translates to:
  /// **'Fields people fill in on assets. Select a list field to edit its choices.'**
  String get pgMetaFieldsDesc;

  /// No description provided for @pgMetaGroups.
  ///
  /// In en, this message translates to:
  /// **'Metadata groups'**
  String get pgMetaGroups;

  /// No description provided for @pgMetaGroupsDesc.
  ///
  /// In en, this message translates to:
  /// **'Tabs of fields on the asset page. Select a group to choose its fields.'**
  String get pgMetaGroupsDesc;

  /// No description provided for @pgMetaTabFields.
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get pgMetaTabFields;

  /// No description provided for @pgMetaTabGroups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get pgMetaTabGroups;

  /// No description provided for @pgColField.
  ///
  /// In en, this message translates to:
  /// **'Field'**
  String get pgColField;

  /// No description provided for @pgFieldType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get pgFieldType;

  /// No description provided for @pgMetaOnlyList.
  ///
  /// In en, this message translates to:
  /// **'Only list fields have choices.'**
  String get pgMetaOnlyList;

  /// No description provided for @pgMetaChoicesOf.
  ///
  /// In en, this message translates to:
  /// **'Choices of {field}'**
  String pgMetaChoicesOf(Object field);

  /// No description provided for @pgMetaNewChoice.
  ///
  /// In en, this message translates to:
  /// **'New choice'**
  String get pgMetaNewChoice;

  /// No description provided for @pgMetaAddChoice.
  ///
  /// In en, this message translates to:
  /// **'Add choice'**
  String get pgMetaAddChoice;

  /// No description provided for @pgMetaChoice.
  ///
  /// In en, this message translates to:
  /// **'Choice'**
  String get pgMetaChoice;

  /// No description provided for @pgMetaRemoveChoice.
  ///
  /// In en, this message translates to:
  /// **'Remove choice'**
  String get pgMetaRemoveChoice;

  /// No description provided for @pgMetaRemoveNChoices.
  ///
  /// In en, this message translates to:
  /// **'Remove {n} choices'**
  String pgMetaRemoveNChoices(Object n);

  /// No description provided for @pgMetaRemoveItem.
  ///
  /// In en, this message translates to:
  /// **'Remove {item}'**
  String pgMetaRemoveItem(Object item);

  /// No description provided for @pgMetaNoChoices.
  ///
  /// In en, this message translates to:
  /// **'No choices yet'**
  String get pgMetaNoChoices;

  /// No description provided for @pgMetaCouldNotChange.
  ///
  /// In en, this message translates to:
  /// **'Could not change the list'**
  String get pgMetaCouldNotChange;

  /// No description provided for @pgMetaFieldsIn.
  ///
  /// In en, this message translates to:
  /// **'Fields in {group}'**
  String pgMetaFieldsIn(Object group);

  /// No description provided for @pgMetaNoFieldsYet.
  ///
  /// In en, this message translates to:
  /// **'No fields in this group yet. Add some below.'**
  String get pgMetaNoFieldsYet;

  /// No description provided for @pgMetaAddFields.
  ///
  /// In en, this message translates to:
  /// **'Add fields'**
  String get pgMetaAddFields;

  /// No description provided for @pgMetaAddAll.
  ///
  /// In en, this message translates to:
  /// **'Add all {n}'**
  String pgMetaAddAll(Object n);

  /// No description provided for @pgMetaFindField.
  ///
  /// In en, this message translates to:
  /// **'Find a field'**
  String get pgMetaFindField;

  /// No description provided for @pgMetaNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No field matches “{q}”'**
  String pgMetaNoMatch(Object q);

  /// No description provided for @pgMetaEveryField.
  ///
  /// In en, this message translates to:
  /// **'Every field is in this group.'**
  String get pgMetaEveryField;

  /// No description provided for @pgMetaAddTo.
  ///
  /// In en, this message translates to:
  /// **'Add to {group}'**
  String pgMetaAddTo(Object group);

  /// No description provided for @pgMetaAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get pgMetaAdd;

  /// No description provided for @pgMetaAddField.
  ///
  /// In en, this message translates to:
  /// **'Add {field}'**
  String pgMetaAddField(Object field);

  /// No description provided for @pgMetaRemoveField.
  ///
  /// In en, this message translates to:
  /// **'Remove {field} from the group'**
  String pgMetaRemoveField(Object field);

  /// No description provided for @pgMetaAddSelected.
  ///
  /// In en, this message translates to:
  /// **'Add {n} selected'**
  String pgMetaAddSelected(Object n);

  /// No description provided for @pgMetaFieldsAdded.
  ///
  /// In en, this message translates to:
  /// **'{n} fields added to {group}'**
  String pgMetaFieldsAdded(Object n, Object group);

  /// No description provided for @pgMetaFieldsRemoved.
  ///
  /// In en, this message translates to:
  /// **'{n} fields removed'**
  String pgMetaFieldsRemoved(Object n);

  /// No description provided for @pgMetaCouldNotChangeGroup.
  ///
  /// In en, this message translates to:
  /// **'Could not change the group'**
  String get pgMetaCouldNotChangeGroup;

  /// No description provided for @pgMetaText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get pgMetaText;

  /// No description provided for @pgMetaMultiline.
  ///
  /// In en, this message translates to:
  /// **'Multiline text'**
  String get pgMetaMultiline;

  /// No description provided for @pgMetaInteger.
  ///
  /// In en, this message translates to:
  /// **'Integer number'**
  String get pgMetaInteger;

  /// No description provided for @pgMetaDecimal.
  ///
  /// In en, this message translates to:
  /// **'Decimal number'**
  String get pgMetaDecimal;

  /// No description provided for @pgMetaCheck.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get pgMetaCheck;

  /// No description provided for @pgMetaDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get pgMetaDate;

  /// No description provided for @pgMetaTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get pgMetaTime;

  /// No description provided for @pgMetaDateTime.
  ///
  /// In en, this message translates to:
  /// **'Date time'**
  String get pgMetaDateTime;

  /// No description provided for @pgMetaList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get pgMetaList;

  /// No description provided for @pgFmtTitle.
  ///
  /// In en, this message translates to:
  /// **'Supported formats'**
  String get pgFmtTitle;

  /// No description provided for @pgFmtDesc.
  ///
  /// In en, this message translates to:
  /// **'File extensions the server accepts and how it treats them.'**
  String get pgFmtDesc;

  /// No description provided for @pgColExtension.
  ///
  /// In en, this message translates to:
  /// **'Extension'**
  String get pgColExtension;

  /// No description provided for @pgColMediaType.
  ///
  /// In en, this message translates to:
  /// **'Media type'**
  String get pgColMediaType;

  /// No description provided for @pgColDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get pgColDescription;

  /// No description provided for @pgPresetTitle.
  ///
  /// In en, this message translates to:
  /// **'Transcode presets'**
  String get pgPresetTitle;

  /// No description provided for @pgPresetDesc.
  ///
  /// In en, this message translates to:
  /// **'Output presets for transcoding and exports.'**
  String get pgPresetDesc;

  /// No description provided for @pgColPreset.
  ///
  /// In en, this message translates to:
  /// **'Preset'**
  String get pgColPreset;

  /// No description provided for @pgColUpdatedBy.
  ///
  /// In en, this message translates to:
  /// **'Updated by'**
  String get pgColUpdatedBy;

  /// No description provided for @pgColUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get pgColUpdated;

  /// No description provided for @pgPresetXml.
  ///
  /// In en, this message translates to:
  /// **'Preset XML'**
  String get pgPresetXml;

  /// No description provided for @pgOvAssets.
  ///
  /// In en, this message translates to:
  /// **'Assets'**
  String get pgOvAssets;

  /// No description provided for @pgOvJobsRunning.
  ///
  /// In en, this message translates to:
  /// **'Jobs running'**
  String get pgOvJobsRunning;

  /// No description provided for @pgOvQueued.
  ///
  /// In en, this message translates to:
  /// **'{n} queued'**
  String pgOvQueued(Object n);

  /// No description provided for @pgOvFailed24.
  ///
  /// In en, this message translates to:
  /// **'Failed (24 h)'**
  String get pgOvFailed24;

  /// No description provided for @pgOvDone.
  ///
  /// In en, this message translates to:
  /// **'{n} done'**
  String pgOvDone(Object n);

  /// No description provided for @pgOvUsers.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get pgOvUsers;

  /// No description provided for @pgOvGroupsN.
  ///
  /// In en, this message translates to:
  /// **'{n} groups'**
  String pgOvGroupsN(Object n);

  /// No description provided for @pgOvLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get pgOvLibrary;

  /// No description provided for @pgOvByType.
  ///
  /// In en, this message translates to:
  /// **'{n} assets by media type'**
  String pgOvByType(Object n);

  /// No description provided for @pgOvSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get pgOvSearch;

  /// No description provided for @pgOvJobs.
  ///
  /// In en, this message translates to:
  /// **'Jobs'**
  String get pgOvJobs;

  /// No description provided for @pgOvJobs24.
  ///
  /// In en, this message translates to:
  /// **'Processing in the last 24 hours'**
  String get pgOvJobs24;

  /// No description provided for @pgOvRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get pgOvRunning;

  /// No description provided for @pgOvQueuedLabel.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get pgOvQueuedLabel;

  /// No description provided for @pgOvDoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get pgOvDoneLabel;

  /// No description provided for @pgOvFailedLabel.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pgOvFailedLabel;

  /// No description provided for @pgOvNoFailures.
  ///
  /// In en, this message translates to:
  /// **'No failed jobs in the last 24 hours.'**
  String get pgOvNoFailures;

  /// No description provided for @pgOvSetup.
  ///
  /// In en, this message translates to:
  /// **'Project setup'**
  String get pgOvSetup;

  /// No description provided for @pgOvSetupDesc.
  ///
  /// In en, this message translates to:
  /// **'What the project still needs'**
  String get pgOvSetupDesc;

  /// No description provided for @pgOvSetupMeta.
  ///
  /// In en, this message translates to:
  /// **'Metadata fields and groups'**
  String get pgOvSetupMeta;

  /// No description provided for @pgOvSetupMetaHint.
  ///
  /// In en, this message translates to:
  /// **'Lets people describe assets and filter searches by them.'**
  String get pgOvSetupMetaHint;

  /// No description provided for @pgOvSetupFormats.
  ///
  /// In en, this message translates to:
  /// **'Accepted file formats'**
  String get pgOvSetupFormats;

  /// No description provided for @pgOvSetupFormatsHint.
  ///
  /// In en, this message translates to:
  /// **'Which uploads are taken in and how they are processed.'**
  String get pgOvSetupFormatsHint;

  /// No description provided for @pgOvSetupPresets.
  ///
  /// In en, this message translates to:
  /// **'Transcode presets'**
  String get pgOvSetupPresets;

  /// No description provided for @pgOvSetupPresetsHint.
  ///
  /// In en, this message translates to:
  /// **'Outputs for transcoding and exports.'**
  String get pgOvSetupPresetsHint;

  /// No description provided for @pgOvSetupGroups.
  ///
  /// In en, this message translates to:
  /// **'User groups'**
  String get pgOvSetupGroups;

  /// No description provided for @pgOvSetupGroupsHint.
  ///
  /// In en, this message translates to:
  /// **'Grant access to teams rather than one person at a time.'**
  String get pgOvSetupGroupsHint;

  /// No description provided for @pgOvSetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get pgOvSetUp;

  /// No description provided for @pgOvContent.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get pgOvContent;

  /// No description provided for @pgOvContentDesc.
  ///
  /// In en, this message translates to:
  /// **'Schema and outputs'**
  String get pgOvContentDesc;

  /// No description provided for @pgOvMetaFields.
  ///
  /// In en, this message translates to:
  /// **'Metadata fields'**
  String get pgOvMetaFields;

  /// No description provided for @pgOvMetaGroups.
  ///
  /// In en, this message translates to:
  /// **'Metadata groups'**
  String get pgOvMetaGroups;

  /// No description provided for @pgOvFormats.
  ///
  /// In en, this message translates to:
  /// **'Formats'**
  String get pgOvFormats;

  /// No description provided for @pgOvPresets.
  ///
  /// In en, this message translates to:
  /// **'Transcode presets'**
  String get pgOvPresets;

  /// No description provided for @pgOvActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get pgOvActivity;

  /// No description provided for @pgTypeAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get pgTypeAll;

  /// No description provided for @pgTypeDocuments.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get pgTypeDocuments;

  /// No description provided for @pgShTitle.
  ///
  /// In en, this message translates to:
  /// **'Share “{name}”'**
  String pgShTitle(Object name);

  /// No description provided for @pgShFolderDesc.
  ///
  /// In en, this message translates to:
  /// **'A public link to this folder and everything in it.'**
  String get pgShFolderDesc;

  /// No description provided for @pgShItemDesc.
  ///
  /// In en, this message translates to:
  /// **'A public link to this item.'**
  String get pgShItemDesc;

  /// No description provided for @pgShAnyone.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link can view, without signing in. Playback works once a preview is ready.'**
  String get pgShAnyone;

  /// No description provided for @pgShExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get pgShExpires;

  /// No description provided for @pgShInDays.
  ///
  /// In en, this message translates to:
  /// **'In {n} days'**
  String pgShInDays(Object n);

  /// No description provided for @pgShInOneDay.
  ///
  /// In en, this message translates to:
  /// **'In 1 day'**
  String get pgShInOneDay;

  /// No description provided for @pgShOnDate.
  ///
  /// In en, this message translates to:
  /// **'On a date'**
  String get pgShOnDate;

  /// No description provided for @pgShExpiryDate.
  ///
  /// In en, this message translates to:
  /// **'Expiry date'**
  String get pgShExpiryDate;

  /// No description provided for @pgShAllowDownload.
  ///
  /// In en, this message translates to:
  /// **'Allow downloading the original'**
  String get pgShAllowDownload;

  /// No description provided for @pgShNoDownload.
  ///
  /// In en, this message translates to:
  /// **'Downloads are not allowed for you on this item'**
  String get pgShNoDownload;

  /// No description provided for @pgShPlayLimit.
  ///
  /// In en, this message translates to:
  /// **'Play limit'**
  String get pgShPlayLimit;

  /// No description provided for @pgShDownloadLimit.
  ///
  /// In en, this message translates to:
  /// **'Download limit'**
  String get pgShDownloadLimit;

  /// No description provided for @pgShBlankNoLimit.
  ///
  /// In en, this message translates to:
  /// **'Blank for no limit'**
  String get pgShBlankNoLimit;

  /// No description provided for @pgShNote.
  ///
  /// In en, this message translates to:
  /// **'Note (only you see it)'**
  String get pgShNote;

  /// No description provided for @pgShCreate.
  ///
  /// In en, this message translates to:
  /// **'Create link'**
  String get pgShCreate;

  /// No description provided for @pgShSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get pgShSave;

  /// No description provided for @pgShEditLink.
  ///
  /// In en, this message translates to:
  /// **'Edit link'**
  String get pgShEditLink;

  /// No description provided for @pgShNewLink.
  ///
  /// In en, this message translates to:
  /// **'New link'**
  String get pgShNewLink;

  /// No description provided for @pgShInFuture.
  ///
  /// In en, this message translates to:
  /// **'Choose an expiry in the future.'**
  String get pgShInFuture;

  /// No description provided for @pgShUpTo30.
  ///
  /// In en, this message translates to:
  /// **'Links can expire up to 30 days from now.'**
  String get pgShUpTo30;

  /// No description provided for @pgShWholeNumbers.
  ///
  /// In en, this message translates to:
  /// **'Usage limits must be whole numbers greater than zero, or left blank.'**
  String get pgShWholeNumbers;

  /// No description provided for @pgShActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get pgShActive;

  /// No description provided for @pgShExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get pgShExpired;

  /// No description provided for @pgShRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get pgShRevoked;

  /// No description provided for @pgShExpiresOn.
  ///
  /// In en, this message translates to:
  /// **'Expires {date}'**
  String pgShExpiresOn(Object date);

  /// No description provided for @pgShPlays.
  ///
  /// In en, this message translates to:
  /// **'Plays'**
  String get pgShPlays;

  /// No description provided for @pgShDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get pgShDownloads;

  /// No description provided for @pgShCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get pgShCopy;

  /// No description provided for @pgShQr.
  ///
  /// In en, this message translates to:
  /// **'QR code'**
  String get pgShQr;

  /// No description provided for @pgShQrLabel.
  ///
  /// In en, this message translates to:
  /// **'QR code of the link'**
  String get pgShQrLabel;

  /// No description provided for @pgShEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get pgShEdit;

  /// No description provided for @pgShNewAddress.
  ///
  /// In en, this message translates to:
  /// **'New address'**
  String get pgShNewAddress;

  /// No description provided for @pgShNewAddressTip.
  ///
  /// In en, this message translates to:
  /// **'A new address; the current one stops working'**
  String get pgShNewAddressTip;

  /// No description provided for @pgShRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get pgShRevoke;

  /// No description provided for @pgShNoAddress.
  ///
  /// In en, this message translates to:
  /// **'The address of this link was created in another browser. Make a new address to copy it here.'**
  String get pgShNoAddress;

  /// No description provided for @pgShCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get pgShCopyLink;

  /// No description provided for @pgShOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get pgShOpenLink;

  /// No description provided for @pgShShowQr.
  ///
  /// In en, this message translates to:
  /// **'Show QR code'**
  String get pgShShowQr;

  /// No description provided for @pgShHideQr.
  ///
  /// In en, this message translates to:
  /// **'Hide QR code'**
  String get pgShHideQr;

  /// No description provided for @pgShNoLonger.
  ///
  /// In en, this message translates to:
  /// **'This link no longer works'**
  String get pgShNoLonger;

  /// No description provided for @pgShRotateTitle.
  ///
  /// In en, this message translates to:
  /// **'Make a new address?'**
  String get pgShRotateTitle;

  /// No description provided for @pgShRotateBody.
  ///
  /// In en, this message translates to:
  /// **'People with the current address lose access. Share the new one with them again.'**
  String get pgShRotateBody;

  /// No description provided for @pgShRotated.
  ///
  /// In en, this message translates to:
  /// **'New address ready'**
  String get pgShRotated;

  /// No description provided for @pgShRevokeTitle.
  ///
  /// In en, this message translates to:
  /// **'Revoke this link?'**
  String get pgShRevokeTitle;

  /// No description provided for @pgShRevokeBody.
  ///
  /// In en, this message translates to:
  /// **'It stops working at once. This cannot be undone.'**
  String get pgShRevokeBody;

  /// No description provided for @pgShRevoked2.
  ///
  /// In en, this message translates to:
  /// **'Link revoked'**
  String get pgShRevoked2;

  /// No description provided for @pgShUpdated.
  ///
  /// In en, this message translates to:
  /// **'Link updated'**
  String get pgShUpdated;

  /// No description provided for @pgShCouldNotUpdate.
  ///
  /// In en, this message translates to:
  /// **'Could not update the link'**
  String get pgShCouldNotUpdate;

  /// No description provided for @pgShCouldNotCreate.
  ///
  /// In en, this message translates to:
  /// **'Could not create the link'**
  String get pgShCouldNotCreate;

  /// No description provided for @pgShCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get pgShCopied;

  /// No description provided for @pgShCreated.
  ///
  /// In en, this message translates to:
  /// **'Link created'**
  String get pgShCreated;

  /// No description provided for @pgShMakeAnother.
  ///
  /// In en, this message translates to:
  /// **'Make another'**
  String get pgShMakeAnother;

  /// No description provided for @pgShExisting.
  ///
  /// In en, this message translates to:
  /// **'Existing links'**
  String get pgShExisting;

  /// No description provided for @pgShNoActive.
  ///
  /// In en, this message translates to:
  /// **'No active links yet.'**
  String get pgShNoActive;

  /// No description provided for @pgShNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing here.'**
  String get pgShNothing;

  /// No description provided for @pgShLinksWhat.
  ///
  /// In en, this message translates to:
  /// **'the links'**
  String get pgShLinksWhat;

  /// No description provided for @pgShNoLinks.
  ///
  /// In en, this message translates to:
  /// **'No links here'**
  String get pgShNoLinks;

  /// No description provided for @pgShNoLinksBody.
  ///
  /// In en, this message translates to:
  /// **'Share an asset or a folder from its menu to create a public link.'**
  String get pgShNoLinksBody;

  /// No description provided for @pgShPostTo.
  ///
  /// In en, this message translates to:
  /// **'Post to'**
  String get pgShPostTo;

  /// No description provided for @pgShShareTo.
  ///
  /// In en, this message translates to:
  /// **'Share to {network}'**
  String pgShShareTo(Object network);

  /// No description provided for @pgShMoreApps.
  ///
  /// In en, this message translates to:
  /// **'More apps'**
  String get pgShMoreApps;

  /// No description provided for @pgShShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get pgShShare;

  /// No description provided for @pgShShareLink.
  ///
  /// In en, this message translates to:
  /// **'Share link'**
  String get pgShShareLink;

  /// No description provided for @pgShPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish to social media'**
  String get pgShPublish;

  /// No description provided for @pgShPublishTip.
  ///
  /// In en, this message translates to:
  /// **'YouTube, Instagram, Facebook, LinkedIn or TikTok'**
  String get pgShPublishTip;

  /// No description provided for @pgShNotReady.
  ///
  /// In en, this message translates to:
  /// **'This upload is still being checked and cannot be published yet'**
  String get pgShNotReady;

  /// No description provided for @pgShNeedDownload.
  ///
  /// In en, this message translates to:
  /// **'You need download permission to publish this video'**
  String get pgShNeedDownload;

  /// No description provided for @pgPubTitle.
  ///
  /// In en, this message translates to:
  /// **'Publish “{name}”'**
  String pgPubTitle(Object name);

  /// No description provided for @pgPubWhere.
  ///
  /// In en, this message translates to:
  /// **'Where to publish'**
  String get pgPubWhere;

  /// No description provided for @pgPubFormat.
  ///
  /// In en, this message translates to:
  /// **'Format and audience'**
  String get pgPubFormat;

  /// No description provided for @pgPubVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get pgPubVideo;

  /// No description provided for @pgPubText.
  ///
  /// In en, this message translates to:
  /// **'Post text'**
  String get pgPubText;

  /// No description provided for @pgPubWhen.
  ///
  /// In en, this message translates to:
  /// **'When'**
  String get pgPubWhen;

  /// No description provided for @pgPubPostAs.
  ///
  /// In en, this message translates to:
  /// **'Post as'**
  String get pgPubPostAs;

  /// No description provided for @pgPubWhoCanSee.
  ///
  /// In en, this message translates to:
  /// **'Who can see it'**
  String get pgPubWhoCanSee;

  /// No description provided for @pgPubAlwaysPublic.
  ///
  /// In en, this message translates to:
  /// **'{platform} posts from this app are always public.'**
  String pgPubAlwaysPublic(Object platform);

  /// No description provided for @pgPubWhole.
  ///
  /// In en, this message translates to:
  /// **'Whole video'**
  String get pgPubWhole;

  /// No description provided for @pgPubATrim.
  ///
  /// In en, this message translates to:
  /// **'A trim'**
  String get pgPubATrim;

  /// No description provided for @pgPubNoTrims.
  ///
  /// In en, this message translates to:
  /// **'This asset has no trims'**
  String get pgPubNoTrims;

  /// No description provided for @pgPubChooseTrim.
  ///
  /// In en, this message translates to:
  /// **'Choose a trim'**
  String get pgPubChooseTrim;

  /// No description provided for @pgPubUntitled.
  ///
  /// In en, this message translates to:
  /// **'Untitled'**
  String get pgPubUntitled;

  /// No description provided for @pgPubTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get pgPubTitleLabel;

  /// No description provided for @pgPubDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get pgPubDescription;

  /// No description provided for @pgPubEmptyDesc.
  ///
  /// In en, this message translates to:
  /// **'Empty: the title is posted as the text.'**
  String get pgPubEmptyDesc;

  /// No description provided for @pgPubPlatformText.
  ///
  /// In en, this message translates to:
  /// **'{platform} text'**
  String pgPubPlatformText(Object platform);

  /// No description provided for @pgPubNow.
  ///
  /// In en, this message translates to:
  /// **'Publish now'**
  String get pgPubNow;

  /// No description provided for @pgPubSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get pgPubSchedule;

  /// No description provided for @pgPubLocalTime.
  ///
  /// In en, this message translates to:
  /// **'Your local time'**
  String get pgPubLocalTime;

  /// No description provided for @pgPubMusic.
  ///
  /// In en, this message translates to:
  /// **'Music usage'**
  String get pgPubMusic;

  /// No description provided for @pgPubMusicBody.
  ///
  /// In en, this message translates to:
  /// **'I confirm the music in this video may be used on TikTok, as TikTok\'s Music Usage Confirmation requires.'**
  String get pgPubMusicBody;

  /// No description provided for @pgPubNoDestination.
  ///
  /// In en, this message translates to:
  /// **'No destination yet'**
  String get pgPubNoDestination;

  /// No description provided for @pgPubUntitledPost.
  ///
  /// In en, this message translates to:
  /// **'Untitled post'**
  String get pgPubUntitledPost;

  /// No description provided for @pgPubChooseWhere.
  ///
  /// In en, this message translates to:
  /// **'Choose where to publish.'**
  String get pgPubChooseWhere;

  /// No description provided for @pgPubChooseTrimBlock.
  ///
  /// In en, this message translates to:
  /// **'Choose the trim to publish.'**
  String get pgPubChooseTrimBlock;

  /// No description provided for @pgPubAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add a title.'**
  String get pgPubAddTitle;

  /// No description provided for @pgPubTitleLong.
  ///
  /// In en, this message translates to:
  /// **'The title is too long.'**
  String get pgPubTitleLong;

  /// No description provided for @pgPubDescLong.
  ///
  /// In en, this message translates to:
  /// **'The description is too long.'**
  String get pgPubDescLong;

  /// No description provided for @pgPubTextLong.
  ///
  /// In en, this message translates to:
  /// **'The post text is too long for {platform}.'**
  String pgPubTextLong(Object platform);

  /// No description provided for @pgPubTwoMinutes.
  ///
  /// In en, this message translates to:
  /// **'Schedule at least two minutes from now.'**
  String get pgPubTwoMinutes;

  /// No description provided for @pgPubConfirmMusic.
  ///
  /// In en, this message translates to:
  /// **'Confirm the music can be used on TikTok.'**
  String get pgPubConfirmMusic;

  /// No description provided for @pgPubReadySchedule.
  ///
  /// In en, this message translates to:
  /// **'Ready to schedule.'**
  String get pgPubReadySchedule;

  /// No description provided for @pgPubReady.
  ///
  /// In en, this message translates to:
  /// **'Ready to publish.'**
  String get pgPubReady;

  /// No description provided for @pgPubSchedulePost.
  ///
  /// In en, this message translates to:
  /// **'Schedule post'**
  String get pgPubSchedulePost;

  /// No description provided for @pgPubPublishTo.
  ///
  /// In en, this message translates to:
  /// **'Publish to {platform}'**
  String pgPubPublishTo(Object platform);

  /// No description provided for @pgPubPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get pgPubPublish;

  /// No description provided for @pgPubNoAccounts.
  ///
  /// In en, this message translates to:
  /// **'No social accounts are connected yet'**
  String get pgPubNoAccounts;

  /// No description provided for @pgPubNoAccountsAdmin.
  ///
  /// In en, this message translates to:
  /// **'Connect a YouTube channel, Instagram account, Facebook Page, LinkedIn profile or TikTok account. You come back here afterwards.'**
  String get pgPubNoAccountsAdmin;

  /// No description provided for @pgPubNoAccountsUser.
  ///
  /// In en, this message translates to:
  /// **'Ask a project administrator to connect the accounts you publish to.'**
  String get pgPubNoAccountsUser;

  /// No description provided for @pgPubConnectAccount.
  ///
  /// In en, this message translates to:
  /// **'Connect an account'**
  String get pgPubConnectAccount;

  /// No description provided for @pgPubConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get pgPubConnect;

  /// No description provided for @pgPubRefreshAccounts.
  ///
  /// In en, this message translates to:
  /// **'Refresh accounts'**
  String get pgPubRefreshAccounts;

  /// No description provided for @pgPubLoadingAccounts.
  ///
  /// In en, this message translates to:
  /// **'Loading accounts…'**
  String get pgPubLoadingAccounts;

  /// No description provided for @pgPubTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get pgPubTryAgain;

  /// No description provided for @pgSocIntro.
  ///
  /// In en, this message translates to:
  /// **'Videos can be published to these accounts from an asset\'s menu. Connecting opens the platform\'s own sign-in, where you choose what Easy MAM may post to.'**
  String get pgSocIntro;

  /// No description provided for @pgSocRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Accounts refreshed'**
  String get pgSocRefreshed;

  /// No description provided for @pgSocRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not refresh the accounts'**
  String get pgSocRefreshFailed;

  /// No description provided for @pgSocConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start connecting'**
  String get pgSocConnectFailed;

  /// No description provided for @pgSocConnectA.
  ///
  /// In en, this message translates to:
  /// **'Connect a {platform} account'**
  String pgSocConnectA(Object platform);

  /// No description provided for @pgSocRefreshThe.
  ///
  /// In en, this message translates to:
  /// **'Refresh the accounts'**
  String get pgSocRefreshThe;

  /// No description provided for @pgSocNone.
  ///
  /// In en, this message translates to:
  /// **'No account connected.'**
  String get pgSocNone;

  /// No description provided for @pgSocDisconnect.
  ///
  /// In en, this message translates to:
  /// **'To disconnect an account, remove Easy MAM\'s access in that platform\'s settings, then refresh the accounts here.'**
  String get pgSocDisconnect;

  /// No description provided for @pgSocUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Social publishing is not available'**
  String get pgSocUnavailable;

  /// No description provided for @pgSocUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'This Easy MAM Cloud server does not publish to social networks.'**
  String get pgSocUnavailableBody;

  /// No description provided for @pgSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get pgSaved;

  /// No description provided for @pgNewSearch.
  ///
  /// In en, this message translates to:
  /// **'New search'**
  String get pgNewSearch;

  /// No description provided for @pgSavedSearches.
  ///
  /// In en, this message translates to:
  /// **'Saved searches'**
  String get pgSavedSearches;

  /// No description provided for @pgFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get pgFavorites;

  /// No description provided for @pgRecentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get pgRecentSearches;

  /// No description provided for @pgColSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get pgColSearch;

  /// No description provided for @pgColSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get pgColSaved;

  /// No description provided for @pgColMediaId.
  ///
  /// In en, this message translates to:
  /// **'Media ID'**
  String get pgColMediaId;

  /// No description provided for @pgRunSearch.
  ///
  /// In en, this message translates to:
  /// **'Run search'**
  String get pgRunSearch;

  /// No description provided for @pgCopySearch.
  ///
  /// In en, this message translates to:
  /// **'Copy search'**
  String get pgCopySearch;

  /// No description provided for @pgRenameSaved.
  ///
  /// In en, this message translates to:
  /// **'Rename saved search'**
  String get pgRenameSaved;

  /// No description provided for @pgRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get pgRename;

  /// No description provided for @pgDeleteNamed.
  ///
  /// In en, this message translates to:
  /// **'Delete “{name}”?'**
  String pgDeleteNamed(Object name);

  /// No description provided for @pgDeleteNSearches.
  ///
  /// In en, this message translates to:
  /// **'Delete {n} saved searches?'**
  String pgDeleteNSearches(Object n);

  /// No description provided for @pgDeleteNSearchesItem.
  ///
  /// In en, this message translates to:
  /// **'Delete {n} saved searches'**
  String pgDeleteNSearchesItem(Object n);

  /// No description provided for @pgNoSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'No saved searches yet'**
  String get pgNoSavedTitle;

  /// No description provided for @pgNoSavedBody.
  ///
  /// In en, this message translates to:
  /// **'Run a search, then choose Save search above the results.'**
  String get pgNoSavedBody;

  /// No description provided for @pgStartSearch.
  ///
  /// In en, this message translates to:
  /// **'Start a search'**
  String get pgStartSearch;

  /// No description provided for @pgOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get pgOpen;

  /// No description provided for @pgCopyMediaId.
  ///
  /// In en, this message translates to:
  /// **'Copy media ID'**
  String get pgCopyMediaId;

  /// No description provided for @pgRemoveFav.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get pgRemoveFav;

  /// No description provided for @pgRemoveNFav.
  ///
  /// In en, this message translates to:
  /// **'Remove {n} from favorites'**
  String pgRemoveNFav(Object n);

  /// No description provided for @pgNoFavTitle.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet'**
  String get pgNoFavTitle;

  /// No description provided for @pgNoFavBody.
  ///
  /// In en, this message translates to:
  /// **'Star assets with S, or Add to favorites in their menu, to find them here.'**
  String get pgNoFavBody;

  /// No description provided for @pgClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get pgClearHistory;

  /// No description provided for @pgSaveSearch.
  ///
  /// In en, this message translates to:
  /// **'Save search'**
  String get pgSaveSearch;

  /// No description provided for @pgNoRecent.
  ///
  /// In en, this message translates to:
  /// **'No recent searches'**
  String get pgNoRecent;

  /// No description provided for @pgThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail'**
  String get pgThumbnail;

  /// No description provided for @panelOpenWindow.
  ///
  /// In en, this message translates to:
  /// **'Open main window'**
  String get panelOpenWindow;

  /// No description provided for @panelHide.
  ///
  /// In en, this message translates to:
  /// **'Hide panel'**
  String get panelHide;

  /// No description provided for @panelQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit Easy MAM'**
  String get panelQuit;

  /// No description provided for @askGuidePeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get askGuidePeople;

  /// No description provided for @askGuideSaid.
  ///
  /// In en, this message translates to:
  /// **'What is said'**
  String get askGuideSaid;

  /// No description provided for @askGuideText.
  ///
  /// In en, this message translates to:
  /// **'Text in the picture'**
  String get askGuideText;

  /// No description provided for @askGuideLooks.
  ///
  /// In en, this message translates to:
  /// **'How it looks'**
  String get askGuideLooks;

  /// No description provided for @askGuideTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get askGuideTags;

  /// No description provided for @askGuideMarkers.
  ///
  /// In en, this message translates to:
  /// **'Markers'**
  String get askGuideMarkers;

  /// No description provided for @askGuideTrims.
  ///
  /// In en, this message translates to:
  /// **'Trims'**
  String get askGuideTrims;

  /// No description provided for @askGuideCut.
  ///
  /// In en, this message translates to:
  /// **'Cut and export'**
  String get askGuideCut;

  /// No description provided for @askGuidePictures.
  ///
  /// In en, this message translates to:
  /// **'Pictures'**
  String get askGuidePictures;

  /// No description provided for @askGuideFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get askGuideFolders;

  /// No description provided for @askGuideNames.
  ///
  /// In en, this message translates to:
  /// **'Names and fields'**
  String get askGuideNames;

  /// No description provided for @askGuideLabels.
  ///
  /// In en, this message translates to:
  /// **'Labels and bookmarks'**
  String get askGuideLabels;

  /// No description provided for @askGuideLists.
  ///
  /// In en, this message translates to:
  /// **'Lists and sheets'**
  String get askGuideLists;

  /// No description provided for @askGuideIdeas.
  ///
  /// In en, this message translates to:
  /// **'Summaries and ideas'**
  String get askGuideIdeas;

  /// No description provided for @askGuideTranslate.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get askGuideTranslate;

  /// No description provided for @askGuideRatings.
  ///
  /// In en, this message translates to:
  /// **'Ratings and more'**
  String get askGuideRatings;

  /// No description provided for @askWhatWorkCanDo.
  ///
  /// In en, this message translates to:
  /// **'What Work can do'**
  String get askWhatWorkCanDo;

  /// No description provided for @askWhatFindCanDo.
  ///
  /// In en, this message translates to:
  /// **'What Find can do'**
  String get askWhatFindCanDo;

  /// No description provided for @askGuideWorkIntro.
  ///
  /// In en, this message translates to:
  /// **'Say what to do. Actions work on the picked results, the open one, or the last answer; you see what will change before it runs, and most changes can be undone. Summaries and ideas come from what is said and written in the clips.'**
  String get askGuideWorkIntro;

  /// No description provided for @askGuideFindIntro.
  ///
  /// In en, this message translates to:
  /// **'Describe what you are looking for: who, what is said or written, how it looks, the format. To act on the results, switch to Work.'**
  String get askGuideFindIntro;

  /// No description provided for @askStartTagLabel.
  ///
  /// In en, this message translates to:
  /// **'Tag what you find'**
  String get askStartTagLabel;

  /// No description provided for @askStartTagText.
  ///
  /// In en, this message translates to:
  /// **'Find interviews from last week and tag them |'**
  String get askStartTagText;

  /// No description provided for @askStartCutLabel.
  ///
  /// In en, this message translates to:
  /// **'Cut the moments something is said'**
  String get askStartCutLabel;

  /// No description provided for @askStartCutText.
  ///
  /// In en, this message translates to:
  /// **'Find interviews about the election and cut where they say |'**
  String get askStartCutText;

  /// No description provided for @askStartMoveLabel.
  ///
  /// In en, this message translates to:
  /// **'Move files to a folder'**
  String get askStartMoveLabel;

  /// No description provided for @askStartMoveText.
  ///
  /// In en, this message translates to:
  /// **'Move today\'s uploads to |'**
  String get askStartMoveText;

  /// No description provided for @askStartSummaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Summarise a clip'**
  String get askStartSummaryLabel;

  /// No description provided for @askStartSummaryText.
  ///
  /// In en, this message translates to:
  /// **'Find interviews about climate and summarise them|'**
  String get askStartSummaryText;

  /// No description provided for @askStartPerson.
  ///
  /// In en, this message translates to:
  /// **'{name} in an HD 16:9 video'**
  String askStartPerson(Object name);

  /// No description provided for @askStartSmiling.
  ///
  /// In en, this message translates to:
  /// **'Someone smiling, close-up'**
  String get askStartSmiling;

  /// No description provided for @askStartDrone.
  ///
  /// In en, this message translates to:
  /// **'Drone shots at sunset in 4K'**
  String get askStartDrone;

  /// No description provided for @askStartElection.
  ///
  /// In en, this message translates to:
  /// **'Interviews that mention the election'**
  String get askStartElection;

  /// No description provided for @askStartBreaking.
  ///
  /// In en, this message translates to:
  /// **'Photos with text “breaking news”'**
  String get askStartBreaking;

  /// No description provided for @askExamples.
  ///
  /// In en, this message translates to:
  /// **'Examples'**
  String get askExamples;

  /// No description provided for @askTopics.
  ///
  /// In en, this message translates to:
  /// **'Topics'**
  String get askTopics;

  /// No description provided for @askShowTopics.
  ///
  /// In en, this message translates to:
  /// **'Show topics'**
  String get askShowTopics;

  /// No description provided for @askHideTopics.
  ///
  /// In en, this message translates to:
  /// **'Hide topics'**
  String get askHideTopics;

  /// No description provided for @askNewTopic.
  ///
  /// In en, this message translates to:
  /// **'New topic'**
  String get askNewTopic;

  /// No description provided for @askNewTopicAlready.
  ///
  /// In en, this message translates to:
  /// **'This is a new topic already'**
  String get askNewTopicAlready;

  /// No description provided for @askNoTopicsYet.
  ///
  /// In en, this message translates to:
  /// **'No topics yet'**
  String get askNoTopicsYet;

  /// No description provided for @askNoTopicMentions.
  ///
  /// In en, this message translates to:
  /// **'No topic mentions that.'**
  String get askNoTopicMentions;

  /// No description provided for @askSearchTopics.
  ///
  /// In en, this message translates to:
  /// **'Search topics'**
  String get askSearchTopics;

  /// No description provided for @askDeleteTopic.
  ///
  /// In en, this message translates to:
  /// **'Delete topic {name}'**
  String askDeleteTopic(Object name);

  /// No description provided for @askInTheLibraryN.
  ///
  /// In en, this message translates to:
  /// **'in the library · {n}'**
  String askInTheLibraryN(Object n);

  /// No description provided for @askInTheLibrary.
  ///
  /// In en, this message translates to:
  /// **'in the library'**
  String get askInTheLibrary;

  /// No description provided for @askRecent.
  ///
  /// In en, this message translates to:
  /// **'recent'**
  String get askRecent;

  /// No description provided for @askOnTheseClips.
  ///
  /// In en, this message translates to:
  /// **'on these clips'**
  String get askOnTheseClips;

  /// No description provided for @askYourSearch.
  ///
  /// In en, this message translates to:
  /// **'your search'**
  String get askYourSearch;

  /// No description provided for @askInTheClip.
  ///
  /// In en, this message translates to:
  /// **'in the clip'**
  String get askInTheClip;

  /// No description provided for @askNMedia.
  ///
  /// In en, this message translates to:
  /// **'{n} media'**
  String askNMedia(Object n);

  /// No description provided for @askTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get askTags;

  /// No description provided for @askSuggestedNames.
  ///
  /// In en, this message translates to:
  /// **'Suggested names'**
  String get askSuggestedNames;

  /// No description provided for @askPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get askPeople;

  /// No description provided for @askNames.
  ///
  /// In en, this message translates to:
  /// **'Names'**
  String get askNames;

  /// No description provided for @askSearchWithMedia.
  ///
  /// In en, this message translates to:
  /// **'Search with a photo, video or sound'**
  String get askSearchWithMedia;

  /// No description provided for @askUseContext.
  ///
  /// In en, this message translates to:
  /// **'Use context'**
  String get askUseContext;

  /// No description provided for @askUseContextHint.
  ///
  /// In en, this message translates to:
  /// **'Follow-ups refine the answer before them'**
  String get askUseContextHint;

  /// No description provided for @askVoiceLanguage.
  ///
  /// In en, this message translates to:
  /// **'Voice language'**
  String get askVoiceLanguage;

  /// No description provided for @askAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get askAuto;

  /// No description provided for @askAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get askAdd;

  /// No description provided for @askContextOff.
  ///
  /// In en, this message translates to:
  /// **'Context off'**
  String get askContextOff;

  /// No description provided for @askContextOffHint.
  ///
  /// In en, this message translates to:
  /// **'Every message is a search of its own. Click to let follow-ups refine the answer before them.'**
  String get askContextOffHint;

  /// No description provided for @askSpeakNowWork.
  ///
  /// In en, this message translates to:
  /// **'Speak now. It sends when you pause.'**
  String get askSpeakNowWork;

  /// No description provided for @askSpeakNowFind.
  ///
  /// In en, this message translates to:
  /// **'Speak now. It searches when you pause.'**
  String get askSpeakNowFind;

  /// No description provided for @askStartingMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Starting the microphone…'**
  String get askStartingMicrophone;

  /// No description provided for @askWorkPlaceholderN.
  ///
  /// In en, this message translates to:
  /// **'What should we do with these {n}? e.g. “tag them archive”'**
  String askWorkPlaceholderN(Object n);

  /// No description provided for @askWorkPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Say what to do, e.g. “find interviews from last week and tag them archive”'**
  String get askWorkPlaceholder;

  /// No description provided for @askRefinePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Refine it, or ask something new, e.g. “only 4K”'**
  String get askRefinePlaceholder;

  /// No description provided for @askFindPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Describe what you are looking for, e.g. someone smiling in a 60 fps video'**
  String get askFindPlaceholder;

  /// No description provided for @askListeningWork.
  ///
  /// In en, this message translates to:
  /// **'Listening in {language}. It sends when you pause, and waits for you to run it. Esc cancels.'**
  String askListeningWork(Object language);

  /// No description provided for @askListeningFind.
  ///
  /// In en, this message translates to:
  /// **'Listening in {language}. It searches when you pause. Esc cancels.'**
  String askListeningFind(Object language);

  /// No description provided for @askSayWhatToDo.
  ///
  /// In en, this message translates to:
  /// **'Say what to do'**
  String get askSayWhatToDo;

  /// No description provided for @askDescribeWhat.
  ///
  /// In en, this message translates to:
  /// **'Describe what you are looking for'**
  String get askDescribeWhat;

  /// No description provided for @askVoiceLanguageIs.
  ///
  /// In en, this message translates to:
  /// **'Voice language: {language}'**
  String askVoiceLanguageIs(Object language);

  /// No description provided for @askCancelVoice.
  ///
  /// In en, this message translates to:
  /// **'Cancel voice search'**
  String get askCancelVoice;

  /// No description provided for @askCancelEsc.
  ///
  /// In en, this message translates to:
  /// **'Cancel (Esc)'**
  String get askCancelEsc;

  /// No description provided for @askSearchNow.
  ///
  /// In en, this message translates to:
  /// **'Search now'**
  String get askSearchNow;

  /// No description provided for @askSearchByVoice.
  ///
  /// In en, this message translates to:
  /// **'Search by voice'**
  String get askSearchByVoice;

  /// No description provided for @askVoiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Voice search needs on-device speech recognition, which this device does not have'**
  String get askVoiceUnavailable;

  /// No description provided for @askVoiceNeedsModel.
  ///
  /// In en, this message translates to:
  /// **'Voice search needs the on-device speech model. Set it up in Settings.'**
  String get askVoiceNeedsModel;

  /// No description provided for @askSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get askSend;

  /// No description provided for @askSending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get askSending;

  /// No description provided for @askHistoryNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Search history couldn’t be saved on this device.'**
  String get askHistoryNotSaved;

  /// No description provided for @askSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t send this request.'**
  String get askSendFailed;

  /// No description provided for @askWhyItMatched.
  ///
  /// In en, this message translates to:
  /// **'Why it matched'**
  String get askWhyItMatched;

  /// No description provided for @askUnselect.
  ///
  /// In en, this message translates to:
  /// **'Unselect'**
  String get askUnselect;

  /// No description provided for @askSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get askSelect;

  /// No description provided for @askPlayFrom.
  ///
  /// In en, this message translates to:
  /// **'Play from {time}'**
  String askPlayFrom(Object time);

  /// No description provided for @askShowFewer.
  ///
  /// In en, this message translates to:
  /// **'Show fewer'**
  String get askShowFewer;

  /// No description provided for @askShowAllN.
  ///
  /// In en, this message translates to:
  /// **'Show all {n}'**
  String askShowAllN(Object n);

  /// No description provided for @askOpenMediaResults.
  ///
  /// In en, this message translates to:
  /// **'Open media search results'**
  String get askOpenMediaResults;

  /// No description provided for @askSameFootage.
  ///
  /// In en, this message translates to:
  /// **'Same footage'**
  String get askSameFootage;

  /// No description provided for @askLooksLikeYourFile.
  ///
  /// In en, this message translates to:
  /// **'Looks like your file'**
  String get askLooksLikeYourFile;

  /// No description provided for @askMatch.
  ///
  /// In en, this message translates to:
  /// **'Match'**
  String get askMatch;

  /// No description provided for @askMatchesYourFilters.
  ///
  /// In en, this message translates to:
  /// **'Matches your filters: {list}.'**
  String askMatchesYourFilters(Object list);

  /// No description provided for @askMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get askMetadata;

  /// No description provided for @askTrims.
  ///
  /// In en, this message translates to:
  /// **'Trims'**
  String get askTrims;

  /// No description provided for @askOpenAt.
  ///
  /// In en, this message translates to:
  /// **'Open at {time}'**
  String askOpenAt(Object time);

  /// No description provided for @askOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get askOpen;

  /// No description provided for @askDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get askDownload;

  /// No description provided for @askShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get askShare;

  /// No description provided for @askShareNotYet.
  ///
  /// In en, this message translates to:
  /// **'This upload is still being checked and cannot be shared yet'**
  String get askShareNotYet;

  /// No description provided for @askCloseEsc.
  ///
  /// In en, this message translates to:
  /// **'Close (Esc)'**
  String get askCloseEsc;

  /// No description provided for @askClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get askClose;

  /// No description provided for @askContainsFootage.
  ///
  /// In en, this message translates to:
  /// **'Contains footage from {file} ({n}% match)'**
  String askContainsFootage(Object file, Object n);

  /// No description provided for @askStrengthFor.
  ///
  /// In en, this message translates to:
  /// **'{strength} for {file}'**
  String askStrengthFor(Object strength, Object file);

  /// No description provided for @askStrengthForWords.
  ///
  /// In en, this message translates to:
  /// **'{strength} for “{what}”'**
  String askStrengthForWords(Object strength, Object what);

  /// No description provided for @askEvidencePeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get askEvidencePeople;

  /// No description provided for @askEvidenceVisual.
  ///
  /// In en, this message translates to:
  /// **'Visual match'**
  String get askEvidenceVisual;

  /// No description provided for @askEvidenceTranscript.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get askEvidenceTranscript;

  /// No description provided for @askEvidenceOcr.
  ///
  /// In en, this message translates to:
  /// **'Text in picture'**
  String get askEvidenceOcr;

  /// No description provided for @askEvidenceTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get askEvidenceTitle;

  /// No description provided for @askEvidenceDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get askEvidenceDescription;

  /// No description provided for @askEvidenceTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get askEvidenceTags;

  /// No description provided for @askEvidenceMarkers.
  ///
  /// In en, this message translates to:
  /// **'Markers'**
  String get askEvidenceMarkers;

  /// No description provided for @askStrongMatch.
  ///
  /// In en, this message translates to:
  /// **'Strong match'**
  String get askStrongMatch;

  /// No description provided for @askGoodMatch.
  ///
  /// In en, this message translates to:
  /// **'Good match'**
  String get askGoodMatch;

  /// No description provided for @askPossibleMatch.
  ///
  /// In en, this message translates to:
  /// **'Possible match'**
  String get askPossibleMatch;

  /// No description provided for @askUnderstoodAs.
  ///
  /// In en, this message translates to:
  /// **'Understood as'**
  String get askUnderstoodAs;

  /// No description provided for @askRemoveWhat.
  ///
  /// In en, this message translates to:
  /// **'Remove {what}'**
  String askRemoveWhat(Object what);

  /// No description provided for @askUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading'**
  String get askUploading;

  /// No description provided for @askFindingMatches.
  ///
  /// In en, this message translates to:
  /// **'Finding matches'**
  String get askFindingMatches;

  /// No description provided for @askAttachAgainHint.
  ///
  /// In en, this message translates to:
  /// **'Files are not kept after the app restarts. Attach {name} again to search with it.'**
  String askAttachAgainHint(Object name);

  /// No description provided for @askAttachAgain.
  ///
  /// In en, this message translates to:
  /// **'Attach again'**
  String get askAttachAgain;

  /// No description provided for @askEditPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview of the edit'**
  String get askEditPreview;

  /// No description provided for @askHoldOriginal.
  ///
  /// In en, this message translates to:
  /// **'Hold to see the original'**
  String get askHoldOriginal;

  /// No description provided for @askOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get askOriginal;

  /// No description provided for @askTheOriginal.
  ///
  /// In en, this message translates to:
  /// **'The original'**
  String get askTheOriginal;

  /// No description provided for @askEditPreviewNote.
  ///
  /// In en, this message translates to:
  /// **'A preview: the copy is saved next to the original when you run it. The original is not changed.'**
  String get askEditPreviewNote;

  /// No description provided for @askCannotSearchFile.
  ///
  /// In en, this message translates to:
  /// **'This file cannot be searched.'**
  String get askCannotSearchFile;

  /// No description provided for @askDropToSearch.
  ///
  /// In en, this message translates to:
  /// **'Drop to search with this file'**
  String get askDropToSearch;

  /// No description provided for @askDropHint.
  ///
  /// In en, this message translates to:
  /// **'It searches at once for the same footage and look-alikes.'**
  String get askDropHint;

  /// No description provided for @aiNotSetUp.
  ///
  /// In en, this message translates to:
  /// **'On-device AI is not set up on this device. You can set it up in Settings → Preferences.'**
  String get aiNotSetUp;

  /// A capability (Translation, Summaries …) cannot run here
  ///
  /// In en, this message translates to:
  /// **'{what} is not available on this device.'**
  String aiUnavailableWhat(String what);

  /// No description provided for @aiWhatTranslation.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get aiWhatTranslation;

  /// No description provided for @aiWhatDetection.
  ///
  /// In en, this message translates to:
  /// **'Language detection'**
  String get aiWhatDetection;

  /// No description provided for @aiWhatSummaries.
  ///
  /// In en, this message translates to:
  /// **'Summaries'**
  String get aiWhatSummaries;

  /// No description provided for @aiWhatModel.
  ///
  /// In en, this message translates to:
  /// **'The on-device language model'**
  String get aiWhatModel;

  /// No description provided for @aiCouldNotFinish.
  ///
  /// In en, this message translates to:
  /// **'On-device AI could not finish'**
  String get aiCouldNotFinish;

  /// No description provided for @aiOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get aiOpenSettings;

  /// No description provided for @aiMarkTip.
  ///
  /// In en, this message translates to:
  /// **'Made on this device by on-device AI. Check it before you use it.'**
  String get aiMarkTip;

  /// No description provided for @aiMarkLabel.
  ///
  /// In en, this message translates to:
  /// **'Made by on-device AI'**
  String get aiMarkLabel;

  /// The device's own language in a language picker
  ///
  /// In en, this message translates to:
  /// **'{lang} (this device)'**
  String aiThisDevice(String lang);

  /// No description provided for @aiAboutClip.
  ///
  /// In en, this message translates to:
  /// **'About this clip'**
  String get aiAboutClip;

  /// No description provided for @aiPlayFrom.
  ///
  /// In en, this message translates to:
  /// **'Play from {time}'**
  String aiPlayFrom(String time);

  /// No description provided for @aiWriteShortSummary.
  ///
  /// In en, this message translates to:
  /// **'Write a short summary'**
  String get aiWriteShortSummary;

  /// No description provided for @aiCouldNotSummarize.
  ///
  /// In en, this message translates to:
  /// **'Could not summarize'**
  String get aiCouldNotSummarize;

  /// No description provided for @aiCouldNotSuggestTags.
  ///
  /// In en, this message translates to:
  /// **'Could not suggest tags'**
  String get aiCouldNotSuggestTags;

  /// No description provided for @aiCouldNotAddTag.
  ///
  /// In en, this message translates to:
  /// **'Could not add “{tag}”'**
  String aiCouldNotAddTag(String tag);

  /// No description provided for @aiAddingTags.
  ///
  /// In en, this message translates to:
  /// **'Adding tags'**
  String get aiAddingTags;

  /// No description provided for @aiTagsAdded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tag added} other{{count} tags added}}'**
  String aiTagsAdded(int count);

  /// No description provided for @aiUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get aiUndo;

  /// No description provided for @aiSuggestTags.
  ///
  /// In en, this message translates to:
  /// **'Suggest tags from the clip'**
  String get aiSuggestTags;

  /// No description provided for @aiSuggested.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get aiSuggested;

  /// No description provided for @aiTopicsTip.
  ///
  /// In en, this message translates to:
  /// **'Topics from on-device AI'**
  String get aiTopicsTip;

  /// No description provided for @aiMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get aiMore;

  /// No description provided for @aiAddAll.
  ///
  /// In en, this message translates to:
  /// **'Add all'**
  String get aiAddAll;

  /// No description provided for @aiCloseSuggestions.
  ///
  /// In en, this message translates to:
  /// **'Close the suggestions'**
  String get aiCloseSuggestions;

  /// No description provided for @aiNothingNew.
  ///
  /// In en, this message translates to:
  /// **'Nothing new to suggest: the clip\'s main names and topics are already tagged.'**
  String get aiNothingNew;

  /// No description provided for @aiCouldNotDescribe.
  ///
  /// In en, this message translates to:
  /// **'Could not write a description'**
  String get aiCouldNotDescribe;

  /// No description provided for @aiSuggestAnotherDescription.
  ///
  /// In en, this message translates to:
  /// **'Suggest another description'**
  String get aiSuggestAnotherDescription;

  /// No description provided for @aiSuggestDescription.
  ///
  /// In en, this message translates to:
  /// **'Suggest a description'**
  String get aiSuggestDescription;

  /// No description provided for @aiWriting.
  ///
  /// In en, this message translates to:
  /// **'Writing…'**
  String get aiWriting;

  /// No description provided for @aiWrittenNote.
  ///
  /// In en, this message translates to:
  /// **'Written by on-device AI from what the clip says. Check it before saving.'**
  String get aiWrittenNote;

  /// No description provided for @aiKeyLinesNote.
  ///
  /// In en, this message translates to:
  /// **'The clip\'s key lines, in its own words.'**
  String get aiKeyLinesNote;

  /// No description provided for @aiRewriteAsProse.
  ///
  /// In en, this message translates to:
  /// **'Rewrite as prose'**
  String get aiRewriteAsProse;

  /// No description provided for @aiDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get aiDiscard;

  /// No description provided for @aiAddToIt.
  ///
  /// In en, this message translates to:
  /// **'Add to it'**
  String get aiAddToIt;

  /// No description provided for @aiReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get aiReplace;

  /// No description provided for @aiUse.
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get aiUse;

  /// No description provided for @aiCouldNotSuggestTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not suggest a title'**
  String get aiCouldNotSuggestTitle;

  /// No description provided for @aiSuggestTitle.
  ///
  /// In en, this message translates to:
  /// **'Suggest a title'**
  String get aiSuggestTitle;

  /// No description provided for @aiBetterTitles.
  ///
  /// In en, this message translates to:
  /// **'Better titles'**
  String get aiBetterTitles;

  /// No description provided for @aiClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get aiClose;

  /// No description provided for @aiCouldNotTranslate.
  ///
  /// In en, this message translates to:
  /// **'Could not translate'**
  String get aiCouldNotTranslate;

  /// No description provided for @aiShowTheOriginal.
  ///
  /// In en, this message translates to:
  /// **'Show the original'**
  String get aiShowTheOriginal;

  /// No description provided for @aiTranslateInto.
  ///
  /// In en, this message translates to:
  /// **'Translate into {lang}'**
  String aiTranslateInto(String lang);

  /// No description provided for @aiTranslate.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get aiTranslate;

  /// No description provided for @aiHideSummary.
  ///
  /// In en, this message translates to:
  /// **'Hide the summary'**
  String get aiHideSummary;

  /// No description provided for @aiSummarize.
  ///
  /// In en, this message translates to:
  /// **'Summarize'**
  String get aiSummarize;

  /// No description provided for @aiSummarizing.
  ///
  /// In en, this message translates to:
  /// **'Summarizing…'**
  String get aiSummarizing;

  /// No description provided for @aiCopySummary.
  ///
  /// In en, this message translates to:
  /// **'Copy the summary'**
  String get aiCopySummary;

  /// No description provided for @aiCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get aiCopied;

  /// No description provided for @aiTranslatingProgress.
  ///
  /// In en, this message translates to:
  /// **'Translating into {lang}… {done} of {total}'**
  String aiTranslatingProgress(String lang, int done, int total);

  /// No description provided for @aiTranslatedInto.
  ///
  /// In en, this message translates to:
  /// **'Translated into {lang}'**
  String aiTranslatedInto(String lang);

  /// No description provided for @aiShowOriginal.
  ///
  /// In en, this message translates to:
  /// **'Show original'**
  String get aiShowOriginal;

  /// No description provided for @aiCardTitle.
  ///
  /// In en, this message translates to:
  /// **'On-device AI'**
  String get aiCardTitle;

  /// No description provided for @aiPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Runs on this device with its own AI models. Text never leaves it, and it works offline once downloaded.'**
  String get aiPrivacy;

  /// No description provided for @aiUseOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Use on-device AI'**
  String get aiUseOnDevice;

  /// No description provided for @aiUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not available on this device.'**
  String get aiUnsupported;

  /// No description provided for @aiTranslateIntoLabel.
  ///
  /// In en, this message translates to:
  /// **'Translate into'**
  String get aiTranslateIntoLabel;

  /// No description provided for @aiTranslateIntoHint.
  ///
  /// In en, this message translates to:
  /// **'Summaries and answers to requests in other languages are written in this language.'**
  String get aiTranslateIntoHint;

  /// No description provided for @aiAbilityTranslate.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get aiAbilityTranslate;

  /// No description provided for @aiAbilityTranslateHint.
  ///
  /// In en, this message translates to:
  /// **'Lets Find understand requests in other languages and answer in them.'**
  String get aiAbilityTranslateHint;

  /// No description provided for @aiAbilityDetect.
  ///
  /// In en, this message translates to:
  /// **'Detect language'**
  String get aiAbilityDetect;

  /// No description provided for @aiAbilityDetectHint.
  ///
  /// In en, this message translates to:
  /// **'Knows which language a text or a request is in, so translation is offered only when it helps.'**
  String get aiAbilityDetectHint;

  /// No description provided for @aiAbilityModel.
  ///
  /// In en, this message translates to:
  /// **'Language model'**
  String get aiAbilityModel;

  /// No description provided for @aiAbilityModelHint.
  ///
  /// In en, this message translates to:
  /// **'Writes summaries as prose, better chapter titles, tags and titles, and reads chatty Find requests. Key moments, chapters, tags and descriptions work without it.'**
  String get aiAbilityModelHint;

  /// No description provided for @aiReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get aiReady;

  /// No description provided for @aiDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get aiDownload;

  /// No description provided for @aiDownloadingPct.
  ///
  /// In en, this message translates to:
  /// **'Downloading {pct}%'**
  String aiDownloadingPct(int pct);

  /// No description provided for @aiWaitingForDownload.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the download'**
  String get aiWaitingForDownload;

  /// No description provided for @aiNotAvailableHere.
  ///
  /// In en, this message translates to:
  /// **'Not available here'**
  String get aiNotAvailableHere;

  /// No description provided for @assetRated.
  ///
  /// In en, this message translates to:
  /// **'Rated “{name}” {n} of 5'**
  String assetRated(String name, int n);

  /// No description provided for @assetRatingCleared.
  ///
  /// In en, this message translates to:
  /// **'Rating cleared from “{name}”'**
  String assetRatingCleared(String name);

  /// No description provided for @assetRatingNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Could not save the rating'**
  String get assetRatingNotSaved;

  /// No description provided for @assetUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get assetUndo;

  /// No description provided for @assetEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get assetEdit;

  /// No description provided for @assetFindSimilar.
  ///
  /// In en, this message translates to:
  /// **'Find similar media'**
  String get assetFindSimilar;

  /// No description provided for @assetNoFingerprint.
  ///
  /// In en, this message translates to:
  /// **'No fingerprint yet'**
  String get assetNoFingerprint;

  /// No description provided for @assetStateMediaError.
  ///
  /// In en, this message translates to:
  /// **'Media error'**
  String get assetStateMediaError;

  /// No description provided for @assetStateArchived.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get assetStateArchived;

  /// No description provided for @assetNoAssetSelected.
  ///
  /// In en, this message translates to:
  /// **'No asset selected'**
  String get assetNoAssetSelected;

  /// No description provided for @assetOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening asset…'**
  String get assetOpening;

  /// No description provided for @assetNotShareableYet.
  ///
  /// In en, this message translates to:
  /// **'This upload is still being checked and cannot be shared yet'**
  String get assetNotShareableYet;

  /// No description provided for @assetLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get assetLinkCopied;

  /// No description provided for @assetTabTranscript.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get assetTabTranscript;

  /// No description provided for @assetTabPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get assetTabPeople;

  /// No description provided for @assetTabOcr.
  ///
  /// In en, this message translates to:
  /// **'OCR'**
  String get assetTabOcr;

  /// No description provided for @assetLanePeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get assetLanePeople;

  /// No description provided for @assetLaneSpeech.
  ///
  /// In en, this message translates to:
  /// **'Speech'**
  String get assetLaneSpeech;

  /// No description provided for @assetLaneOcr.
  ///
  /// In en, this message translates to:
  /// **'OCR'**
  String get assetLaneOcr;

  /// No description provided for @assetUnknownPerson.
  ///
  /// In en, this message translates to:
  /// **'Unknown person'**
  String get assetUnknownPerson;

  /// No description provided for @assetShowInPeople.
  ///
  /// In en, this message translates to:
  /// **'Show in People'**
  String get assetShowInPeople;

  /// No description provided for @assetEverywhereTheyAppear.
  ///
  /// In en, this message translates to:
  /// **'Everywhere they appear'**
  String get assetEverywhereTheyAppear;

  /// No description provided for @assetTrimsFromAppearances.
  ///
  /// In en, this message translates to:
  /// **'Make trims from all appearances'**
  String get assetTrimsFromAppearances;

  /// No description provided for @assetShowInTranscript.
  ///
  /// In en, this message translates to:
  /// **'Show in the transcript'**
  String get assetShowInTranscript;

  /// No description provided for @assetCopyText.
  ///
  /// In en, this message translates to:
  /// **'Copy the text'**
  String get assetCopyText;

  /// No description provided for @assetTrimOfLine.
  ///
  /// In en, this message translates to:
  /// **'Make a trim of this line'**
  String get assetTrimOfLine;

  /// No description provided for @assetTrimsWhereTextShows.
  ///
  /// In en, this message translates to:
  /// **'Make trims wherever this text shows'**
  String get assetTrimsWhereTextShows;

  /// No description provided for @assetOverlayText.
  ///
  /// In en, this message translates to:
  /// **'Text (OCR)'**
  String get assetOverlayText;

  /// No description provided for @assetOverlayTranscript.
  ///
  /// In en, this message translates to:
  /// **'Transcript captions'**
  String get assetOverlayTranscript;

  /// No description provided for @assetPlayFromHere.
  ///
  /// In en, this message translates to:
  /// **'Play from here'**
  String get assetPlayFromHere;

  /// No description provided for @assetAddMarkerHere.
  ///
  /// In en, this message translates to:
  /// **'Add marker here'**
  String get assetAddMarkerHere;

  /// No description provided for @assetClearInOut.
  ///
  /// In en, this message translates to:
  /// **'Clear in and out'**
  String get assetClearInOut;

  /// No description provided for @assetTrimInToOut.
  ///
  /// In en, this message translates to:
  /// **'Make a trim from in to out'**
  String get assetTrimInToOut;

  /// No description provided for @assetCopyTimecode.
  ///
  /// In en, this message translates to:
  /// **'Copy timecode'**
  String get assetCopyTimecode;

  /// No description provided for @assetZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get assetZoomOut;

  /// No description provided for @assetZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get assetZoomIn;

  /// No description provided for @assetActualPixels.
  ///
  /// In en, this message translates to:
  /// **'Actual pixels'**
  String get assetActualPixels;

  /// No description provided for @assetFit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get assetFit;

  /// No description provided for @assetCannotPreview.
  ///
  /// In en, this message translates to:
  /// **'This file type cannot be previewed in the browser.'**
  String get assetCannotPreview;

  /// No description provided for @assetCannotPreviewApp.
  ///
  /// In en, this message translates to:
  /// **'This file type cannot be previewed here.'**
  String get assetCannotPreviewApp;

  /// No description provided for @assetFileUnreadable.
  ///
  /// In en, this message translates to:
  /// **'The file could not be read.'**
  String get assetFileUnreadable;

  /// No description provided for @assetQuickLook.
  ///
  /// In en, this message translates to:
  /// **'Quick Look'**
  String get assetQuickLook;

  /// No description provided for @assetImageEditorSoon.
  ///
  /// In en, this message translates to:
  /// **'The image editor is not available yet.'**
  String get assetImageEditorSoon;

  /// No description provided for @assetOverlayFaces.
  ///
  /// In en, this message translates to:
  /// **'Faces'**
  String get assetOverlayFaces;

  /// No description provided for @assetThisAsset.
  ///
  /// In en, this message translates to:
  /// **'this asset'**
  String get assetThisAsset;

  /// No description provided for @assetPreviewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The preview is currently unavailable.'**
  String get assetPreviewUnavailable;

  /// No description provided for @ocrTab.
  ///
  /// In en, this message translates to:
  /// **'OCR'**
  String get ocrTab;

  /// No description provided for @ocrAlreadyHasJob.
  ///
  /// In en, this message translates to:
  /// **'This file already has a text-reading job. It is shown here.'**
  String get ocrAlreadyHasJob;

  /// No description provided for @ocrNoAccess.
  ///
  /// In en, this message translates to:
  /// **'You cannot read the text of this file. Ask the project owner about the license or your access.'**
  String get ocrNoAccess;

  /// No description provided for @ocrStarted.
  ///
  /// In en, this message translates to:
  /// **'Reading the text'**
  String get ocrStarted;

  /// No description provided for @ocrStartedBody.
  ///
  /// In en, this message translates to:
  /// **'Progress shows here. You can keep working meanwhile.'**
  String get ocrStartedBody;

  /// No description provided for @ocrAlreadyBeingRead.
  ///
  /// In en, this message translates to:
  /// **'Already being read'**
  String get ocrAlreadyBeingRead;

  /// No description provided for @ocrCouldNotStart.
  ///
  /// In en, this message translates to:
  /// **'Could not start reading the text'**
  String get ocrCouldNotStart;

  /// No description provided for @ocrTryingAgain.
  ///
  /// In en, this message translates to:
  /// **'Trying again'**
  String get ocrTryingAgain;

  /// No description provided for @ocrCouldNotRetry.
  ///
  /// In en, this message translates to:
  /// **'Could not retry'**
  String get ocrCouldNotRetry;

  /// No description provided for @ocrMarkerAdded.
  ///
  /// In en, this message translates to:
  /// **'Marker added at {tc}'**
  String ocrMarkerAdded(String tc);

  /// No description provided for @ocrCouldNotAddMarker.
  ///
  /// In en, this message translates to:
  /// **'Could not add the marker'**
  String get ocrCouldNotAddMarker;

  /// No description provided for @ocrDescriptionUpdated.
  ///
  /// In en, this message translates to:
  /// **'Description updated'**
  String get ocrDescriptionUpdated;

  /// No description provided for @ocrCouldNotUpdateDescription.
  ///
  /// In en, this message translates to:
  /// **'Could not update the description'**
  String get ocrCouldNotUpdateDescription;

  /// No description provided for @ocrNothingToRead.
  ///
  /// In en, this message translates to:
  /// **'Nothing to read'**
  String get ocrNothingToRead;

  /// No description provided for @ocrNoMediaFile.
  ///
  /// In en, this message translates to:
  /// **'This asset has no media file.'**
  String get ocrNoMediaFile;

  /// No description provided for @ocrNotAvailableToYou.
  ///
  /// In en, this message translates to:
  /// **'The text of this file is not available to you'**
  String get ocrNotAvailableToYou;

  /// No description provided for @ocrWhat.
  ///
  /// In en, this message translates to:
  /// **'the text in the picture'**
  String get ocrWhat;

  /// No description provided for @ocrLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading the text…'**
  String get ocrLoading;

  /// No description provided for @ocrNoTextFound.
  ///
  /// In en, this message translates to:
  /// **'No text found'**
  String get ocrNoTextFound;

  /// No description provided for @ocrNothingReadable.
  ///
  /// In en, this message translates to:
  /// **'Nothing readable was found in the picture.'**
  String get ocrNothingReadable;

  /// No description provided for @ocrNotAnalysed.
  ///
  /// In en, this message translates to:
  /// **'This file has not been analysed yet'**
  String get ocrNotAnalysed;

  /// No description provided for @ocrNotAnalysedBody.
  ///
  /// In en, this message translates to:
  /// **'Read the text that appears in the picture, such as names, headlines, signs and scoreboards, and find footage by it.'**
  String get ocrNotAnalysedBody;

  /// No description provided for @ocrReadTheText.
  ///
  /// In en, this message translates to:
  /// **'Read the text'**
  String get ocrReadTheText;

  /// No description provided for @ocrColSure.
  ///
  /// In en, this message translates to:
  /// **'Sure'**
  String get ocrColSure;

  /// No description provided for @ocrColSeen.
  ///
  /// In en, this message translates to:
  /// **'Seen'**
  String get ocrColSeen;

  /// No description provided for @ocrPieces.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 piece of text} other{{count} pieces of text}}'**
  String ocrPieces(int count);

  /// No description provided for @ocrCopyAllTip.
  ///
  /// In en, this message translates to:
  /// **'Copy all the text'**
  String get ocrCopyAllTip;

  /// No description provided for @ocrUseAsInOut.
  ///
  /// In en, this message translates to:
  /// **'Use as in / out'**
  String get ocrUseAsInOut;

  /// No description provided for @ocrAddAsMarker.
  ///
  /// In en, this message translates to:
  /// **'Add as marker'**
  String get ocrAddAsMarker;

  /// No description provided for @ocrUseAsDescription.
  ///
  /// In en, this message translates to:
  /// **'Use as description'**
  String get ocrUseAsDescription;

  /// No description provided for @ocrFindElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Find elsewhere'**
  String get ocrFindElsewhere;

  /// No description provided for @ocrFindClips.
  ///
  /// In en, this message translates to:
  /// **'Find clips showing this text'**
  String get ocrFindClips;

  /// No description provided for @ocrReadingProgress.
  ///
  /// In en, this message translates to:
  /// **'Reading the text… {percent}%'**
  String ocrReadingProgress(int percent);

  /// No description provided for @ocrReadSoon.
  ///
  /// In en, this message translates to:
  /// **'The text will be read soon…'**
  String get ocrReadSoon;

  /// No description provided for @ocrProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'Text reading progress'**
  String get ocrProgressLabel;

  /// No description provided for @ocrDisabled.
  ///
  /// In en, this message translates to:
  /// **'Reading the text is switched off for this file\'s job. It starts when someone turns it on under Activity.'**
  String get ocrDisabled;

  /// No description provided for @ocrFailed.
  ///
  /// In en, this message translates to:
  /// **'Reading the text failed.'**
  String get ocrFailed;

  /// No description provided for @ocrCanceled.
  ///
  /// In en, this message translates to:
  /// **'Reading the text was canceled.'**
  String get ocrCanceled;

  /// No description provided for @assetPanelOutAfterIn.
  ///
  /// In en, this message translates to:
  /// **'The out point must be after the in point'**
  String get assetPanelOutAfterIn;

  /// No description provided for @assetPanelCouldNotSave.
  ///
  /// In en, this message translates to:
  /// **'Could not save'**
  String get assetPanelCouldNotSave;

  /// No description provided for @assetPanelRenamedTo.
  ///
  /// In en, this message translates to:
  /// **'Renamed to “{name}”'**
  String assetPanelRenamedTo(String name);

  /// No description provided for @assetPanelDeletedNamed.
  ///
  /// In en, this message translates to:
  /// **'Deleted “{name}”'**
  String assetPanelDeletedNamed(String name);

  /// No description provided for @assetPanelDeleteNMarkers.
  ///
  /// In en, this message translates to:
  /// **'Delete {n} markers?'**
  String assetPanelDeleteNMarkers(int n);

  /// No description provided for @assetPanelDeleteNMarkersLabel.
  ///
  /// In en, this message translates to:
  /// **'Delete {n} markers'**
  String assetPanelDeleteNMarkersLabel(int n);

  /// No description provided for @assetPanelNDeleted.
  ///
  /// In en, this message translates to:
  /// **'{n} deleted'**
  String assetPanelNDeleted(int n);

  /// No description provided for @assetPanelNNotDeleted.
  ///
  /// In en, this message translates to:
  /// **'{n} of {total} were not deleted'**
  String assetPanelNNotDeleted(int n, int total);

  /// No description provided for @assetPanelNoMetadataFields.
  ///
  /// In en, this message translates to:
  /// **'No metadata fields'**
  String get assetPanelNoMetadataFields;

  /// No description provided for @assetPanelNoMetadataFieldsBody.
  ///
  /// In en, this message translates to:
  /// **'An administrator can add metadata groups to this project.'**
  String get assetPanelNoMetadataFieldsBody;

  /// No description provided for @assetPanelTheMetadata.
  ///
  /// In en, this message translates to:
  /// **'the metadata'**
  String get assetPanelTheMetadata;

  /// No description provided for @assetPanelCouldNotSaveMetadata.
  ///
  /// In en, this message translates to:
  /// **'Could not save metadata'**
  String get assetPanelCouldNotSaveMetadata;

  /// No description provided for @assetPanelChangesStillHere.
  ///
  /// In en, this message translates to:
  /// **'Your changes are still here. {reason}'**
  String assetPanelChangesStillHere(String reason);

  /// No description provided for @assetPanelNothingToAdd.
  ///
  /// In en, this message translates to:
  /// **'Nothing to add'**
  String get assetPanelNothingToAdd;

  /// No description provided for @assetPanelTagRule.
  ///
  /// In en, this message translates to:
  /// **'Tags need at least 2 characters and can\'t repeat an existing tag.'**
  String get assetPanelTagRule;

  /// No description provided for @assetPanelAddTagsHint.
  ///
  /// In en, this message translates to:
  /// **'Add tags, separated by commas'**
  String get assetPanelAddTagsHint;

  /// No description provided for @assetPanelNewTags.
  ///
  /// In en, this message translates to:
  /// **'New tags'**
  String get assetPanelNewTags;

  /// No description provided for @assetPanelTagTooShort.
  ///
  /// In en, this message translates to:
  /// **'Tags need at least 2 characters'**
  String get assetPanelTagTooShort;

  /// No description provided for @assetPanelSaveTag.
  ///
  /// In en, this message translates to:
  /// **'Save tag'**
  String get assetPanelSaveTag;

  /// No description provided for @assetPanelShowAllWithTag.
  ///
  /// In en, this message translates to:
  /// **'Show all with this tag'**
  String get assetPanelShowAllWithTag;

  /// No description provided for @assetPanelCouldNotAddTag.
  ///
  /// In en, this message translates to:
  /// **'Could not add “{tag}”'**
  String assetPanelCouldNotAddTag(String tag);

  /// No description provided for @assetPanelSkippedTags.
  ///
  /// In en, this message translates to:
  /// **'Skipped {tags}'**
  String assetPanelSkippedTags(String tags);

  /// No description provided for @assetPanelTagChanged.
  ///
  /// In en, this message translates to:
  /// **'Tag changed to “{to}”'**
  String assetPanelTagChanged(String to);

  /// No description provided for @assetPanelTagMerged.
  ///
  /// In en, this message translates to:
  /// **'“{from}” merged into “{to}”'**
  String assetPanelTagMerged(String from, String to);

  /// No description provided for @assetPanelCouldNotChangeTag.
  ///
  /// In en, this message translates to:
  /// **'Could not change “{tag}”'**
  String assetPanelCouldNotChangeTag(String tag);

  /// No description provided for @assetPanelCouldNotRemoveTag.
  ///
  /// In en, this message translates to:
  /// **'Could not remove “{tag}”'**
  String assetPanelCouldNotRemoveTag(String tag);

  /// No description provided for @assetPanelEditTag.
  ///
  /// In en, this message translates to:
  /// **'Edit tag {tag}'**
  String assetPanelEditTag(String tag);

  /// No description provided for @assetPanelRemoveTag.
  ///
  /// In en, this message translates to:
  /// **'Remove tag {tag}'**
  String assetPanelRemoveTag(String tag);

  /// No description provided for @assetPanelNewNameForTag.
  ///
  /// In en, this message translates to:
  /// **'New name for tag {tag}'**
  String assetPanelNewNameForTag(String tag);

  /// No description provided for @assetPanelTheCaptions.
  ///
  /// In en, this message translates to:
  /// **'the captions'**
  String get assetPanelTheCaptions;

  /// No description provided for @assetPanelNoCaptions.
  ///
  /// In en, this message translates to:
  /// **'No captions yet'**
  String get assetPanelNoCaptions;

  /// No description provided for @assetPanelNoCaptionsBody.
  ///
  /// In en, this message translates to:
  /// **'Add a Closed Caption or subtitle file above to read its lines here, in sync with the video.'**
  String get assetPanelNoCaptionsBody;

  /// No description provided for @assetPanelPlayThisLine.
  ///
  /// In en, this message translates to:
  /// **'Play this line'**
  String get assetPanelPlayThisLine;

  /// No description provided for @assetPanelCaptionTrack.
  ///
  /// In en, this message translates to:
  /// **'Caption track'**
  String get assetPanelCaptionTrack;

  /// No description provided for @assetPanelTrackN.
  ///
  /// In en, this message translates to:
  /// **'Track {id}'**
  String assetPanelTrackN(String id);

  /// No description provided for @assetPanelNLines.
  ///
  /// In en, this message translates to:
  /// **'{n} lines'**
  String assetPanelNLines(int n);

  /// No description provided for @assetPanelTheCollection.
  ///
  /// In en, this message translates to:
  /// **'the collection'**
  String get assetPanelTheCollection;

  /// No description provided for @assetPanelLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get assetPanelLanguage;

  /// No description provided for @assetPanelRelation.
  ///
  /// In en, this message translates to:
  /// **'Relation'**
  String get assetPanelRelation;

  /// No description provided for @assetPanelPartOfAsset.
  ///
  /// In en, this message translates to:
  /// **'Part of asset'**
  String get assetPanelPartOfAsset;

  /// No description provided for @assetPanelRelated.
  ///
  /// In en, this message translates to:
  /// **'Related'**
  String get assetPanelRelated;

  /// No description provided for @assetPanelPart.
  ///
  /// In en, this message translates to:
  /// **'Part'**
  String get assetPanelPart;

  /// No description provided for @assetPanelConvertToSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Convert to subtitle'**
  String get assetPanelConvertToSubtitle;

  /// No description provided for @assetPanelMakeClosedCaption.
  ///
  /// In en, this message translates to:
  /// **'Make this the Closed Caption'**
  String get assetPanelMakeClosedCaption;

  /// No description provided for @assetPanelCouldNotConvert.
  ///
  /// In en, this message translates to:
  /// **'Could not convert'**
  String get assetPanelCouldNotConvert;

  /// No description provided for @assetPanelNowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is now a subtitle'**
  String assetPanelNowSubtitle(String name);

  /// No description provided for @assetPanelNowClosedCaption.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is now the Closed Caption'**
  String assetPanelNowClosedCaption(String name);

  /// No description provided for @assetPanelCollectionProperties.
  ///
  /// In en, this message translates to:
  /// **'Collection properties'**
  String get assetPanelCollectionProperties;

  /// No description provided for @assetPanelRemoveFromCollection.
  ///
  /// In en, this message translates to:
  /// **'Remove from collection'**
  String get assetPanelRemoveFromCollection;

  /// No description provided for @assetPanelRemoveFromCollectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove “{name}” from the collection?'**
  String assetPanelRemoveFromCollectionTitle(String name);

  /// No description provided for @assetPanelToRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'The files move to the recycle bin.'**
  String get assetPanelToRecycleBin;

  /// No description provided for @assetPanelRemovedFromCollection.
  ///
  /// In en, this message translates to:
  /// **'Removed from the collection'**
  String get assetPanelRemovedFromCollection;

  /// No description provided for @assetPanelCouldNotRemove.
  ///
  /// In en, this message translates to:
  /// **'Could not remove'**
  String get assetPanelCouldNotRemove;

  /// No description provided for @assetPanelNoLinkedFiles.
  ///
  /// In en, this message translates to:
  /// **'No linked files'**
  String get assetPanelNoLinkedFiles;

  /// No description provided for @assetPanelNoLinkedFilesEdit.
  ///
  /// In en, this message translates to:
  /// **'Add a Closed Caption or other files to this asset\'s collection.'**
  String get assetPanelNoLinkedFilesEdit;

  /// No description provided for @assetPanelNoLinkedFilesView.
  ///
  /// In en, this message translates to:
  /// **'Caption files and other files attached to this asset are listed here.'**
  String get assetPanelNoLinkedFilesView;

  /// No description provided for @assetPanelRelatedToAsset.
  ///
  /// In en, this message translates to:
  /// **'Related to the asset'**
  String get assetPanelRelatedToAsset;

  /// No description provided for @assetPanelPartOfTheAsset.
  ///
  /// In en, this message translates to:
  /// **'Part of the asset'**
  String get assetPanelPartOfTheAsset;

  /// No description provided for @assetPanelPartNumber.
  ///
  /// In en, this message translates to:
  /// **'Part number'**
  String get assetPanelPartNumber;

  /// No description provided for @assetPanelPartNumberHint.
  ///
  /// In en, this message translates to:
  /// **'Order of parts when the asset is split across files.'**
  String get assetPanelPartNumberHint;

  /// No description provided for @assetPanelLanguageHint.
  ///
  /// In en, this message translates to:
  /// **'ISO code, e.g. en, fa, tr.'**
  String get assetPanelLanguageHint;

  /// No description provided for @assetPanelDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get assetPanelDownloadFailed;

  /// No description provided for @assetPanelClosedCaptionExists.
  ///
  /// In en, this message translates to:
  /// **'This collection already has a Closed Caption. Convert it to a subtitle before adding another.'**
  String get assetPanelClosedCaptionExists;

  /// No description provided for @assetPanelTheVersions.
  ///
  /// In en, this message translates to:
  /// **'the versions'**
  String get assetPanelTheVersions;

  /// No description provided for @assetPanelOpenThisVersion.
  ///
  /// In en, this message translates to:
  /// **'Open this version'**
  String get assetPanelOpenThisVersion;

  /// No description provided for @assetPanelOnlyOneVersion.
  ///
  /// In en, this message translates to:
  /// **'Only one version'**
  String get assetPanelOnlyOneVersion;

  /// No description provided for @assetPanelOnlyOneVersionBody.
  ///
  /// In en, this message translates to:
  /// **'Re-uploading a file over this asset creates a new version.'**
  String get assetPanelOnlyOneVersionBody;

  /// No description provided for @assetPanelQc.
  ///
  /// In en, this message translates to:
  /// **'QC'**
  String get assetPanelQc;

  /// No description provided for @assetPanelStreams.
  ///
  /// In en, this message translates to:
  /// **'Streams'**
  String get assetPanelStreams;

  /// No description provided for @assetPanelNoStreamDetails.
  ///
  /// In en, this message translates to:
  /// **'No stream details yet. They appear once the file has been analysed.'**
  String get assetPanelNoStreamDetails;

  /// No description provided for @assetPanelStream.
  ///
  /// In en, this message translates to:
  /// **'Stream'**
  String get assetPanelStream;

  /// No description provided for @assetPeopleFindingFaces.
  ///
  /// In en, this message translates to:
  /// **'Finding faces'**
  String get assetPeopleFindingFaces;

  /// No description provided for @assetPeopleProgressHere.
  ///
  /// In en, this message translates to:
  /// **'Progress shows here. You can keep working meanwhile.'**
  String get assetPeopleProgressHere;

  /// No description provided for @assetPeopleCouldNotStart.
  ///
  /// In en, this message translates to:
  /// **'Could not start finding faces'**
  String get assetPeopleCouldNotStart;

  /// No description provided for @assetPeopleCouldNotRetry.
  ///
  /// In en, this message translates to:
  /// **'Could not retry'**
  String get assetPeopleCouldNotRetry;

  /// No description provided for @assetPeopleNothingToAnalyse.
  ///
  /// In en, this message translates to:
  /// **'Nothing to analyse'**
  String get assetPeopleNothingToAnalyse;

  /// No description provided for @assetPeopleNoMediaFile.
  ///
  /// In en, this message translates to:
  /// **'This asset has no media file.'**
  String get assetPeopleNoMediaFile;

  /// No description provided for @assetPeopleWhat.
  ///
  /// In en, this message translates to:
  /// **'the people in this clip'**
  String get assetPeopleWhat;

  /// No description provided for @assetPeopleFindWho.
  ///
  /// In en, this message translates to:
  /// **'Find who is in this clip'**
  String get assetPeopleFindWho;

  /// No description provided for @assetPeopleFindWhoBody.
  ///
  /// In en, this message translates to:
  /// **'Faces are found once. Name someone and they are found in every clip they appear in.'**
  String get assetPeopleFindWhoBody;

  /// No description provided for @assetPeopleFindPeople.
  ///
  /// In en, this message translates to:
  /// **'Find people'**
  String get assetPeopleFindPeople;

  /// No description provided for @assetPeopleEditorCanStart.
  ///
  /// In en, this message translates to:
  /// **'Someone who can edit this asset can start it.'**
  String get assetPeopleEditorCanStart;

  /// No description provided for @assetPeopleNoFaces.
  ///
  /// In en, this message translates to:
  /// **'No faces found in this clip'**
  String get assetPeopleNoFaces;

  /// No description provided for @assetPeopleNoFacesBody.
  ///
  /// In en, this message translates to:
  /// **'Nobody was recognisable on screen.'**
  String get assetPeopleNoFacesBody;

  /// No description provided for @assetPeopleRenamePerson.
  ///
  /// In en, this message translates to:
  /// **'Rename person'**
  String get assetPeopleRenamePerson;

  /// No description provided for @assetPeopleRenameBody.
  ///
  /// In en, this message translates to:
  /// **'The name changes everywhere this person appears.'**
  String get assetPeopleRenameBody;

  /// No description provided for @assetPeopleCouldNotSaveName.
  ///
  /// In en, this message translates to:
  /// **'Could not save the name'**
  String get assetPeopleCouldNotSaveName;

  /// No description provided for @assetPeopleYesThem.
  ///
  /// In en, this message translates to:
  /// **'Yes, this is them'**
  String get assetPeopleYesThem;

  /// No description provided for @assetPeopleConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get assetPeopleConfirmed;

  /// No description provided for @assetPeopleCouldNotConfirm.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm'**
  String get assetPeopleCouldNotConfirm;

  /// No description provided for @assetPeopleNotThem.
  ///
  /// In en, this message translates to:
  /// **'Not this person'**
  String get assetPeopleNotThem;

  /// No description provided for @assetPeopleSeparated.
  ///
  /// In en, this message translates to:
  /// **'Separated'**
  String get assetPeopleSeparated;

  /// No description provided for @assetPeopleSeparatedBody.
  ///
  /// In en, this message translates to:
  /// **'The faces are back among the faces to name.'**
  String get assetPeopleSeparatedBody;

  /// No description provided for @assetPeopleCouldNotChangePerson.
  ///
  /// In en, this message translates to:
  /// **'Could not change the person'**
  String get assetPeopleCouldNotChangePerson;

  /// No description provided for @assetPeopleUseAsPicture.
  ///
  /// In en, this message translates to:
  /// **'Use this face as their picture'**
  String get assetPeopleUseAsPicture;

  /// No description provided for @assetPeoplePictureChanged.
  ///
  /// In en, this message translates to:
  /// **'Picture changed'**
  String get assetPeoplePictureChanged;

  /// No description provided for @assetPeopleCouldNotChangePicture.
  ///
  /// In en, this message translates to:
  /// **'Could not change the picture'**
  String get assetPeopleCouldNotChangePicture;

  /// No description provided for @assetPeopleEverywhere.
  ///
  /// In en, this message translates to:
  /// **'Everywhere they appear'**
  String get assetPeopleEverywhere;

  /// No description provided for @assetPeopleFindClips.
  ///
  /// In en, this message translates to:
  /// **'Find clips with this person'**
  String get assetPeopleFindClips;

  /// No description provided for @assetPeopleSimilarAdded.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 similar face added} other{{n} similar faces added}}'**
  String assetPeopleSimilarAdded(int n);

  /// No description provided for @assetPeopleNoMoreLike.
  ///
  /// In en, this message translates to:
  /// **'No more faces like these in this clip'**
  String get assetPeopleNoMoreLike;

  /// No description provided for @assetPeopleNameFaces.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{Name this face} other{Name these {n} faces}}'**
  String assetPeopleNameFaces(int n);

  /// No description provided for @assetPeopleSelectLike.
  ///
  /// In en, this message translates to:
  /// **'Select faces like this one'**
  String get assetPeopleSelectLike;

  /// No description provided for @assetPeopleCopyTimecode.
  ///
  /// In en, this message translates to:
  /// **'Copy the timecode'**
  String get assetPeopleCopyTimecode;

  /// No description provided for @assetPeopleTimecodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Timecode copied'**
  String get assetPeopleTimecodeCopied;

  /// No description provided for @assetPeopleCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 person} other{{n} people}}'**
  String assetPeopleCount(int n);

  /// No description provided for @assetPeopleSomeToName.
  ///
  /// In en, this message translates to:
  /// **'some to name'**
  String get assetPeopleSomeToName;

  /// No description provided for @assetPeopleNotIdentified.
  ///
  /// In en, this message translates to:
  /// **'Not identified yet'**
  String get assetPeopleNotIdentified;

  /// No description provided for @assetPeopleFaces.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 face} other{{n} faces}}'**
  String assetPeopleFaces(int n);

  /// No description provided for @assetPeopleSimilarHint.
  ///
  /// In en, this message translates to:
  /// **'Also pick the faces that look like the picked ones'**
  String get assetPeopleSimilarHint;

  /// No description provided for @assetPeoplePickFirst.
  ///
  /// In en, this message translates to:
  /// **'Pick a face first'**
  String get assetPeoplePickFirst;

  /// No description provided for @assetPeopleSelectSimilar.
  ///
  /// In en, this message translates to:
  /// **'Select similar'**
  String get assetPeopleSelectSimilar;

  /// No description provided for @assetPeopleClickHint.
  ///
  /// In en, this message translates to:
  /// **'Click faces to pick them, then say who it is. Right-click for more.'**
  String get assetPeopleClickHint;

  /// No description provided for @assetPeopleTapHint.
  ///
  /// In en, this message translates to:
  /// **'Tap faces to pick them, then say who it is. Touch and hold for more.'**
  String get assetPeopleTapHint;

  /// No description provided for @assetPeopleFacesNotIdentified.
  ///
  /// In en, this message translates to:
  /// **'Faces not identified yet'**
  String get assetPeopleFacesNotIdentified;

  /// No description provided for @assetPeopleSelected.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 face selected} other{{n} faces selected}}'**
  String assetPeopleSelected(int n);

  /// No description provided for @assetPeopleWhoIsThis.
  ///
  /// In en, this message translates to:
  /// **'Who is this?'**
  String get assetPeopleWhoIsThis;

  /// No description provided for @assetPeoplePlayFirst.
  ///
  /// In en, this message translates to:
  /// **'Play from their first appearance'**
  String get assetPeoplePlayFirst;

  /// No description provided for @assetPeopleAppearances.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 appearance} other{{n} appearances}}'**
  String assetPeopleAppearances(int n);

  /// No description provided for @assetPeopleMoreFor.
  ///
  /// In en, this message translates to:
  /// **'More for {name}'**
  String assetPeopleMoreFor(Object name);

  /// No description provided for @assetPeoplePrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous appearance'**
  String get assetPeoplePrevious;

  /// No description provided for @assetPeopleNext.
  ///
  /// In en, this message translates to:
  /// **'Next appearance'**
  String get assetPeopleNext;

  /// No description provided for @assetPeopleAppearancesLabel.
  ///
  /// In en, this message translates to:
  /// **'Appearances'**
  String get assetPeopleAppearancesLabel;

  /// No description provided for @assetPeoplePlayFrom.
  ///
  /// In en, this message translates to:
  /// **'Play from {tc}'**
  String assetPeoplePlayFrom(Object tc);

  /// No description provided for @assetPeopleAtMost.
  ///
  /// In en, this message translates to:
  /// **'At most {n} faces at a time'**
  String assetPeopleAtMost(int n);

  /// No description provided for @assetPeopleFaceAt.
  ///
  /// In en, this message translates to:
  /// **'Face in {media} at {tc}'**
  String assetPeopleFaceAt(Object media, Object tc);

  /// No description provided for @assetPeopleAClip.
  ///
  /// In en, this message translates to:
  /// **'a clip'**
  String get assetPeopleAClip;

  /// No description provided for @assetPeopleNamed.
  ///
  /// In en, this message translates to:
  /// **'Named {name}'**
  String assetPeopleNamed(Object name);

  /// No description provided for @assetPeopleShownEverywhere.
  ///
  /// In en, this message translates to:
  /// **'Shown everywhere they appear.'**
  String get assetPeopleShownEverywhere;

  /// No description provided for @assetPeopleSaveName.
  ///
  /// In en, this message translates to:
  /// **'Save name'**
  String get assetPeopleSaveName;

  /// No description provided for @assetPeopleSamePersonAs.
  ///
  /// In en, this message translates to:
  /// **'Same person as'**
  String get assetPeopleSamePersonAs;

  /// No description provided for @assetPeopleMedia.
  ///
  /// In en, this message translates to:
  /// **'{n} media'**
  String assetPeopleMedia(int n);

  /// No description provided for @assetPeopleNameThem.
  ///
  /// In en, this message translates to:
  /// **'Name them “{name}”'**
  String assetPeopleNameThem(Object name);

  /// No description provided for @assetPeopleNewPerson.
  ///
  /// In en, this message translates to:
  /// **'New person “{name}”'**
  String assetPeopleNewPerson(Object name);

  /// No description provided for @assetPeopleFinding.
  ///
  /// In en, this message translates to:
  /// **'Finding faces… {p}%'**
  String assetPeopleFinding(int p);

  /// No description provided for @assetPeopleWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting to find faces…'**
  String get assetPeopleWaiting;

  /// No description provided for @assetPeopleProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'Face analysis progress'**
  String get assetPeopleProgressLabel;

  /// No description provided for @assetPeopleDidNotFinish.
  ///
  /// In en, this message translates to:
  /// **'Finding faces did not finish.'**
  String get assetPeopleDidNotFinish;

  /// No description provided for @assetPeopleUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get assetPeopleUnknown;

  /// No description provided for @assetPeopleShowInPeople.
  ///
  /// In en, this message translates to:
  /// **'Show in People'**
  String get assetPeopleShowInPeople;

  /// No description provided for @assetPeopleFacesOverlay.
  ///
  /// In en, this message translates to:
  /// **'Faces'**
  String get assetPeopleFacesOverlay;

  /// No description provided for @assetPeopleErrAlreadyAssigned.
  ///
  /// In en, this message translates to:
  /// **'Some of these faces are already on another person. Take them off there first (Not this person), or merge the two people.'**
  String get assetPeopleErrAlreadyAssigned;

  /// No description provided for @assetPeopleErrRejectionConflict.
  ///
  /// In en, this message translates to:
  /// **'Someone said earlier that some of these faces are not this person. Assign them one by one to override that.'**
  String get assetPeopleErrRejectionConflict;

  /// No description provided for @assetPeopleErrAlreadyCompleted.
  ///
  /// In en, this message translates to:
  /// **'This media was already analysed.'**
  String get assetPeopleErrAlreadyCompleted;

  /// No description provided for @assetPeopleErrJobExists.
  ///
  /// In en, this message translates to:
  /// **'This media is already being analysed.'**
  String get assetPeopleErrJobExists;

  /// No description provided for @assetPeopleErrNotFailed.
  ///
  /// In en, this message translates to:
  /// **'Only a failed analysis can be retried.'**
  String get assetPeopleErrNotFailed;

  /// No description provided for @assetPeopleErrQueue.
  ///
  /// In en, this message translates to:
  /// **'Analysis is not available right now. Try again later.'**
  String get assetPeopleErrQueue;

  /// No description provided for @assetPeopleErrDisabled.
  ///
  /// In en, this message translates to:
  /// **'Face recognition is off for this project.'**
  String get assetPeopleErrDisabled;

  /// No description provided for @assetPeopleOnScreen.
  ///
  /// In en, this message translates to:
  /// **'People on screen'**
  String get assetPeopleOnScreen;

  /// No description provided for @assetPhoneOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder “{name}”'**
  String assetPhoneOpenFolder(String name);

  /// No description provided for @assetPhoneHideFind.
  ///
  /// In en, this message translates to:
  /// **'Hide find'**
  String get assetPhoneHideFind;

  /// No description provided for @playerOverlays.
  ///
  /// In en, this message translates to:
  /// **'Overlays'**
  String get playerOverlays;

  /// No description provided for @playerShowOnPicture.
  ///
  /// In en, this message translates to:
  /// **'Show on the picture'**
  String get playerShowOnPicture;

  /// No description provided for @playerMarkOutSaveKey.
  ///
  /// In en, this message translates to:
  /// **'Mark out (O): name and save the trim'**
  String get playerMarkOutSaveKey;

  /// No description provided for @playerLogSameFrame.
  ///
  /// In en, this message translates to:
  /// **'In and out are on the same frame'**
  String get playerLogSameFrame;

  /// No description provided for @playerLogSameFrameHint.
  ///
  /// In en, this message translates to:
  /// **'Move the playhead, then set the out point.'**
  String get playerLogSameFrameHint;

  /// No description provided for @playerLogTrimNotSaved.
  ///
  /// In en, this message translates to:
  /// **'The trim “{name}” was not saved'**
  String playerLogTrimNotSaved(String name);

  /// No description provided for @playerLogMarkerNotSaved.
  ///
  /// In en, this message translates to:
  /// **'The marker “{name}” was not saved'**
  String playerLogMarkerNotSaved(String name);

  /// No description provided for @playerLogOpenAgain.
  ///
  /// In en, this message translates to:
  /// **'Open it again'**
  String get playerLogOpenAgain;

  /// No description provided for @playerLogUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get playerLogUndo;

  /// No description provided for @playerLogUndoFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not undo'**
  String get playerLogUndoFailed;

  /// No description provided for @playerLogSlow.
  ///
  /// In en, this message translates to:
  /// **'Still saving: the server is slow. You can keep working; the bar closes when it is saved.'**
  String get playerLogSlow;

  /// No description provided for @playerLogTrimFailed.
  ///
  /// In en, this message translates to:
  /// **'The trim was not saved.'**
  String get playerLogTrimFailed;

  /// No description provided for @playerLogMarkerFailed.
  ///
  /// In en, this message translates to:
  /// **'The marker was not saved.'**
  String get playerLogMarkerFailed;

  /// No description provided for @playerLogNameKept.
  ///
  /// In en, this message translates to:
  /// **'Your name is kept; press Enter to try again.'**
  String get playerLogNameKept;

  /// No description provided for @playerLogSaveAs.
  ///
  /// In en, this message translates to:
  /// **'Save as “{name}”'**
  String playerLogSaveAs(String name);

  /// No description provided for @playerLogSaveShare.
  ///
  /// In en, this message translates to:
  /// **'Save & share'**
  String get playerLogSaveShare;

  /// No description provided for @playerLogSaveShareTip.
  ///
  /// In en, this message translates to:
  /// **'Save the trim, then share it as a clip (saved as a new asset in the background)'**
  String get playerLogSaveShareTip;

  /// No description provided for @playerLogSaveKey.
  ///
  /// In en, this message translates to:
  /// **'Save (Enter)'**
  String get playerLogSaveKey;

  /// No description provided for @playerLogTryAgainKey.
  ///
  /// In en, this message translates to:
  /// **'Try again (Enter)'**
  String get playerLogTryAgainKey;

  /// No description provided for @playerTrimsNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to trim here'**
  String get playerTrimsNothing;

  /// No description provided for @playerTrimsNoLength.
  ///
  /// In en, this message translates to:
  /// **'These appearances have no length on the timeline.'**
  String get playerTrimsNoLength;

  /// No description provided for @playerTrimsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Make {n} trims of “{name}”?'**
  String playerTrimsConfirm(int n, String name);

  /// No description provided for @playerTrimsMake.
  ///
  /// In en, this message translates to:
  /// **'Make trims'**
  String get playerTrimsMake;

  /// No description provided for @playerTrimsMadeOne.
  ///
  /// In en, this message translates to:
  /// **'Trim made: {name}'**
  String playerTrimsMadeOne(String name);

  /// No description provided for @playerTrimsMade.
  ///
  /// In en, this message translates to:
  /// **'{n} trims made'**
  String playerTrimsMade(int n);

  /// No description provided for @playerTrimsWhere.
  ///
  /// In en, this message translates to:
  /// **'Find them under Markers; share or export them from there.'**
  String get playerTrimsWhere;

  /// No description provided for @playerTrimsPartial.
  ///
  /// In en, this message translates to:
  /// **'Only {n} of {total} trims were made'**
  String playerTrimsPartial(int n, int total);

  /// No description provided for @playerTrimsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not make the trims'**
  String get playerTrimsFailed;

  /// No description provided for @timelineResizeTip.
  ///
  /// In en, this message translates to:
  /// **'Drag to resize · double-click to fit'**
  String get timelineResizeTip;

  /// No description provided for @timelineResize.
  ///
  /// In en, this message translates to:
  /// **'Resize the timeline'**
  String get timelineResize;

  /// No description provided for @timelineItemsHere.
  ///
  /// In en, this message translates to:
  /// **'{n} items here'**
  String timelineItemsHere(int n);

  /// No description provided for @transcriptNoLicenseTitle.
  ///
  /// In en, this message translates to:
  /// **'Speech to text is not available in this project'**
  String get transcriptNoLicenseTitle;

  /// No description provided for @transcriptNoLicenseBody.
  ///
  /// In en, this message translates to:
  /// **'The project\'s license does not include speech to text. Ask the project owner to add it.'**
  String get transcriptNoLicenseBody;

  /// No description provided for @transcriptNothingTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing to transcribe'**
  String get transcriptNothingTitle;

  /// No description provided for @transcriptNoMediaBody.
  ///
  /// In en, this message translates to:
  /// **'This asset has no media file.'**
  String get transcriptNoMediaBody;

  /// No description provided for @transcriptNoMediaFile.
  ///
  /// In en, this message translates to:
  /// **'This asset has no media file to transcribe.'**
  String get transcriptNoMediaFile;

  /// No description provided for @transcriptQueued.
  ///
  /// In en, this message translates to:
  /// **'Transcription queued'**
  String get transcriptQueued;

  /// No description provided for @transcriptQueuedBody.
  ///
  /// In en, this message translates to:
  /// **'Progress shows here and under Jobs.'**
  String get transcriptQueuedBody;

  /// No description provided for @transcriptStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start the transcription'**
  String get transcriptStartFailed;

  /// No description provided for @transcriptCorrected.
  ///
  /// In en, this message translates to:
  /// **'Transcript corrected'**
  String get transcriptCorrected;

  /// No description provided for @transcriptSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the correction'**
  String get transcriptSaveFailed;

  /// No description provided for @transcriptEditForbidden.
  ///
  /// In en, this message translates to:
  /// **'You can no longer edit this transcript: the asset may be locked, or your permissions changed.'**
  String get transcriptEditForbidden;

  /// No description provided for @transcriptSegmentGone.
  ///
  /// In en, this message translates to:
  /// **'This segment is no longer in the transcript. It has been reloaded.'**
  String get transcriptSegmentGone;

  /// No description provided for @transcriptTextRequired.
  ///
  /// In en, this message translates to:
  /// **'The text cannot be empty.'**
  String get transcriptTextRequired;

  /// No description provided for @transcriptMarkDescription.
  ///
  /// In en, this message translates to:
  /// **'From the transcript'**
  String get transcriptMarkDescription;

  /// No description provided for @transcriptMarkerAdded.
  ///
  /// In en, this message translates to:
  /// **'Marker added at {tc}'**
  String transcriptMarkerAdded(String tc);

  /// No description provided for @transcriptTrimAdded.
  ///
  /// In en, this message translates to:
  /// **'Trim added: {a} – {b}'**
  String transcriptTrimAdded(String a, String b);

  /// No description provided for @transcriptMarkerFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add the marker'**
  String get transcriptMarkerFailed;

  /// No description provided for @transcriptTrimFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add the trim'**
  String get transcriptTrimFailed;

  /// No description provided for @transcriptCopyWhole.
  ///
  /// In en, this message translates to:
  /// **'Copy the whole transcript'**
  String get transcriptCopyWhole;

  /// No description provided for @transcriptSetInOut.
  ///
  /// In en, this message translates to:
  /// **'Set in and out to this segment'**
  String get transcriptSetInOut;

  /// No description provided for @transcriptCorrect.
  ///
  /// In en, this message translates to:
  /// **'Correct the text'**
  String get transcriptCorrect;

  /// No description provided for @transcriptDoubleClick.
  ///
  /// In en, this message translates to:
  /// **'Double-click'**
  String get transcriptDoubleClick;

  /// No description provided for @transcriptAddMarkerHere.
  ///
  /// In en, this message translates to:
  /// **'Add marker here'**
  String get transcriptAddMarkerHere;

  /// No description provided for @transcriptMakeTrimOf.
  ///
  /// In en, this message translates to:
  /// **'Make a trim of this segment'**
  String get transcriptMakeTrimOf;

  /// No description provided for @transcriptCopyText.
  ///
  /// In en, this message translates to:
  /// **'Copy the text'**
  String get transcriptCopyText;

  /// No description provided for @transcriptCopyQuote.
  ///
  /// In en, this message translates to:
  /// **'Copy as a quote with timecodes'**
  String get transcriptCopyQuote;

  /// No description provided for @transcriptFindClips.
  ///
  /// In en, this message translates to:
  /// **'Find clips where this is said'**
  String get transcriptFindClips;

  /// No description provided for @transcriptSrt.
  ///
  /// In en, this message translates to:
  /// **'Subtitles (.srt)'**
  String get transcriptSrt;

  /// No description provided for @transcriptVtt.
  ///
  /// In en, this message translates to:
  /// **'Web captions (.vtt)'**
  String get transcriptVtt;

  /// No description provided for @transcriptTxtTimecodes.
  ///
  /// In en, this message translates to:
  /// **'Text with timecodes (.txt)'**
  String get transcriptTxtTimecodes;

  /// No description provided for @transcriptTxtPlain.
  ///
  /// In en, this message translates to:
  /// **'Plain text (.txt)'**
  String get transcriptTxtPlain;

  /// No description provided for @transcriptJson.
  ///
  /// In en, this message translates to:
  /// **'Segments and timings (.json)'**
  String get transcriptJson;

  /// No description provided for @transcriptWhat.
  ///
  /// In en, this message translates to:
  /// **'the transcript'**
  String get transcriptWhat;

  /// No description provided for @transcriptLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading the transcript…'**
  String get transcriptLoading;

  /// No description provided for @transcriptNoneYet.
  ///
  /// In en, this message translates to:
  /// **'No transcript yet'**
  String get transcriptNoneYet;

  /// No description provided for @transcriptNoneYetBody.
  ///
  /// In en, this message translates to:
  /// **'Turn what is said into text you can read along with, search across the library, and export as captions.'**
  String get transcriptNoneYetBody;

  /// No description provided for @transcriptSegments.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{{n} segment} other{{n} segments}}'**
  String transcriptSegments(int n);

  /// No description provided for @transcriptTranscribedOn.
  ///
  /// In en, this message translates to:
  /// **'Transcribed {date}'**
  String transcriptTranscribedOn(String date);

  /// No description provided for @transcriptLockedHint.
  ///
  /// In en, this message translates to:
  /// **'The asset is locked: the transcript cannot be corrected.'**
  String get transcriptLockedHint;

  /// No description provided for @transcriptFollowing.
  ///
  /// In en, this message translates to:
  /// **'Following the playhead'**
  String get transcriptFollowing;

  /// No description provided for @transcriptFollowPlayhead.
  ///
  /// In en, this message translates to:
  /// **'Follow the playhead'**
  String get transcriptFollowPlayhead;

  /// No description provided for @transcriptHideOnPicture.
  ///
  /// In en, this message translates to:
  /// **'Hide the transcript on the picture'**
  String get transcriptHideOnPicture;

  /// No description provided for @transcriptShowOnPicture.
  ///
  /// In en, this message translates to:
  /// **'Show the transcript on the picture'**
  String get transcriptShowOnPicture;

  /// No description provided for @transcriptMoreOptions.
  ///
  /// In en, this message translates to:
  /// **'More transcript options'**
  String get transcriptMoreOptions;

  /// No description provided for @transcriptAgain.
  ///
  /// In en, this message translates to:
  /// **'Transcribe again'**
  String get transcriptAgain;

  /// No description provided for @transcriptNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No match'**
  String get transcriptNoMatch;

  /// No description provided for @transcriptPrevMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get transcriptPrevMatch;

  /// No description provided for @transcriptNextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get transcriptNextMatch;

  /// No description provided for @transcriptBackToPlayhead.
  ///
  /// In en, this message translates to:
  /// **'Back to the playhead'**
  String get transcriptBackToPlayhead;

  /// No description provided for @transcriptSelectedText.
  ///
  /// In en, this message translates to:
  /// **'Selected text'**
  String get transcriptSelectedText;

  /// No description provided for @transcriptInOut.
  ///
  /// In en, this message translates to:
  /// **'In / out'**
  String get transcriptInOut;

  /// No description provided for @transcriptInOutHint.
  ///
  /// In en, this message translates to:
  /// **'Set the in and out points to the selected segments'**
  String get transcriptInOutHint;

  /// No description provided for @transcriptQuote.
  ///
  /// In en, this message translates to:
  /// **'Quote'**
  String get transcriptQuote;

  /// No description provided for @transcriptRunning.
  ///
  /// In en, this message translates to:
  /// **'Transcribing… {p}%'**
  String transcriptRunning(int p);

  /// No description provided for @transcriptWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting to transcribe…'**
  String get transcriptWaiting;

  /// No description provided for @transcriptStaysNote.
  ///
  /// In en, this message translates to:
  /// **'The current transcript stays until the new one is ready.'**
  String get transcriptStaysNote;

  /// No description provided for @transcriptProgress.
  ///
  /// In en, this message translates to:
  /// **'Transcription progress'**
  String get transcriptProgress;

  /// No description provided for @transcriptLastFailed.
  ///
  /// In en, this message translates to:
  /// **'The last transcription failed.'**
  String get transcriptLastFailed;

  /// No description provided for @transcriptKept.
  ///
  /// In en, this message translates to:
  /// **'The transcript below was kept.'**
  String get transcriptKept;

  /// No description provided for @transcriptCorrectAt.
  ///
  /// In en, this message translates to:
  /// **'Correct the text at {tc}'**
  String transcriptCorrectAt(String tc);

  /// No description provided for @transcriptEditHint.
  ///
  /// In en, this message translates to:
  /// **'Enter to save · Esc to cancel'**
  String get transcriptEditHint;

  /// No description provided for @transcriptReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace the transcript?'**
  String get transcriptReplaceTitle;

  /// No description provided for @transcriptReplaceBody.
  ///
  /// In en, this message translates to:
  /// **'This clip already has a transcript ({n, plural, =1{{n} segment} other{{n} segments}}). If the new transcription succeeds, it replaces the current one, including any corrections. If it fails, the current transcript stays.'**
  String transcriptReplaceBody(int n);

  /// No description provided for @transcriptShowOriginalHint.
  ///
  /// In en, this message translates to:
  /// **'Show the original'**
  String get transcriptShowOriginalHint;

  /// No description provided for @transcriptTranslateInto.
  ///
  /// In en, this message translates to:
  /// **'Translate into {lang}'**
  String transcriptTranslateInto(String lang);

  /// No description provided for @transcriptTranslate.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get transcriptTranslate;

  /// No description provided for @transcriptHideSummary.
  ///
  /// In en, this message translates to:
  /// **'Hide the summary'**
  String get transcriptHideSummary;

  /// No description provided for @transcriptSummarize.
  ///
  /// In en, this message translates to:
  /// **'Summarize'**
  String get transcriptSummarize;

  /// No description provided for @transcriptSummarizing.
  ///
  /// In en, this message translates to:
  /// **'Summarizing…'**
  String get transcriptSummarizing;

  /// No description provided for @transcriptCopySummary.
  ///
  /// In en, this message translates to:
  /// **'Copy the summary'**
  String get transcriptCopySummary;

  /// No description provided for @transcriptTranslating.
  ///
  /// In en, this message translates to:
  /// **'Translating into {lang}… {done} of {total}'**
  String transcriptTranslating(String lang, int done, int total);

  /// No description provided for @transcriptTranslated.
  ///
  /// In en, this message translates to:
  /// **'Translated into {lang}'**
  String transcriptTranslated(String lang);

  /// No description provided for @transcriptShowOriginal.
  ///
  /// In en, this message translates to:
  /// **'Show original'**
  String get transcriptShowOriginal;

  /// No description provided for @transcriptTranslateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not translate'**
  String get transcriptTranslateFailed;

  /// No description provided for @transcriptSummarizeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not summarize'**
  String get transcriptSummarizeFailed;

  /// No description provided for @browseShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get browseShortcuts;

  /// No description provided for @browseBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get browseBookmarks;

  /// No description provided for @browseToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get browseToday;

  /// No description provided for @browseWhatsNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get browseWhatsNew;

  /// No description provided for @browseWhatsNewInFolders.
  ///
  /// In en, this message translates to:
  /// **'What\'s new in folders you follow'**
  String get browseWhatsNewInFolders;

  /// No description provided for @browseNNew.
  ///
  /// In en, this message translates to:
  /// **'{n} new'**
  String browseNNew(Object n);

  /// No description provided for @browseNewSinceYouLastLooked.
  ///
  /// In en, this message translates to:
  /// **'New since you last looked'**
  String get browseNewSinceYouLastLooked;

  /// No description provided for @browseNAssetsInAll.
  ///
  /// In en, this message translates to:
  /// **'{n} assets in all'**
  String browseNAssetsInAll(Object n);

  /// No description provided for @browseThisFolderAndItsSubfolders.
  ///
  /// In en, this message translates to:
  /// **'This folder and its subfolders'**
  String get browseThisFolderAndItsSubfolders;

  /// No description provided for @browseTheWholeLibrary.
  ///
  /// In en, this message translates to:
  /// **'The whole library'**
  String get browseTheWholeLibrary;

  /// No description provided for @browseUpdatedWhen.
  ///
  /// In en, this message translates to:
  /// **'Updated {when}'**
  String browseUpdatedWhen(Object when);

  /// No description provided for @browseNBookmarked.
  ///
  /// In en, this message translates to:
  /// **'“{name}” bookmarked'**
  String browseNBookmarked(Object name);

  /// No description provided for @browseItShowsOnTheStartPage.
  ///
  /// In en, this message translates to:
  /// **'It shows on the start page.'**
  String get browseItShowsOnTheStartPage;

  /// No description provided for @browseBookmarkOnNRemoved.
  ///
  /// In en, this message translates to:
  /// **'Bookmark on “{name}” removed'**
  String browseBookmarkOnNRemoved(Object name);

  /// No description provided for @browseNoLongerFollowingN.
  ///
  /// In en, this message translates to:
  /// **'No longer following “{name}”'**
  String browseNoLongerFollowingN(Object name);

  /// No description provided for @browseFollowingN.
  ///
  /// In en, this message translates to:
  /// **'Following “{name}”'**
  String browseFollowingN(Object name);

  /// No description provided for @browseNewFilesInItWillShow.
  ///
  /// In en, this message translates to:
  /// **'New files in it will show under the bell and on the start page.'**
  String get browseNewFilesInItWillShow;

  /// No description provided for @browseExportAsCsv.
  ///
  /// In en, this message translates to:
  /// **'Export as CSV'**
  String get browseExportAsCsv;

  /// No description provided for @browseRemoveBookmark.
  ///
  /// In en, this message translates to:
  /// **'Remove bookmark'**
  String get browseRemoveBookmark;

  /// No description provided for @browseBookmark.
  ///
  /// In en, this message translates to:
  /// **'Bookmark'**
  String get browseBookmark;

  /// No description provided for @browseUnfollow.
  ///
  /// In en, this message translates to:
  /// **'Unfollow'**
  String get browseUnfollow;

  /// No description provided for @browseFollowNewFiles.
  ///
  /// In en, this message translates to:
  /// **'Follow new files'**
  String get browseFollowNewFiles;

  /// No description provided for @browseTranscodeFolder.
  ///
  /// In en, this message translates to:
  /// **'Transcode folder'**
  String get browseTranscodeFolder;

  /// No description provided for @browseOneTranscodeJobQueued.
  ///
  /// In en, this message translates to:
  /// **'1 transcode job queued'**
  String get browseOneTranscodeJobQueued;

  /// No description provided for @browseNTranscodeJobsQueued.
  ///
  /// In en, this message translates to:
  /// **'{n} transcode jobs queued'**
  String browseNTranscodeJobsQueued(int n);

  /// No description provided for @browseFilesInNAreTranscoded.
  ///
  /// In en, this message translates to:
  /// **'Files in “{folder}” are transcoded when a process server is free.'**
  String browseFilesInNAreTranscoded(Object folder);

  /// No description provided for @browseNothingToTranscode.
  ///
  /// In en, this message translates to:
  /// **'Nothing to transcode'**
  String get browseNothingToTranscode;

  /// No description provided for @browseNoFileInNNeedsTranscoding.
  ///
  /// In en, this message translates to:
  /// **'No file in “{folder}” needs transcoding.'**
  String browseNoFileInNNeedsTranscoding(Object folder);

  /// No description provided for @browseCheckingTheFoldersTranscodeSettings.
  ///
  /// In en, this message translates to:
  /// **'Checking the folder\'s transcode settings…'**
  String get browseCheckingTheFoldersTranscodeSettings;

  /// No description provided for @browseTheFoldersProcessingOptions.
  ///
  /// In en, this message translates to:
  /// **'the folder\'s processing options'**
  String get browseTheFoldersProcessingOptions;

  /// No description provided for @browseThisFolderHasNoTranscodePreset.
  ///
  /// In en, this message translates to:
  /// **'This folder has no transcode preset'**
  String get browseThisFolderHasNoTranscodePreset;

  /// No description provided for @browseChooseOneInTheFoldersFileProcessing.
  ///
  /// In en, this message translates to:
  /// **'Choose one in the folder\'s File processing settings, then transcode again.'**
  String get browseChooseOneInTheFoldersFileProcessing;

  /// No description provided for @browseTranscodeSettings.
  ///
  /// In en, this message translates to:
  /// **'Transcode settings'**
  String get browseTranscodeSettings;

  /// No description provided for @browsePreset.
  ///
  /// In en, this message translates to:
  /// **'Preset'**
  String get browsePreset;

  /// No description provided for @browseLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get browseLoading;

  /// No description provided for @browsePresetN.
  ///
  /// In en, this message translates to:
  /// **'Preset #{id}'**
  String browsePresetN(int id);

  /// No description provided for @browsePriority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get browsePriority;

  /// No description provided for @browsePriorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get browsePriorityHigh;

  /// No description provided for @browsePriorityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get browsePriorityNormal;

  /// No description provided for @browsePriorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get browsePriorityLow;

  /// No description provided for @browsePriorityManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get browsePriorityManual;

  /// No description provided for @browseQueueATranscodeJobForEvery.
  ///
  /// In en, this message translates to:
  /// **'Queue a transcode job for every file in “{folder}”, with the folder\'s preset.'**
  String browseQueueATranscodeJobForEvery(Object folder);

  /// No description provided for @browseChooseAPreset.
  ///
  /// In en, this message translates to:
  /// **'Choose a preset'**
  String get browseChooseAPreset;

  /// No description provided for @browseQueuing.
  ///
  /// In en, this message translates to:
  /// **'Queuing…'**
  String get browseQueuing;

  /// No description provided for @browseTranscode.
  ///
  /// In en, this message translates to:
  /// **'Transcode'**
  String get browseTranscode;

  /// No description provided for @browseCouldNotReadTheFolder.
  ///
  /// In en, this message translates to:
  /// **'Could not read the folder'**
  String get browseCouldNotReadTheFolder;

  /// No description provided for @browseRatedNOf5.
  ///
  /// In en, this message translates to:
  /// **'Rated {n} of 5'**
  String browseRatedNOf5(int n);

  /// No description provided for @browseBookmarked.
  ///
  /// In en, this message translates to:
  /// **'Bookmarked'**
  String get browseBookmarked;

  /// No description provided for @browseColourLabel.
  ///
  /// In en, this message translates to:
  /// **'{colour} label'**
  String browseColourLabel(Object colour);

  /// No description provided for @browseRate.
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get browseRate;

  /// No description provided for @browseMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get browseMore;

  /// No description provided for @libOrganize.
  ///
  /// In en, this message translates to:
  /// **'Organize'**
  String get libOrganize;

  /// No description provided for @browseEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get browseEdit;

  /// No description provided for @browseEditHint.
  ///
  /// In en, this message translates to:
  /// **'Tags, metadata, rating or names of the selection'**
  String get browseEditHint;

  /// No description provided for @browseSelection.
  ///
  /// In en, this message translates to:
  /// **'Selection'**
  String get browseSelection;

  /// No description provided for @browseResults.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get browseResults;

  /// No description provided for @browseContactSheetOfTheseN.
  ///
  /// In en, this message translates to:
  /// **'Contact sheet of these {n}'**
  String browseContactSheetOfTheseN(int n);

  /// No description provided for @browseExportTheseNAsCsv.
  ///
  /// In en, this message translates to:
  /// **'Export these {n} as CSV'**
  String browseExportTheseNAsCsv(int n);

  /// No description provided for @browseGroupByMediaType.
  ///
  /// In en, this message translates to:
  /// **'Group by media type'**
  String get browseGroupByMediaType;

  /// No description provided for @browseStopGroupingByMediaType.
  ///
  /// In en, this message translates to:
  /// **'Stop grouping by media type'**
  String get browseStopGroupingByMediaType;

  /// No description provided for @browseNoLabel.
  ///
  /// In en, this message translates to:
  /// **'No label'**
  String get browseNoLabel;

  /// No description provided for @browseClearRating.
  ///
  /// In en, this message translates to:
  /// **'Clear rating'**
  String get browseClearRating;

  /// No description provided for @browseRateKeys.
  ///
  /// In en, this message translates to:
  /// **'1–5: rate, 0: clear'**
  String get browseRateKeys;

  /// No description provided for @browseUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get browseUploadFailed;

  /// No description provided for @browsePaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get browsePaused;

  /// No description provided for @browseWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting…'**
  String get browseWaiting;

  /// No description provided for @browsePause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get browsePause;

  /// No description provided for @browseResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get browseResume;

  /// No description provided for @browseRemoveFromTheList.
  ///
  /// In en, this message translates to:
  /// **'Remove from the list'**
  String get browseRemoveFromTheList;

  /// No description provided for @browseUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading…'**
  String get browseUploading;

  /// No description provided for @browseUploadingLeft.
  ///
  /// In en, this message translates to:
  /// **'Uploading · {left} left'**
  String browseUploadingLeft(Object left);

  /// No description provided for @browseRemovedFromBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Removed from bookmarks'**
  String get browseRemovedFromBookmarks;

  /// No description provided for @browseNAssetsBookmarked.
  ///
  /// In en, this message translates to:
  /// **'{n} assets bookmarked'**
  String browseNAssetsBookmarked(int n);

  /// No description provided for @browseCouldNotRemoveTheBookmark.
  ///
  /// In en, this message translates to:
  /// **'Could not remove the bookmark'**
  String get browseCouldNotRemoveTheBookmark;

  /// No description provided for @browseCouldNotBookmark.
  ///
  /// In en, this message translates to:
  /// **'Could not bookmark'**
  String get browseCouldNotBookmark;

  /// No description provided for @browseNOfTotalWereNotChanged.
  ///
  /// In en, this message translates to:
  /// **'{n} of {total} were not changed.'**
  String browseNOfTotalWereNotChanged(int n, int total);

  /// No description provided for @searchHideTheFilters.
  ///
  /// In en, this message translates to:
  /// **'Hide the filters'**
  String get searchHideTheFilters;

  /// No description provided for @searchFiltersTooltip.
  ///
  /// In en, this message translates to:
  /// **'Filters: narrow by date, duration, people, tags and more'**
  String get searchFiltersTooltip;

  /// No description provided for @searchActiveFilters.
  ///
  /// In en, this message translates to:
  /// **'Active filters'**
  String get searchActiveFilters;

  /// No description provided for @searchNMoreFilters.
  ///
  /// In en, this message translates to:
  /// **'{n} more filters'**
  String searchNMoreFilters(int n);

  /// No description provided for @libOptLibraryOptions.
  ///
  /// In en, this message translates to:
  /// **'Library options'**
  String get libOptLibraryOptions;

  /// No description provided for @libOptViewOptions.
  ///
  /// In en, this message translates to:
  /// **'View options'**
  String get libOptViewOptions;

  /// No description provided for @libOptViewOptionsDescription.
  ///
  /// In en, this message translates to:
  /// **'Shared with the Library. Folder options and file types are in the Library.'**
  String get libOptViewOptionsDescription;

  /// No description provided for @libOptGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get libOptGeneral;

  /// No description provided for @libOptView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get libOptView;

  /// No description provided for @libOptShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get libOptShow;

  /// No description provided for @libOptRestoreDefaults.
  ///
  /// In en, this message translates to:
  /// **'Restore defaults'**
  String get libOptRestoreDefaults;

  /// No description provided for @libOptChangesApply.
  ///
  /// In en, this message translates to:
  /// **'Changes apply right away.'**
  String get libOptChangesApply;

  /// No description provided for @libOptClickItems.
  ///
  /// In en, this message translates to:
  /// **'Click items as follows'**
  String get libOptClickItems;

  /// No description provided for @libOptOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open a folder'**
  String get libOptOpenFolder;

  /// No description provided for @libOptOpenFolderSingleHint.
  ///
  /// In en, this message translates to:
  /// **'One click opens it, like a web page.'**
  String get libOptOpenFolderSingleHint;

  /// No description provided for @libOptOpenFolderDoubleHint.
  ///
  /// In en, this message translates to:
  /// **'One click selects it, a double-click opens it, like a desktop.'**
  String get libOptOpenFolderDoubleHint;

  /// No description provided for @libOptSingleClick.
  ///
  /// In en, this message translates to:
  /// **'Single click'**
  String get libOptSingleClick;

  /// No description provided for @libOptDoubleClick.
  ///
  /// In en, this message translates to:
  /// **'Double-click'**
  String get libOptDoubleClick;

  /// No description provided for @libOptOpenFile.
  ///
  /// In en, this message translates to:
  /// **'Open a file'**
  String get libOptOpenFile;

  /// No description provided for @libOptOpenFileHint.
  ///
  /// In en, this message translates to:
  /// **'What a double-click or Enter does. One click always shows it in the preview panel.'**
  String get libOptOpenFileHint;

  /// No description provided for @libOptAssetPage.
  ///
  /// In en, this message translates to:
  /// **'Asset page'**
  String get libOptAssetPage;

  /// No description provided for @libOptQuickLook.
  ///
  /// In en, this message translates to:
  /// **'Quick look'**
  String get libOptQuickLook;

  /// No description provided for @libOptNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get libOptNavigation;

  /// No description provided for @libOptWhenOpens.
  ///
  /// In en, this message translates to:
  /// **'When the library opens'**
  String get libOptWhenOpens;

  /// No description provided for @libOptWhenOpensHint.
  ///
  /// In en, this message translates to:
  /// **'What Library shows when no folder is chosen.'**
  String get libOptWhenOpensHint;

  /// No description provided for @libOptStartFirst.
  ///
  /// In en, this message translates to:
  /// **'The first folder'**
  String get libOptStartFirst;

  /// No description provided for @libOptStartLast.
  ///
  /// In en, this message translates to:
  /// **'The last folder I used'**
  String get libOptStartLast;

  /// No description provided for @libOptStartTop.
  ///
  /// In en, this message translates to:
  /// **'All top-level folders'**
  String get libOptStartTop;

  /// No description provided for @libOptShowTree.
  ///
  /// In en, this message translates to:
  /// **'Show the folder tree'**
  String get libOptShowTree;

  /// No description provided for @libOptShowTreeHint.
  ///
  /// In en, this message translates to:
  /// **'The folders pane beside the files, on wide screens.'**
  String get libOptShowTreeHint;

  /// No description provided for @libOptBrowsing.
  ///
  /// In en, this message translates to:
  /// **'Browsing'**
  String get libOptBrowsing;

  /// No description provided for @libOptLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more files'**
  String get libOptLoadMore;

  /// No description provided for @libOptAlsoInSearch.
  ///
  /// In en, this message translates to:
  /// **'Also used in search results.'**
  String get libOptAlsoInSearch;

  /// No description provided for @libOptAlsoInLibrary.
  ///
  /// In en, this message translates to:
  /// **'Also used in the Library.'**
  String get libOptAlsoInLibrary;

  /// No description provided for @libOptWhileScrolling.
  ///
  /// In en, this message translates to:
  /// **'While scrolling'**
  String get libOptWhileScrolling;

  /// No description provided for @libOptWithButton.
  ///
  /// In en, this message translates to:
  /// **'With a button'**
  String get libOptWithButton;

  /// No description provided for @libOptHoverPlay.
  ///
  /// In en, this message translates to:
  /// **'Play videos when hovering'**
  String get libOptHoverPlay;

  /// No description provided for @libOptHoverPlayHint.
  ///
  /// In en, this message translates to:
  /// **'A muted preview plays under the pointer. Also used in search results.'**
  String get libOptHoverPlayHint;

  /// No description provided for @libOptLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get libOptLayout;

  /// No description provided for @libOptThumbSizeHint.
  ///
  /// In en, this message translates to:
  /// **'Also + and − on the keyboard.'**
  String get libOptThumbSizeHint;

  /// No description provided for @libOptGroupHintLibrary.
  ///
  /// In en, this message translates to:
  /// **'Video, photos, audio and documents under their own headings, where a folder shows no subfolders. Also used in search results.'**
  String get libOptGroupHintLibrary;

  /// No description provided for @libOptGroupHintBrowse.
  ///
  /// In en, this message translates to:
  /// **'Video, photos, audio and documents under their own headings. Also used in the Library.'**
  String get libOptGroupHintBrowse;

  /// No description provided for @libOptFolderViews.
  ///
  /// In en, this message translates to:
  /// **'Folder views'**
  String get libOptFolderViews;

  /// No description provided for @libOptPerFolder.
  ///
  /// In en, this message translates to:
  /// **'Each folder keeps its own view'**
  String get libOptPerFolder;

  /// No description provided for @libOptPerFolderHint.
  ///
  /// In en, this message translates to:
  /// **'A layout or sort you choose stays with that folder. The others use the layout above.'**
  String get libOptPerFolderHint;

  /// No description provided for @libOptApplyToAll.
  ///
  /// In en, this message translates to:
  /// **'Apply to all folders'**
  String get libOptApplyToAll;

  /// No description provided for @libOptApplyToAllTip.
  ///
  /// In en, this message translates to:
  /// **'Use this folder\'s layout and sort everywhere'**
  String get libOptApplyToAllTip;

  /// No description provided for @libOptResetAllFolders.
  ///
  /// In en, this message translates to:
  /// **'Reset all folders'**
  String get libOptResetAllFolders;

  /// No description provided for @libOptCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get libOptCards;

  /// No description provided for @libOptShowFacts.
  ///
  /// In en, this message translates to:
  /// **'Show file facts and age'**
  String get libOptShowFacts;

  /// No description provided for @libOptShowFactsHint.
  ///
  /// In en, this message translates to:
  /// **'Frame size, frame rate, audio channels and file type under the name.'**
  String get libOptShowFactsHint;

  /// No description provided for @libOptShowBadges.
  ///
  /// In en, this message translates to:
  /// **'Show status badges'**
  String get libOptShowBadges;

  /// No description provided for @libOptShowBadgesHint.
  ///
  /// In en, this message translates to:
  /// **'Rating, bookmark, shortcut and resolution on the picture.'**
  String get libOptShowBadgesHint;

  /// No description provided for @libOptShowFlags.
  ///
  /// In en, this message translates to:
  /// **'Show P / T / F letters'**
  String get libOptShowFlags;

  /// No description provided for @libOptShowFlagsHint.
  ///
  /// In en, this message translates to:
  /// **'Whether the proxy, thumbnail and fingerprint are ready. Face, text and transcript icons stay.'**
  String get libOptShowFlagsHint;

  /// No description provided for @libOptShowExtensions.
  ///
  /// In en, this message translates to:
  /// **'Show file extensions'**
  String get libOptShowExtensions;

  /// No description provided for @libOptShowExtensionsHint.
  ///
  /// In en, this message translates to:
  /// **'Interview.mp4 rather than Interview.'**
  String get libOptShowExtensionsHint;

  /// No description provided for @libOptThumbnails.
  ///
  /// In en, this message translates to:
  /// **'Thumbnails'**
  String get libOptThumbnails;

  /// No description provided for @libOptFitHint.
  ///
  /// In en, this message translates to:
  /// **'The whole picture, with bars when its shape differs.'**
  String get libOptFitHint;

  /// No description provided for @libOptFillHint.
  ///
  /// In en, this message translates to:
  /// **'Fill the card edge to edge; the edges may be cropped.'**
  String get libOptFillHint;

  /// No description provided for @libOptFit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get libOptFit;

  /// No description provided for @libOptFill.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get libOptFill;

  /// No description provided for @libOptFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get libOptFolders;

  /// No description provided for @libOptShowSubfolders.
  ///
  /// In en, this message translates to:
  /// **'Show subfolders with the files'**
  String get libOptShowSubfolders;

  /// No description provided for @libOptShowSubfoldersHint.
  ///
  /// In en, this message translates to:
  /// **'Folder cards come first. Off: reach subfolders from the folder tree.'**
  String get libOptShowSubfoldersHint;

  /// No description provided for @libOptShowTypes.
  ///
  /// In en, this message translates to:
  /// **'Show these file types'**
  String get libOptShowTypes;

  /// No description provided for @libOptShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get libOptShowAll;

  /// No description provided for @libOptTypesNote.
  ///
  /// In en, this message translates to:
  /// **'Hidden types are left out of folder listings only; search still finds them.'**
  String get libOptTypesNote;

  /// No description provided for @libOptOtherItems.
  ///
  /// In en, this message translates to:
  /// **'Other items'**
  String get libOptOtherItems;

  /// No description provided for @libOptShowShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Show shortcuts'**
  String get libOptShowShortcuts;

  /// No description provided for @libOptShowShortcutsHint.
  ///
  /// In en, this message translates to:
  /// **'Links to assets that live in another folder.'**
  String get libOptShowShortcutsHint;

  /// No description provided for @libOptOnly.
  ///
  /// In en, this message translates to:
  /// **'Only'**
  String get libOptOnly;

  /// No description provided for @libOptThisFolderOnly.
  ///
  /// In en, this message translates to:
  /// **'This folder only'**
  String get libOptThisFolderOnly;

  /// No description provided for @libOptOnCards.
  ///
  /// In en, this message translates to:
  /// **'On cards'**
  String get libOptOnCards;

  /// No description provided for @libOptNames.
  ///
  /// In en, this message translates to:
  /// **'Names'**
  String get libOptNames;

  /// No description provided for @libOptFactsAndAge.
  ///
  /// In en, this message translates to:
  /// **'File facts and age'**
  String get libOptFactsAndAge;

  /// No description provided for @libOptStatusBadges.
  ///
  /// In en, this message translates to:
  /// **'Status badges'**
  String get libOptStatusBadges;

  /// No description provided for @libOptFileExtensions.
  ///
  /// In en, this message translates to:
  /// **'File extensions'**
  String get libOptFileExtensions;

  /// No description provided for @libOptFillThumbnails.
  ///
  /// In en, this message translates to:
  /// **'Fill thumbnails'**
  String get libOptFillThumbnails;

  /// No description provided for @libOptFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get libOptFiles;

  /// No description provided for @libOptDoubleClickQuickLook.
  ///
  /// In en, this message translates to:
  /// **'Double-click opens Quick look'**
  String get libOptDoubleClickQuickLook;

  /// No description provided for @libOptSubfoldersWithFiles.
  ///
  /// In en, this message translates to:
  /// **'Subfolders with the files'**
  String get libOptSubfoldersWithFiles;

  /// No description provided for @libOptOpenWithDoubleClick.
  ///
  /// In en, this message translates to:
  /// **'Open with a double-click'**
  String get libOptOpenWithDoubleClick;

  /// No description provided for @libOptReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get libOptReset;

  /// No description provided for @libOptAllLibraryOptions.
  ///
  /// In en, this message translates to:
  /// **'All library options'**
  String get libOptAllLibraryOptions;

  /// No description provided for @libOptAllViewOptions.
  ///
  /// In en, this message translates to:
  /// **'All view options'**
  String get libOptAllViewOptions;

  /// No description provided for @libOptHiddenTip.
  ///
  /// In en, this message translates to:
  /// **'Library options hide some file types here'**
  String get libOptHiddenTip;

  /// No description provided for @libOptAllHidden.
  ///
  /// In en, this message translates to:
  /// **'Everything here is hidden'**
  String get libOptAllHidden;

  /// No description provided for @libOptAllHiddenBody.
  ///
  /// In en, this message translates to:
  /// **'Library options hide the file types in this folder.'**
  String get libOptAllHiddenBody;

  /// No description provided for @libOptShowAllTypes.
  ///
  /// In en, this message translates to:
  /// **'Show all file types'**
  String get libOptShowAllTypes;

  /// No description provided for @libOptLayoutOf.
  ///
  /// In en, this message translates to:
  /// **'Layout of {name}'**
  String libOptLayoutOf(String name);

  /// No description provided for @libOptNFoldersOwnView.
  ///
  /// In en, this message translates to:
  /// **'{n} folders have their own view'**
  String libOptNFoldersOwnView(int n);

  /// No description provided for @libOptShowOnly.
  ///
  /// In en, this message translates to:
  /// **'Show only {type}'**
  String libOptShowOnly(String type);

  /// No description provided for @libOptNHidden.
  ///
  /// In en, this message translates to:
  /// **'{n} hidden · Show all'**
  String libOptNHidden(String n);

  /// No description provided for @bulkEditNAssets.
  ///
  /// In en, this message translates to:
  /// **'Edit {n} assets'**
  String bulkEditNAssets(int n);

  /// No description provided for @bulkRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get bulkRating;

  /// No description provided for @bulkAddTags.
  ///
  /// In en, this message translates to:
  /// **'Add tags'**
  String get bulkAddTags;

  /// No description provided for @bulkSeparatedByCommas.
  ///
  /// In en, this message translates to:
  /// **'Separated by commas'**
  String get bulkSeparatedByCommas;

  /// No description provided for @bulkAddTagsPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'e.g. flood, aerial'**
  String get bulkAddTagsPlaceholder;

  /// No description provided for @bulkTagsToAdd.
  ///
  /// In en, this message translates to:
  /// **'Tags to add'**
  String get bulkTagsToAdd;

  /// No description provided for @bulkRemoveTags.
  ///
  /// In en, this message translates to:
  /// **'Remove tags'**
  String get bulkRemoveTags;

  /// No description provided for @bulkSeparatedAnyCase.
  ///
  /// In en, this message translates to:
  /// **'Separated by commas; any case'**
  String get bulkSeparatedAnyCase;

  /// No description provided for @bulkRemoveTagsPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'e.g. draft'**
  String get bulkRemoveTagsPlaceholder;

  /// No description provided for @bulkTagsToRemove.
  ///
  /// In en, this message translates to:
  /// **'Tags to remove'**
  String get bulkTagsToRemove;

  /// No description provided for @bulkAddsTags.
  ///
  /// In en, this message translates to:
  /// **'Adds {tags}'**
  String bulkAddsTags(String tags);

  /// No description provided for @bulkRemovesTags.
  ///
  /// In en, this message translates to:
  /// **'removes {tags}'**
  String bulkRemovesTags(String tags);

  /// No description provided for @bulkAnd.
  ///
  /// In en, this message translates to:
  /// **' and '**
  String get bulkAnd;

  /// No description provided for @bulkOnNAssetsMatch.
  ///
  /// In en, this message translates to:
  /// **'on {n} assets. Assets that already match are left as they are.'**
  String bulkOnNAssetsMatch(int n);

  /// No description provided for @bulkUpdateNAssets.
  ///
  /// In en, this message translates to:
  /// **'Update {n} assets'**
  String bulkUpdateNAssets(int n);

  /// No description provided for @bulkChooseField.
  ///
  /// In en, this message translates to:
  /// **'Choose a field'**
  String get bulkChooseField;

  /// No description provided for @bulkChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get bulkChange;

  /// No description provided for @bulkSetTo.
  ///
  /// In en, this message translates to:
  /// **'Set to'**
  String get bulkSetTo;

  /// No description provided for @bulkEmptiesField.
  ///
  /// In en, this message translates to:
  /// **'Empties “{field}” on {n} assets.'**
  String bulkEmptiesField(String field, int n);

  /// No description provided for @bulkSetsField.
  ///
  /// In en, this message translates to:
  /// **'Sets “{field}” on {n} assets; their other fields stay as they are.'**
  String bulkSetsField(String field, int n);

  /// No description provided for @bulkRatingToGive.
  ///
  /// In en, this message translates to:
  /// **'Rating to give'**
  String get bulkRatingToGive;

  /// No description provided for @bulkNOf5.
  ///
  /// In en, this message translates to:
  /// **'{n} of 5'**
  String bulkNOf5(int n);

  /// No description provided for @bulkRatesN.
  ///
  /// In en, this message translates to:
  /// **'Rates {n} assets {stars} of 5.'**
  String bulkRatesN(int n, int stars);

  /// No description provided for @bulkClearsRatingN.
  ///
  /// In en, this message translates to:
  /// **'Clears the rating of {n} assets.'**
  String bulkClearsRatingN(int n);

  /// No description provided for @bulkRateN.
  ///
  /// In en, this message translates to:
  /// **'Rate {n} assets'**
  String bulkRateN(int n);

  /// No description provided for @bulkClearNRatings.
  ///
  /// In en, this message translates to:
  /// **'Clear {n} ratings'**
  String bulkClearNRatings(int n);

  /// No description provided for @bulkNewName.
  ///
  /// In en, this message translates to:
  /// **'New name'**
  String get bulkNewName;

  /// No description provided for @bulkNamePattern.
  ///
  /// In en, this message translates to:
  /// **'Name pattern'**
  String get bulkNamePattern;

  /// No description provided for @bulkInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get bulkInsert;

  /// No description provided for @bulkStartAt.
  ///
  /// In en, this message translates to:
  /// **'Start at'**
  String get bulkStartAt;

  /// No description provided for @bulkDigits.
  ///
  /// In en, this message translates to:
  /// **'Digits'**
  String get bulkDigits;

  /// No description provided for @bulkEmptyNameShown.
  ///
  /// In en, this message translates to:
  /// **'(empty)'**
  String get bulkEmptyNameShown;

  /// No description provided for @bulkEmptyName.
  ///
  /// In en, this message translates to:
  /// **'Empty name'**
  String get bulkEmptyName;

  /// No description provided for @bulkSameNameAsAnother.
  ///
  /// In en, this message translates to:
  /// **'Same name as another'**
  String get bulkSameNameAsAnother;

  /// No description provided for @bulkAndNMore.
  ///
  /// In en, this message translates to:
  /// **'…and {n} more'**
  String bulkAndNMore(int n);

  /// No description provided for @bulkSomeNamesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Some names would be empty.'**
  String get bulkSomeNamesEmpty;

  /// No description provided for @bulkSomeNamesSame.
  ///
  /// In en, this message translates to:
  /// **'Some names would be the same; add {token} to number them.'**
  String bulkSomeNamesSame(String token);

  /// No description provided for @bulkRenameNAssets.
  ///
  /// In en, this message translates to:
  /// **'Rename {n} assets'**
  String bulkRenameNAssets(int n);

  /// No description provided for @bulkRatingN.
  ///
  /// In en, this message translates to:
  /// **'Rating {n} assets {stars} of 5'**
  String bulkRatingN(int n, int stars);

  /// No description provided for @bulkClearingRatingN.
  ///
  /// In en, this message translates to:
  /// **'Clearing the rating of {n} assets'**
  String bulkClearingRatingN(int n);

  /// No description provided for @bulkAlreadyRatedSo.
  ///
  /// In en, this message translates to:
  /// **'already rated so'**
  String get bulkAlreadyRatedSo;

  /// No description provided for @bulkRatedN.
  ///
  /// In en, this message translates to:
  /// **'Rated {n} assets {stars} of 5'**
  String bulkRatedN(int n, int stars);

  /// No description provided for @bulkClearedRatingN.
  ///
  /// In en, this message translates to:
  /// **'Cleared the rating of {n} assets'**
  String bulkClearedRatingN(int n);

  /// No description provided for @bulkUpdatingTagsN.
  ///
  /// In en, this message translates to:
  /// **'Updating the tags of {n} assets'**
  String bulkUpdatingTagsN(int n);

  /// No description provided for @bulkAlreadyUpToDate.
  ///
  /// In en, this message translates to:
  /// **'already up to date'**
  String get bulkAlreadyUpToDate;

  /// No description provided for @bulkTagsUpdatedN.
  ///
  /// In en, this message translates to:
  /// **'Tags updated on {n} assets'**
  String bulkTagsUpdatedN(int n);

  /// No description provided for @bulkClearingField.
  ///
  /// In en, this message translates to:
  /// **'Clearing “{field}” on {n} assets'**
  String bulkClearingField(String field, int n);

  /// No description provided for @bulkSettingField.
  ///
  /// In en, this message translates to:
  /// **'Setting “{field}” on {n} assets'**
  String bulkSettingField(String field, int n);

  /// No description provided for @bulkFieldNotInMetadata.
  ///
  /// In en, this message translates to:
  /// **'the field is not in its metadata'**
  String get bulkFieldNotInMetadata;

  /// No description provided for @bulkNoPermission.
  ///
  /// In en, this message translates to:
  /// **'no permission'**
  String get bulkNoPermission;

  /// No description provided for @bulkAlreadySetSo.
  ///
  /// In en, this message translates to:
  /// **'already set so'**
  String get bulkAlreadySetSo;

  /// No description provided for @bulkClearedField.
  ///
  /// In en, this message translates to:
  /// **'Cleared “{field}” on {n} assets'**
  String bulkClearedField(String field, int n);

  /// No description provided for @bulkSetField.
  ///
  /// In en, this message translates to:
  /// **'Set “{field}” on {n} assets'**
  String bulkSetField(String field, int n);

  /// No description provided for @bulkRenamingN.
  ///
  /// In en, this message translates to:
  /// **'Renaming {n} assets'**
  String bulkRenamingN(int n);

  /// No description provided for @bulkRenamedN.
  ///
  /// In en, this message translates to:
  /// **'Renamed {n} assets'**
  String bulkRenamedN(int n);

  /// No description provided for @bulkProgress.
  ///
  /// In en, this message translates to:
  /// **'{i} of {n}'**
  String bulkProgress(int i, int n);

  /// No description provided for @bulkUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get bulkUndo;

  /// No description provided for @bulkFailed.
  ///
  /// In en, this message translates to:
  /// **'failed'**
  String get bulkFailed;

  /// No description provided for @bulkSkipped.
  ///
  /// In en, this message translates to:
  /// **'{n} skipped ({why}).'**
  String bulkSkipped(int n, String why);

  /// No description provided for @bulkNothingToChange.
  ///
  /// In en, this message translates to:
  /// **'nothing to change'**
  String get bulkNothingToChange;

  /// No description provided for @bulkDoneFailed.
  ///
  /// In en, this message translates to:
  /// **'{done} of {n} done, {failed} failed'**
  String bulkDoneFailed(int done, int n, int failed);

  /// No description provided for @bulkRetryFailed.
  ///
  /// In en, this message translates to:
  /// **'Retry failed'**
  String get bulkRetryFailed;

  /// No description provided for @bulkStoppedAfter.
  ///
  /// In en, this message translates to:
  /// **'Stopped after {done} of {n}'**
  String bulkStoppedAfter(int done, int n);

  /// No description provided for @bulkUndoing.
  ///
  /// In en, this message translates to:
  /// **'Undoing…'**
  String get bulkUndoing;

  /// No description provided for @bulkCouldNotUndo.
  ///
  /// In en, this message translates to:
  /// **'Could not undo {n} changes'**
  String bulkCouldNotUndo(int n);

  /// No description provided for @bulkUndone.
  ///
  /// In en, this message translates to:
  /// **'Undone'**
  String get bulkUndone;

  /// No description provided for @bulkTagNotThere.
  ///
  /// In en, this message translates to:
  /// **'the tag is no longer there'**
  String get bulkTagNotThere;

  /// No description provided for @bulkRenamingTag.
  ///
  /// In en, this message translates to:
  /// **'Renaming “{from}” to “{to}”'**
  String bulkRenamingTag(String from, String to);

  /// No description provided for @bulkRenamedTag.
  ///
  /// In en, this message translates to:
  /// **'Renamed “{from}” to “{to}” on {n} assets'**
  String bulkRenamedTag(String from, String to, int n);

  /// No description provided for @bulkRemovingTag.
  ///
  /// In en, this message translates to:
  /// **'Removing “{tag}”'**
  String bulkRemovingTag(String tag);

  /// No description provided for @bulkRemovedTag.
  ///
  /// In en, this message translates to:
  /// **'Removed “{tag}” from {n} assets'**
  String bulkRemovedTag(String tag, int n);

  /// No description provided for @bulkMergeQuestion.
  ///
  /// In en, this message translates to:
  /// **'Merge “{from}” into “{to}”?'**
  String bulkMergeQuestion(String from, String to);

  /// No description provided for @bulkRenameQuestion.
  ///
  /// In en, this message translates to:
  /// **'Rename “{from}” to “{to}”?'**
  String bulkRenameQuestion(String from, String to);

  /// No description provided for @bulkChangesNAssets.
  ///
  /// In en, this message translates to:
  /// **'This changes {n} assets. You can undo it from the notification afterwards.'**
  String bulkChangesNAssets(int n);

  /// No description provided for @bulkMergeTags.
  ///
  /// In en, this message translates to:
  /// **'Merge tags'**
  String get bulkMergeTags;

  /// No description provided for @bulkRenameTag.
  ///
  /// In en, this message translates to:
  /// **'Rename tag'**
  String get bulkRenameTag;

  /// No description provided for @bulkRemoveFromNQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remove “{tag}” from {n} assets?'**
  String bulkRemoveFromNQuestion(String tag, int n);

  /// No description provided for @bulkRemoveTagBody.
  ///
  /// In en, this message translates to:
  /// **'The assets stay; only the tag is removed. You can undo it from the notification afterwards.'**
  String get bulkRemoveTagBody;

  /// No description provided for @bulkTagPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'e.g. flood'**
  String get bulkTagPlaceholder;

  /// No description provided for @bulkTagToFind.
  ///
  /// In en, this message translates to:
  /// **'Tag to find'**
  String get bulkTagToFind;

  /// No description provided for @bulkCheckingNofM.
  ///
  /// In en, this message translates to:
  /// **'Checking {done} of {total} assets…'**
  String bulkCheckingNofM(int done, int total);

  /// No description provided for @bulkNoAssetHasTag.
  ///
  /// In en, this message translates to:
  /// **'No asset has the tag “{tag}”.'**
  String bulkNoAssetHasTag(String tag);

  /// No description provided for @bulkTagOnOne.
  ///
  /// In en, this message translates to:
  /// **'“{tag}” is on 1 asset'**
  String bulkTagOnOne(String tag);

  /// No description provided for @bulkTagOnN.
  ///
  /// In en, this message translates to:
  /// **'“{tag}” is on {n} assets'**
  String bulkTagOnN(String tag, int n);

  /// No description provided for @bulkShowThem.
  ///
  /// In en, this message translates to:
  /// **'Show them'**
  String get bulkShowThem;

  /// No description provided for @bulkOnlyFirstN.
  ///
  /// In en, this message translates to:
  /// **'Only the first {n} assets with this tag are included.'**
  String bulkOnlyFirstN(int n);

  /// No description provided for @bulkAssetsWithTag.
  ///
  /// In en, this message translates to:
  /// **'Assets with this tag'**
  String get bulkAssetsWithTag;

  /// No description provided for @bulkNewTagName.
  ///
  /// In en, this message translates to:
  /// **'New tag name'**
  String get bulkNewTagName;

  /// No description provided for @bulkAlreadyExistsMerge.
  ///
  /// In en, this message translates to:
  /// **'“{to}” already exists: the two tags will be merged into one.'**
  String bulkAlreadyExistsMerge(String to);

  /// No description provided for @bulkMergeOnN.
  ///
  /// In en, this message translates to:
  /// **'Merge on {n} assets'**
  String bulkMergeOnN(int n);

  /// No description provided for @bulkRenameOnN.
  ///
  /// In en, this message translates to:
  /// **'Rename on {n} assets'**
  String bulkRenameOnN(int n);

  /// No description provided for @bulkRemoveFromAll.
  ///
  /// In en, this message translates to:
  /// **'Remove from all'**
  String get bulkRemoveFromAll;

  /// No description provided for @bulkTagEverywhere.
  ///
  /// In en, this message translates to:
  /// **'Tag “{tag}” everywhere'**
  String bulkTagEverywhere(String tag);

  /// No description provided for @bulkTagEverywhereBody.
  ///
  /// In en, this message translates to:
  /// **'Rename, merge or remove this tag on every asset that has it.'**
  String get bulkTagEverywhereBody;

  /// No description provided for @bulkTagInSelection.
  ///
  /// In en, this message translates to:
  /// **'Tags of {n} assets'**
  String bulkTagInSelection(int n);

  /// No description provided for @bulkTagInSelectionBody.
  ///
  /// In en, this message translates to:
  /// **'Rename, merge or remove a tag on the selected assets that have it.'**
  String get bulkTagInSelectionBody;

  /// No description provided for @bulkTagsSectionIntro.
  ///
  /// In en, this message translates to:
  /// **'Find a tag to see where it is used, fix its spelling everywhere, merge it into another tag, or remove it. Changes are made asset by asset and can be undone.'**
  String get bulkTagsSectionIntro;

  /// No description provided for @bulkExportNCsv.
  ///
  /// In en, this message translates to:
  /// **'Export {n} assets as CSV'**
  String bulkExportNCsv(int n);

  /// No description provided for @bulkHeight.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get bulkHeight;

  /// No description provided for @bulkSizeMb.
  ///
  /// In en, this message translates to:
  /// **'Size (MB)'**
  String get bulkSizeMb;

  /// No description provided for @bulkAddedBy.
  ///
  /// In en, this message translates to:
  /// **'Added by'**
  String get bulkAddedBy;

  /// No description provided for @bulkNCouldNotBeRead.
  ///
  /// In en, this message translates to:
  /// **'{n} assets could not be read completely'**
  String bulkNCouldNotBeRead(int n);

  /// No description provided for @bulkCellsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Their tag and metadata cells are empty.'**
  String get bulkCellsEmpty;

  /// No description provided for @bulkCouldNotExport.
  ///
  /// In en, this message translates to:
  /// **'Could not export'**
  String get bulkCouldNotExport;

  /// No description provided for @bulkReadingNofM.
  ///
  /// In en, this message translates to:
  /// **'Reading {done} of {total}…'**
  String bulkReadingNofM(int done, int total);

  /// No description provided for @bulkReadsPerAsset.
  ///
  /// In en, this message translates to:
  /// **'Tags and metadata are read for each asset, which takes a moment for long lists.'**
  String get bulkReadsPerAsset;

  /// No description provided for @bulkOpensIn.
  ///
  /// In en, this message translates to:
  /// **'Opens in Excel, Numbers or Google Sheets.'**
  String get bulkOpensIn;

  /// No description provided for @bulkStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get bulkStop;

  /// No description provided for @bulkReadForEach.
  ///
  /// In en, this message translates to:
  /// **'Read for each asset'**
  String get bulkReadForEach;

  /// No description provided for @bulkSelection.
  ///
  /// In en, this message translates to:
  /// **'Selection'**
  String get bulkSelection;

  /// No description provided for @bulkExportAsCsv.
  ///
  /// In en, this message translates to:
  /// **'Export as CSV'**
  String get bulkExportAsCsv;

  /// No description provided for @bulkExportTheseNCsv.
  ///
  /// In en, this message translates to:
  /// **'Export these {n} as CSV'**
  String bulkExportTheseNCsv(int n);

  /// No description provided for @searchSizeUnder100MB.
  ///
  /// In en, this message translates to:
  /// **'Under 100 MB'**
  String get searchSizeUnder100MB;

  /// No description provided for @searchSize100MBTo1GB.
  ///
  /// In en, this message translates to:
  /// **'100 MB – 1 GB'**
  String get searchSize100MBTo1GB;

  /// No description provided for @searchSize1To10GB.
  ///
  /// In en, this message translates to:
  /// **'1 – 10 GB'**
  String get searchSize1To10GB;

  /// No description provided for @searchSizeOver10GB.
  ///
  /// In en, this message translates to:
  /// **'Over 10 GB'**
  String get searchSizeOver10GB;

  /// No description provided for @searchBookmarked.
  ///
  /// In en, this message translates to:
  /// **'Bookmarked'**
  String get searchBookmarked;

  /// No description provided for @searchNotBookmarked.
  ///
  /// In en, this message translates to:
  /// **'Not bookmarked'**
  String get searchNotBookmarked;

  /// No description provided for @searchChipRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get searchChipRating;

  /// No description provided for @searchChipLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get searchChipLabel;

  /// A rating filter of at least this many stars, e.g. ★★★ or more
  ///
  /// In en, this message translates to:
  /// **'{stars} or more'**
  String searchRatingOrMore(String stars);

  /// No description provided for @searchRatedOrMore.
  ///
  /// In en, this message translates to:
  /// **'Rated {n} or more'**
  String searchRatedOrMore(int n);

  /// No description provided for @searchColourLabel.
  ///
  /// In en, this message translates to:
  /// **'Colour label'**
  String get searchColourLabel;

  /// No description provided for @searchNobodyFoundYet.
  ///
  /// In en, this message translates to:
  /// **'Nobody found yet. Analyse media from the People page.'**
  String get searchNobodyFoundYet;

  /// No description provided for @searchNobodyMatches.
  ///
  /// In en, this message translates to:
  /// **'Nobody matches “{query}”'**
  String searchNobodyMatches(String query);

  /// No description provided for @searchPersonOnItsOwn.
  ///
  /// In en, this message translates to:
  /// **'A person search shows every clip they appear in, on its own.'**
  String get searchPersonOnItsOwn;

  /// No description provided for @refineOnlyVideos.
  ///
  /// In en, this message translates to:
  /// **'Only videos'**
  String get refineOnlyVideos;

  /// No description provided for @refineOnlyPhotos.
  ///
  /// In en, this message translates to:
  /// **'Only photos'**
  String get refineOnlyPhotos;

  /// No description provided for @refineOnlyDocuments.
  ///
  /// In en, this message translates to:
  /// **'Only documents'**
  String get refineOnlyDocuments;

  /// No description provided for @refineOnly4K.
  ///
  /// In en, this message translates to:
  /// **'Only 4K'**
  String get refineOnly4K;

  /// No description provided for @refineLongerThan10Min.
  ///
  /// In en, this message translates to:
  /// **'Longer than 10 min'**
  String get refineLongerThan10Min;

  /// No description provided for @refineShorterThan1Min.
  ///
  /// In en, this message translates to:
  /// **'Shorter than 1 min'**
  String get refineShorterThan1Min;

  /// No description provided for @refineLast7Days.
  ///
  /// In en, this message translates to:
  /// **'From the last 7 days'**
  String get refineLast7Days;

  /// No description provided for @refineBiggerThan1GB.
  ///
  /// In en, this message translates to:
  /// **'Bigger than 1 GB'**
  String get refineBiggerThan1GB;

  /// No description provided for @typeGroupOtherFiles.
  ///
  /// In en, this message translates to:
  /// **'Other files'**
  String get typeGroupOtherFiles;

  /// No description provided for @ratingNotEditable.
  ///
  /// In en, this message translates to:
  /// **'You cannot change the metadata of this asset.'**
  String get ratingNotEditable;

  /// No description provided for @ratingNoField.
  ///
  /// In en, this message translates to:
  /// **'This asset has no Rating field.'**
  String get ratingNoField;

  /// No description provided for @ratingFieldNotCreated.
  ///
  /// In en, this message translates to:
  /// **'The Rating field could not be created.'**
  String get ratingFieldNotCreated;

  /// No description provided for @ratingGroupNotCreated.
  ///
  /// In en, this message translates to:
  /// **'The Review group could not be created.'**
  String get ratingGroupNotCreated;

  /// No description provided for @mpMoreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get mpMoreActions;

  /// No description provided for @mpTabPresets.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get mpTabPresets;

  /// No description provided for @mpTabLinks.
  ///
  /// In en, this message translates to:
  /// **'Links'**
  String get mpTabLinks;

  /// No description provided for @mpTabSocial.
  ///
  /// In en, this message translates to:
  /// **'Social'**
  String get mpTabSocial;

  /// No description provided for @mpDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get mpDetails;

  /// No description provided for @mpDeleteWhat.
  ///
  /// In en, this message translates to:
  /// **'Delete {what}'**
  String mpDeleteWhat(String what);

  /// No description provided for @mpMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get mpMembers;

  /// No description provided for @mpChoices.
  ///
  /// In en, this message translates to:
  /// **'Choices'**
  String get mpChoices;

  /// No description provided for @mpPermAccess.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get mpPermAccess;

  /// No description provided for @mpPermNone.
  ///
  /// In en, this message translates to:
  /// **'No access'**
  String get mpPermNone;

  /// No description provided for @mpPermAll.
  ///
  /// In en, this message translates to:
  /// **'Everything'**
  String get mpPermAll;

  /// No description provided for @mpPermAbout.
  ///
  /// In en, this message translates to:
  /// **'About permissions'**
  String get mpPermAbout;

  /// No description provided for @msNounVideo.
  ///
  /// In en, this message translates to:
  /// **'videos'**
  String get msNounVideo;

  /// No description provided for @msNounImage.
  ///
  /// In en, this message translates to:
  /// **'photos'**
  String get msNounImage;

  /// No description provided for @msNounAudio.
  ///
  /// In en, this message translates to:
  /// **'audio files'**
  String get msNounAudio;

  /// No description provided for @msNounDocument.
  ///
  /// In en, this message translates to:
  /// **'documents'**
  String get msNounDocument;

  /// No description provided for @msNounGraphics.
  ///
  /// In en, this message translates to:
  /// **'graphics'**
  String get msNounGraphics;

  /// No description provided for @msNounCaption.
  ///
  /// In en, this message translates to:
  /// **'captions'**
  String get msNounCaption;

  /// No description provided for @msNounFile.
  ///
  /// In en, this message translates to:
  /// **'other files'**
  String get msNounFile;

  /// No description provided for @msAllMedia.
  ///
  /// In en, this message translates to:
  /// **'All media'**
  String get msAllMedia;

  /// No description provided for @msAllMediaTypes.
  ///
  /// In en, this message translates to:
  /// **'All media types'**
  String get msAllMediaTypes;

  /// No description provided for @msUsedFor.
  ///
  /// In en, this message translates to:
  /// **'Used for'**
  String get msUsedFor;

  /// No description provided for @msGroupsDesc.
  ///
  /// In en, this message translates to:
  /// **'Tabs of fields on the asset page. Select a group to choose its fields and the media types it is for.'**
  String get msGroupsDesc;

  /// No description provided for @msGroupUsedFor.
  ///
  /// In en, this message translates to:
  /// **'{group} is used for {types}'**
  String msGroupUsedFor(String group, String types);

  /// No description provided for @msGroupUsedForAll.
  ///
  /// In en, this message translates to:
  /// **'{group} is used for all media types'**
  String msGroupUsedForAll(String group);

  /// No description provided for @msOnlyTypesShow.
  ///
  /// In en, this message translates to:
  /// **'Only {types} show this group. Other assets keep any values they already have, folded away at the bottom.'**
  String msOnlyTypesShow(String types);

  /// No description provided for @msEveryAssetShows.
  ///
  /// In en, this message translates to:
  /// **'Every asset shows this group. Choose types to keep it off assets it does not fit, like “Director” on a document.'**
  String get msEveryAssetShows;

  /// No description provided for @msGroupsFor.
  ///
  /// In en, this message translates to:
  /// **'Groups for {type}'**
  String msGroupsFor(String type);

  /// No description provided for @msCopyHint.
  ///
  /// In en, this message translates to:
  /// **'Copy this asset\'s metadata, then paste it onto other assets'**
  String get msCopyHint;

  /// No description provided for @msChooseFieldsCopiedFrom.
  ///
  /// In en, this message translates to:
  /// **'Choose fields copied from “{source}”'**
  String msChooseFieldsCopiedFrom(String source);

  /// No description provided for @msNoGroupsFor.
  ///
  /// In en, this message translates to:
  /// **'No metadata groups for {type}'**
  String msNoGroupsFor(String type);

  /// No description provided for @msNoGroupsForBody.
  ///
  /// In en, this message translates to:
  /// **'An administrator chooses which media types each group is for in Manage → Metadata → Groups.'**
  String get msNoGroupsForBody;

  /// No description provided for @msNotUsuallyUsedFor.
  ///
  /// In en, this message translates to:
  /// **'Not usually used for {type} ({n})'**
  String msNotUsuallyUsedFor(String type, int n);

  /// No description provided for @msOtherTypesHaveValues.
  ///
  /// In en, this message translates to:
  /// **'These groups are for other media types, but this asset has values in them.'**
  String get msOtherTypesHaveValues;

  /// No description provided for @msNothingToCopy.
  ///
  /// In en, this message translates to:
  /// **'“{name}” has no metadata to copy'**
  String msNothingToCopy(String name);

  /// No description provided for @msFillInFirst.
  ///
  /// In en, this message translates to:
  /// **'Fill in its fields in the Metadata tab first.'**
  String get msFillInFirst;

  /// No description provided for @msFieldsNotInMetadata.
  ///
  /// In en, this message translates to:
  /// **'the fields are not in its metadata'**
  String get msFieldsNotInMetadata;

  /// No description provided for @msGroupNotUsedFor.
  ///
  /// In en, this message translates to:
  /// **'“{group}” is not used for {type}'**
  String msGroupNotUsedFor(String group, String type);

  /// No description provided for @msAlreadyHaveValues.
  ///
  /// In en, this message translates to:
  /// **'its fields already have values'**
  String get msAlreadyHaveValues;

  /// No description provided for @msAlreadyHasTheseValues.
  ///
  /// In en, this message translates to:
  /// **'it already has these values'**
  String get msAlreadyHasTheseValues;

  /// No description provided for @msNothingToPaste.
  ///
  /// In en, this message translates to:
  /// **'nothing to paste'**
  String get msNothingToPaste;

  /// No description provided for @msPastingMetadata.
  ///
  /// In en, this message translates to:
  /// **'Pasting metadata'**
  String get msPastingMetadata;

  /// No description provided for @msPastedOnto.
  ///
  /// In en, this message translates to:
  /// **'Pasted metadata onto “{name}”'**
  String msPastedOnto(String name);

  /// No description provided for @msPastedOntoN.
  ///
  /// In en, this message translates to:
  /// **'Pasted metadata onto {n} assets'**
  String msPastedOntoN(int n);

  /// No description provided for @msOneField.
  ///
  /// In en, this message translates to:
  /// **'1 field'**
  String get msOneField;

  /// No description provided for @msNFields.
  ///
  /// In en, this message translates to:
  /// **'{n} fields'**
  String msNFields(int n);

  /// No description provided for @msCountingAssets.
  ///
  /// In en, this message translates to:
  /// **'Counting assets…'**
  String get msCountingAssets;

  /// No description provided for @msNoAssetsToPasteOnto.
  ///
  /// In en, this message translates to:
  /// **'No assets to paste onto'**
  String get msNoAssetsToPasteOnto;

  /// No description provided for @msOnto.
  ///
  /// In en, this message translates to:
  /// **'Onto “{name}”'**
  String msOnto(String name);

  /// No description provided for @msOntoFolder.
  ///
  /// In en, this message translates to:
  /// **'Onto the {n} assets in “{folder}”'**
  String msOntoFolder(int n, String folder);

  /// No description provided for @msOntoN.
  ///
  /// In en, this message translates to:
  /// **'Onto {n} assets'**
  String msOntoN(int n);

  /// No description provided for @msPasteDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose the fields to paste. Nothing changes until you press Paste.'**
  String get msPasteDescription;

  /// No description provided for @msPasteFields.
  ///
  /// In en, this message translates to:
  /// **'Paste {fields}'**
  String msPasteFields(String fields);

  /// No description provided for @msPasteFieldsOntoN.
  ///
  /// In en, this message translates to:
  /// **'Paste {fields} onto {n} assets'**
  String msPasteFieldsOntoN(String fields, int n);

  /// No description provided for @msTheFoldersAssets.
  ///
  /// In en, this message translates to:
  /// **'the folder\'s assets'**
  String get msTheFoldersAssets;

  /// No description provided for @msNotUsuallyUsedForThese.
  ///
  /// In en, this message translates to:
  /// **'Not usually used for these assets'**
  String get msNotUsuallyUsedForThese;

  /// No description provided for @msNotUsedForThese.
  ///
  /// In en, this message translates to:
  /// **'Not used for these assets'**
  String get msNotUsedForThese;

  /// No description provided for @msAlsoOnto.
  ///
  /// In en, this message translates to:
  /// **'Also onto {types}'**
  String msAlsoOnto(String types);

  /// No description provided for @msReachSkips.
  ///
  /// In en, this message translates to:
  /// **'{r} of {n} assets · skips {types}'**
  String msReachSkips(int r, int n, String types);

  /// No description provided for @msTheirValues.
  ///
  /// In en, this message translates to:
  /// **'Their values'**
  String get msTheirValues;

  /// No description provided for @msReplaceHint.
  ///
  /// In en, this message translates to:
  /// **'The pasted values replace what the assets have'**
  String get msReplaceHint;

  /// No description provided for @msOnlyFillEmpty.
  ///
  /// In en, this message translates to:
  /// **'Only fill empty fields'**
  String get msOnlyFillEmpty;

  /// No description provided for @msOnlyFillEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Fields that already have a value are kept'**
  String get msOnlyFillEmptyHint;

  /// No description provided for @msAlsoPasteOffType.
  ///
  /// In en, this message translates to:
  /// **'Also paste onto assets a group is not used for'**
  String get msAlsoPasteOffType;

  /// No description provided for @msFillNote.
  ///
  /// In en, this message translates to:
  /// **'Fields that already have a value are kept. You can undo the paste afterwards.'**
  String get msFillNote;

  /// No description provided for @msReplaceNote.
  ///
  /// In en, this message translates to:
  /// **'Fields you don\'t tick are kept as they are. You can undo the paste afterwards.'**
  String get msReplaceNote;

  /// No description provided for @msNFieldsFrom.
  ///
  /// In en, this message translates to:
  /// **'{n} fields from “{source}”'**
  String msNFieldsFrom(int n, String source);

  /// No description provided for @msFieldN.
  ///
  /// In en, this message translates to:
  /// **'Field {n}'**
  String msFieldN(int n);

  /// No description provided for @msRemoveThisField.
  ///
  /// In en, this message translates to:
  /// **'Remove this field'**
  String get msRemoveThisField;

  /// No description provided for @msAddAnotherField.
  ///
  /// In en, this message translates to:
  /// **'Add another field'**
  String get msAddAnotherField;

  /// No description provided for @msSomeSkipped.
  ///
  /// In en, this message translates to:
  /// **'For {r} of the {n} assets: “{group}” is not used for {types}, so those are skipped.'**
  String msSomeSkipped(int r, int n, String group, String types);

  /// No description provided for @msNoneGetsIt.
  ///
  /// In en, this message translates to:
  /// **'“{group}” is not used for {types}: none of these assets gets it.'**
  String msNoneGetsIt(String group, String types);

  /// No description provided for @msChangesSome.
  ///
  /// In en, this message translates to:
  /// **'Changes {fields} on {r} of {n} assets; the rest are skipped. Fields you don\'t list stay as they are.'**
  String msChangesSome(String fields, int r, int n);

  /// No description provided for @msChangesAll.
  ///
  /// In en, this message translates to:
  /// **'Changes {fields} on {n} assets. Fields you don\'t list stay as they are.'**
  String msChangesAll(String fields, int n);

  /// No description provided for @msSettingNFields.
  ///
  /// In en, this message translates to:
  /// **'Setting {f} fields on {n} assets'**
  String msSettingNFields(int f, int n);

  /// No description provided for @msSetNFields.
  ///
  /// In en, this message translates to:
  /// **'Set {f} fields on {n} assets'**
  String msSetNFields(int f, int n);

  /// No description provided for @pgShActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete this action. Check your access, media availability and link settings, then try again.'**
  String get pgShActionFailed;

  /// No description provided for @pgShUnexpected.
  ///
  /// In en, this message translates to:
  /// **'The service returned an unexpected response. Refresh the links to check the result.'**
  String get pgShUnexpected;

  /// No description provided for @pgShAddPeople.
  ///
  /// In en, this message translates to:
  /// **'Add people'**
  String get pgShAddPeople;

  /// No description provided for @pgShAddPeoplePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Add people by name or email'**
  String get pgShAddPeoplePlaceholder;

  /// No description provided for @pgShAnyoneWithLink.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link'**
  String get pgShAnyoneWithLink;

  /// No description provided for @pgShSelectedPeople.
  ///
  /// In en, this message translates to:
  /// **'Selected people'**
  String get pgShSelectedPeople;

  /// No description provided for @pgShWhoCanOpen.
  ///
  /// In en, this message translates to:
  /// **'Who can open it'**
  String get pgShWhoCanOpen;

  /// No description provided for @pgShLinkLabel.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get pgShLinkLabel;

  /// No description provided for @pgShNPeople.
  ///
  /// In en, this message translates to:
  /// **'{n} people'**
  String pgShNPeople(int n);

  /// No description provided for @pgShOnePerson.
  ///
  /// In en, this message translates to:
  /// **'1 person'**
  String get pgShOnePerson;

  /// No description provided for @pgShNoOne.
  ///
  /// In en, this message translates to:
  /// **'No one: this link can\'t be opened'**
  String get pgShNoOne;

  /// No description provided for @pgShNoOneFound.
  ///
  /// In en, this message translates to:
  /// **'No one found'**
  String get pgShNoOneFound;

  /// No description provided for @pgShSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get pgShSearching;

  /// No description provided for @pgShNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get pgShNoteLabel;

  /// No description provided for @pgShNoLinksHere.
  ///
  /// In en, this message translates to:
  /// **'No links here'**
  String get pgShNoLinksHere;

  /// No description provided for @pgShOnlyChosen.
  ///
  /// In en, this message translates to:
  /// **'Only the people you choose can open it, after signing in with their Easy MAM account. Playback works once a preview is ready.'**
  String get pgShOnlyChosen;

  /// No description provided for @pgShOpenToAnyone.
  ///
  /// In en, this message translates to:
  /// **'Open to anyone'**
  String get pgShOpenToAnyone;

  /// No description provided for @pgShOpenToAnyoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Make this link open to anyone?'**
  String get pgShOpenToAnyoneTitle;

  /// No description provided for @pgShOpenToAnyoneBody.
  ///
  /// In en, this message translates to:
  /// **'Anyone with the link will be able to view it without signing in.'**
  String get pgShOpenToAnyoneBody;

  /// No description provided for @pgShPeople.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get pgShPeople;

  /// No description provided for @pgShPickSomeone.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one person.'**
  String get pgShPickSomeone;

  /// No description provided for @pgShRecipientsInvalid.
  ///
  /// In en, this message translates to:
  /// **'Some of these people can\'t receive links (their account is inactive or has no project). Remove them and try again.'**
  String get pgShRecipientsInvalid;

  /// No description provided for @pgShRemovePerson.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String pgShRemovePerson(String name);

  /// No description provided for @pgShSendToChosen.
  ///
  /// In en, this message translates to:
  /// **'Send it to the people you chose. They sign in to open it.'**
  String get pgShSendToChosen;

  /// No description provided for @pgShUpToPeople.
  ///
  /// In en, this message translates to:
  /// **'Up to {n} people'**
  String pgShUpToPeople(int n);

  /// No description provided for @pgAssets.
  ///
  /// In en, this message translates to:
  /// **'Assets'**
  String get pgAssets;

  /// No description provided for @pgBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get pgBookmarks;

  /// No description provided for @pgColAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get pgColAdded;

  /// No description provided for @pgCouldNotLoadBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Could not load bookmarks'**
  String get pgCouldNotLoadBookmarks;

  /// No description provided for @pgCouldNotRemoveBookmark.
  ///
  /// In en, this message translates to:
  /// **'Could not remove the bookmark'**
  String get pgCouldNotRemoveBookmark;

  /// No description provided for @pgFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get pgFolders;

  /// No description provided for @pgNameAZ.
  ///
  /// In en, this message translates to:
  /// **'Name A–Z'**
  String get pgNameAZ;

  /// No description provided for @pgNewestFirst.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get pgNewestFirst;

  /// No description provided for @pgNoBookmarksTitle.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet'**
  String get pgNoBookmarksTitle;

  /// No description provided for @pgNoBookmarksBody.
  ///
  /// In en, this message translates to:
  /// **'Bookmark assets with B, or choose Bookmark in the menu of an asset or folder, to find them here.'**
  String get pgNoBookmarksBody;

  /// No description provided for @pgNoMatchingBookmarks.
  ///
  /// In en, this message translates to:
  /// **'No matching bookmarks'**
  String get pgNoMatchingBookmarks;

  /// No description provided for @pgRemoveBookmark.
  ///
  /// In en, this message translates to:
  /// **'Remove bookmark'**
  String get pgRemoveBookmark;

  /// No description provided for @pgRemoveNBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Remove {n} bookmarks'**
  String pgRemoveNBookmarks(int n);

  /// No description provided for @pgSortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get pgSortBy;

  /// No description provided for @pgHelpAbout.
  ///
  /// In en, this message translates to:
  /// **'About Easy MAM'**
  String get pgHelpAbout;

  /// No description provided for @pgHelpAppVersion.
  ///
  /// In en, this message translates to:
  /// **'App version'**
  String get pgHelpAppVersion;

  /// No description provided for @pgHelpDeployment.
  ///
  /// In en, this message translates to:
  /// **'Deployment'**
  String get pgHelpDeployment;

  /// No description provided for @pgHelpApi.
  ///
  /// In en, this message translates to:
  /// **'API'**
  String get pgHelpApi;

  /// No description provided for @pgHelpGetAround.
  ///
  /// In en, this message translates to:
  /// **'Get around'**
  String get pgHelpGetAround;

  /// No description provided for @pgHelpGetAroundBody.
  ///
  /// In en, this message translates to:
  /// **'Every action has a keyboard shortcut, and the command palette finds any command by name.'**
  String get pgHelpGetAroundBody;

  /// No description provided for @pgHelpShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get pgHelpShortcuts;

  /// No description provided for @pgHelpPalette.
  ///
  /// In en, this message translates to:
  /// **'Command palette'**
  String get pgHelpPalette;

  /// No description provided for @pgHelpSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get pgHelpSettings;

  /// No description provided for @pgHelpReleaseNotes.
  ///
  /// In en, this message translates to:
  /// **'Release notes'**
  String get pgHelpReleaseNotes;

  /// No description provided for @pgHelpSearchNotes.
  ///
  /// In en, this message translates to:
  /// **'Search the release notes'**
  String get pgHelpSearchNotes;

  /// No description provided for @pgHelpNotesWhat.
  ///
  /// In en, this message translates to:
  /// **'the release notes'**
  String get pgHelpNotesWhat;

  /// No description provided for @pgHelpNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No release mentions “{q}”.'**
  String pgHelpNoMatch(String q);

  /// No description provided for @pgHelpNoNotes.
  ///
  /// In en, this message translates to:
  /// **'No release notes yet.'**
  String get pgHelpNoNotes;

  /// No description provided for @pgHelpThisVersion.
  ///
  /// In en, this message translates to:
  /// **'This version'**
  String get pgHelpThisVersion;

  /// No description provided for @pgHelpNNotes.
  ///
  /// In en, this message translates to:
  /// **'{n} notes'**
  String pgHelpNNotes(int n);

  /// No description provided for @pgHelpFeatures.
  ///
  /// In en, this message translates to:
  /// **'Features'**
  String get pgHelpFeatures;

  /// No description provided for @pgHelpImprovements.
  ///
  /// In en, this message translates to:
  /// **'Improvements'**
  String get pgHelpImprovements;

  /// No description provided for @pgHelpFixes.
  ///
  /// In en, this message translates to:
  /// **'Fixes'**
  String get pgHelpFixes;

  /// No description provided for @pgJobTypeThumbnail.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail'**
  String get pgJobTypeThumbnail;

  /// No description provided for @pgJobTypeProxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get pgJobTypeProxy;

  /// No description provided for @pgJobTypeTranscode.
  ///
  /// In en, this message translates to:
  /// **'Transcode'**
  String get pgJobTypeTranscode;

  /// No description provided for @pgJobTypeQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality check'**
  String get pgJobTypeQuality;

  /// No description provided for @pgJobTypeVisual.
  ///
  /// In en, this message translates to:
  /// **'Visual search index'**
  String get pgJobTypeVisual;

  /// No description provided for @pgJobTypeSpeech.
  ///
  /// In en, this message translates to:
  /// **'Speech to text'**
  String get pgJobTypeSpeech;

  /// No description provided for @pgJobTypeFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint'**
  String get pgJobTypeFingerprint;

  /// No description provided for @pgJobTypeFace.
  ///
  /// In en, this message translates to:
  /// **'Face recognition'**
  String get pgJobTypeFace;

  /// No description provided for @pgJobTypeOcr.
  ///
  /// In en, this message translates to:
  /// **'Text in picture (OCR)'**
  String get pgJobTypeOcr;

  /// No description provided for @pgJobSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Succeeded'**
  String get pgJobSucceeded;

  /// No description provided for @pgJobCanceled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get pgJobCanceled;

  /// No description provided for @pgWindowTitle.
  ///
  /// In en, this message translates to:
  /// **'Processing window'**
  String get pgWindowTitle;

  /// No description provided for @pgWindowBody.
  ///
  /// In en, this message translates to:
  /// **'{n} jobs run only between these times each day (server time). Use it to keep heavy work out of busy hours.'**
  String pgWindowBody(int n);

  /// No description provided for @pgWindowFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get pgWindowFrom;

  /// No description provided for @pgWindowTo.
  ///
  /// In en, this message translates to:
  /// **'Until'**
  String get pgWindowTo;

  /// No description provided for @pgWindowAnyTime.
  ///
  /// In en, this message translates to:
  /// **'Any time'**
  String get pgWindowAnyTime;

  /// No description provided for @pgWindowSave.
  ///
  /// In en, this message translates to:
  /// **'Save window'**
  String get pgWindowSave;

  /// No description provided for @pgWindowSet.
  ///
  /// In en, this message translates to:
  /// **'Processing window set'**
  String get pgWindowSet;

  /// No description provided for @pgWindowCleared.
  ///
  /// In en, this message translates to:
  /// **'Processing window cleared'**
  String get pgWindowCleared;

  /// No description provided for @pgWindowFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not change the schedule'**
  String get pgWindowFailed;

  /// No description provided for @pgWindowButton.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get pgWindowButton;

  /// No description provided for @pgTimeRange.
  ///
  /// In en, this message translates to:
  /// **'Time range'**
  String get pgTimeRange;

  /// No description provided for @pgCustomRange.
  ///
  /// In en, this message translates to:
  /// **'Time range'**
  String get pgCustomRange;

  /// No description provided for @pgCustomRangeMenu.
  ///
  /// In en, this message translates to:
  /// **'Custom range…'**
  String get pgCustomRangeMenu;

  /// No description provided for @pgWindowMenu.
  ///
  /// In en, this message translates to:
  /// **'Processing window'**
  String get pgWindowMenu;

  /// No description provided for @pgColWindow.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get pgColWindow;

  /// No description provided for @pgPsSharedWithYou.
  ///
  /// In en, this message translates to:
  /// **'Shared with you'**
  String get pgPsSharedWithYou;

  /// No description provided for @pgPsAvailableUntil.
  ///
  /// In en, this message translates to:
  /// **'Available until {date}'**
  String pgPsAvailableUntil(String date);

  /// No description provided for @pgPsSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get pgPsSignOut;

  /// No description provided for @pgPsSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get pgPsSignIn;

  /// No description provided for @pgPsSignInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to open this link'**
  String get pgPsSignInTitle;

  /// No description provided for @pgPsSignInBody.
  ///
  /// In en, this message translates to:
  /// **'This link is shared with specific people. Sign in with your Easy MAM account to open it.'**
  String get pgPsSignInBody;

  /// No description provided for @pgPsNoAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have access to this link'**
  String get pgPsNoAccessTitle;

  /// No description provided for @pgPsNoAccessNamed.
  ///
  /// In en, this message translates to:
  /// **'It isn\'t shared with {name}. Ask the person who shared it to add you, or sign in with another account.'**
  String pgPsNoAccessNamed(String name);

  /// No description provided for @pgPsNoAccessBody.
  ///
  /// In en, this message translates to:
  /// **'It isn\'t shared with this account. Ask the person who shared it to add you, or sign in with another account.'**
  String get pgPsNoAccessBody;

  /// No description provided for @pgPsAnotherAccount.
  ///
  /// In en, this message translates to:
  /// **'Use another account'**
  String get pgPsAnotherAccount;

  /// No description provided for @pgPsExpiredTitle.
  ///
  /// In en, this message translates to:
  /// **'This link has expired'**
  String get pgPsExpiredTitle;

  /// No description provided for @pgPsExpiredBody.
  ///
  /// In en, this message translates to:
  /// **'Ask the person who shared it for a new one.'**
  String get pgPsExpiredBody;

  /// No description provided for @pgPsOriginTitle.
  ///
  /// In en, this message translates to:
  /// **'This shared content can\'t be opened here'**
  String get pgPsOriginTitle;

  /// No description provided for @pgPsOriginBody.
  ///
  /// In en, this message translates to:
  /// **'This site isn\'t allowed to open media of this link. Contact your administrator.'**
  String get pgPsOriginBody;

  /// No description provided for @pgPsUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'This shared content is no longer available.'**
  String get pgPsUnavailableTitle;

  /// No description provided for @pgPsUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'The link may have expired, been revoked, or reached its limit. Ask the person who shared it for a new one.'**
  String get pgPsUnavailableBody;

  /// No description provided for @pgPsErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Unable to load shared content.'**
  String get pgPsErrorTitle;

  /// No description provided for @pgPsErrorBody.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get pgPsErrorBody;

  /// No description provided for @pgPsTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get pgPsTryAgain;

  /// No description provided for @pgPsOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening the shared link…'**
  String get pgPsOpening;

  /// No description provided for @pgPsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get pgPsLoading;

  /// No description provided for @pgPsPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get pgPsPlay;

  /// No description provided for @pgPsPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pgPsPause;

  /// No description provided for @pgPsDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get pgPsDownload;

  /// No description provided for @pgPsBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get pgPsBack;

  /// No description provided for @pgPsNItems.
  ///
  /// In en, this message translates to:
  /// **'{n} items'**
  String pgPsNItems(int n);

  /// No description provided for @pgPsEmptyFolder.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty.'**
  String get pgPsEmptyFolder;

  /// No description provided for @pgPsPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get pgPsPrevious;

  /// No description provided for @pgPsNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get pgPsNext;

  /// No description provided for @pgPsPageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {n} of {total}'**
  String pgPsPageOf(int n, int total);

  /// No description provided for @pgPsPlayLimit.
  ///
  /// In en, this message translates to:
  /// **'This link has reached its play limit.'**
  String get pgPsPlayLimit;

  /// No description provided for @pgPsDownloadLimit.
  ///
  /// In en, this message translates to:
  /// **'This link has reached its download limit.'**
  String get pgPsDownloadLimit;

  /// No description provided for @pgPsDownloadNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Downloading is not allowed for this link.'**
  String get pgPsDownloadNotAllowed;

  /// No description provided for @pgPsProcessing.
  ///
  /// In en, this message translates to:
  /// **'This media is still being prepared. Try again in a few minutes.'**
  String get pgPsProcessing;

  /// No description provided for @pgPsMediaMissing.
  ///
  /// In en, this message translates to:
  /// **'This media is not available right now.'**
  String get pgPsMediaMissing;

  /// No description provided for @pgDropTo.
  ///
  /// In en, this message translates to:
  /// **'Drop to upload to'**
  String get pgDropTo;

  /// No description provided for @pgDropChooseNext.
  ///
  /// In en, this message translates to:
  /// **'Drop to upload. You choose the folder next.'**
  String get pgDropChooseNext;

  /// No description provided for @pgDropKeepStructure.
  ///
  /// In en, this message translates to:
  /// **'Folders keep their structure · drop on a folder to upload into it'**
  String get pgDropKeepStructure;

  /// No description provided for @pgDropFilesAndFolders.
  ///
  /// In en, this message translates to:
  /// **'Files and folders'**
  String get pgDropFilesAndFolders;

  /// No description provided for @seqPlayAsSequence.
  ///
  /// In en, this message translates to:
  /// **'Play as sequence'**
  String get seqPlayAsSequence;

  /// No description provided for @seqTitle.
  ///
  /// In en, this message translates to:
  /// **'Image sequence'**
  String get seqTitle;

  /// No description provided for @seqNothingHere.
  ///
  /// In en, this message translates to:
  /// **'No image sequence here'**
  String get seqNothingHere;

  /// No description provided for @seqNothingHereBody.
  ///
  /// In en, this message translates to:
  /// **'A sequence is three or more images numbered in order, like shot_010.1001.png, shot_010.1002.png. Play one from a folder\'s menu or from a selection of frames.'**
  String get seqNothingHereBody;

  /// No description provided for @seqSequence.
  ///
  /// In en, this message translates to:
  /// **'Sequence'**
  String get seqSequence;

  /// No description provided for @seqFullImagesTip.
  ///
  /// In en, this message translates to:
  /// **'Full images look best; thumbnails load faster'**
  String get seqFullImagesTip;

  /// No description provided for @seqThumbnailsOnlyTip.
  ///
  /// In en, this message translates to:
  /// **'These frames are not a format the browser can show: they play from their thumbnails'**
  String get seqThumbnailsOnlyTip;

  /// No description provided for @seqFullImages.
  ///
  /// In en, this message translates to:
  /// **'Full images'**
  String get seqFullImages;

  /// No description provided for @seqFrameN.
  ///
  /// In en, this message translates to:
  /// **'Frame {n}'**
  String seqFrameN(int n);

  /// No description provided for @seqFrameMissing.
  ///
  /// In en, this message translates to:
  /// **'Frame {n} is missing'**
  String seqFrameMissing(int n);

  /// No description provided for @seqLoadingFrames.
  ///
  /// In en, this message translates to:
  /// **'Loading frames'**
  String get seqLoadingFrames;

  /// No description provided for @seqFirstFrame.
  ///
  /// In en, this message translates to:
  /// **'First frame (Home)'**
  String get seqFirstFrame;

  /// No description provided for @seqLastFrame.
  ///
  /// In en, this message translates to:
  /// **'Last frame (End)'**
  String get seqLastFrame;

  /// No description provided for @seqNFrames.
  ///
  /// In en, this message translates to:
  /// **'{n} frames'**
  String seqNFrames(int n);

  /// No description provided for @seqNMissing.
  ///
  /// In en, this message translates to:
  /// **'{n} missing'**
  String seqNMissing(int n);

  /// No description provided for @seqNUnreadable.
  ///
  /// In en, this message translates to:
  /// **'{n} could not be read'**
  String seqNUnreadable(int n);

  /// No description provided for @seqLoadingNOfTotal.
  ///
  /// In en, this message translates to:
  /// **'Loading {n} of {total}'**
  String seqLoadingNOfTotal(int n, int total);

  /// No description provided for @seqLoopOn.
  ///
  /// In en, this message translates to:
  /// **'Loop is on'**
  String get seqLoopOn;

  /// No description provided for @seqLoopOff.
  ///
  /// In en, this message translates to:
  /// **'Loop is off'**
  String get seqLoopOff;

  /// No description provided for @seqOpenThisFrame.
  ///
  /// In en, this message translates to:
  /// **'Open this frame'**
  String get seqOpenThisFrame;

  /// No description provided for @seqSecondsPerFrame.
  ///
  /// In en, this message translates to:
  /// **'{n} s per frame'**
  String seqSecondsPerFrame(String n);

  /// No description provided for @secSection.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get secSection;

  /// No description provided for @secSectionDesc.
  ///
  /// In en, this message translates to:
  /// **'Your authenticator app, which approves sensitive actions.'**
  String get secSectionDesc;

  /// No description provided for @secErrInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That code was not accepted. Enter a new current code from your authenticator.'**
  String get secErrInvalidCode;

  /// No description provided for @secErrRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment before trying again.'**
  String get secErrRateLimited;

  /// No description provided for @secErrSetupExpired.
  ///
  /// In en, this message translates to:
  /// **'The setup code expired. Scan the new QR code and enter the code it shows.'**
  String get secErrSetupExpired;

  /// No description provided for @secErrSetupRequired.
  ///
  /// In en, this message translates to:
  /// **'Set up your authenticator first.'**
  String get secErrSetupRequired;

  /// No description provided for @secAlreadyOn.
  ///
  /// In en, this message translates to:
  /// **'Your authenticator is already set up.'**
  String get secAlreadyOn;

  /// No description provided for @secAlreadyOff.
  ///
  /// In en, this message translates to:
  /// **'Your authenticator is already off.'**
  String get secAlreadyOff;

  /// No description provided for @secErrSessionChanged.
  ///
  /// In en, this message translates to:
  /// **'The project session changed. Start again.'**
  String get secErrSessionChanged;

  /// No description provided for @secErrProofInvalid.
  ///
  /// In en, this message translates to:
  /// **'Approval expired or was rejected. Use a new authenticator code to approve again.'**
  String get secErrProofInvalid;

  /// No description provided for @secErrProofReused.
  ///
  /// In en, this message translates to:
  /// **'That approval has already been used. Use a new authenticator code to approve again.'**
  String get secErrProofReused;

  /// No description provided for @secErrRequired.
  ///
  /// In en, this message translates to:
  /// **'Approval is required again. Use a new authenticator code.'**
  String get secErrRequired;

  /// No description provided for @secErrUnreachable.
  ///
  /// In en, this message translates to:
  /// **'The authenticator service could not be reached. Check the connection and try again.'**
  String get secErrUnreachable;

  /// No description provided for @secErrSession.
  ///
  /// In en, this message translates to:
  /// **'Your session could not be verified. Sign in again, then retry.'**
  String get secErrSession;

  /// No description provided for @secErrForbidden.
  ///
  /// In en, this message translates to:
  /// **'You are not allowed to approve this action in this project.'**
  String get secErrForbidden;

  /// No description provided for @secErrNoService.
  ///
  /// In en, this message translates to:
  /// **'This server does not offer authenticator approval (the MFA service was not found). Ask your administrator to check the API gateway.'**
  String get secErrNoService;

  /// No description provided for @secErrServer.
  ///
  /// In en, this message translates to:
  /// **'The authenticator service had a problem (HTTP {status}). Try again in a moment.'**
  String secErrServer(int status);

  /// No description provided for @secErrFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete this action.'**
  String get secErrFailed;

  /// No description provided for @secSetupStep1.
  ///
  /// In en, this message translates to:
  /// **'Open an authenticator app on your phone, such as Google Authenticator, Microsoft Authenticator, 1Password or Authy.'**
  String get secSetupStep1;

  /// No description provided for @secSetupStep2.
  ///
  /// In en, this message translates to:
  /// **'Scan this QR code with the app. If you can\'t scan it, enter the setup key instead.'**
  String get secSetupStep2;

  /// No description provided for @secSetupStep2Touch.
  ///
  /// In en, this message translates to:
  /// **'Add Easy MAM to the app with the button below, or by entering the setup key.'**
  String get secSetupStep2Touch;

  /// No description provided for @secSetupStep3.
  ///
  /// In en, this message translates to:
  /// **'Enter the six-digit code the app shows for Easy MAM.'**
  String get secSetupStep3;

  /// No description provided for @secOpenInApp.
  ///
  /// In en, this message translates to:
  /// **'Open in authenticator app'**
  String get secOpenInApp;

  /// No description provided for @secSetupKey.
  ///
  /// In en, this message translates to:
  /// **'Setup key'**
  String get secSetupKey;

  /// No description provided for @secKeyCopied.
  ///
  /// In en, this message translates to:
  /// **'Setup key copied'**
  String get secKeyCopied;

  /// No description provided for @secSetupValid.
  ///
  /// In en, this message translates to:
  /// **'This setup code is valid for {time}.'**
  String secSetupValid(String time);

  /// No description provided for @secSetupRenewing.
  ///
  /// In en, this message translates to:
  /// **'Getting a new setup code…'**
  String get secSetupRenewing;

  /// No description provided for @secTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in {time}.'**
  String secTooMany(String time);

  /// No description provided for @secUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Authenticator approval is not available'**
  String get secUnavailable;

  /// No description provided for @secUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'This server does not offer authenticator approval. Ask your administrator if you expected it.'**
  String get secUnavailableBody;

  /// No description provided for @secAuthenticatorApp.
  ///
  /// In en, this message translates to:
  /// **'Authenticator app'**
  String get secAuthenticatorApp;

  /// No description provided for @secAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Authenticator'**
  String get secAuthenticator;

  /// No description provided for @secIntro.
  ///
  /// In en, this message translates to:
  /// **'Sensitive actions are approved with a six-digit code from an authenticator app on your phone, so nobody else can do them with just your session.'**
  String get secIntro;

  /// No description provided for @secSetUpOn.
  ///
  /// In en, this message translates to:
  /// **'Set up on {date}.'**
  String secSetUpOn(String date);

  /// No description provided for @secSetUpDone.
  ///
  /// In en, this message translates to:
  /// **'Set up.'**
  String get secSetUpDone;

  /// No description provided for @secNotSetUp.
  ///
  /// In en, this message translates to:
  /// **'Not set up yet. You can do it now, or the first time an action asks for it.'**
  String get secNotSetUp;

  /// No description provided for @secNewPhone.
  ///
  /// In en, this message translates to:
  /// **'Got a new phone? Turn the authenticator off with a code from your current phone, then set it up again on the new one.'**
  String get secNewPhone;

  /// No description provided for @secSetUpButton.
  ///
  /// In en, this message translates to:
  /// **'Set up authenticator'**
  String get secSetUpButton;

  /// No description provided for @secNeedApproval.
  ///
  /// In en, this message translates to:
  /// **'Actions that need approval'**
  String get secNeedApproval;

  /// No description provided for @secPurge.
  ///
  /// In en, this message translates to:
  /// **'Permanently deleting from the Recycle Bin'**
  String get secPurge;

  /// No description provided for @secPurgeHint.
  ///
  /// In en, this message translates to:
  /// **'Always asks for a current code, because it cannot be undone.'**
  String get secPurgeHint;

  /// No description provided for @secOnTitle.
  ///
  /// In en, this message translates to:
  /// **'Authenticator is on'**
  String get secOnTitle;

  /// No description provided for @secOnBody.
  ///
  /// In en, this message translates to:
  /// **'From now on, actions that need approval ask for a code from your authenticator app.'**
  String get secOnBody;

  /// No description provided for @secKeepApp.
  ///
  /// In en, this message translates to:
  /// **'Keep the app on your phone. If you lose it, ask your project administrator for help.'**
  String get secKeepApp;

  /// No description provided for @secPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing your setup code…'**
  String get secPreparing;

  /// No description provided for @secTurnOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn off the authenticator?'**
  String get secTurnOffTitle;

  /// No description provided for @secTurnOffBody.
  ///
  /// In en, this message translates to:
  /// **'Enter a current code from your authenticator app to confirm. The next action that needs approval will ask you to set one up again.'**
  String get secTurnOffBody;

  /// No description provided for @secMfaDeleteOne.
  ///
  /// In en, this message translates to:
  /// **'Permanently deleting this item cannot be undone. Approve it with a code from your authenticator app.'**
  String get secMfaDeleteOne;

  /// No description provided for @secMfaSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Permanently deleting is approved with a code from an authenticator app. Set one up once; after that, a code is all it takes.'**
  String get secMfaSetupBody;

  /// No description provided for @secMfaEnrolled.
  ///
  /// In en, this message translates to:
  /// **'Your authenticator is set up. Each code works once, so enter the next code your app shows to approve the deletion.'**
  String get secMfaEnrolled;

  /// No description provided for @secMfaOpenApp.
  ///
  /// In en, this message translates to:
  /// **'Open your authenticator app and enter the code for Easy MAM.'**
  String get secMfaOpenApp;

  /// No description provided for @secMfaLost.
  ///
  /// In en, this message translates to:
  /// **'Lost access to your authenticator? Ask your project administrator for help.'**
  String get secMfaLost;

  /// No description provided for @secMfaNextCode.
  ///
  /// In en, this message translates to:
  /// **'Next code in {time}'**
  String secMfaNextCode(String time);

  /// No description provided for @caiTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect your AI assistant'**
  String get caiTitle;

  /// No description provided for @caiIntro.
  ///
  /// In en, this message translates to:
  /// **'Let your AI assistant search, log trims, find people and share from this library. It works through the Easy MAM MCP server, with a token that acts as you.'**
  String get caiIntro;

  /// No description provided for @caiToken.
  ///
  /// In en, this message translates to:
  /// **'Token'**
  String get caiToken;

  /// No description provided for @caiStepToken.
  ///
  /// In en, this message translates to:
  /// **'1. Your token'**
  String get caiStepToken;

  /// No description provided for @caiNoTokenApi.
  ///
  /// In en, this message translates to:
  /// **'This server cannot issue tokens yet. Ask your administrator for one, then put it in the setup below.'**
  String get caiNoTokenApi;

  /// No description provided for @caiAccess.
  ///
  /// In en, this message translates to:
  /// **'Token access'**
  String get caiAccess;

  /// No description provided for @caiSearchRead.
  ///
  /// In en, this message translates to:
  /// **'Search and read'**
  String get caiSearchRead;

  /// No description provided for @caiCanChange.
  ///
  /// In en, this message translates to:
  /// **'Can also change'**
  String get caiCanChange;

  /// No description provided for @caiCreate.
  ///
  /// In en, this message translates to:
  /// **'Create token'**
  String get caiCreate;

  /// No description provided for @caiCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the token'**
  String get caiCreateFailed;

  /// No description provided for @caiCopyNow.
  ///
  /// In en, this message translates to:
  /// **'Copy it now: it is shown only once. It is already in the setup below.'**
  String get caiCopyNow;

  /// No description provided for @caiScopeWrite.
  ///
  /// In en, this message translates to:
  /// **'Can change'**
  String get caiScopeWrite;

  /// No description provided for @caiScopeRead.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get caiScopeRead;

  /// No description provided for @caiNoExpiry.
  ///
  /// In en, this message translates to:
  /// **'no expiry'**
  String get caiNoExpiry;

  /// No description provided for @caiUntil.
  ///
  /// In en, this message translates to:
  /// **'until {date}'**
  String caiUntil(String date);

  /// No description provided for @caiRevokeName.
  ///
  /// In en, this message translates to:
  /// **'Revoke {name}'**
  String caiRevokeName(String name);

  /// No description provided for @caiRevokeTitle.
  ///
  /// In en, this message translates to:
  /// **'Revoke this token?'**
  String get caiRevokeTitle;

  /// No description provided for @caiRevokeBody.
  ///
  /// In en, this message translates to:
  /// **'AI tools using it stop working at once.'**
  String get caiRevokeBody;

  /// No description provided for @caiRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get caiRevoke;

  /// No description provided for @caiRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not revoke the token'**
  String get caiRevokeFailed;

  /// No description provided for @caiSetup.
  ///
  /// In en, this message translates to:
  /// **'Setup'**
  String get caiSetup;

  /// No description provided for @caiStepAssistant.
  ///
  /// In en, this message translates to:
  /// **'2. Your assistant'**
  String get caiStepAssistant;

  /// No description provided for @caiClaudeDesktop.
  ///
  /// In en, this message translates to:
  /// **'Claude Desktop: add to claude_desktop_config.json'**
  String get caiClaudeDesktop;

  /// No description provided for @caiClaudeCode.
  ///
  /// In en, this message translates to:
  /// **'Claude Code: run once'**
  String get caiClaudeCode;

  /// No description provided for @caiMcpAddress.
  ///
  /// In en, this message translates to:
  /// **'MCP server address'**
  String get caiMcpAddress;

  /// No description provided for @caiMcpHint.
  ///
  /// In en, this message translates to:
  /// **'Where the Easy MAM MCP server runs in HTTP mode (node server.mjs --http 8765).'**
  String get caiMcpHint;

  /// No description provided for @caiTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get caiTest;

  /// No description provided for @caiMcpOk.
  ///
  /// In en, this message translates to:
  /// **'The MCP server answers.'**
  String get caiMcpOk;

  /// No description provided for @caiMcpFail.
  ///
  /// In en, this message translates to:
  /// **'No answer from the MCP server at this address.'**
  String get caiMcpFail;

  /// No description provided for @caiChatGpt.
  ///
  /// In en, this message translates to:
  /// **'ChatGPT → Settings → Connectors → Add: server URL (bearer token: your MCP_HTTP_TOKEN)'**
  String get caiChatGpt;

  /// No description provided for @caiCustomGpt.
  ///
  /// In en, this message translates to:
  /// **'Custom GPT → Actions → Import from URL'**
  String get caiCustomGpt;

  /// No description provided for @caiGemini.
  ///
  /// In en, this message translates to:
  /// **'Gemini CLI: add to ~/.gemini/settings.json'**
  String get caiGemini;

  /// No description provided for @caiExample.
  ///
  /// In en, this message translates to:
  /// **'Then ask, for example: “Find interviews with Osman from last month and make trims of only his parts.”'**
  String get caiExample;

  /// No description provided for @caiCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get caiCopy;

  /// No description provided for @setThumbSize.
  ///
  /// In en, this message translates to:
  /// **'Thumbnail size'**
  String get setThumbSize;

  /// No description provided for @setCardLabels.
  ///
  /// In en, this message translates to:
  /// **'Names under thumbnails'**
  String get setCardLabels;

  /// No description provided for @setTypeTint.
  ///
  /// In en, this message translates to:
  /// **'Colour by media type'**
  String get setTypeTint;

  /// No description provided for @setTypeTintHint.
  ///
  /// In en, this message translates to:
  /// **'Cards and rows take a light tint of their type: video, photos, audio, documents. Change the colours under Colours.'**
  String get setTypeTintHint;

  /// No description provided for @setTintOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get setTintOff;

  /// No description provided for @setTintSubtle.
  ///
  /// In en, this message translates to:
  /// **'Subtle'**
  String get setTintSubtle;

  /// No description provided for @setTintStrong.
  ///
  /// In en, this message translates to:
  /// **'Strong'**
  String get setTintStrong;

  /// No description provided for @setGroupByType.
  ///
  /// In en, this message translates to:
  /// **'Group results by media type'**
  String get setGroupByType;

  /// No description provided for @setGroupByTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Video, photos and documents under their own headings.'**
  String get setGroupByTypeHint;

  /// No description provided for @setBrowsing.
  ///
  /// In en, this message translates to:
  /// **'Browsing'**
  String get setBrowsing;

  /// No description provided for @setHoverPlay.
  ///
  /// In en, this message translates to:
  /// **'Play video on hover'**
  String get setHoverPlay;

  /// No description provided for @setHoverPlayHint.
  ///
  /// In en, this message translates to:
  /// **'Muted preview when the pointer rests on a video; move across the card to scrub.'**
  String get setHoverPlayHint;

  /// No description provided for @setFilterPanel.
  ///
  /// In en, this message translates to:
  /// **'Filter panel'**
  String get setFilterPanel;

  /// No description provided for @setFilterPanelHint.
  ///
  /// In en, this message translates to:
  /// **'Docked beside the results on wide screens.'**
  String get setFilterPanelHint;

  /// No description provided for @setPaging.
  ///
  /// In en, this message translates to:
  /// **'Loading results'**
  String get setPaging;

  /// No description provided for @setPagingScroll.
  ///
  /// In en, this message translates to:
  /// **'Infinite scroll'**
  String get setPagingScroll;

  /// No description provided for @setPagingButton.
  ///
  /// In en, this message translates to:
  /// **'Load more button'**
  String get setPagingButton;

  /// No description provided for @setMediaMatch.
  ///
  /// In en, this message translates to:
  /// **'Find by media: minimum match'**
  String get setMediaMatch;

  /// No description provided for @setMediaMatchHint.
  ///
  /// In en, this message translates to:
  /// **'Results must match at least this much: fingerprint matches and pictures that look alike. Lower finds more, higher finds closer matches.'**
  String get setMediaMatchHint;

  /// No description provided for @setMediaMatchDefault.
  ///
  /// In en, this message translates to:
  /// **'{n}% (default)'**
  String setMediaMatchDefault(int n);

  /// No description provided for @setOnDeviceAi.
  ///
  /// In en, this message translates to:
  /// **'On-device AI'**
  String get setOnDeviceAi;

  /// No description provided for @setOnDeviceAiPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Runs on this computer with the app\'s own models. Media never leaves it, and it works offline once downloaded.'**
  String get setOnDeviceAiPrivacy;

  /// No description provided for @setUseOnDeviceAi.
  ///
  /// In en, this message translates to:
  /// **'Use on-device AI'**
  String get setUseOnDeviceAi;

  /// No description provided for @setColours.
  ///
  /// In en, this message translates to:
  /// **'Colours ({theme} theme)'**
  String setColours(String theme);

  /// No description provided for @setDark.
  ///
  /// In en, this message translates to:
  /// **'dark'**
  String get setDark;

  /// No description provided for @setLight.
  ///
  /// In en, this message translates to:
  /// **'light'**
  String get setLight;

  /// No description provided for @setResetColours.
  ///
  /// In en, this message translates to:
  /// **'Reset colours'**
  String get setResetColours;

  /// No description provided for @setLiveUpdates.
  ///
  /// In en, this message translates to:
  /// **'Live updates'**
  String get setLiveUpdates;

  /// No description provided for @setNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get setNotAvailable;

  /// No description provided for @setResetSettings.
  ///
  /// In en, this message translates to:
  /// **'Reset settings'**
  String get setResetSettings;

  /// No description provided for @setResetSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'Back to the defaults; the models you chose and developer mode stay.'**
  String get setResetSettingsHint;

  /// No description provided for @setReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get setReset;

  /// No description provided for @mgIntegrations.
  ///
  /// In en, this message translates to:
  /// **'Integrations'**
  String get mgIntegrations;

  /// No description provided for @mgAi.
  ///
  /// In en, this message translates to:
  /// **'AI & API'**
  String get mgAi;

  /// No description provided for @mgAiDesc.
  ///
  /// In en, this message translates to:
  /// **'Connect ChatGPT, Claude or Gemini; API tokens for AI tools.'**
  String get mgAiDesc;

  /// No description provided for @mgFolders.
  ///
  /// In en, this message translates to:
  /// **'{n} folders'**
  String mgFolders(String n);

  /// No description provided for @mgFoldersLabel.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get mgFoldersLabel;

  /// No description provided for @mgFiles.
  ///
  /// In en, this message translates to:
  /// **'{n} files'**
  String mgFiles(String n);

  /// No description provided for @mgStoredFiles.
  ///
  /// In en, this message translates to:
  /// **'{n} stored files'**
  String mgStoredFiles(String n);

  /// No description provided for @mgStorageUsed.
  ///
  /// In en, this message translates to:
  /// **'Storage used'**
  String get mgStorageUsed;

  /// No description provided for @mgPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing'**
  String get mgPreparing;

  /// No description provided for @mgPreparingBody.
  ///
  /// In en, this message translates to:
  /// **'Preparing statistics. The first figures appear within a few minutes.'**
  String get mgPreparingBody;

  /// No description provided for @mgUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated {when}'**
  String mgUpdated(String when);

  /// No description provided for @mgTotals.
  ///
  /// In en, this message translates to:
  /// **'Library totals'**
  String get mgTotals;

  /// No description provided for @mgArchived.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get mgArchived;

  /// No description provided for @mgVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get mgVideo;

  /// No description provided for @mgAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get mgAudio;

  /// No description provided for @mgImages.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get mgImages;

  /// No description provided for @mgInRecycleBin.
  ///
  /// In en, this message translates to:
  /// **'In the recycle bin'**
  String get mgInRecycleBin;

  /// No description provided for @mgSpaceUsed.
  ///
  /// In en, this message translates to:
  /// **'Space used'**
  String get mgSpaceUsed;

  /// No description provided for @mgOriginals.
  ///
  /// In en, this message translates to:
  /// **'Originals'**
  String get mgOriginals;

  /// No description provided for @mgTranscodes.
  ///
  /// In en, this message translates to:
  /// **'Transcodes'**
  String get mgTranscodes;

  /// No description provided for @mgProxies.
  ///
  /// In en, this message translates to:
  /// **'Proxies (HLS included)'**
  String get mgProxies;

  /// No description provided for @mgThumbnails.
  ///
  /// In en, this message translates to:
  /// **'Thumbnails'**
  String get mgThumbnails;

  /// No description provided for @mgPendingDeletion.
  ///
  /// In en, this message translates to:
  /// **'Waiting to be deleted'**
  String get mgPendingDeletion;

  /// No description provided for @mgOriginalsOutputs.
  ///
  /// In en, this message translates to:
  /// **'{n} original files · {m} transcoded outputs'**
  String mgOriginalsOutputs(String n, String m);

  /// No description provided for @mgProcessingJobs.
  ///
  /// In en, this message translates to:
  /// **'Processing jobs'**
  String get mgProcessingJobs;

  /// No description provided for @mgLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get mgLive;

  /// No description provided for @mgNoJobs.
  ///
  /// In en, this message translates to:
  /// **'No processing jobs yet.'**
  String get mgNoJobs;

  /// No description provided for @mgJobName.
  ///
  /// In en, this message translates to:
  /// **'Job name'**
  String get mgJobName;

  /// No description provided for @mgWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get mgWaiting;

  /// No description provided for @mgCanceled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get mgCanceled;

  /// No description provided for @mgFilesDone.
  ///
  /// In en, this message translates to:
  /// **'Files done'**
  String get mgFilesDone;

  /// No description provided for @setMobileData.
  ///
  /// In en, this message translates to:
  /// **'Mobile data'**
  String get setMobileData;

  /// No description provided for @setLegalPolicies.
  ///
  /// In en, this message translates to:
  /// **'Legal policies'**
  String get setLegalPolicies;

  /// No description provided for @phoneInfoResults.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get phoneInfoResults;

  /// No description provided for @phoneInfoItems.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get phoneInfoItems;

  /// No description provided for @phoneInfoHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get phoneInfoHidden;

  /// No description provided for @phoneInfoLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get phoneInfoLibrary;

  /// No description provided for @phoneSearchVisual.
  ///
  /// In en, this message translates to:
  /// **'Visual search'**
  String get phoneSearchVisual;

  /// No description provided for @phoneSearchByMedia.
  ///
  /// In en, this message translates to:
  /// **'Search by image or video'**
  String get phoneSearchByMedia;

  /// No description provided for @phoneSearchByClip.
  ///
  /// In en, this message translates to:
  /// **'Search by video clip'**
  String get phoneSearchByClip;

  /// No description provided for @phoneSearchEverywhere.
  ///
  /// In en, this message translates to:
  /// **'Search all folders'**
  String get phoneSearchEverywhere;

  /// No description provided for @phoneOptFacts.
  ///
  /// In en, this message translates to:
  /// **'File facts'**
  String get phoneOptFacts;

  /// No description provided for @phoneOptBadges.
  ///
  /// In en, this message translates to:
  /// **'Badges'**
  String get phoneOptBadges;

  /// No description provided for @phoneOptExtensions.
  ///
  /// In en, this message translates to:
  /// **'Extensions'**
  String get phoneOptExtensions;

  /// No description provided for @phoneOptSubfolders.
  ///
  /// In en, this message translates to:
  /// **'Subfolders'**
  String get phoneOptSubfolders;

  /// No description provided for @phoneOptPerFolder.
  ///
  /// In en, this message translates to:
  /// **'View per folder'**
  String get phoneOptPerFolder;

  /// No description provided for @phoneOptAll.
  ///
  /// In en, this message translates to:
  /// **'All options'**
  String get phoneOptAll;

  /// No description provided for @phonePeopleIntro.
  ///
  /// In en, this message translates to:
  /// **'Name someone once to find every clip with them.'**
  String get phonePeopleIntro;

  /// No description provided for @phonePeopleAnalyse.
  ///
  /// In en, this message translates to:
  /// **'Analyse'**
  String get phonePeopleAnalyse;

  /// No description provided for @phoneViewLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout: {name}'**
  String phoneViewLayout(String name);

  /// No description provided for @phoneViewGroup.
  ///
  /// In en, this message translates to:
  /// **'Group by type'**
  String get phoneViewGroup;

  /// No description provided for @phoneViewActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get phoneViewActions;

  /// No description provided for @cshA4Landscape.
  ///
  /// In en, this message translates to:
  /// **'A4 landscape'**
  String get cshA4Landscape;

  /// No description provided for @cshA4Portrait.
  ///
  /// In en, this message translates to:
  /// **'A4 portrait'**
  String get cshA4Portrait;

  /// No description provided for @cshBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get cshBack;

  /// No description provided for @cshCouldNotPrint.
  ///
  /// In en, this message translates to:
  /// **'Could not make the PDF'**
  String get cshCouldNotPrint;

  /// No description provided for @cshDateAdded.
  ///
  /// In en, this message translates to:
  /// **'Date added'**
  String get cshDateAdded;

  /// No description provided for @cshDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get cshDescription;

  /// No description provided for @cshDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get cshDuration;

  /// No description provided for @cshFrameSize.
  ///
  /// In en, this message translates to:
  /// **'Frame size and file'**
  String get cshFrameSize;

  /// No description provided for @cshItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 items} other{{count} items}}'**
  String cshItems(int count);

  /// No description provided for @cshLetterLandscape.
  ///
  /// In en, this message translates to:
  /// **'Letter landscape'**
  String get cshLetterLandscape;

  /// No description provided for @cshLetterPortrait.
  ///
  /// In en, this message translates to:
  /// **'Letter portrait'**
  String get cshLetterPortrait;

  /// No description provided for @cshName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get cshName;

  /// No description provided for @cshNothingToPrint.
  ///
  /// In en, this message translates to:
  /// **'Nothing to print'**
  String get cshNothingToPrint;

  /// No description provided for @cshNothingToPrintBody.
  ///
  /// In en, this message translates to:
  /// **'Open a contact sheet from a selection (its More menu), from the results, or from a folder\'s menu.'**
  String get cshNothingToPrintBody;

  /// No description provided for @cshOnlyFirst.
  ///
  /// In en, this message translates to:
  /// **'Only the first {n} items are on the sheet.'**
  String cshOnlyFirst(int n);

  /// No description provided for @cshPaper.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get cshPaper;

  /// No description provided for @cshPerRow.
  ///
  /// In en, this message translates to:
  /// **'{n} per row'**
  String cshPerRow(int n);

  /// No description provided for @cshPrint.
  ///
  /// In en, this message translates to:
  /// **'Print or save as PDF'**
  String get cshPrint;

  /// No description provided for @cshRating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get cshRating;

  /// No description provided for @cshReadingTags.
  ///
  /// In en, this message translates to:
  /// **'Reading tags…'**
  String get cshReadingTags;

  /// No description provided for @cshSelection.
  ///
  /// In en, this message translates to:
  /// **'Selection'**
  String get cshSelection;

  /// No description provided for @cshShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get cshShow;

  /// No description provided for @cshTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get cshTags;

  /// No description provided for @cshTitle.
  ///
  /// In en, this message translates to:
  /// **'Contact sheet'**
  String get cshTitle;

  /// No description provided for @dupAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get dupAdded;

  /// No description provided for @dupAlmostIdentical.
  ///
  /// In en, this message translates to:
  /// **'Almost identical'**
  String get dupAlmostIdentical;

  /// No description provided for @dupChecked.
  ///
  /// In en, this message translates to:
  /// **'Checked {n} files.'**
  String dupChecked(int n);

  /// No description provided for @dupChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get dupChoose;

  /// No description provided for @dupChooseKeep.
  ///
  /// In en, this message translates to:
  /// **'Choose the one to keep.'**
  String get dupChooseKeep;

  /// No description provided for @dupCollection.
  ///
  /// In en, this message translates to:
  /// **'Collection'**
  String get dupCollection;

  /// No description provided for @dupCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare'**
  String get dupCompare;

  /// No description provided for @dupComparing.
  ///
  /// In en, this message translates to:
  /// **'Comparing {done} of {total}…'**
  String dupComparing(int done, int total);

  /// No description provided for @dupCopiesAlike.
  ///
  /// In en, this message translates to:
  /// **'{n} copies · {p}% alike'**
  String dupCopiesAlike(int n, int p);

  /// No description provided for @dupCouldNotMove.
  ///
  /// In en, this message translates to:
  /// **'Could not move them to the recycle bin'**
  String get dupCouldNotMove;

  /// No description provided for @dupDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get dupDuration;

  /// No description provided for @dupFailed.
  ///
  /// In en, this message translates to:
  /// **'{n} could not be checked.'**
  String dupFailed(int n);

  /// No description provided for @dupFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get dupFile;

  /// No description provided for @dupFind.
  ///
  /// In en, this message translates to:
  /// **'Find duplicates'**
  String get dupFind;

  /// No description provided for @dupFindIn.
  ///
  /// In en, this message translates to:
  /// **'Find duplicates in'**
  String get dupFindIn;

  /// No description provided for @dupFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get dupFolder;

  /// No description provided for @dupGroups.
  ///
  /// In en, this message translates to:
  /// **'Groups of duplicates'**
  String get dupGroups;

  /// No description provided for @dupGroupsSoFar.
  ///
  /// In en, this message translates to:
  /// **'{n} groups so far'**
  String dupGroupsSoFar(int n);

  /// No description provided for @dupHowSimilar.
  ///
  /// In en, this message translates to:
  /// **'How similar'**
  String get dupHowSimilar;

  /// No description provided for @dupIntroBoth.
  ///
  /// In en, this message translates to:
  /// **'Video and audio are compared by their fingerprints, photos by how they look. Choose a folder, or scan the newest {n} files of the library.'**
  String dupIntroBoth(int n);

  /// No description provided for @dupIntroFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Video and audio are compared by their fingerprints (photos can\'t be compared on this server). Choose a folder, or scan the newest {n} files.'**
  String dupIntroFingerprint(int n);

  /// No description provided for @dupIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'Find files that look the same'**
  String get dupIntroTitle;

  /// No description provided for @dupIntroVisual.
  ///
  /// In en, this message translates to:
  /// **'Photos are compared by how they look (video can\'t be compared on this server). Choose a folder, or scan the newest {n} files.'**
  String dupIntroVisual(int n);

  /// No description provided for @dupKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get dupKeep;

  /// No description provided for @dupKeepBinOther.
  ///
  /// In en, this message translates to:
  /// **'Keep the chosen one, bin the other'**
  String get dupKeepBinOther;

  /// No description provided for @dupKeepBinOthers.
  ///
  /// In en, this message translates to:
  /// **'Keep the chosen one, bin {n} others'**
  String dupKeepBinOthers(int n);

  /// No description provided for @dupKeepStays.
  ///
  /// In en, this message translates to:
  /// **'“{keep}” stays. You can restore the others from the recycle bin.'**
  String dupKeepStays(String keep);

  /// No description provided for @dupListing.
  ///
  /// In en, this message translates to:
  /// **'Listing files…'**
  String get dupListing;

  /// No description provided for @dupLookIn.
  ///
  /// In en, this message translates to:
  /// **'Look in'**
  String get dupLookIn;

  /// No description provided for @dupLookInWholeLibrary.
  ///
  /// In en, this message translates to:
  /// **'Look in the whole library'**
  String get dupLookInWholeLibrary;

  /// No description provided for @dupLookTheSame.
  ///
  /// In en, this message translates to:
  /// **'{n} files look the same'**
  String dupLookTheSame(int n);

  /// No description provided for @dupLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for look-alikes…'**
  String get dupLooking;

  /// No description provided for @dupLookingBody.
  ///
  /// In en, this message translates to:
  /// **'Groups appear here as they are found.'**
  String get dupLookingBody;

  /// No description provided for @dupMarkedNot.
  ///
  /// In en, this message translates to:
  /// **'Marked as not duplicates'**
  String get dupMarkedNot;

  /// No description provided for @dupMarkedNotBody.
  ///
  /// In en, this message translates to:
  /// **'They will not be suggested again on this device.'**
  String get dupMarkedNotBody;

  /// No description provided for @dupMoveMany.
  ///
  /// In en, this message translates to:
  /// **'Move {n} copies to the recycle bin?'**
  String dupMoveMany(int n);

  /// No description provided for @dupMoveOne.
  ///
  /// In en, this message translates to:
  /// **'Move “{name}” to the recycle bin?'**
  String dupMoveOne(String name);

  /// No description provided for @dupMoveToBin.
  ///
  /// In en, this message translates to:
  /// **'Move to recycle bin'**
  String get dupMoveToBin;

  /// No description provided for @dupMovedMany.
  ///
  /// In en, this message translates to:
  /// **'Moved {n} copies to the recycle bin'**
  String dupMovedMany(int n);

  /// No description provided for @dupMovedOne.
  ///
  /// In en, this message translates to:
  /// **'Moved “{name}” to the recycle bin'**
  String dupMovedOne(String name);

  /// No description provided for @dupNoneFound.
  ///
  /// In en, this message translates to:
  /// **'No duplicates found'**
  String get dupNoneFound;

  /// No description provided for @dupNoneFoundBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing in this scan is {level} to another file. Try a looser setting or another folder.'**
  String dupNoneFoundBody(String level);

  /// No description provided for @dupNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Duplicate search is not available'**
  String get dupNotAvailable;

  /// No description provided for @dupNotAvailableBody.
  ///
  /// In en, this message translates to:
  /// **'This server compares neither fingerprints nor pictures, so look-alike files cannot be found.'**
  String get dupNotAvailableBody;

  /// No description provided for @dupNotDuplicates.
  ///
  /// In en, this message translates to:
  /// **'Not duplicates'**
  String get dupNotDuplicates;

  /// No description provided for @dupOnlyNewest.
  ///
  /// In en, this message translates to:
  /// **'Only the newest {n} of {all} were included.'**
  String dupOnlyNewest(String all, int n);

  /// No description provided for @dupOpen.
  ///
  /// In en, this message translates to:
  /// **'Open {name}'**
  String dupOpen(String name);

  /// No description provided for @dupPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get dupPhotos;

  /// No description provided for @dupScanAgain.
  ///
  /// In en, this message translates to:
  /// **'Scan again'**
  String get dupScanAgain;

  /// No description provided for @dupScanStopped.
  ///
  /// In en, this message translates to:
  /// **'The scan stopped'**
  String get dupScanStopped;

  /// No description provided for @dupSimilar.
  ///
  /// In en, this message translates to:
  /// **'Similar'**
  String get dupSimilar;

  /// No description provided for @dupSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get dupSize;

  /// No description provided for @dupSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get dupSkip;

  /// No description provided for @dupSkipped.
  ///
  /// In en, this message translates to:
  /// **'{n} could not be compared (documents, or no fingerprint yet).'**
  String dupSkipped(int n);

  /// No description provided for @dupStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get dupStop;

  /// No description provided for @dupStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped.'**
  String get dupStopped;

  /// No description provided for @dupSuggested.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get dupSuggested;

  /// No description provided for @dupSuggestedWhy.
  ///
  /// In en, this message translates to:
  /// **'Suggested: the largest and earliest copy'**
  String get dupSuggestedWhy;

  /// No description provided for @dupVerySimilar.
  ///
  /// In en, this message translates to:
  /// **'Very similar'**
  String get dupVerySimilar;

  /// No description provided for @dupVideoAudio.
  ///
  /// In en, this message translates to:
  /// **'Video & audio'**
  String get dupVideoAudio;

  /// No description provided for @dupWholeLibrary.
  ///
  /// In en, this message translates to:
  /// **'The whole library'**
  String get dupWholeLibrary;

  /// No description provided for @iedAsNewIn.
  ///
  /// In en, this message translates to:
  /// **'As a new picture in “{folder}”'**
  String iedAsNewIn(String folder);

  /// No description provided for @iedBlackWhite.
  ///
  /// In en, this message translates to:
  /// **'Black and white'**
  String get iedBlackWhite;

  /// No description provided for @iedBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get iedBrightness;

  /// No description provided for @iedCannotAdd.
  ///
  /// In en, this message translates to:
  /// **'You cannot add files to this folder.'**
  String get iedCannotAdd;

  /// No description provided for @iedContrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get iedContrast;

  /// No description provided for @iedCopyInfo.
  ///
  /// In en, this message translates to:
  /// **'Copy tags and metadata'**
  String get iedCopyInfo;

  /// No description provided for @iedCouldNotOpen.
  ///
  /// In en, this message translates to:
  /// **'The original file could not be opened here: {why}'**
  String iedCouldNotOpen(String why);

  /// No description provided for @iedCouldNotSave.
  ///
  /// In en, this message translates to:
  /// **'Could not save the edited picture'**
  String get iedCouldNotSave;

  /// No description provided for @iedCrop.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get iedCrop;

  /// No description provided for @iedCropFrame.
  ///
  /// In en, this message translates to:
  /// **'Crop frame'**
  String get iedCropFrame;

  /// No description provided for @iedCropHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the frame or its corners. Arrow keys move it.'**
  String get iedCropHint;

  /// No description provided for @iedCropValue.
  ///
  /// In en, this message translates to:
  /// **'{w}% by {h}% of the picture'**
  String iedCropValue(int h, int w);

  /// No description provided for @iedEditPreview.
  ///
  /// In en, this message translates to:
  /// **'Edit the preview copy instead (lower resolution)'**
  String get iedEditPreview;

  /// No description provided for @iedEditedPicture.
  ///
  /// In en, this message translates to:
  /// **'Edited picture'**
  String get iedEditedPicture;

  /// No description provided for @iedFlip.
  ///
  /// In en, this message translates to:
  /// **'Flip'**
  String get iedFlip;

  /// No description provided for @iedFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get iedFree;

  /// No description provided for @iedHoldToCompare.
  ///
  /// In en, this message translates to:
  /// **'Hold to compare'**
  String get iedHoldToCompare;

  /// No description provided for @iedHoldToCompareHint.
  ///
  /// In en, this message translates to:
  /// **'Hold to see the original (or hold \\)'**
  String get iedHoldToCompareHint;

  /// No description provided for @iedInCollection.
  ///
  /// In en, this message translates to:
  /// **'In this picture\'s collection'**
  String get iedInCollection;

  /// No description provided for @iedInfoCopied.
  ///
  /// In en, this message translates to:
  /// **'Tags and metadata copied to “{name}”'**
  String iedInfoCopied(String name);

  /// No description provided for @iedInfoNotCopied.
  ///
  /// In en, this message translates to:
  /// **'It did not appear in the library in time, so its tags and metadata were not copied.'**
  String get iedInfoNotCopied;

  /// No description provided for @iedKeys.
  ///
  /// In en, this message translates to:
  /// **'Keys'**
  String get iedKeys;

  /// No description provided for @iedKeysHint.
  ///
  /// In en, this message translates to:
  /// **'R / Shift+R turn · H mirror · V flip · C crop to original shape · hold \\ to compare'**
  String get iedKeysHint;

  /// No description provided for @iedLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get iedLeft;

  /// No description provided for @iedLightColour.
  ///
  /// In en, this message translates to:
  /// **'Light and colour'**
  String get iedLightColour;

  /// No description provided for @iedMirror.
  ///
  /// In en, this message translates to:
  /// **'Mirror'**
  String get iedMirror;

  /// No description provided for @iedOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get iedOriginal;

  /// No description provided for @iedOriginalStays.
  ///
  /// In en, this message translates to:
  /// **'The original stays as it is. Location data (EXIF) is not kept in the copy.'**
  String get iedOriginalStays;

  /// No description provided for @iedPreviewWarning.
  ///
  /// In en, this message translates to:
  /// **'Editing the preview copy: the saved picture has its lower resolution.'**
  String get iedPreviewWarning;

  /// No description provided for @iedReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get iedReset;

  /// No description provided for @iedRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get iedRight;

  /// No description provided for @iedRotateMirror.
  ///
  /// In en, this message translates to:
  /// **'Rotate and mirror'**
  String get iedRotateMirror;

  /// No description provided for @iedSameFolder.
  ///
  /// In en, this message translates to:
  /// **'the same folder'**
  String get iedSameFolder;

  /// No description provided for @iedSaturation.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get iedSaturation;

  /// No description provided for @iedSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get iedSave;

  /// No description provided for @iedSaveCopy.
  ///
  /// In en, this message translates to:
  /// **'Save copy'**
  String get iedSaveCopy;

  /// No description provided for @iedSaved.
  ///
  /// In en, this message translates to:
  /// **'The edited copy is saved'**
  String get iedSaved;

  /// No description provided for @iedSavedInfoFailed.
  ///
  /// In en, this message translates to:
  /// **'The edited copy is saved, but its tags and metadata could not be copied'**
  String get iedSavedInfoFailed;

  /// No description provided for @iedSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving “{name}”'**
  String iedSaving(String name);

  /// No description provided for @iedSavingCollection.
  ///
  /// In en, this message translates to:
  /// **'Added to the original\'s collection; the original is unchanged.'**
  String get iedSavingCollection;

  /// No description provided for @iedSavingCopy.
  ///
  /// In en, this message translates to:
  /// **'A new picture next to the original; the original is unchanged.'**
  String get iedSavingCopy;

  /// No description provided for @iedTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit “{name}”'**
  String iedTitle(String name);

  /// No description provided for @iedTools.
  ///
  /// In en, this message translates to:
  /// **'Edit tools'**
  String get iedTools;

  /// No description provided for @pplAClip.
  ///
  /// In en, this message translates to:
  /// **'a clip'**
  String get pplAClip;

  /// No description provided for @pplAddTo.
  ///
  /// In en, this message translates to:
  /// **'Add {n} to {name}'**
  String pplAddTo(int n, String name);

  /// No description provided for @pplAddedTo.
  ///
  /// In en, this message translates to:
  /// **'Added to {name}'**
  String pplAddedTo(String name);

  /// No description provided for @pplAllFaces.
  ///
  /// In en, this message translates to:
  /// **'All faces'**
  String get pplAllFaces;

  /// No description provided for @pplAllOn.
  ///
  /// In en, this message translates to:
  /// **'All appearances are now on {name}.'**
  String pplAllOn(String name);

  /// No description provided for @pplAnalyseMedia.
  ///
  /// In en, this message translates to:
  /// **'Analyse media'**
  String get pplAnalyseMedia;

  /// No description provided for @pplAnalyseThenRest.
  ///
  /// In en, this message translates to:
  /// **'Analyse them, then select the rest.'**
  String get pplAnalyseThenRest;

  /// No description provided for @pplAnalyseToFind.
  ///
  /// In en, this message translates to:
  /// **'Analyse media to find the people in it.'**
  String get pplAnalyseToFind;

  /// No description provided for @pplAnalysing.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Analysing 1 media} other{Analysing {count} media}}'**
  String pplAnalysing(int count);

  /// No description provided for @pplAppearanceCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 appearance} other{{count} appearances}}'**
  String pplAppearanceCount(int count);

  /// No description provided for @pplAppearances.
  ///
  /// In en, this message translates to:
  /// **'Appearances'**
  String get pplAppearances;

  /// No description provided for @pplAtMostFaces.
  ///
  /// In en, this message translates to:
  /// **'At most {n} faces at a time'**
  String pplAtMostFaces(int n);

  /// No description provided for @pplAtMostMedia.
  ///
  /// In en, this message translates to:
  /// **'At most {n} media at a time'**
  String pplAtMostMedia(int n);

  /// No description provided for @pplBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get pplBalanced;

  /// No description provided for @pplBalancedHint.
  ///
  /// In en, this message translates to:
  /// **'The recommended balance'**
  String get pplBalancedHint;

  /// No description provided for @pplClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get pplClear;

  /// No description provided for @pplCloseMatch.
  ///
  /// In en, this message translates to:
  /// **'Close match'**
  String get pplCloseMatch;

  /// No description provided for @pplConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get pplConfirmed;

  /// No description provided for @pplCouldNotAdd.
  ///
  /// In en, this message translates to:
  /// **'Could not add them'**
  String get pplCouldNotAdd;

  /// No description provided for @pplCouldNotJoin.
  ///
  /// In en, this message translates to:
  /// **'Could not join them'**
  String get pplCouldNotJoin;

  /// No description provided for @pplCouldNotRetry.
  ///
  /// In en, this message translates to:
  /// **'Could not retry'**
  String get pplCouldNotRetry;

  /// No description provided for @pplCouldNotSave.
  ///
  /// In en, this message translates to:
  /// **'Could not save'**
  String get pplCouldNotSave;

  /// No description provided for @pplCouldNotSaveName.
  ///
  /// In en, this message translates to:
  /// **'Could not save the name'**
  String get pplCouldNotSaveName;

  /// No description provided for @pplCouldNotSelect.
  ///
  /// In en, this message translates to:
  /// **'Could not select them'**
  String get pplCouldNotSelect;

  /// No description provided for @pplDropPhoto.
  ///
  /// In en, this message translates to:
  /// **'Drop a photo to find the people in it'**
  String get pplDropPhoto;

  /// No description provided for @pplDropPhotoHint.
  ///
  /// In en, this message translates to:
  /// **'Drop a JPEG, PNG or WebP photo to search with it'**
  String get pplDropPhotoHint;

  /// No description provided for @pplErrAlreadyAssigned.
  ///
  /// In en, this message translates to:
  /// **'Some of these faces are already on another person. Take them off there first (Not this person), or merge the two people.'**
  String get pplErrAlreadyAssigned;

  /// No description provided for @pplErrAlreadyCompleted.
  ///
  /// In en, this message translates to:
  /// **'This media was already analysed.'**
  String get pplErrAlreadyCompleted;

  /// No description provided for @pplErrFaceDisabled.
  ///
  /// In en, this message translates to:
  /// **'Face recognition is off for this project.'**
  String get pplErrFaceDisabled;

  /// No description provided for @pplErrJobExists.
  ///
  /// In en, this message translates to:
  /// **'This media is already being analysed.'**
  String get pplErrJobExists;

  /// No description provided for @pplErrNotFailed.
  ///
  /// In en, this message translates to:
  /// **'Only a failed analysis can be retried.'**
  String get pplErrNotFailed;

  /// No description provided for @pplErrQueryExpired.
  ///
  /// In en, this message translates to:
  /// **'This photo search expired. Upload the photo again.'**
  String get pplErrQueryExpired;

  /// No description provided for @pplErrQueryNotReady.
  ///
  /// In en, this message translates to:
  /// **'The photo is still being read. Try again in a moment.'**
  String get pplErrQueryNotReady;

  /// No description provided for @pplErrQueueUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Analysis is not available right now. Try again later.'**
  String get pplErrQueueUnavailable;

  /// No description provided for @pplErrRejectionConflict.
  ///
  /// In en, this message translates to:
  /// **'Someone said earlier that some of these faces are not this person. Assign them one by one to override that.'**
  String get pplErrRejectionConflict;

  /// No description provided for @pplEveryone.
  ///
  /// In en, this message translates to:
  /// **'Everyone'**
  String get pplEveryone;

  /// No description provided for @pplEveryoneIdentified.
  ///
  /// In en, this message translates to:
  /// **'Everyone is identified'**
  String get pplEveryoneIdentified;

  /// No description provided for @pplFaceCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 face} other{{count} faces}}'**
  String pplFaceCount(int count);

  /// No description provided for @pplFaceIn.
  ///
  /// In en, this message translates to:
  /// **'Face in {media} at {tc}'**
  String pplFaceIn(String media, String tc);

  /// No description provided for @pplFaceProgress.
  ///
  /// In en, this message translates to:
  /// **'Face analysis progress'**
  String get pplFaceProgress;

  /// No description provided for @pplFacesIn.
  ///
  /// In en, this message translates to:
  /// **'Faces in {name}'**
  String pplFacesIn(String name);

  /// No description provided for @pplFacesLikeTheirs.
  ///
  /// In en, this message translates to:
  /// **'Faces that look like them'**
  String get pplFacesLikeTheirs;

  /// No description provided for @pplFacesLikeThis.
  ///
  /// In en, this message translates to:
  /// **'Faces like this one'**
  String get pplFacesLikeThis;

  /// No description provided for @pplFacesToIdentify.
  ///
  /// In en, this message translates to:
  /// **'Faces to identify'**
  String get pplFacesToIdentify;

  /// No description provided for @pplFilterByMedia.
  ///
  /// In en, this message translates to:
  /// **'Filter by media name'**
  String get pplFilterByMedia;

  /// No description provided for @pplFindInArchive.
  ///
  /// In en, this message translates to:
  /// **'Find in archive'**
  String get pplFindInArchive;

  /// No description provided for @pplFindLookalikes.
  ///
  /// In en, this message translates to:
  /// **'Find faces that look like them'**
  String get pplFindLookalikes;

  /// No description provided for @pplFindMedia.
  ///
  /// In en, this message translates to:
  /// **'Find media by name'**
  String get pplFindMedia;

  /// No description provided for @pplFindPeople.
  ///
  /// In en, this message translates to:
  /// **'Find people'**
  String get pplFindPeople;

  /// No description provided for @pplFindPerson.
  ///
  /// In en, this message translates to:
  /// **'Find a person'**
  String get pplFindPerson;

  /// No description provided for @pplFindingFaces.
  ///
  /// In en, this message translates to:
  /// **'Finding faces… {p}%'**
  String pplFindingFaces(int p);

  /// No description provided for @pplFindingFacesFailed.
  ///
  /// In en, this message translates to:
  /// **'Finding faces did not finish.'**
  String get pplFindingFacesFailed;

  /// No description provided for @pplFirstSelected.
  ///
  /// In en, this message translates to:
  /// **'The first {n} were selected'**
  String pplFirstSelected(int n);

  /// No description provided for @pplIntro.
  ///
  /// In en, this message translates to:
  /// **'Found on screen across the archive. Name someone once and every clip with them can be found.'**
  String get pplIntro;

  /// No description provided for @pplJoin.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get pplJoin;

  /// No description provided for @pplJoined.
  ///
  /// In en, this message translates to:
  /// **'Joined'**
  String get pplJoined;

  /// No description provided for @pplLookMoreLoosely.
  ///
  /// In en, this message translates to:
  /// **'Look more loosely'**
  String get pplLookMoreLoosely;

  /// No description provided for @pplLooksLike.
  ///
  /// In en, this message translates to:
  /// **'Looks like'**
  String get pplLooksLike;

  /// No description provided for @pplLoose.
  ///
  /// In en, this message translates to:
  /// **'Loose'**
  String get pplLoose;

  /// No description provided for @pplLooseHint.
  ///
  /// In en, this message translates to:
  /// **'More matches, more mistakes'**
  String get pplLooseHint;

  /// No description provided for @pplMatching.
  ///
  /// In en, this message translates to:
  /// **'Matching'**
  String get pplMatching;

  /// No description provided for @pplMaybeAlsoThem.
  ///
  /// In en, this message translates to:
  /// **'Maybe also them'**
  String get pplMaybeAlsoThem;

  /// No description provided for @pplMedia.
  ///
  /// In en, this message translates to:
  /// **'Media'**
  String get pplMedia;

  /// No description provided for @pplMediaCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 media} other{{count} media}}'**
  String pplMediaCount(int count);

  /// No description provided for @pplMediaId.
  ///
  /// In en, this message translates to:
  /// **'Media {id}'**
  String pplMediaId(int id);

  /// No description provided for @pplMergeDescription.
  ///
  /// In en, this message translates to:
  /// **'Every appearance of {name} moves to the person you choose, who keeps their name and picture.'**
  String pplMergeDescription(String name);

  /// No description provided for @pplName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get pplName;

  /// No description provided for @pplNameShowsEverywhere.
  ///
  /// In en, this message translates to:
  /// **'The name shows everywhere this person appears.'**
  String get pplNameShowsEverywhere;

  /// No description provided for @pplNameThem.
  ///
  /// In en, this message translates to:
  /// **'Name them “{name}”'**
  String pplNameThem(String name);

  /// No description provided for @pplNamed.
  ///
  /// In en, this message translates to:
  /// **'Named {name}'**
  String pplNamed(String name);

  /// No description provided for @pplNewFacesAppear.
  ///
  /// In en, this message translates to:
  /// **'New faces appear here after media is analysed.'**
  String get pplNewFacesAppear;

  /// No description provided for @pplNewPerson.
  ///
  /// In en, this message translates to:
  /// **'New person “{name}”'**
  String pplNewPerson(String name);

  /// No description provided for @pplNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get pplNextPage;

  /// No description provided for @pplNoAppearances.
  ///
  /// In en, this message translates to:
  /// **'No appearances'**
  String get pplNoAppearances;

  /// No description provided for @pplNoFacesInMedia.
  ///
  /// In en, this message translates to:
  /// **'No faces to identify in media named “{name}”'**
  String pplNoFacesInMedia(String name);

  /// No description provided for @pplNoFacesYouCanSee.
  ///
  /// In en, this message translates to:
  /// **'This person has no faces you can see.'**
  String get pplNoFacesYouCanSee;

  /// No description provided for @pplNoMediaMatches.
  ///
  /// In en, this message translates to:
  /// **'No media matches “{q}”'**
  String pplNoMediaMatches(String q);

  /// No description provided for @pplNoMediaToAnalyse.
  ///
  /// In en, this message translates to:
  /// **'No media to analyse'**
  String get pplNoMediaToAnalyse;

  /// No description provided for @pplNoOtherFaces.
  ///
  /// In en, this message translates to:
  /// **'No other faces like theirs'**
  String get pplNoOtherFaces;

  /// No description provided for @pplNobodyMatches.
  ///
  /// In en, this message translates to:
  /// **'Nobody matches “{q}”'**
  String pplNobodyMatches(String q);

  /// No description provided for @pplNobodyMatchesPlain.
  ///
  /// In en, this message translates to:
  /// **'Nobody matches'**
  String get pplNobodyMatchesPlain;

  /// No description provided for @pplNobodyYet.
  ///
  /// In en, this message translates to:
  /// **'Nobody found yet'**
  String get pplNobodyYet;

  /// No description provided for @pplNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Face recognition is not available in this project'**
  String get pplNotAvailable;

  /// No description provided for @pplNotAvailableBody.
  ///
  /// In en, this message translates to:
  /// **'Ask your administrator to turn it on. Once it is, people found in your media appear here.'**
  String get pplNotAvailableBody;

  /// No description provided for @pplNotNamedYet.
  ///
  /// In en, this message translates to:
  /// **'Not named yet'**
  String get pplNotNamedYet;

  /// No description provided for @pplNotThem.
  ///
  /// In en, this message translates to:
  /// **'Not them'**
  String get pplNotThem;

  /// No description provided for @pplNothingAnalysed.
  ///
  /// In en, this message translates to:
  /// **'Nothing analysed yet.'**
  String get pplNothingAnalysed;

  /// No description provided for @pplNothingStarted.
  ///
  /// In en, this message translates to:
  /// **'Nothing was started'**
  String get pplNothingStarted;

  /// No description provided for @pplOpenName.
  ///
  /// In en, this message translates to:
  /// **'Open {name}'**
  String pplOpenName(String name);

  /// No description provided for @pplPeopleCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person} other{{count} people}}'**
  String pplPeopleCount(int count);

  /// No description provided for @pplPickTheOnes.
  ///
  /// In en, this message translates to:
  /// **'Pick the ones that are them. Faces already on another person need “Not this person” there first.'**
  String get pplPickTheOnes;

  /// No description provided for @pplPickThenSay.
  ///
  /// In en, this message translates to:
  /// **'Pick the faces of one person, then say who it is.'**
  String get pplPickThenSay;

  /// No description provided for @pplPictureChanged.
  ///
  /// In en, this message translates to:
  /// **'Picture changed'**
  String get pplPictureChanged;

  /// No description provided for @pplPlayFromHere.
  ///
  /// In en, this message translates to:
  /// **'Play from here'**
  String get pplPlayFromHere;

  /// No description provided for @pplPossibleMatch.
  ///
  /// In en, this message translates to:
  /// **'Possible match'**
  String get pplPossibleMatch;

  /// No description provided for @pplPreviousPage.
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get pplPreviousPage;

  /// No description provided for @pplProgressBelow.
  ///
  /// In en, this message translates to:
  /// **'Progress shows below.'**
  String get pplProgressBelow;

  /// No description provided for @pplRecentAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Recent analysis'**
  String get pplRecentAnalysis;

  /// No description provided for @pplRemovedFrom.
  ///
  /// In en, this message translates to:
  /// **'Removed from {name}'**
  String pplRemovedFrom(String name);

  /// No description provided for @pplRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get pplRename;

  /// No description provided for @pplRenameMessage.
  ///
  /// In en, this message translates to:
  /// **'The name shows everywhere this person appears. Two people with the same name stay two people: use “Same person as” to join them.'**
  String get pplRenameMessage;

  /// No description provided for @pplRenamePerson.
  ///
  /// In en, this message translates to:
  /// **'Rename person'**
  String get pplRenamePerson;

  /// No description provided for @pplSameName.
  ///
  /// In en, this message translates to:
  /// **'another file, same name'**
  String get pplSameName;

  /// No description provided for @pplSameNameHint.
  ///
  /// In en, this message translates to:
  /// **'Another file has the same name'**
  String get pplSameNameHint;

  /// No description provided for @pplSamePersonAs.
  ///
  /// In en, this message translates to:
  /// **'Same person as'**
  String get pplSamePersonAs;

  /// No description provided for @pplSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get pplSave;

  /// No description provided for @pplSaveName.
  ///
  /// In en, this message translates to:
  /// **'Save name'**
  String get pplSaveName;

  /// No description provided for @pplSearchWithPhoto.
  ///
  /// In en, this message translates to:
  /// **'Search with a photo'**
  String get pplSearchWithPhoto;

  /// No description provided for @pplSearchWithPhotoHint.
  ///
  /// In en, this message translates to:
  /// **'Find every clip with the people in a photo'**
  String get pplSearchWithPhotoHint;

  /// No description provided for @pplSelectAllFromMedia.
  ///
  /// In en, this message translates to:
  /// **'Select all from this media'**
  String get pplSelectAllFromMedia;

  /// No description provided for @pplSelectAllNotAnalysed.
  ///
  /// In en, this message translates to:
  /// **'Select all not analysed'**
  String get pplSelectAllNotAnalysed;

  /// No description provided for @pplSelectAllNotAnalysedHere.
  ///
  /// In en, this message translates to:
  /// **'Select all not analysed in these results'**
  String get pplSelectAllNotAnalysedHere;

  /// No description provided for @pplSelectAllShown.
  ///
  /// In en, this message translates to:
  /// **'Select all shown'**
  String get pplSelectAllShown;

  /// No description provided for @pplSelectFacesFirst.
  ///
  /// In en, this message translates to:
  /// **'Select faces first'**
  String get pplSelectFacesFirst;

  /// No description provided for @pplSelectName.
  ///
  /// In en, this message translates to:
  /// **'Select {name}'**
  String pplSelectName(String name);

  /// No description provided for @pplSelected.
  ///
  /// In en, this message translates to:
  /// **'{n} selected'**
  String pplSelected(int n);

  /// No description provided for @pplShowSimilar.
  ///
  /// In en, this message translates to:
  /// **'Show similar'**
  String get pplShowSimilar;

  /// No description provided for @pplShownEverywhere.
  ///
  /// In en, this message translates to:
  /// **'Shown everywhere they appear.'**
  String get pplShownEverywhere;

  /// No description provided for @pplStateDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get pplStateDone;

  /// No description provided for @pplStateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pplStateFailed;

  /// No description provided for @pplStateNone.
  ///
  /// In en, this message translates to:
  /// **'Not analysed'**
  String get pplStateNone;

  /// No description provided for @pplStateRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get pplStateRunning;

  /// No description provided for @pplStateWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get pplStateWaiting;

  /// No description provided for @pplStrict.
  ///
  /// In en, this message translates to:
  /// **'Strict'**
  String get pplStrict;

  /// No description provided for @pplStrictHint.
  ///
  /// In en, this message translates to:
  /// **'Fewer, surer matches'**
  String get pplStrictHint;

  /// No description provided for @pplTheMostAtOnce.
  ///
  /// In en, this message translates to:
  /// **'the most at once'**
  String get pplTheMostAtOnce;

  /// No description provided for @pplTheseFacesAre.
  ///
  /// In en, this message translates to:
  /// **'These faces are {name}'**
  String pplTheseFacesAre(String name);

  /// No description provided for @pplToIdentify.
  ///
  /// In en, this message translates to:
  /// **'To identify'**
  String get pplToIdentify;

  /// No description provided for @pplTryAnotherName.
  ///
  /// In en, this message translates to:
  /// **'Try another name, or clear the filter.'**
  String get pplTryAnotherName;

  /// No description provided for @pplTryPartOfName.
  ///
  /// In en, this message translates to:
  /// **'Try part of the name.'**
  String get pplTryPartOfName;

  /// No description provided for @pplTryingAgain.
  ///
  /// In en, this message translates to:
  /// **'Trying again'**
  String get pplTryingAgain;

  /// No description provided for @pplUnknownPerson.
  ///
  /// In en, this message translates to:
  /// **'Unknown person'**
  String get pplUnknownPerson;

  /// No description provided for @pplUntitledMedia.
  ///
  /// In en, this message translates to:
  /// **'Untitled media'**
  String get pplUntitledMedia;

  /// No description provided for @pplUseAsPicture.
  ///
  /// In en, this message translates to:
  /// **'Use as picture'**
  String get pplUseAsPicture;

  /// No description provided for @pplVideoCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 video} other{{count} videos}}'**
  String pplVideoCount(int count);

  /// No description provided for @pplViews.
  ///
  /// In en, this message translates to:
  /// **'People views'**
  String get pplViews;

  /// No description provided for @pplWaitingToFindFaces.
  ///
  /// In en, this message translates to:
  /// **'Waiting to find faces…'**
  String get pplWaitingToFindFaces;

  /// No description provided for @pplWhatFacesToIdentify.
  ///
  /// In en, this message translates to:
  /// **'the faces to identify'**
  String get pplWhatFacesToIdentify;

  /// No description provided for @pplWhatJobs.
  ///
  /// In en, this message translates to:
  /// **'the analysis jobs'**
  String get pplWhatJobs;

  /// No description provided for @pplWhatLookalikes.
  ///
  /// In en, this message translates to:
  /// **'faces like theirs'**
  String get pplWhatLookalikes;

  /// No description provided for @pplWhatMedia.
  ///
  /// In en, this message translates to:
  /// **'the media'**
  String get pplWhatMedia;

  /// No description provided for @pplWhatPeople.
  ///
  /// In en, this message translates to:
  /// **'the people'**
  String get pplWhatPeople;

  /// No description provided for @pplWhatThisPerson.
  ///
  /// In en, this message translates to:
  /// **'this person'**
  String get pplWhatThisPerson;

  /// No description provided for @pplWhoIsThis.
  ///
  /// In en, this message translates to:
  /// **'Who is this?'**
  String get pplWhoIsThis;

  /// No description provided for @pplYesThisIsThem.
  ///
  /// In en, this message translates to:
  /// **'Yes, this is them'**
  String get pplYesThisIsThem;

  /// No description provided for @tmlAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get tmlAll;

  /// No description provided for @tmlAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get tmlAudio;

  /// No description provided for @tmlBackToToday.
  ///
  /// In en, this message translates to:
  /// **'Back to today'**
  String get tmlBackToToday;

  /// No description provided for @tmlByDateAdded.
  ///
  /// In en, this message translates to:
  /// **'By date added'**
  String get tmlByDateAdded;

  /// No description provided for @tmlByDateAddedHint.
  ///
  /// In en, this message translates to:
  /// **'Files are placed on the day they were added to the library.'**
  String get tmlByDateAddedHint;

  /// No description provided for @tmlDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get tmlDays;

  /// No description provided for @tmlDaysHint.
  ///
  /// In en, this message translates to:
  /// **'A heading for every day'**
  String get tmlDaysHint;

  /// No description provided for @tmlDocuments.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get tmlDocuments;

  /// No description provided for @tmlFromMonthBack.
  ///
  /// In en, this message translates to:
  /// **'From {month} back'**
  String tmlFromMonthBack(String month);

  /// No description provided for @tmlImages.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get tmlImages;

  /// No description provided for @tmlInFolder.
  ///
  /// In en, this message translates to:
  /// **'In {folder}'**
  String tmlInFolder(String folder);

  /// No description provided for @tmlItems.
  ///
  /// In en, this message translates to:
  /// **'{num} items'**
  String tmlItems(String num);

  /// No description provided for @tmlJumpToDate.
  ///
  /// In en, this message translates to:
  /// **'Jump to a date'**
  String get tmlJumpToDate;

  /// No description provided for @tmlMediaType.
  ///
  /// In en, this message translates to:
  /// **'Media type'**
  String get tmlMediaType;

  /// No description provided for @tmlMonthItems.
  ///
  /// In en, this message translates to:
  /// **'{month} · {num} items'**
  String tmlMonthItems(String month, String num);

  /// No description provided for @tmlMonths.
  ///
  /// In en, this message translates to:
  /// **'Months'**
  String get tmlMonths;

  /// No description provided for @tmlMonthsHint.
  ///
  /// In en, this message translates to:
  /// **'A heading for every month'**
  String get tmlMonthsHint;

  /// No description provided for @tmlNewestFirst.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get tmlNewestFirst;

  /// No description provided for @tmlNoDate.
  ///
  /// In en, this message translates to:
  /// **'No date'**
  String get tmlNoDate;

  /// No description provided for @tmlNothingBefore.
  ///
  /// In en, this message translates to:
  /// **'Nothing was added in or before {month}.'**
  String tmlNothingBefore(String month);

  /// No description provided for @tmlNothingYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get tmlNothingYet;

  /// No description provided for @tmlNothingYetBody.
  ///
  /// In en, this message translates to:
  /// **'Files appear here on the day they are added to the library.'**
  String get tmlNothingYetBody;

  /// No description provided for @tmlOneItem.
  ///
  /// In en, this message translates to:
  /// **'1 item'**
  String get tmlOneItem;

  /// No description provided for @tmlToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get tmlToday;

  /// No description provided for @tmlVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get tmlVideo;

  /// No description provided for @tmlWhat.
  ///
  /// In en, this message translates to:
  /// **'the timeline'**
  String get tmlWhat;

  /// No description provided for @tmlWholeLibrary.
  ///
  /// In en, this message translates to:
  /// **'Show the whole library'**
  String get tmlWholeLibrary;

  /// No description provided for @tmlYearItems.
  ///
  /// In en, this message translates to:
  /// **'{year} · {num} items'**
  String tmlYearItems(String num, String year);

  /// No description provided for @tmlYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get tmlYesterday;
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
