// GENERATED CODE - DO NOT MODIFY BY HAND

import 'dart:ui' as ui;
import 'monitor_strings_en.dart';
import 'monitor_strings_vi.dart';

/// Represents a localization key that can be translated.
class MonitorLocaleKey {
  final String key;
  const MonitorLocaleKey(this.key);

  /// Translates the key to the current system locale.
  String get tr => MonitorStrings.get(key);

  /// Translates the key and replaces parameter placeholders.
  String trWith(Map<String, dynamic> params) {
    String val = tr;
    // Keys declared with `hasOne` get a singular variant `<key>One`.
    if (params['count'] == 1) {
      final oneVal = MonitorStrings.get('${key}One');
      if (oneVal.isNotEmpty) val = oneVal;
    }
    params.forEach((placeholder, value) {
      val = val.replaceAll('{$placeholder}', '$value');
    });
    return val;
  }
}

/// Dispatches localized strings based on system locale using key-value Maps.
class MonitorStrings {
  /// The active translation dictionary resolved once at class load.
  static Map<String, String> _currentMap = _resolveTranslations();

  /// Chỉ dùng trong test: ép ngôn ngữ (`'vi'` / `'en'`); `null` = theo máy.
  static void debugOverrideLanguage(String? lang) {
    _currentMap = lang == null
        ? _resolveTranslations()
        : (lang == 'vi' ? viTranslations : enTranslations);
  }

  static Map<String, String> _resolveTranslations() {
    try {
      final String lang = ui.PlatformDispatcher.instance.locale.languageCode;
      if (lang == 'vi') {
        return viTranslations;
      }
    } catch (_) {}
    return enTranslations;
  }

  /// Helper to fetch a key safely.
  static String get(String key) => _currentMap[key] ?? '';
}

/// Constants representing localized keys for easy type-safe access.
class LocaleKeys {
  static const tabTimeline = MonitorLocaleKey('tabTimeline');
  static const tabRequest = MonitorLocaleKey('tabRequest');
  static const tabResponse = MonitorLocaleKey('tabResponse');
  static const tabHeaders = MonitorLocaleKey('tabHeaders');
  static const initLabel = MonitorLocaleKey('initLabel');
  static const actionLabel = MonitorLocaleKey('actionLabel');
  static const screensTitle = MonitorLocaleKey('screensTitle');
  static const allScreens = MonitorLocaleKey('allScreens');
  static const unknownScreen = MonitorLocaleKey('unknownScreen');
  static const samples = MonitorLocaleKey('samples');
  static const fpsHistory = MonitorLocaleKey('fpsHistory');
  static const ramHistory = MonitorLocaleKey('ramHistory');
  static const noApiCalls = MonitorLocaleKey('noApiCalls');
  static const onThisScreen = MonitorLocaleKey('onThisScreen');
  static const noErrors = MonitorLocaleKey('noErrors');
  static const caughtYet = MonitorLocaleKey('caughtYet');
  static const filterAll = MonitorLocaleKey('filterAll');
  static const filterSlow = MonitorLocaleKey('filterSlow');
  static const filterError = MonitorLocaleKey('filterError');
  static const searchPlaceholder = MonitorLocaleKey('searchPlaceholder');
  static const searchResponsePlaceholder = MonitorLocaleKey(
    'searchResponsePlaceholder',
  );
  static const previousMatch = MonitorLocaleKey('previousMatch');
  static const nextMatch = MonitorLocaleKey('nextMatch');
  static const found = MonitorLocaleKey('found');
  static const errorCopied = MonitorLocaleKey('errorCopied');
  static const goBack = MonitorLocaleKey('goBack');
  static const noRouteEvents = MonitorLocaleKey('noRouteEvents');
  static const navigateAround = MonitorLocaleKey('navigateAround');
  static const liveNavigationStack = MonitorLocaleKey('liveNavigationStack');
  static const current = MonitorLocaleKey('current');
  static const step = MonitorLocaleKey('step');
  static const errorsCount = MonitorLocaleKey('errorsCount');
  static const overlayHoldToOpen = MonitorLocaleKey('overlayHoldToOpen');
  static const overlayCollapse = MonitorLocaleKey('overlayCollapse');
  static const overlayGrid = MonitorLocaleKey('overlayGrid');
  static const overlayDash = MonitorLocaleKey('overlayDash');
  static const overlayReset = MonitorLocaleKey('overlayReset');
  static const overlayHide = MonitorLocaleKey('overlayHide');
  static const overlayFpsLabel = MonitorLocaleKey('overlayFpsLabel');
  static const overlayApiLabel = MonitorLocaleKey('overlayApiLabel');
  static const overlayMemLabel = MonitorLocaleKey('overlayMemLabel');
  static const overlayNetLabel = MonitorLocaleKey('overlayNetLabel');
  static const overlayJankLabel = MonitorLocaleKey('overlayJankLabel');
  static const overlayBigJankLabel = MonitorLocaleKey('overlayBigJankLabel');
  static const overlayDropLabel = MonitorLocaleKey('overlayDropLabel');
  static const overlayStutterLabel = MonitorLocaleKey('overlayStutterLabel');
  static const overlayIdleLabel = MonitorLocaleKey('overlayIdleLabel');
  static const overlayApiErr = MonitorLocaleKey('overlayApiErr');
  static const overlayApiSlow = MonitorLocaleKey('overlayApiSlow');
  static const overlayApiCalls = MonitorLocaleKey('overlayApiCalls');
  static const overlayRamLabel = MonitorLocaleKey('overlayRamLabel');
  static const overlayRomLabel = MonitorLocaleKey('overlayRomLabel');
  static const overlayFreeLabel = MonitorLocaleKey('overlayFreeLabel');
  static const logsForScreen = MonitorLocaleKey('logsForScreen');
  static const diffRequestsLabel = MonitorLocaleKey('diffRequestsLabel');
  static const mapNoApiRequests = MonitorLocaleKey('mapNoApiRequests');
  static const mapNoMatchingApi = MonitorLocaleKey('mapNoMatchingApi');
  static const mapNoFlutterErrors = MonitorLocaleKey('mapNoFlutterErrors');
  static const mapSubject = MonitorLocaleKey('mapSubject');
  static const mapBack = MonitorLocaleKey('mapBack');
  static const mapSwitchGrid = MonitorLocaleKey('mapSwitchGrid');
  static const mapSwitchStream = MonitorLocaleKey('mapSwitchStream');
  static const mapSwitchCircular = MonitorLocaleKey('mapSwitchCircular');
  static const mapSwitchTree = MonitorLocaleKey('mapSwitchTree');
  static const mapRecenterCamera = MonitorLocaleKey('mapRecenterCamera');
  static const mapSearchScreen = MonitorLocaleKey('mapSearchScreen');
  static const mapExportWeb = MonitorLocaleKey('mapExportWeb');
  static const mapHideGrid = MonitorLocaleKey('mapHideGrid');
  static const mapShowGrid = MonitorLocaleKey('mapShowGrid');
  static const mapResetLayoutZoom = MonitorLocaleKey('mapResetLayoutZoom');
  static const mapExitFullScreen = MonitorLocaleKey('mapExitFullScreen');
  static const mapFullScreen = MonitorLocaleKey('mapFullScreen');
  static const mapZoomOut = MonitorLocaleKey('mapZoomOut');
  static const mapZoomIn = MonitorLocaleKey('mapZoomIn');
  static const mapSearchTitle = MonitorLocaleKey('mapSearchTitle');
  static const mapSearchHint = MonitorLocaleKey('mapSearchHint');
  static const mapSearchNotFound = MonitorLocaleKey('mapSearchNotFound');
  static const mapApisCount = MonitorLocaleKey('mapApisCount');
  static const mapVisitsCount = MonitorLocaleKey('mapVisitsCount');
  static const mapRequestsCount = MonitorLocaleKey('mapRequestsCount');
  static const tabStats = MonitorLocaleKey('tabStats');
  static const statsTopScreens = MonitorLocaleKey('statsTopScreens');
  static const statsTopApis = MonitorLocaleKey('statsTopApis');
  static const statsTopErrors = MonitorLocaleKey('statsTopErrors');
  static const statsTopSlow = MonitorLocaleKey('statsTopSlow');
  static const statsNoData = MonitorLocaleKey('statsNoData');
  static const statsVisits = MonitorLocaleKey('statsVisits');
  static const statsCalls = MonitorLocaleKey('statsCalls');
  static const statsErrors = MonitorLocaleKey('statsErrors');
  static const statsApiTraffic = MonitorLocaleKey('statsApiTraffic');
  static const statsErrorDistribution = MonitorLocaleKey(
    'statsErrorDistribution',
  );
  static const resetConfirmTitle = MonitorLocaleKey('resetConfirmTitle');
  static const resetConfirmMessage = MonitorLocaleKey('resetConfirmMessage');
  static const resetFlowConfirmMessage = MonitorLocaleKey(
    'resetFlowConfirmMessage',
  );
  static const resetErrorsConfirmMessage = MonitorLocaleKey(
    'resetErrorsConfirmMessage',
  );
  static const resetStatsConfirmMessage = MonitorLocaleKey(
    'resetStatsConfirmMessage',
  );
  static const resetLayoutConfirmMessage = MonitorLocaleKey(
    'resetLayoutConfirmMessage',
  );
  static const confirm = MonitorLocaleKey('confirm');
  static const cancel = MonitorLocaleKey('cancel');
  static const collapse = MonitorLocaleKey('collapse');
  static const sheetAvgDuration = MonitorLocaleKey('sheetAvgDuration');
  static const apiCountSlow = MonitorLocaleKey('apiCountSlow');
  static const sheetApiErrorCount = MonitorLocaleKey('sheetApiErrorCount');
  static const sheetFlutterErrorCount = MonitorLocaleKey(
    'sheetFlutterErrorCount',
  );
  static const sheetScreenLogsTitle = MonitorLocaleKey('sheetScreenLogsTitle');
  static const sheetNoApiOnScreen = MonitorLocaleKey('sheetNoApiOnScreen');
  static const sheetNoApiMatch = MonitorLocaleKey('sheetNoApiMatch');
  static const sheetNoErrorsOnScreen = MonitorLocaleKey(
    'sheetNoErrorsOnScreen',
  );
  static const sheetSearchHint = MonitorLocaleKey('sheetSearchHint');
  static const dashboardLoadTime = MonitorLocaleKey('dashboardLoadTime');
  static const dashboardPerformance = MonitorLocaleKey('dashboardPerformance');
  static const dashboardOldestFirst = MonitorLocaleKey('dashboardOldestFirst');
  static const dashboardNewestFirst = MonitorLocaleKey('dashboardNewestFirst');
  static const close = MonitorLocaleKey('close');
  static const mapScreenMapTitle = MonitorLocaleKey('mapScreenMapTitle');
  static const dashboardToggleTheme = MonitorLocaleKey('dashboardToggleTheme');
  static const dashboardClearData = MonitorLocaleKey('dashboardClearData');
  static const apiCountErrors = MonitorLocaleKey('apiCountErrors');
  static const mapRouteTypeDialog = MonitorLocaleKey('mapRouteTypeDialog');
  static const mapRouteTypePage = MonitorLocaleKey('mapRouteTypePage');
  static const mapNoApiCalls = MonitorLocaleKey('mapNoApiCalls');
  static const segmentAll = MonitorLocaleKey('segmentAll');
  static const segmentSlow = MonitorLocaleKey('segmentSlow');
  static const segmentErrors = MonitorLocaleKey('segmentErrors');
  static const chartNoFpsData = MonitorLocaleKey('chartNoFpsData');
  static const chartNoRamData = MonitorLocaleKey('chartNoRamData');
  static const chartAverageFps = MonitorLocaleKey('chartAverageFps');
  static const chartTargetHz = MonitorLocaleKey('chartTargetHz');
  static const chartSampleCount = MonitorLocaleKey('chartSampleCount');
  static const chartAverage = MonitorLocaleKey('chartAverage');
  static const chartMin = MonitorLocaleKey('chartMin');
  static const chartMax = MonitorLocaleKey('chartMax');
  static const chartAppLimit = MonitorLocaleKey('chartAppLimit');
  static const chartMacRam = MonitorLocaleKey('chartMacRam');
  static const chartDeviceRam = MonitorLocaleKey('chartDeviceRam');
  static const chartRamInUse = MonitorLocaleKey('chartRamInUse');
  static const chartUsage = MonitorLocaleKey('chartUsage');
  static const chartSamplesAgo = MonitorLocaleKey('chartSamplesAgo');
  static const chartTapToInspect = MonitorLocaleKey('chartTapToInspect');
  static const chartNow = MonitorLocaleKey('chartNow');
  static const chartSampleRange = MonitorLocaleKey('chartSampleRange');
  static const chartSampleIndex = MonitorLocaleKey('chartSampleIndex');
  static const mapPathModeCurved = MonitorLocaleKey('mapPathModeCurved');
  static const mapPathModeMetro = MonitorLocaleKey('mapPathModeMetro');
  static const mapPathModeArc = MonitorLocaleKey('mapPathModeArc');
  static const gridLegendPageMargin = MonitorLocaleKey('gridLegendPageMargin');
  static const gridLegendCardInset = MonitorLocaleKey('gridLegendCardInset');
  static const gridLegendDivider = MonitorLocaleKey('gridLegendDivider');
  static const gridLegendSafeArea = MonitorLocaleKey('gridLegendSafeArea');
  static const gridLegendGrid = MonitorLocaleKey('gridLegendGrid');
  static const gridLegendCenter = MonitorLocaleKey('gridLegendCenter');
  static const healthTitle = MonitorLocaleKey('healthTitle');
  static const healthStable = MonitorLocaleKey('healthStable');
  static const healthIssueStalls = MonitorLocaleKey('healthIssueStalls');
  static const healthIssueDuplicates = MonitorLocaleKey(
    'healthIssueDuplicates',
  );
  static const healthIssueLeaks = MonitorLocaleKey('healthIssueLeaks');
  static const healthIssueSlowStartup = MonitorLocaleKey(
    'healthIssueSlowStartup',
  );
  static const healthStartupTitle = MonitorLocaleKey('healthStartupTitle');
  static const healthStartupNotMeasured = MonitorLocaleKey(
    'healthStartupNotMeasured',
  );
  static const healthStartupDetail = MonitorLocaleKey('healthStartupDetail');
  static const healthStallsTitle = MonitorLocaleKey('healthStallsTitle');
  static const healthNone = MonitorLocaleKey('healthNone');
  static const healthTimes = MonitorLocaleKey('healthTimes');
  static const healthScreens = MonitorLocaleKey('healthScreens');
  static const healthStallsDetail = MonitorLocaleKey('healthStallsDetail');
  static const healthLongest = MonitorLocaleKey('healthLongest');
  static const healthLatestAt = MonitorLocaleKey('healthLatestAt');
  static const healthDuplicatesTitle = MonitorLocaleKey(
    'healthDuplicatesTitle',
  );
  static const healthDuplicatesDetail = MonitorLocaleKey(
    'healthDuplicatesDetail',
  );
  static const healthLeaksTitle = MonitorLocaleKey('healthLeaksTitle');
  static const healthLeaksDetail = MonitorLocaleKey('healthLeaksDetail');
  static const healthLeakGrowth = MonitorLocaleKey('healthLeakGrowth');
  static const overlayFpsIdle = MonitorLocaleKey('overlayFpsIdle');
  static const overlayFpsRange = MonitorLocaleKey('overlayFpsRange');
  static const overlayStalls = MonitorLocaleKey('overlayStalls');
  static const overlayStallsValue = MonitorLocaleKey('overlayStallsValue');
  static const overlayDuplicates = MonitorLocaleKey('overlayDuplicates');
  static const overlayStartup = MonitorLocaleKey('overlayStartup');
  static const overlayNetwork = MonitorLocaleKey('overlayNetwork');
  static const overlaySuspectedLeak = MonitorLocaleKey('overlaySuspectedLeak');
  static const overlayImages = MonitorLocaleKey('overlayImages');
  static const overlayStorage = MonitorLocaleKey('overlayStorage');
  static const storageFree = MonitorLocaleKey('storageFree');
  static const overlayGridMargins = MonitorLocaleKey('overlayGridMargins');
  static const overlayGridUnit = MonitorLocaleKey('overlayGridUnit');
  static const hwDeviceFree = MonitorLocaleKey('hwDeviceFree');
  static const hwExcludesMonitor = MonitorLocaleKey('hwExcludesMonitor');
  static const hwRamApp = MonitorLocaleKey('hwRamApp');
  static const hwRamShareOfDevice = MonitorLocaleKey('hwRamShareOfDevice');
  static const hwRamShareOfMac = MonitorLocaleKey('hwRamShareOfMac');
  static const hwRamDeviceFree = MonitorLocaleKey('hwRamDeviceFree');
  static const hwRamAppLimit = MonitorLocaleKey('hwRamAppLimit');
  static const thermalTitle = MonitorLocaleKey('thermalTitle');
  static const thermalUnknown = MonitorLocaleKey('thermalUnknown');
  static const thermalNormal = MonitorLocaleKey('thermalNormal');
  static const thermalFair = MonitorLocaleKey('thermalFair');
  static const thermalSerious = MonitorLocaleKey('thermalSerious');
  static const thermalCritical = MonitorLocaleKey('thermalCritical');
  static const thermalSimulator = MonitorLocaleKey('thermalSimulator');
  static const thermalBattery = MonitorLocaleKey('thermalBattery');
  static const thermalHottest = MonitorLocaleKey('thermalHottest');
  static const thermalThrottleNote = MonitorLocaleKey('thermalThrottleNote');
  static const thermalDetail = MonitorLocaleKey('thermalDetail');
  static const thermalFirstHot = MonitorLocaleKey('thermalFirstHot');
  static const healthIssueHot = MonitorLocaleKey('healthIssueHot');
  static const hwAppStorage = MonitorLocaleKey('hwAppStorage');
  static const hwImageCache = MonitorLocaleKey('hwImageCache');
  static const hwImageCount = MonitorLocaleKey('hwImageCount');
  static const apiParamNotSent = MonitorLocaleKey('apiParamNotSent');
  static const apiParamMoreDiffs = MonitorLocaleKey('apiParamMoreDiffs');
  static const apiParamSameAs = MonitorLocaleKey('apiParamSameAs');
  static const apiParamMoreChars = MonitorLocaleKey('apiParamMoreChars');
  static const statusNoResponse = MonitorLocaleKey('statusNoResponse');
  static const statusBadRequest = MonitorLocaleKey('statusBadRequest');
  static const statusUnauthorized = MonitorLocaleKey('statusUnauthorized');
  static const statusForbidden = MonitorLocaleKey('statusForbidden');
  static const statusNotFound = MonitorLocaleKey('statusNotFound');
  static const statusTimeout = MonitorLocaleKey('statusTimeout');
  static const statusConflict = MonitorLocaleKey('statusConflict');
  static const statusTooLarge = MonitorLocaleKey('statusTooLarge');
  static const statusInvalidData = MonitorLocaleKey('statusInvalidData');
  static const statusTooMany = MonitorLocaleKey('statusTooMany');
  static const statusUnavailable = MonitorLocaleKey('statusUnavailable');
  static const statusServerError = MonitorLocaleKey('statusServerError');
  static const statusClientError = MonitorLocaleKey('statusClientError');
  static const statusRedirect = MonitorLocaleKey('statusRedirect');
  static const apiSlowTag = MonitorLocaleKey('apiSlowTag');
  static const apiNoParams = MonitorLocaleKey('apiNoParams');
  static const apiCopied = MonitorLocaleKey('apiCopied');
  static const apiCurlCopied = MonitorLocaleKey('apiCurlCopied');
  static const apiCallIndex = MonitorLocaleKey('apiCallIndex');
  static const apiCallIndexSame = MonitorLocaleKey('apiCallIndexSame');
  static const apiParamDiffCount = MonitorLocaleKey('apiParamDiffCount');
  static const apiParamsTable = MonitorLocaleKey('apiParamsTable');
  static const apiShowMore = MonitorLocaleKey('apiShowMore');
  static const apiPhaseAction = MonitorLocaleKey('apiPhaseAction');
  static const apiPhaseActionNumber = MonitorLocaleKey('apiPhaseActionNumber');
  static const apiCompareCalls = MonitorLocaleKey('apiCompareCalls');
  static const apiCalledSameParams = MonitorLocaleKey('apiCalledSameParams');
  static const apiCallNumber = MonitorLocaleKey('apiCallNumber');
  static const apiCallNumberViewing = MonitorLocaleKey('apiCallNumberViewing');
  static const apiParamsDiffer = MonitorLocaleKey('apiParamsDiffer');
  static const apiJumpTop = MonitorLocaleKey('apiJumpTop');
  static const apiJumpBottom = MonitorLocaleKey('apiJumpBottom');
  static const apiLineCount = MonitorLocaleKey('apiLineCount');
  static const apiSlowWarning = MonitorLocaleKey('apiSlowWarning');
  static const apiDetails = MonitorLocaleKey('apiDetails');
  static const apiTimelineTitle = MonitorLocaleKey('apiTimelineTitle');
  static const apiTimelineSend = MonitorLocaleKey('apiTimelineSend');
  static const apiTimelineSendDetail = MonitorLocaleKey(
    'apiTimelineSendDetail',
  );
  static const apiTimelineNetwork = MonitorLocaleKey('apiTimelineNetwork');
  static const apiTimelineNetworkSlow = MonitorLocaleKey(
    'apiTimelineNetworkSlow',
  );
  static const apiTimelineNetworkDetail = MonitorLocaleKey(
    'apiTimelineNetworkDetail',
  );
  static const apiTimelineReceive = MonitorLocaleKey('apiTimelineReceive');
  static const apiTimelineDone = MonitorLocaleKey('apiTimelineDone');
  static const apiTimelineError = MonitorLocaleKey('apiTimelineError');
  static const apiReleasedBodyNote = MonitorLocaleKey('apiReleasedBodyNote');
  static const htmlLang = MonitorLocaleKey('htmlLang');
  static const htmlTitle = MonitorLocaleKey('htmlTitle');
  static const htmlNoApiCalls = MonitorLocaleKey('htmlNoApiCalls');
  static const htmlNoErrors = MonitorLocaleKey('htmlNoErrors');
  static const htmlRoute = MonitorLocaleKey('htmlRoute');
  static const htmlVisits = MonitorLocaleKey('htmlVisits');
  static const htmlFlutterErrors = MonitorLocaleKey('htmlFlutterErrors');
  static const htmlDetailsHeading = MonitorLocaleKey('htmlDetailsHeading');
  static const htmlDetailsNote = MonitorLocaleKey('htmlDetailsNote');
  static const htmlSearchScreens = MonitorLocaleKey('htmlSearchScreens');
  static const htmlLayoutTree = MonitorLocaleKey('htmlLayoutTree');
  static const htmlLayoutGrid = MonitorLocaleKey('htmlLayoutGrid');
  static const htmlLayoutStream = MonitorLocaleKey('htmlLayoutStream');
  static const htmlLayoutCircle = MonitorLocaleKey('htmlLayoutCircle');
  static const htmlPathCurved = MonitorLocaleKey('htmlPathCurved');
  static const htmlPathMetro = MonitorLocaleKey('htmlPathMetro');
  static const htmlPathArc = MonitorLocaleKey('htmlPathArc');
  static const htmlRecenter = MonitorLocaleKey('htmlRecenter');
  static const htmlMapMissing = MonitorLocaleKey('htmlMapMissing');
  static const htmlShowMap = MonitorLocaleKey('htmlShowMap');
  static const htmlScreenDetails = MonitorLocaleKey('htmlScreenDetails');
  static const htmlSearchApis = MonitorLocaleKey('htmlSearchApis');
  static const htmlNoFlutterErrors = MonitorLocaleKey('htmlNoFlutterErrors');
  static const htmlNoApiLogs = MonitorLocaleKey('htmlNoApiLogs');
  static const htmlTime = MonitorLocaleKey('htmlTime');
  static const htmlDuration = MonitorLocaleKey('htmlDuration');
  static const htmlResponseSize = MonitorLocaleKey('htmlResponseSize');
  static const htmlPhase = MonitorLocaleKey('htmlPhase');
  static const htmlGeneralInfo = MonitorLocaleKey('htmlGeneralInfo');
  static const triggerInit = MonitorLocaleKey('triggerInit');
  static const triggerReady = MonitorLocaleKey('triggerReady');
  static const triggerAction = MonitorLocaleKey('triggerAction');
  static const triggerInitShort = MonitorLocaleKey('triggerInitShort');
  static const triggerReadyShort = MonitorLocaleKey('triggerReadyShort');
  static const loadTotalLine = MonitorLocaleKey('loadTotalLine');
  static const loadVisitSuffix = MonitorLocaleKey('loadVisitSuffix');
  static const loadTimingHint = MonitorLocaleKey('loadTimingHint');
  static const apiCalledFrom = MonitorLocaleKey('apiCalledFrom');
  static const loadInferredCount = MonitorLocaleKey('loadInferredCount');
  static const apiTabRequest = MonitorLocaleKey('apiTabRequest');
  static const apiTabResponse = MonitorLocaleKey('apiTabResponse');
  static const apiTabTimeline = MonitorLocaleKey('apiTabTimeline');
  static const apiTabHeaders = MonitorLocaleKey('apiTabHeaders');
  static const apiCopy = MonitorLocaleKey('apiCopy');
  static const apiEndpointUrl = MonitorLocaleKey('apiEndpointUrl');
  static const apiRawBody = MonitorLocaleKey('apiRawBody');
  static const apiNoRequestData = MonitorLocaleKey('apiNoRequestData');
  static const apiNoResponseBody = MonitorLocaleKey('apiNoResponseBody');
  static const apiNoHeaders = MonitorLocaleKey('apiNoHeaders');
  static const apiRequestHeadersTitle = MonitorLocaleKey(
    'apiRequestHeadersTitle',
  );
  static const apiResponseHeadersTitle = MonitorLocaleKey(
    'apiResponseHeadersTitle',
  );
  static const apiQueryParams = MonitorLocaleKey('apiQueryParams');
  static const apiRequestBody = MonitorLocaleKey('apiRequestBody');
  static const apiResponseBody = MonitorLocaleKey('apiResponseBody');
  static const apiRequestHeaders = MonitorLocaleKey('apiRequestHeaders');
  static const apiResponseHeaders = MonitorLocaleKey('apiResponseHeaders');
  static const apiHeaderCount = MonitorLocaleKey('apiHeaderCount');
  static const apiParamsCount = MonitorLocaleKey('apiParamsCount');
  static const apiParamsSplit = MonitorLocaleKey('apiParamsSplit');
  static const apiJsonBody = MonitorLocaleKey('apiJsonBody');
  static const apiParamsChips = MonitorLocaleKey('apiParamsChips');
  static const apiText = MonitorLocaleKey('apiText');
  static const apiWrap = MonitorLocaleKey('apiWrap');
  static const apiPretty = MonitorLocaleKey('apiPretty');
  static const apiRaw = MonitorLocaleKey('apiRaw');
  static const apiSearch = MonitorLocaleKey('apiSearch');
  static const apiBodyPrefix = MonitorLocaleKey('apiBodyPrefix');
  static const errorCopyText = MonitorLocaleKey('errorCopyText');
  static const badgeResetData = MonitorLocaleKey('badgeResetData');
  static const badgeResetAll = MonitorLocaleKey('badgeResetAll');
  static const badgeResetView = MonitorLocaleKey('badgeResetView');
  static const mapRouteTypeSheet = MonitorLocaleKey('mapRouteTypeSheet');
  static const overlayBuild = MonitorLocaleKey('overlayBuild');
  static const overlayStutterValue = MonitorLocaleKey('overlayStutterValue');
  static const overlayApiValue = MonitorLocaleKey('overlayApiValue');
  static const overlayImagesValue = MonitorLocaleKey('overlayImagesValue');
  static const deviceSimulator = MonitorLocaleKey('deviceSimulator');
  static const htmlTypePopup = MonitorLocaleKey('htmlTypePopup');
  static const htmlTypePage = MonitorLocaleKey('htmlTypePage');
  static const htmlApiErrors = MonitorLocaleKey('htmlApiErrors');
  static const htmlApiErrWord = MonitorLocaleKey('htmlApiErrWord');
  static const htmlErrWord = MonitorLocaleKey('htmlErrWord');
  static const htmlVisitsWord = MonitorLocaleKey('htmlVisitsWord');
  static const htmlRequestsWord = MonitorLocaleKey('htmlRequestsWord');
  static const htmlApiRequests = MonitorLocaleKey('htmlApiRequests');
  static const htmlApiLogs = MonitorLocaleKey('htmlApiLogs');
  static const htmlSlow = MonitorLocaleKey('htmlSlow');
  static const htmlStackTrace = MonitorLocaleKey('htmlStackTrace');
  static const htmlCopied = MonitorLocaleKey('htmlCopied');
  static const htmlMethod = MonitorLocaleKey('htmlMethod');
  static const htmlStatus = MonitorLocaleKey('htmlStatus');
  static const pillIdle = MonitorLocaleKey('pillIdle');
  static const pillJank = MonitorLocaleKey('pillJank');
  static const pillApi = MonitorLocaleKey('pillApi');
  static const pillPing = MonitorLocaleKey('pillPing');
  static const apiTrackerLabel = MonitorLocaleKey('apiTrackerLabel');
  static const apiNoBodyTracker = MonitorLocaleKey('apiNoBodyTracker');
  static const apiNoBodyStatus = MonitorLocaleKey('apiNoBodyStatus');
  static const apiNoBodyBinary = MonitorLocaleKey('apiNoBodyBinary');
  static const kindStatic = MonitorLocaleKey('kindStatic');
  static const kindSocket = MonitorLocaleKey('kindSocket');
  static const kindPage = MonitorLocaleKey('kindPage');
  static const segmentApiOnly = MonitorLocaleKey('segmentApiOnly');
  static const segmentNonApi = MonitorLocaleKey('segmentNonApi');
  static const apiNewItems = MonitorLocaleKey('apiNewItems');
  static const apiTimelineWait = MonitorLocaleKey('apiTimelineWait');
  static const apiTimelineWaitDetail = MonitorLocaleKey(
    'apiTimelineWaitDetail',
  );
  static const apiTimelineDownload = MonitorLocaleKey('apiTimelineDownload');
  static const apiTimelineDownloadDetail = MonitorLocaleKey(
    'apiTimelineDownloadDetail',
  );
  static const apiTimelineApp = MonitorLocaleKey('apiTimelineApp');
  static const apiTimelineAppDetail = MonitorLocaleKey('apiTimelineAppDetail');
  static const apiTimelineAppSlow = MonitorLocaleKey('apiTimelineAppSlow');
}
