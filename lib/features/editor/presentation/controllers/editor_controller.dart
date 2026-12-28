import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../package_code/src/paint_extension/ex_paint.dart';
import '../../../../package_code/paint_contents.dart';
import '../../../../package_code/src/drawing_controller.dart';
import '../../../../package_code/src/paint_contents/layer_data.dart';
import '../../../../package_code/src/helper/layer_compositor.dart';
import '../../../../package_code/src/helper/canvas_shift.dart';
import '../../../../package_code/src/paint_contents/paint_content_decoder.dart';
import '../../../../package_code/src/ruler/ruler_config.dart';
import '../../../projects/data/project_repository.dart';
import '../../../projects/data/project_thumbnail_helper.dart';
import '../../../projects/presentation/widgets/preview_pattern_painter.dart';
import '../../../../core/services/analytics_service.dart';
import '../../../../core/utils/app_path_provider.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../audio/domain/models/audio_project_state.dart';
import '../widgets/sticker_widgets/text_sticker_widget.dart';
import '../widgets/sticker_widgets/shape_sticker_widget.dart';
import '../widgets/sticker_widgets/straight_line_sticker_widget.dart';
import '../widgets/sticker_widgets/freehand_line_sticker_widget.dart';
import '../../services/global_clipboard.dart';
import '../../services/auto_between_service.dart';
import '../widgets/fast_scroll_counter_overlay.dart';
import '../widgets/layer_panel.dart';
import '../../../premium/data/pro_feature_gate.dart';

class CanvasBackground {
  final Color color;
  final ui.Image? image;
  final String? imagePath;
  final double imageOpacity;
  final String? pattern;

  CanvasBackground({
    this.color = Colors.white,
    this.image,
    this.imagePath,
    this.imageOpacity = 1.0,
    this.pattern,
  });

  CanvasBackground copyWith({
    Color? color,
    ui.Image? image,
    String? imagePath,
    double? imageOpacity,
    String? pattern,
    bool clearImage = false,
    bool clearPattern = false,
  }) {
    return CanvasBackground(
      color: color ?? this.color,
      image: clearImage ? null : (image ?? this.image),
      imagePath: clearImage ? null : (imagePath ?? this.imagePath),
      imageOpacity: imageOpacity ?? this.imageOpacity,
      pattern: clearPattern ? null : (pattern ?? this.pattern),
    );
  }
}

class EditorController extends ChangeNotifier {
  final ProjectRepository repository;
  String? _projectId;
  String? get projectId => _projectId;

  EditorController({required this.repository, String? projectId})
    : _projectId = projectId {
    _globalStrokeWidth = 10.0;
    _colorOpacity = 1.0;
    _activeCategory = 'Brush';
    _currentSubMenu = 'none';
    _isTextToolSelected = false;
    GlobalToolState.instance.resetToDefaultBrush();
    GlobalToolState.instance.setStyle(strokeWidth: 10.0, color: Colors.black);
    _addNewCanvas(initial: true);
    _loadGlobalPreferences();
    _loadStickerHintPersistence();
    if (projectId != null) {
      loadProjectData();
    }
  }

  bool _isDisposed = false;
  final List<DrawingController> _canvases = [];
  final List<ui.Image?> _thumbnails = [];
  CanvasBackground _globalBackground = CanvasBackground();
  int _currentIndex = 0;
  bool _isLoadingProject = false;
  final ValueNotifier<double> _loadingProgressNotifier = ValueNotifier<double>(
    0.0,
  );
  ValueNotifier<double> get loadingProgressNotifier => _loadingProgressNotifier;
  final ValueNotifier<String> _loadingStatusNotifier = ValueNotifier<String>(
    'Restoring drawing layers...',
  );
  ValueNotifier<String> get loadingStatusNotifier => _loadingStatusNotifier;

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  double _aspectRatio = 1.0;
  String? _templateFolder;
  String? _templateExtension;
  String? _templateMode;
  int? _templateFrameCount;
  List<String> _templateFrameAssets = [];
  int _fps = 9;
  String _projectName = 'Movie Name';
  String _exportType = 'Mp4';
  bool _enableStickers = false;
  bool _userToggledStickers = false;

  /// Fast-scroll frame counter overlay state notifier
  final ValueNotifier<FastScrollState> fastScrollNotifier =
      ValueNotifier<FastScrollState>(const FastScrollState());
  // Auto-save and persistence state
  Timer? _autoSaveTimer;
  bool _isSaving = false;
  bool _hasPendingSave = false;
  bool _isDirty = false;

  /// Bumped on every edit. A save records the value it started with; if it
  /// changed by the time the save finishes, edits made DURING the save are
  /// still unsaved, so the project stays dirty instead of being marked clean.
  int _dirtyGeneration = 0;
  bool _needsThumbnailUpdate = false;
  bool _hasThumbnailOnDisk = false;

  bool get isDirty => _isDirty;
  bool get needsThumbnailUpdate => _needsThumbnailUpdate;
  bool get isSaving => _isSaving;

  void markDirty() {
    _isDirty = true;
    _dirtyGeneration++;
    _needsThumbnailUpdate = true;
    _scheduleAutoSave();
  }

  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    if (_activeSticker != null) return;
    _autoSaveTimer = Timer(const Duration(milliseconds: 3000), () {
      saveProject();
    });
  }

  // Onion skin settings
  bool _isOnionEnabled = true;
  bool _onionColorMode = false;
  bool _onionLoop = false;
  int _onionBefore = 1;
  int _onionAfter = 0;
  // Opacity of the nearest onion frame (farther frames fade from this).
  // 0.4 matches the original fixed value.
  double _onionOpacity = 0.4;
  // Frames skipped between onion skins (0 = every neighbouring frame).
  int _onionSkip = 0;

  // Grid settings
  bool _isGridEnabled = false;
  double _gridOpacity = 0.25;
  double _gridVerticalSpacing = 80.0;
  double _gridHorizontalSpacing = 80.0;

  // UI state properties
  bool _isTextToolSelected = false;
  String _currentSubMenu = 'none';
  String _selectedSubTool = 'pen';
  String _selectedShape = 'heart';
  bool _showRulerMenu = false;
  bool _showLayerPanel = false;
  Offset? _layersPanelPosition;

  // Active Sticker placement state
  Object? _activeSticker;
  DateTime? _activeStickerCreatedAt;
  List<Object> _activeStickerHistory = [];
  int _activeStickerHistoryIndex = -1;

  // Select Tool state
  Offset? _selectStartPoint;
  Rect? _selectMarqueeRect;
  Rect? get selectMarqueeRect => _selectMarqueeRect;

  /// Live marquee rectangle for the painter. Updating this (instead of
  /// notifyListeners) on every pointer move repaints only the marquee, not the
  /// whole editor screen.
  final ValueNotifier<Rect?> selectMarqueeNotifier = ValueNotifier<Rect?>(null);

  void _setMarquee(Rect? rect) {
    _selectMarqueeRect = rect;
    selectMarqueeNotifier.value = rect;
  }
  String? _selectionSourceTargetId;
  LayerData? _selectionSourceLayer;

  // Audio Studio state
  AudioProjectState _audioState = AudioProjectState();
  bool _isAudioStudioOpen = false;

  AudioProjectState get audioState => _audioState;
  bool get isAudioStudioOpen => _isAudioStudioOpen;

  /// Whether project audio is muted while previewing the animation.
  /// Saved per project.
  bool _previewAudioMuted = false;
  bool get previewAudioMuted => _previewAudioMuted;
  set previewAudioMuted(bool val) {
    if (_previewAudioMuted == val) return;
    _previewAudioMuted = val;
    markDirty();
    notifyListeners();
  }
  set isAudioStudioOpen(bool val) {
    _isAudioStudioOpen = val;
    notifyListeners();
  }

  /// Checks if a canvas has any drawings, text, stickers, or custom background.
  bool isCanvasEmpty(DrawingController canvas, {int? canvasIndex}) {
    if (canvas.backgroundImage != null) return false;
    if (_activeSticker != null &&
        canvasIndex != null &&
        canvasIndex == _currentIndex)
      return false;
    for (final layer in canvas.layers) {
      final effectiveHistory = layer.getEffectiveHistory();
      for (final content in effectiveHistory) {
        if (content is! EmptyContent) {
          return false;
        }
      }
    }
    return true;
  }

  /// Automatically synchronizes project frames with the active audio duration:
  /// - If audio is added or lengthened: adds empty frames to match audio duration.
  /// - If audio is deleted, trimmed, or shortened: trims trailing empty frames down to
  ///   the new audio duration or minimum project frames (never deleting frames that have drawings).
  ///
  /// Returns:
  /// - Positive integer (> 0): number of frames added
  /// - Negative integer (< 0): number of trailing empty frames removed
  /// - 0: frame count remained unchanged
  int syncFramesWithAudio({
    bool autoAddFrames = true,
    bool autoRemoveFrames = true,
    bool notify = true,
  }) {
    final int maxMs = _audioState.maxDurationMs;
    final int effectiveFps = _fps > 0 ? _fps : 9;
    final int requiredFrames = maxMs > 0
        ? ((maxMs / 1000.0) * effectiveFps).ceil()
        : 0;
    final int currentFrames = _canvases.length;

    // 1. Audio requires more frames -> Add frames
    if (autoAddFrames && requiredFrames > currentFrames) {
      final int framesToAdd = requiredFrames - currentFrames;
      for (int i = 0; i < framesToAdd; i++) {
        final controller = DrawingController();
        controller.drawConfig.value = controller.drawConfig.value.copyWith(
          strokeWidth: _globalStrokeWidth,
          size: drawingControllerSize,
        );
        _setupCanvasController(controller);
        _canvases.add(controller);
        _thumbnails.add(null);
      }
      markDirty();
      if (notify) {
        notifyListeners();
      }
      return framesToAdd;
    }

    // 2. Audio duration was reduced or audio was deleted -> Remove trailing empty frames
    if (autoRemoveFrames && currentFrames > 1) {
      final int minFrames =
          (_templateFrameCount != null && _templateFrameCount! > 0)
          ? _templateFrameCount!
          : 1;
      final int targetMinFrames = requiredFrames > minFrames
          ? requiredFrames
          : minFrames;

      int removedFrames = 0;
      // Trim empty frames from the end backwards
      while (_canvases.length > targetMinFrames) {
        final int lastIdx = _canvases.length - 1;
        final DrawingController lastCanvas = _canvases[lastIdx];
        if (isCanvasEmpty(lastCanvas, canvasIndex: lastIdx)) {
          final removed = _canvases.removeLast();
          removed.drawConfig.removeListener(_onDrawConfigChanged);
          removed.dispose();
          if (_thumbnails.isNotEmpty) {
            final t = _thumbnails.removeLast();
            try {
              t?.dispose();
            } catch (_) {}
          }
          removedFrames++;
        } else {
          // Hit a frame with user drawings/content -> Stop trimming
          break;
        }
      }

      if (removedFrames > 0) {
        if (_currentIndex >= _canvases.length) {
          _currentIndex = _canvases.length - 1;
        }
        markDirty();
        if (notify) {
          notifyListeners();
        }
        return -removedFrames;
      }
    }

    return 0;
  }

  /// Automatically ensures that the project has enough frames to cover the complete duration
  /// of all active audio tracks and clips.
  /// Returns the number of frames added.
  int ensureFramesForAudio({bool notify = true}) {
    return syncFramesWithAudio(
      autoAddFrames: true,
      autoRemoveFrames: false,
      notify: notify,
    );
  }

  int updateAudioState(
    AudioProjectState newState, {
    bool autoAddFrames = true,
    bool autoRemoveFrames = true,
  }) {
    _audioState = newState;
    final int frameDelta = syncFramesWithAudio(
      autoAddFrames: autoAddFrames,
      autoRemoveFrames: autoRemoveFrames,
      notify: false,
    );
    markDirty();
    notifyListeners();
    return frameDelta;
  }

  Object? _undoneSticker;
  List<Object> _undoneStickerHistory = [];
  int _undoneStickerHistoryIndex = -1;

  bool _isUndoingActiveStickerPlacement = false;
  double _globalStrokeWidth = 10.0;
  double _blurStrength = 0.75;
  double _smudgeStrength = 0.75;
  String _activeCategory = 'Brush';
  double _colorOpacity = 1.0;

  // Getters
  List<DrawingController> get canvases => _canvases;
  List<ui.Image?> get thumbnails => _thumbnails;
  final List<String?> _frameImagePaths = [];
  List<String?> get frameImagePaths => List.unmodifiable(_frameImagePaths);
  List<Key> _canvasKeys = [];
  List<Key> get canvasKeys {
    if (_canvasKeys.length != _canvases.length) {
      _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    }
    return _canvasKeys;
  }

  String? getFrameImagePath(int index) {
    if (index >= 0 && index < _frameImagePaths.length) {
      return _frameImagePaths[index];
    }
    return null;
  }

  String? _extractImagePath(DrawingController canvas) {
    for (final layer in canvas.layers) {
      for (final content in layer.history) {
        if (content is ImageContent &&
            content.imageUrl != null &&
            content.imageUrl!.isNotEmpty) {
          return content.imageUrl;
        }
      }
    }
    return null;
  }

  bool frameHasCustomStrokes(int index) {
    if (index < 0 || index >= _canvases.length) return false;
    final canvas = _canvases[index];
    for (final layer in canvas.layers) {
      for (final content in layer.history) {
        if (content is! ImageContent) {
          return true;
        }
      }
    }
    return false;
  }

  CanvasBackground get globalBackground => _globalBackground;
  int get currentIndex => _currentIndex;
  DrawingController get drawingController {
    if (_canvases.isEmpty) {
      _addNewCanvas(initial: true);
    }
    final int safeIndex = _currentIndex.clamp(0, _canvases.length - 1);
    return _canvases[safeIndex];
  }

  bool get isLoadingProject => _isLoadingProject;

  double get aspectRatio {
    if (_aspectRatio > 0.05 && _aspectRatio.isFinite) {
      return _aspectRatio;
    }
    final size = drawingControllerSize;
    if (size != null && size.width > 0 && size.height > 0) {
      return size.width / size.height;
    }
    return 1.0;
  }

  String? get templateFolder => _templateFolder;
  String? get templateExtension => _templateExtension;
  String? get templateMode => _templateMode;
  int? get templateFrameCount => _templateFrameCount;
  List<String> get templateFrameAssets => _templateFrameAssets;
  int get fps => _fps;
  String get projectName => _projectName;
  String get exportType => _exportType;
  bool get enableStickers => _enableStickers;

  static bool _hasShownStickerHint = false;
  static bool _hintPersistenceLoaded = false;

  bool get hasShownStickerHint => _hasShownStickerHint;

  Future<void> _loadStickerHintPersistence() async {
    if (_hintPersistenceLoaded) return;
    try {
      final docDir = await AppPathProvider.getSafeDocumentsDirectory();
      final flagFile = File('${docDir.path}/sticker_hint_shown.flag');
      if (await flagFile.exists()) {
        _hasShownStickerHint = true;
      }
      _hintPersistenceLoaded = true;
      notifyListeners();
    } catch (_) {}
  }

  void markStickerHintShown() {
    if (!_hasShownStickerHint) {
      _hasShownStickerHint = true;
      _persistStickerHintShown();
      notifyListeners();
    }
  }

  Future<void> _persistStickerHintShown() async {
    try {
      final docDir = await AppPathProvider.getSafeDocumentsDirectory();
      final flagFile = File('${docDir.path}/sticker_hint_shown.flag');
      if (!await flagFile.exists()) {
        await flagFile.create(recursive: true);
        await flagFile.writeAsString('1');
      }
    } catch (_) {}
  }

  static bool _globalPreferencesLoaded = false;
  static bool _lastGlobalOnionEnabled = true;
  static bool _lastGlobalGridEnabled = false;
  static bool _lastGlobalOnionColorMode = false;
  static bool _lastGlobalOnionLoop = false;
  static int _lastGlobalOnionBefore = 1;
  static int _lastGlobalOnionAfter = 0;
  static double _lastGlobalOnionOpacity = 0.4;
  static int _lastGlobalOnionSkip = 0;
  static double _lastGlobalGridOpacity = 0.25;
  static double _lastGlobalGridVerticalSpacing = 80.0;
  static double _lastGlobalGridHorizontalSpacing = 80.0;

  Future<void> _loadGlobalPreferences() async {
    try {
      final docDir = await AppPathProvider.getSafeDocumentsDirectory();
      final prefFile = File('${docDir.path}/app_preferences.json');
      if (await prefFile.exists()) {
        final content = await prefFile.readAsString();
        final Map<String, dynamic> data = jsonDecode(content);
        if (data.containsKey('isOnionEnabled')) {
          _lastGlobalOnionEnabled = data['isOnionEnabled'] as bool;
        }
        if (data.containsKey('isGridEnabled')) {
          _lastGlobalGridEnabled = data['isGridEnabled'] as bool;
        }
        if (data.containsKey('onionColorMode')) {
          _lastGlobalOnionColorMode = data['onionColorMode'] as bool;
        }
        if (data.containsKey('onionLoop')) {
          _lastGlobalOnionLoop = data['onionLoop'] as bool;
        }
        if (data.containsKey('onionBefore')) {
          _lastGlobalOnionBefore = data['onionBefore'] as int;
        }
        if (data.containsKey('onionAfter')) {
          _lastGlobalOnionAfter = data['onionAfter'] as int;
        }
        if (data.containsKey('onionOpacity')) {
          _lastGlobalOnionOpacity = (data['onionOpacity'] as num).toDouble();
        }
        if (data.containsKey('onionSkip')) {
          _lastGlobalOnionSkip = (data['onionSkip'] as num).toInt();
        }
        if (data.containsKey('gridOpacity')) {
          _lastGlobalGridOpacity = (data['gridOpacity'] as num).toDouble();
        }
        if (data.containsKey('gridVerticalSpacing')) {
          _lastGlobalGridVerticalSpacing = (data['gridVerticalSpacing'] as num)
              .toDouble();
        }
        if (data.containsKey('gridHorizontalSpacing')) {
          _lastGlobalGridHorizontalSpacing =
              (data['gridHorizontalSpacing'] as num).toDouble();
        }
      }
      _globalPreferencesLoaded = true;

      // Apply to this controller if projectId is null (new project) or not yet overridden
      if (projectId == null) {
        _isOnionEnabled = _lastGlobalOnionEnabled;
        _isGridEnabled = _lastGlobalGridEnabled;
        _onionColorMode = _lastGlobalOnionColorMode;
        _onionLoop = _lastGlobalOnionLoop;
        _onionBefore = _lastGlobalOnionBefore;
        _onionAfter = _lastGlobalOnionAfter;
        _onionOpacity = _lastGlobalOnionOpacity;
        _onionSkip = _lastGlobalOnionSkip;
        _gridOpacity = _lastGlobalGridOpacity;
        _gridVerticalSpacing = _lastGlobalGridVerticalSpacing;
        _gridHorizontalSpacing = _lastGlobalGridHorizontalSpacing;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _persistGlobalPreferences() async {
    try {
      _lastGlobalOnionEnabled = _isOnionEnabled;
      _lastGlobalGridEnabled = _isGridEnabled;
      _lastGlobalOnionColorMode = _onionColorMode;
      _lastGlobalOnionLoop = _onionLoop;
      _lastGlobalOnionBefore = _onionBefore;
      _lastGlobalOnionAfter = _onionAfter;
      _lastGlobalOnionOpacity = _onionOpacity;
      _lastGlobalOnionSkip = _onionSkip;
      _lastGlobalGridOpacity = _gridOpacity;
      _lastGlobalGridVerticalSpacing = _gridVerticalSpacing;
      _lastGlobalGridHorizontalSpacing = _gridHorizontalSpacing;

      final docDir = await AppPathProvider.getSafeDocumentsDirectory();
      final prefFile = File('${docDir.path}/app_preferences.json');
      final data = {
        'isOnionEnabled': _isOnionEnabled,
        'isGridEnabled': _isGridEnabled,
        'onionColorMode': _onionColorMode,
        'onionLoop': _onionLoop,
        'onionBefore': _onionBefore,
        'onionAfter': _onionAfter,
        'onionOpacity': _onionOpacity,
        'onionSkip': _onionSkip,
        'gridOpacity': _gridOpacity,
        'gridVerticalSpacing': _gridVerticalSpacing,
        'gridHorizontalSpacing': _gridHorizontalSpacing,
      };
      await prefFile.writeAsString(jsonEncode(data));
    } catch (_) {}
  }

  set projectName(String val) {
    _projectName = val;
    markDirty();
    notifyListeners();
  }

  set exportType(String val) {
    _exportType = val;
    markDirty();
    notifyListeners();
  }

  bool get isOnionEnabled => _isOnionEnabled;
  // Onion settings other than on/off are Pro (FlipaClip-style). While
  // locked the canvas and the sheet use the free defaults; the saved values
  // are kept, so they come back once the user has Pro.
  bool get _onionLocked => ProFeatureGate.isOnionSettingsLocked;
  bool get onionColorMode => _onionLocked ? false : _onionColorMode;
  bool get onionLoop => _onionLocked ? false : _onionLoop;
  int get onionBefore => _onionLocked ? 1 : _onionBefore;
  int get onionAfter => _onionLocked ? 0 : _onionAfter;
  double get onionOpacity => _onionLocked ? 0.4 : _onionOpacity;
  int get onionSkip => _onionLocked ? 0 : _onionSkip;

  /// Redraws after the Pro status changed (e.g. bought on the Pro screen).
  void refreshProAccess() => notifyListeners();

  bool get isGridEnabled => _isGridEnabled;
  // Grid opacity/spacing are Pro (FlipaClip-style); free defaults while
  // locked, saved values kept.
  bool get _gridLocked => ProFeatureGate.isGridSettingsLocked;
  double get gridOpacity => _gridLocked ? 0.25 : _gridOpacity;
  double get gridVerticalSpacing => _gridLocked ? 80.0 : _gridVerticalSpacing;
  double get gridHorizontalSpacing =>
      _gridLocked ? 80.0 : _gridHorizontalSpacing;

  bool get isTextToolSelected => _isTextToolSelected;
  String get currentSubMenu => _currentSubMenu;
  String get selectedSubTool => _selectedSubTool;
  String get selectedShape => _selectedShape;
  bool get showRulerMenu => _showRulerMenu;
  bool get showLayerPanel => _showLayerPanel;
  Offset? get layersPanelPosition => _layersPanelPosition;

  Object? get activeSticker => _activeSticker;
  DateTime? get activeStickerCreatedAt => _activeStickerCreatedAt;
  double get globalStrokeWidth => _globalStrokeWidth;
  double get blurStrength => _blurStrength;
  double get smudgeStrength => _smudgeStrength;
  String get activeCategory => _activeCategory;
  double get colorOpacity => _colorOpacity;

  set blurStrength(double val) {
    _blurStrength = val.clamp(0.0, 1.0);
    // setStyle writes the shared GlobalToolState, which every canvas already
    // listens to. Calling it once per canvas made each slider tick do
    // canvases x canvases config updates and caused ANRs on long animations.
    GlobalToolState.instance.setStyle(strength: _blurStrength);
    if (drawingController.drawingContent is BlurContent) {
      (drawingController.drawingContent as BlurContent).strength =
          _blurStrength;
    }
    markDirty();
    notifyListeners();
  }

  set smudgeStrength(double val) {
    _smudgeStrength = val.clamp(0.0, 1.0);
    // setStyle writes the shared GlobalToolState, which every canvas already
    // listens to. Calling it once per canvas made each slider tick do
    // canvases x canvases config updates and caused ANRs on long animations.
    GlobalToolState.instance.setStyle(strength: _smudgeStrength);
    if (drawingController.drawingContent is SmudgeContent) {
      (drawingController.drawingContent as SmudgeContent).strength =
          _smudgeStrength;
    }
    markDirty();
    notifyListeners();
  }

  set colorOpacity(double val) {
    _colorOpacity = val;
    markDirty();
    notifyListeners();
  }

  set isTextToolSelected(bool val) {
    _isTextToolSelected = val;
    notifyListeners();
  }

  set currentSubMenu(String val) {
    _currentSubMenu = val;
    notifyListeners();
  }

  set selectedSubTool(String val) {
    _selectedSubTool = val;
    notifyListeners();
  }

  set selectedShape(String val) {
    _selectedShape = val;
    notifyListeners();
  }

  void selectShape(String shape) {
    if (_activeSticker != null) {
      stampActiveSticker();
    }
    drawingController.rulerConfig.value = drawingController.rulerConfig.value
        .copyWith(type: RulerType.none);
    _selectedShape = shape;
    switch (shape) {
      case 'line':
        drawingController.setPaintContent(SimpleLine());
        break;
      case 'circle':
        drawingController.setPaintContent(Circle());
        break;
      case 'square':
        drawingController.setPaintContent(Rectangle());
        break;
      case 'triangle':
        drawingController.setPaintContent(Triangle());
        break;
      case 'heart':
      default:
        drawingController.setPaintContent(Heart());
        break;
    }
    drawingController.setStyle(strokeWidth: _globalStrokeWidth);
    markDirty();
    notifyListeners();
  }

  set showRulerMenu(bool val) {
    _showRulerMenu = val;
    notifyListeners();
  }

  set showLayerPanel(bool val) {
    _showLayerPanel = val;
    notifyListeners();
  }

  set layersPanelPosition(Offset? pos) {
    _layersPanelPosition = pos;
    notifyListeners();
  }

  set activeSticker(Object? value) {
    if (_activeSticker == value) return;
    _activeSticker = value;
    if (value == null) {
      _clearActiveStickerHistory();
    } else {
      _initActiveStickerHistory(value);
      _undoneSticker = null;
      _undoneStickerHistory.clear();
      _undoneStickerHistoryIndex = -1;
    }
    updateSnapshot();
    markDirty();
    notifyListeners();
  }

  /// Returns to the Brush tool exactly like tapping "Brush" in the toolbar.
  ///
  /// After a text sticker was committed or deleted, only the highlight used
  /// to switch to Brush: the previous drawing tool (e.g. Shapes → Line) stayed
  /// active, so users saw "Brush" selected but drew straight lines.
  /// (Reproduced on a Samsung A10.)
  void _switchToBrushTool() {
    _activeCategory = 'Brush';
    drawingController.activeBrushPresetId = null;
    drawingController.setPaintContent(FreehandLine());
    drawingController.setStyle(strokeWidth: _globalStrokeWidth);
  }

  set activeCategory(String value) {
    if (_activeCategory != value && _activeSticker != null) {
      stampActiveSticker();
    }
    if (_activeCategory != value && value != 'Brush') {
      drawingController.rulerConfig.value = drawingController.rulerConfig.value
          .copyWith(type: RulerType.none);
    }
    if (_activeCategory != value) {
      AnalyticsService.instance.logToolSelected(toolName: value);
    }
    _activeCategory = value;
    notifyListeners();
  }

  set globalStrokeWidth(double val) {
    _globalStrokeWidth = val;
    markDirty();
    notifyListeners();
  }

  set globalBackground(CanvasBackground bg) {
    _globalBackground = bg;
    markDirty();
    notifyListeners();
  }

  set enableStickers(bool val) {
    _enableStickers = val;
    _userToggledStickers = true;
    if (!val && _activeSticker != null) {
      stampActiveSticker();
    }
    markDirty();
    notifyListeners();
  }

  set aspectRatio(double? ratio) {
    _aspectRatio = ratio ?? 1.0;
    markDirty();
    notifyListeners();
  }

  set fps(int value) {
    _fps = value;
    if (_audioState.isNotEmpty) {
      syncFramesWithAudio(
        autoAddFrames: true,
        autoRemoveFrames: true,
        notify: false,
      );
    }
    markDirty();
    notifyListeners();
  }

  void updateGrid({
    bool? enabled,
    double? opacity,
    double? vertical,
    double? horizontal,
  }) {
    if (enabled != null) _isGridEnabled = enabled;
    if (opacity != null) _gridOpacity = opacity;
    if (vertical != null) _gridVerticalSpacing = vertical;
    if (horizontal != null) _gridHorizontalSpacing = horizontal;
    _persistGlobalPreferences();
    markDirty();
    notifyListeners();
  }

  void updateOnion({
    bool? enabled,
    bool? colorMode,
    bool? loop,
    int? before,
    int? after,
    double? opacity,
    int? skip,
  }) {
    if (enabled != null) _isOnionEnabled = enabled;
    if (opacity != null) _onionOpacity = opacity.clamp(0.05, 0.9);
    if (skip != null) _onionSkip = skip.clamp(0, 3);
    if (colorMode != null) _onionColorMode = colorMode;
    if (loop != null) _onionLoop = loop;
    if (before != null) _onionBefore = before;
    if (after != null) _onionAfter = after;
    _persistGlobalPreferences();
    markDirty();
    notifyListeners();
  }

  // Project hydration helpers
  Future<ui.Image> _getImage(String path) async {
    final Completer<ImageInfo> completer = Completer<ImageInfo>();
    final NetworkImage img = NetworkImage(path);
    img
        .resolve(ImageConfiguration.empty)
        .addListener(
          ImageStreamListener(
            (ImageInfo info, _) {
              if (!completer.isCompleted) completer.complete(info);
            },
            onError: (dynamic error, StackTrace? stackTrace) {
              if (!completer.isCompleted)
                completer.completeError(error, stackTrace);
            },
          ),
        );
    final ImageInfo imageInfo = await completer.future;
    return imageInfo.image;
  }

  Future<ui.Image> _getFileImage(String path) async {
    final File file = File(path);
    if (!await file.exists()) {
      throw FileSystemException('Image file does not exist at $path', path);
    }
    final Uint8List bytes = await file.readAsBytes();
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    try {
      final ui.FrameInfo fi = await codec.getNextFrame();
      return fi.image;
    } finally {
      codec.dispose();
    }
  }

  Future<ui.Image> _getAssetImage(String assetPath) async {
    final ByteData data = await rootBundle.load(assetPath);
    final Uint8List bytes = data.buffer.asUint8List();
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    try {
      final ui.FrameInfo fi = await codec.getNextFrame();
      return fi.image;
    } finally {
      codec.dispose();
    }
  }

  /// Canvas size the current frame's snapshot was last refreshed for.
  Size? _lastConfigSnapshotSize;

  void _onDrawConfigChanged() {
    final Size? activeSize = drawingController.drawConfig.value.size;
    if (activeSize != null && !activeSize.isEmpty) {
      // Brush settings (colour, width, smudge/blur strength…) also live in
      // drawConfig and change on every slider tick. Only a canvas SIZE change
      // affects the content snapshot; re-rendering it on each tick ran on
      // Android's main thread and caused ANRs while dragging sliders.
      final bool sizeChanged = activeSize != _lastConfigSnapshotSize;
      _lastConfigSnapshotSize = activeSize;
      bool propagated = false;
      for (var controller in _canvases) {
        if (controller.drawConfig.value.size != activeSize) {
          controller.drawConfig.removeListener(_onDrawConfigChanged);
          controller.drawConfig.value = controller.drawConfig.value.copyWith(
            size: activeSize,
          );
          controller.drawConfig.addListener(_onDrawConfigChanged);
          propagated = true;
        }
      }

      if ((sizeChanged || propagated) &&
          _canvases.isNotEmpty &&
          _currentIndex < _canvases.length) {
        _canvases[_currentIndex].updateSnapshot(includeBackground: false);
      }
      if (propagated) {
        notifyListeners();
      }
    }
  }

  bool _hasCheckedLegacyScale = false;

  /// Detects whether this project was authored in the legacy 360x202.5 mobile tutorial
  /// coordinate space and scales vector content to seamlessly fill tablet canvases.
  void checkAndScaleLegacyCanvasSize(Size targetSize) {
    if (_hasCheckedLegacyScale ||
        _canvases.isEmpty ||
        targetSize.width <= 0 ||
        targetSize.height <= 0)
      return;

    final firstSize = _canvases.first.drawConfig.value.size;
    if (firstSize != null &&
        (firstSize.width - 360.0).abs() < 1.0 &&
        (firstSize.height - 202.5).abs() < 1.0 &&
        (targetSize.width - 360.0).abs() > 5.0) {
      _hasCheckedLegacyScale = true;
      final double scaleX = targetSize.width / 360.0;
      final double scaleY = targetSize.height / 202.5;
      for (final canvas in _canvases) {
        canvas.scaleContent(scaleX, scaleY);
        canvas.drawConfig.value = canvas.drawConfig.value.copyWith(
          size: targetSize,
        );
        canvas.updateSnapshot(includeBackground: false);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isDisposed) {
          notifyListeners();
        }
      });
    } else if (firstSize != null) {
      _hasCheckedLegacyScale = true;
    }
  }

  Future<void>? _loadProjectFuture;

  Future<void> loadProjectData() {
    if (_isDisposed || projectId == null) return Future.value();
    if (_loadProjectFuture != null) return _loadProjectFuture!;
    _loadProjectFuture = _performLoadProjectData().whenComplete(() {
      _loadProjectFuture = null;
    });
    return _loadProjectFuture!;
  }

  bool _projectLoadFailed = false;

  /// True when the project could not be read. The original files are left
  /// untouched; new work is saved as a separate project.
  bool get projectLoadFailed => _projectLoadFailed;

  Future<void> _performLoadProjectData() async {
    try {
      await _performLoadProjectDataUnguarded();
    } catch (e, st) {
      debugPrint('[EditorController] Project load failed: $e\n$st');
      if (!_isDisposed) _handleProjectLoadFailure();
    } finally {
      // Never leave the user on an endless loading screen.
      if (!_isDisposed && _isLoadingProject) {
        _isLoadingProject = false;
        notifyListeners();
      }
    }
  }

  /// Called when the saved project could not be read (missing / corrupt).
  ///
  /// Previously the editor showed an empty canvas under the SAME project id,
  /// and the first autosave overwrote the user's real (maybe recoverable)
  /// files with that empty project. Now we detach from the id so nothing is
  /// ever written over the original, and new work becomes a new project.
  void _handleProjectLoadFailure() {
    debugPrint('[EditorController] Could not load project $_projectId; '
        'leaving its files untouched and saving new work as a new project.');
    _projectLoadFailed = true;
    _projectId = null;
    if (_canvases.isEmpty) {
      _addNewCanvas(initial: true);
    }
    _isDirty = false;
  }

  Future<void> _performLoadProjectDataUnguarded() async {
    if (_isDisposed || projectId == null) return;
    _isLoadingProject = true;
    notifyListeners();

    final data = await repository.loadProject(projectId!);
    if (_isDisposed) return;
    if (data != null && data.state['canvases'] != null) {
      _projectName = data.meta.title;
      if (data.state.containsKey('exportType')) {
        _exportType = data.state['exportType'] as String? ?? 'Mp4';
      }
      if (data.state.containsKey('aspectRatio') &&
          data.state['aspectRatio'] != null) {
        final rawRatio = data.state['aspectRatio'];
        if (rawRatio is num) {
          _aspectRatio = rawRatio.toDouble();
        } else if (rawRatio is String) {
          if (rawRatio.contains(':')) {
            final parts = rawRatio.split(':');
            final w = double.tryParse(parts[0]);
            final h = double.tryParse(parts[1]);
            _aspectRatio = (w != null && h != null && h > 0) ? w / h : 1.0;
          } else if (rawRatio.contains('/')) {
            final parts = rawRatio.split('/');
            final w = double.tryParse(parts[0]);
            final h = double.tryParse(parts[1]);
            _aspectRatio = (w != null && h != null && h > 0) ? w / h : 1.0;
          } else {
            _aspectRatio = double.tryParse(rawRatio) ?? 1.0;
          }
        }
      } else {
        _aspectRatio = 1.0;
      }
      if (data.state.containsKey('fps')) {
        _fps = data.state['fps'] as int;
      }
      _templateFolder = data.state['templateFolder'] as String?;
      _templateExtension = data.state['templateExtension'] as String?;
      _templateMode = data.state['templateMode'] as String?;
      _templateFrameCount = data.state['templateFrameCount'] as int?;
      if (data.state.containsKey('templateFrameAssets')) {
        _templateFrameAssets = List<String>.from(
          data.state['templateFrameAssets'] as List,
        );
      } else {
        _templateFrameAssets = [];
      }
      if (data.state.containsKey('userToggledStickers')) {
        _userToggledStickers =
            data.state['userToggledStickers'] as bool? ?? false;
      }
      if (data.state.containsKey('enableStickers')) {
        _enableStickers = data.state['enableStickers'] as bool;
        if ((_templateFolder != null || _templateMode != null) &&
            !_userToggledStickers) {
          _enableStickers = false;
        }
      }
      if (data.state.containsKey('isOnionEnabled')) {
        _isOnionEnabled = data.state['isOnionEnabled'] as bool;
      } else {
        _isOnionEnabled = _lastGlobalOnionEnabled;
      }
      if (data.state.containsKey('onionColorMode')) {
        _onionColorMode = data.state['onionColorMode'] as bool;
      }
      if (data.state.containsKey('onionLoop')) {
        _onionLoop = data.state['onionLoop'] as bool;
      }
      if (data.state.containsKey('onionBefore')) {
        _onionBefore = data.state['onionBefore'] as int;
      }
      if (data.state.containsKey('onionAfter')) {
        _onionAfter = data.state['onionAfter'] as int;
      }
      if (data.state.containsKey('onionOpacity')) {
        _onionOpacity = (data.state['onionOpacity'] as num).toDouble();
      }
      if (data.state.containsKey('onionSkip')) {
        _onionSkip = (data.state['onionSkip'] as num).toInt();
      }
      if (data.state.containsKey('isGridEnabled')) {
        _isGridEnabled = data.state['isGridEnabled'] as bool;
      } else {
        _isGridEnabled = _lastGlobalGridEnabled;
      }
      if (data.state.containsKey('gridOpacity')) {
        _gridOpacity = (data.state['gridOpacity'] as num).toDouble();
      }
      if (data.state.containsKey('gridVerticalSpacing')) {
        _gridVerticalSpacing = (data.state['gridVerticalSpacing'] as num)
            .toDouble();
      }
      if (data.state.containsKey('gridHorizontalSpacing')) {
        _gridHorizontalSpacing = (data.state['gridHorizontalSpacing'] as num)
            .toDouble();
      }
      if (data.state.containsKey('audio')) {
        try {
          _audioState = AudioProjectState.fromJson(
            data.state['audio'] as Map<String, dynamic>,
          );
        } catch (e) {
          debugPrint('Failed to parse audio state: $e');
        }
      }

      // Restore background
      final bgMap = data.state['globalBackground'] as Map<String, dynamic>?;
      if (bgMap != null) {
        _globalBackground = _globalBackground.copyWith(
          color: Color(bgMap['color'] as int? ?? Colors.white.value),
          imagePath: bgMap['imagePath'] as String?,
          imageOpacity: (bgMap['imageOpacity'] as num?)?.toDouble() ?? 1.0,
          pattern: bgMap['pattern'] as String?,
          clearImage: bgMap['imagePath'] == null,
          clearPattern: bgMap['pattern'] == null,
        );
        if (_globalBackground.imagePath != null) {
          try {
            final file = File(_globalBackground.imagePath!);
            if (await file.exists()) {
              final bytes = await file.readAsBytes();
              final codec = await ui.instantiateImageCodec(bytes);
              final frame = await codec.getNextFrame();
              _globalBackground = _globalBackground.copyWith(
                image: frame.image,
              );
            } else {
              debugPrint(
                'Background image file not found: ${_globalBackground.imagePath}',
              );
              _globalBackground = _globalBackground.copyWith(clearImage: true);
            }
          } catch (e) {
            debugPrint('Failed to load bg image: $e');
            _globalBackground = _globalBackground.copyWith(clearImage: true);
          }
        }
      }

      // Restore tool preferences up front so all frames can be configured in a single pass without secondary cascades
      if (data.state.containsKey('strokeWidth')) {
        _globalStrokeWidth = (data.state['strokeWidth'] as num).toDouble();
      }
      _previewAudioMuted = data.state['previewAudioMuted'] == true;
      if (data.state.containsKey('colorOpacity')) {
        _colorOpacity = (data.state['colorOpacity'] as num).toDouble();
      }
      if (data.state.containsKey('blurStrength')) {
        _blurStrength = (data.state['blurStrength'] as num).toDouble().clamp(
          0.0,
          1.0,
        );
      }
      if (data.state.containsKey('smudgeStrength')) {
        _smudgeStrength = (data.state['smudgeStrength'] as num)
            .toDouble()
            .clamp(0.0, 1.0);
      }
      Color restoredColor = Colors.black;
      if (data.state.containsKey('strokeColor')) {
        restoredColor = Color(data.state['strokeColor'] as int);
      }
      _activeCategory = 'Brush';
      _currentSubMenu = 'none';
      _isTextToolSelected = false;
      GlobalToolState.instance.resetToDefaultBrush();
      GlobalToolState.instance.setStyle(
        strokeWidth: _globalStrokeWidth,
        color: restoredColor,
      );

      // Rehydrate canvases
      for (final canvas in _canvases) {
        canvas.drawConfig.removeListener(_onDrawConfigChanged);
        canvas.dispose();
      }
      _canvases.clear();
      for (final t in _thumbnails) {
        try {
          t?.dispose();
        } catch (_) {}
      }
      _thumbnails.clear();
      _frameImagePaths.clear();

      final canvasesList = data.state['canvases'] as List<dynamic>;
      final int totalFrames = canvasesList.length;

      // High-performance loading for projects with many frames (e.g. 150+ frames):
      // Only decode full raster images for the initial active frame and immediate onion skin window (0..2).
      // For other frames, restore their vector structure and metadata, and load image assets on demand.
      // Reopen on the frame the user was last working on (FlipaClip-style).
      final int restoreIndex = totalFrames == 0
          ? 0
          : ((data.state['lastFrameIndex'] as num?)?.toInt() ?? 0).clamp(
              0,
              totalFrames - 1,
            );
      final int initialWindowStart = math.max(0, restoreIndex - 2);
      final int initialWindowEnd = math.min(
        totalFrames - 1,
        math.max(2, restoreIndex + 2),
      );
      final List<DrawingController> loadedCanvases = [];

      // Yielding interval: for large frame counts, yield to the event loop every 6 frames
      // so Flutter and Android Choreographer maintain a buttery 60/120 FPS render loop without skipping frames
      final int yieldInterval = totalFrames > 60
          ? 6
          : (totalFrames > 15 ? 4 : 2);

      _loadingProgressNotifier.value = 0.0;
      _loadingStatusNotifier.value = 'Preparing $totalFrames frames...';

      for (int i = 0; i < totalFrames; i++) {
        if (_isDisposed) {
          for (final c in loadedCanvases) {
            c.dispose();
          }
          return;
        }
        final cMap = canvasesList[i] as Map<String, dynamic>;
        final bool shouldLoadFullImages =
            (i <= 2) || (i >= initialWindowStart && i <= initialWindowEnd);
        final c = await _createControllerFromData(
          cMap,
          loadImages: shouldLoadFullImages,
          initialStrokeWidth: _globalStrokeWidth,
          initialColor: restoredColor,
        );
        loadedCanvases.add(c);
        _frameImagePaths.add(_extractImagePath(c));
        _thumbnails.add(null);

        // Update progress & yield to event loop so loading UI stays 100% responsive and smooth
        if (i % yieldInterval == 0 || i == totalFrames - 1) {
          final double progress = (i + 1) / totalFrames;
          _loadingProgressNotifier.value = progress;
          _loadingStatusNotifier.value =
              'Restoring frame ${i + 1} of $totalFrames...';
          // Yield execution to allow Android Choreographer to draw frames
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      }

      if (_isDisposed) {
        for (final c in loadedCanvases) {
          c.dispose();
        }
        return;
      }
      _canvases.addAll(loadedCanvases);
      _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();

      // Pre-warm the imageCache asynchronously for instant display of initial timeline frames
      for (int i = 0; i < math.min(_frameImagePaths.length, 12); i++) {
        final p = _frameImagePaths[i];
        if (p != null && p.isNotEmpty) {
          final int? preWarmW = _aspectRatio > 1.0 ? 120 : null;
          final int? preWarmH = _aspectRatio > 1.0 ? null : 120;
          final provider = ResizeImage(
            FileImage(File(p)),
            width: preWarmW,
            height: preWarmH,
          );
          provider.resolve(ImageConfiguration.empty);
        }
      }

      if (_canvases.isEmpty) {
        _addNewCanvas(initial: true);
      } else {
        _currentIndex = restoreIndex.clamp(0, _canvases.length - 1);
        _activeSticker = null;

        // Instantly refresh and snapshot the active canvas so drawing is available immediately
        final active = _canvases[_currentIndex];
        active.forceRefreshLayers();
        active.updateSnapshot(includeBackground: false);

        // Stagger background frame layer redraws asynchronously to maintain smooth 60/120fps UI
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _refreshBackgroundCanvasesAsync();
        });
      }

      _isDirty = false;
      final String? existingThumb = data.meta.thumbnailPath;
      final bool hasThumbFile =
          existingThumb != null &&
          existingThumb.isNotEmpty &&
          File(existingThumb).existsSync();
      _hasThumbnailOnDisk = hasThumbFile;
      _needsThumbnailUpdate = !hasThumbFile && _hasVisualThumbnailContent;
      _autoSaveTimer?.cancel();
      _loadingProgressNotifier.value = 1.0;
      _loadingStatusNotifier.value = 'Ready!';
      await Future<void>.delayed(const Duration(milliseconds: 80));
    } else {
      _handleProjectLoadFailure();
    }

    _isLoadingProject = false;
    notifyListeners();
  }

  void _refreshBackgroundCanvasesAsync() async {
    // For large projects (e.g. 15+ frames), do not run background layer redraws all at once.
    // Thumbnails are loaded lazily as needed, avoiding GPU thrashing and memory spikes.
    if (_canvases.length > 15) return;

    for (int i = 0; i < _canvases.length; i++) {
      if (_isDisposed) return;
      if (i == _currentIndex) continue;
      await Future.delayed(const Duration(milliseconds: 15));
      if (_isDisposed) return;
      if (!_isLoadingProject && i < _canvases.length) {
        _canvases[i].forceRefreshLayers();
        _canvases[i].updateSnapshot(includeBackground: false);
      }
    }
  }

  bool get hasAnyDrawing {
    if (_templateFolder != null && _templateFolder!.isNotEmpty) return true;
    if (_templateFrameAssets.isNotEmpty) return true;
    if (_activeSticker != null) return true;
    if (_globalBackground.imagePath != null &&
        _globalBackground.imagePath!.isNotEmpty)
      return true;
    if (_canvases.length > 1) return true;

    for (final canvas in _canvases) {
      for (final layer in canvas.layers) {
        final effectiveHistory = layer.getEffectiveHistory();
        for (final content in effectiveHistory) {
          if (content is! EmptyContent) {
            return true;
          }
        }
      }
    }
    return false;
  }

  Completer<void>? _saveCompleter;
  bool _hasPendingStampSave = false;

  /// Writes EVERYTHING to disk now (stamps stickers, regenerates the
  /// thumbnail). Call before another screen reads/writes this project from
  /// disk (e.g. Project settings), otherwise edits made since the last 3s
  /// autosave are lost when the editor reloads afterwards.
  /// Marks the project thumbnail as out of date so the next immediate save
  /// (e.g. leaving the editor) re-renders it. Used after Project settings
  /// changes the background: the reload leaves nothing "dirty", so the list
  /// kept showing the old (white) thumbnail.
  void invalidateThumbnail() {
    _needsThumbnailUpdate = true;
  }

  Future<bool> flushToDisk() => saveProject(immediate: true, stampStickers: true, force: true);

  Future<bool> saveProject({
    bool immediate = false,
    bool stampStickers = false,
    bool force = false,
    bool allowThumbnail = true,
  }) async {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = null;

    if (stampStickers) {
      _hasPendingStampSave = true;
    }

    // Do not auto-save or dismiss active sticker while user is manipulating it
    if (_activeSticker != null && !stampStickers && !_hasPendingStampSave) {
      return false;
    }

    final bool willStamp =
        (stampStickers && _activeSticker != null) ||
        (_hasPendingStampSave && _activeSticker != null);
    // A project that failed to load is detached (no id). Don't create an
    // empty "Untitled" copy on close unless the user actually drew something.
    if (_projectLoadFailed && !_isDirty && !willStamp) {
      return true;
    }
    if (!force &&
        !_isDirty &&
        !(immediate && allowThumbnail && _needsThumbnailUpdate) &&
        !willStamp &&
        !_hasPendingSave &&
        !_isSaving &&
        _projectId != null) {
      return true;
    }

    if (_isSaving) {
      _hasPendingSave = true;
      while (_isSaving) {
        if (_saveCompleter != null) {
          try {
            await _saveCompleter!.future;
          } catch (_) {}
        } else {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
      return true;
    }

    final bool isManualOrImmediate = immediate || force;
    _isSaving = true;
    _saveCompleter = Completer<void>();

    try {
      do {
        final bool stamp = stampStickers || _hasPendingStampSave;
        _hasPendingSave = false;
        _hasPendingStampSave = false;
        await _performSave(
          stampStickers: stamp,
          generateThumbnail: allowThumbnail &&
              (isManualOrImmediate || _projectId == null || !_hasThumbnailOnDisk),
        );
        // Repeat only if edits/stamping happened while saving. Bursts of
        // lifecycle saves (inactive → hidden → paused) otherwise each forced
        // another full save + thumbnail render while the app was backgrounding.
      } while (_hasPendingSave && (_isDirty || _hasPendingStampSave));
      return true;
    } catch (e) {
      debugPrint('Error in saveProject: $e');
      return false;
    } finally {
      _isSaving = false;
      final completer = _saveCompleter;
      _saveCompleter = null;
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  Future<void> _performSave({
    bool stampStickers = false,
    bool generateThumbnail = true,
  }) async {
    if (stampStickers && _activeSticker != null) {
      stampActiveSticker();
    }
    if (_canvases.isEmpty) return;
    final int generationAtStart = _dirtyGeneration;

    final Map<String, dynamic> state = {
      'globalBackground': {
        'color': _globalBackground.color.value,
        'imagePath': _globalBackground.imagePath,
        'imageOpacity': _globalBackground.imageOpacity,
        'pattern': _globalBackground.pattern,
      },
      'aspectRatio': _aspectRatio,
      'fps': _fps,
      'projectName': _projectName,
      'exportType': _exportType,
      'strokeWidth': _globalStrokeWidth,
      'strokeColor': drawingController.drawConfig.value.color.value,
      'colorOpacity': _colorOpacity,
      'blurStrength': _blurStrength,
      'smudgeStrength': _smudgeStrength,
      'templateFolder': _templateFolder,
      'templateExtension': _templateExtension,
      'templateMode': _templateMode,
      'templateFrameCount': _templateFrameCount,
      'templateFrameAssets': List<String>.of(_templateFrameAssets),
      'enableStickers': _enableStickers,
      'userToggledStickers': _userToggledStickers,
      'isOnionEnabled': _isOnionEnabled,
      'onionColorMode': _onionColorMode,
      'onionLoop': _onionLoop,
      'onionBefore': _onionBefore,
      'onionAfter': _onionAfter,
      'onionOpacity': _onionOpacity,
      'onionSkip': _onionSkip,
      'isGridEnabled': _isGridEnabled,
      'gridOpacity': _gridOpacity,
      'gridVerticalSpacing': _gridVerticalSpacing,
      'gridHorizontalSpacing': _gridHorizontalSpacing,
      'audio': _audioState.toJson(),
      'previewAudioMuted': _previewAudioMuted,
      'lastFrameIndex': _currentIndex,
      'canvases': [],
    };

    // Serialise frame by frame, yielding to the event loop every ~8 ms.
    // Since Flutter 3.29 Dart shares Android's main thread, so serialising a
    // big project in one go blocked input and lifecycle binder calls
    // (activityTopResumedStateLost) long enough to cause ANRs on save-on-pause.
    // Snapshot the list so frames added/removed during a yield can't break the
    // loop; such edits bump _dirtyGeneration and trigger a follow-up save.
    final List<DrawingController> canvasesSnapshot =
        List<DrawingController>.of(_canvases);
    final List<Map<String, dynamic>> canvasesData = <Map<String, dynamic>>[];
    final Stopwatch sliceTimer = Stopwatch()..start();
    for (final controller in canvasesSnapshot) {
      final size = controller.drawConfig.value.size ?? Size.zero;
      canvasesData.add({
        'size': {'width': size.width, 'height': size.height},
        'backgroundColor': controller.backgroundColor.value,
        'strokeWidth': controller.drawConfig.value.strokeWidth,
        'strokeColor': controller.drawConfig.value.color.value,
        'layers': await controller.getLayersConfig(),
        'activeLayerId': controller.activeLayer.value?.id,
      });
      if (sliceTimer.elapsedMilliseconds >= 8) {
        await Future<void>.delayed(Duration.zero);
        sliceTimer.reset();
      }
    }
    state['canvases'] = canvasesData;

    List<int>? thumbBytes;
    if (generateThumbnail) {
      thumbBytes = await _generateSolidThumbnailBytes();
      if (thumbBytes == null && _canvases.isNotEmpty) {
        final snapshotImg = _canvases.first.realTimeSnapshot.value;
        if (snapshotImg != null) {
          final byteData = await snapshotImg.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (byteData != null) {
            thumbBytes = byteData.buffer.asUint8List();
          }
        }
      }
    }

    final savedId = await repository.saveProject(
      projectId: _projectId,
      title: _projectName,
      state: state,
      thumbnailBytes: thumbBytes,
    );
    _projectId ??= savedId;

    // Clean only if nothing changed while this save was running.
    _isDirty = _dirtyGeneration != generationAtStart;
    if (_isDirty && _autoSaveTimer == null) {
      _scheduleAutoSave();
    }
    if (thumbBytes != null && thumbBytes.isNotEmpty) {
      _hasThumbnailOnDisk = true;
    }
    if (generateThumbnail &&
        ((thumbBytes != null && thumbBytes.isNotEmpty) ||
            !_hasVisualThumbnailContent)) {
      _needsThumbnailUpdate = false;
    }
  }

  bool _hasCanvasVisualLayers(int canvasIndex, {required bool includeGuide}) {
    for (final layer in _canvases[canvasIndex].layers) {
      final bool isGuide =
          layer.isGuide || layer.name == 'Stencil Guide' || layer.name.contains('Guide');
      if (!layer.isVisible || isGuide != includeGuide) {
        continue;
      }
      for (final item in layer.getEffectiveHistory()) {
        if (item is! EmptyContent) return true;
      }
    }
    return false;
  }

  bool get _hasVisualThumbnailContent {
    if (_activeSticker != null) return true;
    if (_globalBackground.imagePath != null &&
        _globalBackground.imagePath!.isNotEmpty) {
      return true;
    }
    if (_globalBackground.pattern != null &&
        _globalBackground.pattern != 'none') {
      return true;
    }
    if (_globalBackground.color != Colors.white) return true;
    if (_templateFrameAssets.isNotEmpty) return true;

    final int limit = math.min(_canvases.length, 50);
    for (int f = 0; f < limit; f++) {
      if (_hasCanvasVisualLayers(f, includeGuide: false) ||
          _hasCanvasVisualLayers(f, includeGuide: true)) {
        return true;
      }
    }
    return false;
  }

  ({int index, bool includeGuide}) _findThumbnailTarget() {
    if (_canvases.isEmpty) return (index: 0, includeGuide: false);
    final int limit = math.min(_canvases.length, 50);
    for (int f = 0; f < limit; f++) {
      if (_hasCanvasVisualLayers(f, includeGuide: false)) {
        return (index: f, includeGuide: false);
      }
      if (_activeSticker != null && _currentIndex == f) {
        return (index: f, includeGuide: false);
      }
    }
    for (int f = 0; f < limit; f++) {
      if (_hasCanvasVisualLayers(f, includeGuide: true)) {
        return (index: f, includeGuide: true);
      }
    }
    return (index: 0, includeGuide: false);
  }

  Future<Uint8List?> _generateSolidThumbnailBytes() async {
    if (_canvases.isEmpty || !_hasVisualThumbnailContent) return null;
    try {
      final target = _findThumbnailTarget();
      final int thumbIdx = target.index;
      final controller = _canvases[thumbIdx];
      final Size? rawSize =
          controller.drawConfig.value.size ?? drawingControllerSize;
      final Size canvasSize =
          (rawSize != null && rawSize.width > 0 && rawSize.height > 0)
              ? rawSize
              : const Size(1920, 1080);

      final Color bgColor = PatternBackgroundHelper.getBaseColor(
        _globalBackground.pattern,
        _globalBackground.color,
      );

      return await ProjectThumbnailHelper.renderSnapshot(
        canvasSize: canvasSize,
        backgroundColor: bgColor,
        backgroundPattern: _globalBackground.pattern,
        backgroundImage: _globalBackground.image,
        backgroundImageOpacity: _globalBackground.imageOpacity,
        layers: controller.layers,
        includeGuideLayers: target.includeGuide,
        overlayPainter: (_activeSticker != null && _currentIndex == thumbIdx)
            ? (canvas, size) =>
                _drawActiveSticker(canvas, size, _activeSticker!)
            : null,
      );
    } catch (e) {
      debugPrint('Error generating solid thumbnail bytes: $e');
      return null;
    }
  }

  Future<DrawingController> _createControllerFromData(
    Map<String, dynamic> cMap, {
    bool loadImages = false,
    double? initialStrokeWidth,
    Color? initialColor,
  }) async {
    final controller = DrawingController();
    controller.backgroundColor = Color(cMap['backgroundColor'] as int);

    final double sWidth = (cMap['strokeWidth'] != null)
        ? (cMap['strokeWidth'] as num).toDouble()
        : (initialStrokeWidth ?? _globalStrokeWidth);
    final Color sColor = (cMap['strokeColor'] != null)
        ? Color(cMap['strokeColor'] as int)
        : (initialColor ?? Colors.black);

    Size? sSize;
    if (cMap['size'] != null) {
      final sMap = cMap['size'] as Map<String, dynamic>;
      sSize = Size(
        (sMap['width'] as num).toDouble(),
        (sMap['height'] as num).toDouble(),
      );
    }

    controller.drawConfig.value = controller.drawConfig.value.copyWith(
      strokeWidth: sWidth,
      color: sColor,
      size: sSize,
      contentType: FreehandLine,
    );

    final layersData = cMap['layers'] as List<dynamic>;
    controller.layers.clear();
    for (final lData in layersData) {
      final lMap = lData as Map<String, dynamic>;

      final historyData = lMap['history'] as List<dynamic>;
      final List<PaintContent> history = [];

      // Optimization & Crash Prevention: Identify latest raster content index in historyData
      int latestRasterDataIndex = -1;
      for (int i = historyData.length - 1; i >= 0; i--) {
        final hMap = historyData[i] as Map<String, dynamic>;
        final type = hMap['type'] as String?;
        if (type == 'SmudgeContent' || type == 'BlurContent') {
          latestRasterDataIndex = i;
          break;
        }
      }

      for (int i = 0; i < historyData.length; i++) {
        final hData = historyData[i];
        final hMap = hData as Map<String, dynamic>;
        final content = decodePaintContent(hMap['type'] as String, hMap);
        if (content != null) {
          // Only rehydrate image if requested (for active/nearby frames)
          // and if it is the latest raster state or non-raster content
          final bool shouldRehydrateImage =
              loadImages &&
              ((i == latestRasterDataIndex) ||
                  (content is! SmudgeContent && content is! BlurContent));
          if (shouldRehydrateImage) {
            await _rehydrateContent(content, hMap);
          }
          history.add(content);
        }
      }

      final int validIndex = (lMap['currentIndex'] as int? ?? history.length)
          .clamp(0, history.length);
      controller.layers.add(
        LayerData(
          id: lMap['id'] as String,
          name: lMap['name'] as String,
          isVisible: lMap['isVisible'] as bool,
          isLocked: lMap['isLocked'] as bool,
          isGuide:
              (lMap['isGuide'] as bool?) ??
              (lMap['name'] == 'Stencil Guide' ||
                  (lMap['name'] as String? ?? '').contains('Guide')),
          alphaLock: (lMap['alphaLock'] as bool?) ?? false,
          clipToBelow: (lMap['clipToBelow'] as bool?) ?? false,
          opacity: (lMap['opacity'] as num).toDouble(),
          blendMode: BlendMode.values[lMap['blendMode'] as int],
          history: history,
          currentIndex: validIndex,
          sessionStartIndex: validIndex,
        ),
      );
    }

    final activeLayerId = cMap['activeLayerId'] as String?;
    if (activeLayerId != null && controller.layers.isNotEmpty) {
      final matchedLayer = controller.layers
          .where((l) => l.id == activeLayerId)
          .firstOrNull;
      if (matchedLayer != null) {
        controller.activeLayer.value = matchedLayer;
      } else {
        controller.activeLayer.value = controller.layers.firstWhere(
          (l) => !l.isLocked,
          orElse: () => controller.layers.first,
        );
      }
    } else if (controller.layers.isNotEmpty) {
      controller.activeLayer.value = controller.layers.firstWhere(
        (l) => !l.isLocked,
        orElse: () => controller.layers.first,
      );
    }

    _setupCanvasController(controller);

    return controller;
  }

  Future<void> _rehydrateContent(
    PaintContent content,
    Map<String, dynamic> data,
  ) async {
    if (content is BlurContent ||
        content is SmudgeContent ||
        content is FillContent) {
      final String? base64Data = data['imageDataBase64'] as String?;
      if (base64Data != null && base64Data.isNotEmpty) {
        try {
          final Uint8List bytes = base64Decode(base64Data);
          final ui.Codec codec = await ui.instantiateImageCodec(bytes);
          final ui.FrameInfo frameInfo = await codec.getNextFrame();
          final ui.Image decodedImage = frameInfo.image;

          if (content is BlurContent) {
            content.image = decodedImage;
            content.cachedBase64Image = base64Data;
          } else if (content is SmudgeContent) {
            content.image = decodedImage;
            content.cachedBase64Image = base64Data;
          } else if (content is FillContent) {
            content.image = decodedImage;
          }
        } catch (e) {
          debugPrint('Failed to rehydrate ${content.contentType}: $e');
        }
      }
    } else if (content is ImageContent) {
      if (content.image == null) {
        final String? imageUrl = data['imageUrl'] as String?;
        if (imageUrl != null) {
          try {
            if (imageUrl.startsWith('http') || imageUrl.startsWith('https')) {
              content.image = await _getImage(imageUrl);
            } else if (imageUrl.startsWith('assets/')) {
              content.image = await _getAssetImage(imageUrl);
            } else {
              content.image = await _getFileImage(imageUrl);
            }
          } catch (e) {
            debugPrint('Failed to rehydrate ImageContent: $e');
          }
        }
      }
    } else if (content is GroupContent) {
      final List<dynamic> childrenData =
          data['children'] as List<dynamic>? ?? [];
      for (
        int i = 0;
        i < content.children.length && i < childrenData.length;
        i++
      ) {
        await _rehydrateContent(
          content.children[i],
          childrenData[i] as Map<String, dynamic>,
        );
      }
    } else if (content is ClippedHistoryContent) {
      final List<dynamic> historyData = data['history'] as List<dynamic>? ?? [];
      for (
        int i = 0;
        i < content.history.length && i < historyData.length;
        i++
      ) {
        await _rehydrateContent(
          content.history[i],
          historyData[i] as Map<String, dynamic>,
        );
      }
    } else if (content is ShapeStickerContent) {
      final Map<String, dynamic>? childData =
          data['child'] as Map<String, dynamic>?;
      if (childData != null) {
        await _rehydrateContent(content.child, childData);
      }
    } else if (content is OffsetContent) {
      final Map<String, dynamic>? childData =
          data['child'] as Map<String, dynamic>?;
      if (childData != null) {
        await _rehydrateContent(content.child, childData);
      }
    } else if (content is ClippedContent) {
      final Map<String, dynamic>? childData =
          data['child'] as Map<String, dynamic>?;
      if (childData != null) {
        await _rehydrateContent(content.child, childData);
      }
    }
  }

  void _setupCanvasController(DrawingController controller) {
    controller.backgroundSnapshotProvider = () => _globalBackground.image;
    controller.drawConfig.addListener(_onDrawConfigChanged);
    controller.interceptDraw = _createInterceptDraw(controller);
    controller.activeOverlayPainter = (canvas, size) {
      if (_activeSticker != null &&
          _canvases.indexOf(controller) == _currentIndex) {
        _drawActiveSticker(canvas, size, _activeSticker!);
      }
    };
    controller.activeLayer.addListener(() {
      if (_activeSticker != null &&
          _canvases.indexOf(controller) == _currentIndex) {
        stampActiveSticker();
      }
    });
    controller.addListener(() {
      markDirty();
    });
    controller.realTimeSnapshot.addListener(() {
      if (_isDisposed) return;
      final idx = _canvases.indexOf(controller);
      if (idx != -1) {
        if (_canvasNeedsImageHydration(controller)) {
          return;
        }
        final snapshot = controller.realTimeSnapshot.value;
        if (snapshot != null) {
          try {
            _recordThumbnailUsage(idx, snapshot.clone());
          } catch (_) {
            _recordThumbnailUsage(idx, snapshot);
          }
        } else {
          final old = _thumbnails[idx];
          _thumbnails[idx] = null;
          try {
            old?.dispose();
          } catch (_) {}
          _thumbnailLru.remove(idx);
        }
        _scheduleThumbnailNotification();
      }
    });
  }

  bool _canvasNeedsImageHydration(DrawingController canvas) {
    for (final layer in canvas.layers) {
      for (final content in layer.history) {
        if (_contentNeedsImageHydration(content)) {
          return true;
        }
      }
    }
    return false;
  }

  bool _contentNeedsImageHydration(PaintContent content) {
    if (content is ImageContent) {
      return content.image == null &&
          content.imageUrl != null &&
          content.imageUrl!.isNotEmpty;
    } else if (content is ShapeStickerContent) {
      return _contentNeedsImageHydration(content.child);
    } else if (content is OffsetContent) {
      return _contentNeedsImageHydration(content.child);
    } else if (content is ClippedContent) {
      return _contentNeedsImageHydration(content.child);
    } else if (content is GroupContent) {
      for (final child in content.children) {
        if (_contentNeedsImageHydration(child)) return true;
      }
    } else if (content is ClippedHistoryContent) {
      for (final item in content.history) {
        if (_contentNeedsImageHydration(item)) return true;
      }
    }
    return false;
  }

  void _addNewCanvas({bool initial = false, int? atIndex}) {
    if (fastScrollNotifier.value.isVisible) {
      fastScrollNotifier.value = fastScrollNotifier.value.copyWith(
        isVisible: false,
      );
    }
    final controller = DrawingController();
    controller.drawConfig.value = controller.drawConfig.value.copyWith(
      strokeWidth: _globalStrokeWidth,
      size: drawingControllerSize,
    );

    _setupCanvasController(controller);

    if (initial) {
      _canvases.add(controller);
      _thumbnails.add(null);
      _frameImagePaths.add(null);
      _currentIndex = 0;
    } else {
      if (_activeSticker != null) {
        stampActiveSticker();
      }
      final targetIndex = atIndex ?? _canvases.length;
      _canvases.insert(targetIndex, controller);
      _thumbnails.insert(targetIndex, null);
      _frameImagePaths.insert(targetIndex, null);
      _currentIndex = targetIndex;
      markDirty();
    }
    _thumbnailLru.clear();
    _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    notifyListeners();
  }

  /// Space the canvas is fitted into (set by the canvas area on layout).
  Size? canvasViewportSize;

  bool _isResizingCanvas = false;
  bool get isResizingCanvas => _isResizingCanvas;

  /// Changes the canvas aspect ratio of every frame. Drawings stay centred
  /// and keep their size (parts outside stay and return if it grows again),
  /// or with [fit] are scaled so the whole old canvas fits. Returns false
  /// when nothing changed.
  Future<bool> resizeCanvas(double ratio, {bool fit = false}) async {
    if (_isDisposed || _isResizingCanvas) return false;
    if (!ratio.isFinite || ratio < 0.05 || _canvases.isEmpty) return false;
    if ((ratio - aspectRatio).abs() < 0.001) return false;
    final Size? current = drawingController.drawConfig.value.size ??
        drawingControllerSize;
    if (current == null || current.isEmpty) return false;

    _isResizingCanvas = true;
    try {
      if (_activeSticker != null) stampActiveSticker();
      if (drawingController.hasPaintingContent) drawingController.cancelDraw();

      final Size box = (canvasViewportSize != null && !canvasViewportSize!.isEmpty)
          ? canvasViewportSize!
          : current;
      final Size target = CanvasShift.fit(box, ratio);
      await CanvasShift.shiftFrames(
        List<DrawingController>.of(_canvases),
        target: target,
        fallback: current,
        fitContent: fit,
        isCancelled: () => _isDisposed,
      );
      if (_isDisposed) return false;
      _hasCheckedLegacyScale = true;
      _aspectRatio = ratio;
      markDirty();
      notifyListeners();
      await flushToDisk();
      invalidateThumbnail();
      return true;
    } finally {
      _isResizingCanvas = false;
    }
  }

  Size? get drawingControllerSize {
    if (_canvases.isNotEmpty) {
      return _canvases.first.drawConfig.value.size;
    }
    return null;
  }

  // Frame manipulation methods
  void selectCanvas(int index) {
    if (fastScrollNotifier.value.isVisible) {
      fastScrollNotifier.value = fastScrollNotifier.value.copyWith(
        isVisible: false,
      );
    }
    if (index >= 0 && index < _canvases.length) {
      if (_activeSticker != null) {
        stampActiveSticker();
      }
      _currentIndex = index;
      final currentCanvas = _canvases[index];

      // 1. Immediately switch the active canvas and notify UI so the frame index,
      // timeline selection, and vector strokes appear INSTANTLY with 0ms lag!
      currentCanvas.forceRefreshLayers();
      _ensureWritableActiveLayer(currentCanvas);
      notifyListeners();

      // 2. Hydrate images for the selected frame in parallel if needed
      final bool needsHydration = _canvasNeedsImageHydration(currentCanvas);
      if (needsHydration) {
        _ensureCanvasImagesLoaded(currentCanvas).then((_) {
          if (_isDisposed || _currentIndex != index) return;
          currentCanvas.forceRefreshLayers();
          currentCanvas.updateSnapshot(includeBackground: false);
          notifyListeners();
        });
      } else {
        currentCanvas.updateSnapshot(includeBackground: false);
      }

      _preloadAdjacentCanvases(index);
      _evictDistantCanvasImages(index);
    }
  }

  final Set<int> _pendingThumbnailLoads = {};
  final List<int> _thumbnailQueue = [];
  final Set<int> _thumbnailLru = <int>{};
  static const int _maxCachedThumbnails = 32;
  int _activeThumbnailJobs = 0;
  static const int _maxConcurrentThumbnailJobs = 1;
  Timer? _thumbnailNotifyDebounce;
  bool _isLifecyclePaused = false;

  /// Pauses background GPU bakes and lazy timeline thumbnail jobs when the
  /// host Activity becomes inactive or backgrounded, preventing `1.raster`
  /// contention during Android `SurfaceDestroyed`.
  void setLifecyclePaused(bool paused) {
    if (_isLifecyclePaused == paused) return;
    _isLifecyclePaused = paused;
    if (paused) {
      _thumbnailNotifyDebounce?.cancel();
      _thumbnailNotifyDebounce = null;
    } else {
      _processThumbnailQueue();
    }
    for (final DrawingController c in _canvases) {
      c.setLifecyclePaused(paused);
    }
  }

  @visibleForTesting
  void recordThumbnailUsageForTesting(int index, ui.Image image) =>
      _recordThumbnailUsage(index, image);

  void _recordThumbnailUsage(int index, ui.Image image) {
    if (_isDisposed || index < 0 || index >= _thumbnails.length) {
      try {
        image.dispose();
      } catch (_) {}
      return;
    }

    final oldThumb = _thumbnails[index];
    if (oldThumb != null && oldThumb != image) {
      try {
        oldThumb.dispose();
      } catch (_) {}
    }

    _thumbnails[index] = image;
    _thumbnailLru.remove(index);
    _thumbnailLru.add(index);

    // Evict least-recently-used thumbnails if capacity exceeded (keeping active and neighbor frames)
    while (_thumbnailLru.length > _maxCachedThumbnails) {
      final evictCandidates = _thumbnailLru
          .where(
            (idx) => idx != _currentIndex && (idx - _currentIndex).abs() > 3,
          )
          .toList();
      if (evictCandidates.isEmpty) break;
      final evictIdx = evictCandidates.first;
      _thumbnailLru.remove(evictIdx);
      if (evictIdx >= 0 && evictIdx < _thumbnails.length) {
        final evictedImage = _thumbnails[evictIdx];
        _thumbnails[evictIdx] = null;
        try {
          evictedImage?.dispose();
        } catch (_) {}
      }
    }
  }

  void _scheduleThumbnailNotification() {
    if (_isDisposed || _isLifecyclePaused) return;
    if (_thumbnailNotifyDebounce?.isActive ?? false) return;
    _thumbnailNotifyDebounce = Timer(const Duration(milliseconds: 200), () {
      if (!_isDisposed && !_isLifecyclePaused) {
        notifyListeners();
      }
    });
  }

  void _processThumbnailQueue() {
    if (_isDisposed || _isLifecyclePaused) return;
    while (_activeThumbnailJobs < _maxConcurrentThumbnailJobs &&
        _thumbnailQueue.isNotEmpty) {
      final nextIndex = _thumbnailQueue.removeAt(0);
      _activeThumbnailJobs++;
      _loadThumbnailAsync(nextIndex).whenComplete(() {
        _activeThumbnailJobs--;
        if (_isDisposed || _isLifecyclePaused) return;
        Future<void>.delayed(const Duration(milliseconds: 16), () {
          _processThumbnailQueue();
        });
      });
    }
  }

  void requestThumbnail(int index) {
    if (index < 0 || index >= _canvases.length || _thumbnails[index] != null)
      return;
    if (_pendingThumbnailLoads.contains(index)) return;
    _pendingThumbnailLoads.add(index);

    // Prioritize visible item at the front of queue
    _thumbnailQueue.insert(0, index);

    // Bound queue size to prevent massive backlogs during fast flings across 400+ frames
    if (_thumbnailQueue.length > 20) {
      final dropped = _thumbnailQueue.removeLast();
      _pendingThumbnailLoads.remove(dropped);
    }

    _processThumbnailQueue();
  }

  static (int?, int?) _calculateThumbnailTargetDimensions(
    Uint8List bytes,
    double fallbackAspectRatio,
  ) {
    int? imgWidth;
    int? imgHeight;

    if (bytes.length >= 24 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      imgWidth =
          (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];
      imgHeight =
          (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
    } else if (bytes.length >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      int offset = 2;
      while (offset + 9 < bytes.length) {
        if (bytes[offset] == 0xFF) {
          final marker = bytes[offset + 1];
          if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
            imgHeight = (bytes[offset + 5] << 8) | bytes[offset + 6];
            imgWidth = (bytes[offset + 7] << 8) | bytes[offset + 8];
            break;
          }
          final length = (bytes[offset + 2] << 8) | bytes[offset + 3];
          offset += 2 + length;
        } else {
          offset++;
        }
      }
    }

    const int maxThumbSide = 80;
    if (imgWidth != null &&
        imgHeight != null &&
        imgWidth > 0 &&
        imgHeight > 0) {
      if (imgWidth >= imgHeight) {
        return (maxThumbSide, null);
      } else {
        return (null, maxThumbSide);
      }
    }

    if (fallbackAspectRatio >= 1.0) {
      return (maxThumbSide, null);
    } else {
      return (null, maxThumbSide);
    }
  }

  Future<void> _loadThumbnailAsync(int index) async {
    try {
      if (_isDisposed ||
          index >= _canvases.length ||
          _thumbnails[index] != null)
        return;
      final canvas = _canvases[index];

      // 1. Check if canvas has a video/image layer with imageUrl
      String? targetImagePath;
      for (final layer in canvas.layers) {
        for (final content in layer.history) {
          if (content is ImageContent && content.imageUrl != null) {
            targetImagePath = content.imageUrl;
            break;
          }
        }
        if (targetImagePath != null) break;
      }

      if (targetImagePath != null) {
        final file = File(targetImagePath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          final (targetW, targetH) = _calculateThumbnailTargetDimensions(
            bytes,
            _aspectRatio,
          );
          final codec = await ui.instantiateImageCodec(
            bytes,
            targetWidth: targetW,
            targetHeight: targetH,
          );
          final fi = await codec.getNextFrame();

          try {
            final Size canvasSize =
                canvas.drawConfig.value.size ??
                drawingControllerSize ??
                (aspectRatio >= 1.0
                    ? Size(1080 * aspectRatio, 1080)
                    : Size(1080, 1080 / aspectRatio));
            const double maxSide = 80.0;
            final double scale = maxSide / canvasSize.longestSide;
            final Size renderSize = canvasSize * scale;

            final recorder = ui.PictureRecorder();
            final c = Canvas(recorder, Offset.zero & renderSize);

            // Draw base video/photo image fitted within canvas bounds
            paintImage(
              canvas: c,
              rect: Offset.zero & renderSize,
              image: fi.image,
              fit: BoxFit.contain,
            );

            // Draw vector strokes on top, scaled to thumbnail
            c.save();
            c.scale(scale);
            compositeLayers(
              c,
              Offset.zero & canvasSize,
              canvas.layers,
              drawContent: (cv, layer) => layer.drawHistory(cv, canvasSize, false),
            );
            c.restore();

            final picture = recorder.endRecording();
            final compositedImage = await picture.toImage(
              renderSize.width.round().clamp(1, 4096),
              renderSize.height.round().clamp(1, 4096),
            );
            picture.dispose();
            fi.image.dispose();
            if (!_isDisposed && index < _thumbnails.length) {
              _recordThumbnailUsage(index, compositedImage);
              _scheduleThumbnailNotification();
            } else {
              try {
                compositedImage.dispose();
              } catch (_) {}
            }
            return;
          } catch (e) {
            debugPrint('Error compositing thumbnail strokes: $e');
            try {
              fi.image.dispose();
            } catch (_) {}
          }
        }
      }

      // 2. Pure vector drawing canvas: generate a lightweight snapshot asynchronously
      if (!_canvasNeedsImageHydration(canvas)) {
        final img = await _generateCanvasThumbnailImage(canvas);
        if (img != null) {
          if (!_isDisposed && index < _thumbnails.length) {
            _recordThumbnailUsage(index, img);
            _scheduleThumbnailNotification();
          } else {
            try {
              img.dispose();
            } catch (_) {}
          }
        }
      }
    } catch (e) {
      debugPrint('Failed to load lazy thumbnail for index $index: $e');
    } finally {
      _pendingThumbnailLoads.remove(index);
    }
  }

  Future<ui.Image?> _generateCanvasThumbnailImage(
    DrawingController canvas,
  ) async {
    final Size? size = canvas.drawConfig.value.size ?? drawingControllerSize;
    if (size == null || size.isEmpty) return null;

    const double maxSide = 80.0;
    final double scale = maxSide / size.longestSide;
    final Size renderSize = size * scale;

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas c = Canvas(recorder, Offset.zero & renderSize);
    c.scale(scale);

    c.saveLayer(Offset.zero & size, Paint());
    compositeLayers(
      c,
      Offset.zero & size,
      canvas.layers,
      drawContent: (cv, layer) => layer.drawHistory(cv, size, false),
    );
    c.restore();

    final ui.Picture picture = recorder.endRecording();
    try {
      final img = await picture.toImage(
        renderSize.width.round().clamp(1, 200),
        renderSize.height.round().clamp(1, 200),
      );
      return img;
    } catch (_) {
      return null;
    } finally {
      try {
        picture.dispose();
      } catch (_) {}
    }
  }

  final Map<DrawingController, Completer<void>> _activeHydrations = {};

  Future<void> _ensureCanvasImagesLoaded(DrawingController canvas) async {
    if (_isDisposed || !_canvasNeedsImageHydration(canvas)) return;
    final existing = _activeHydrations[canvas];
    if (existing != null) {
      await existing.future;
      return;
    }

    final completer = Completer<void>();
    _activeHydrations[canvas] = completer;

    try {
      for (final layer in List<LayerData>.from(canvas.layers)) {
        if (_isDisposed) return;
        for (final content in List<PaintContent>.from(layer.history)) {
          if (_isDisposed) return;
          await _ensureContentImageLoaded(content);
        }
      }
      if (!_isDisposed && _canvases.contains(canvas)) {
        canvas.forceRefreshLayers();
      }
    } finally {
      _activeHydrations.remove(canvas);
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  Future<void> _ensureContentImageLoaded(PaintContent content) async {
    if (content is ImageContent) {
      if (content.image == null &&
          content.imageUrl != null &&
          content.imageUrl!.isNotEmpty) {
        try {
          if (content.imageUrl!.startsWith('http') ||
              content.imageUrl!.startsWith('https')) {
            content.image = await _getImage(content.imageUrl!);
          } else if (content.imageUrl!.startsWith('assets/')) {
            content.image = await _getAssetImage(content.imageUrl!);
          } else {
            content.image = await _getFileImage(content.imageUrl!);
          }
        } catch (e) {
          debugPrint('Error loading image content on demand: $e');
        }
      }
    } else if (content is FillContent) {
      if (content.image == null &&
          content.cachedBase64Image != null &&
          content.cachedBase64Image!.isNotEmpty) {
        try {
          final Uint8List bytes = base64Decode(content.cachedBase64Image!);
          final ui.Codec codec = await ui.instantiateImageCodec(bytes);
          final ui.FrameInfo fi = await codec.getNextFrame();
          content.image = fi.image;
        } catch (e) {
          debugPrint('Error loading fill image on demand: $e');
        }
      }
    } else if (content is ShapeStickerContent) {
      await _ensureContentImageLoaded(content.child);
    } else if (content is OffsetContent) {
      await _ensureContentImageLoaded(content.child);
    } else if (content is ClippedContent) {
      await _ensureContentImageLoaded(content.child);
    } else if (content is GroupContent) {
      for (final child in content.children) {
        await _ensureContentImageLoaded(child);
      }
    } else if (content is ClippedHistoryContent) {
      for (final item in content.history) {
        await _ensureContentImageLoaded(item);
      }
    }
  }

  void _preloadAdjacentCanvases(int centerIndex) {
    final int before = math.max(0, centerIndex - math.max(_onionBefore, 3));
    final int after = math.min(
      _canvases.length - 1,
      centerIndex + math.max(_onionAfter, 5),
    );
    for (int i = before; i <= after; i++) {
      if (i != centerIndex) {
        _ensureCanvasImagesLoaded(_canvases[i]);
      }
    }
  }

  Future<void> ensureCanvasImagesLoaded(int index) async {
    if (index >= 0 && index < _canvases.length) {
      await _ensureCanvasImagesLoaded(_canvases[index]);
    }
  }

  void _evictContentImages(PaintContent content) {
    if (content is ImageContent &&
        content.imageUrl != null &&
        content.image != null) {
      final imgToDispose = content.image;
      content.image = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          imgToDispose?.dispose();
        } catch (_) {}
      });
    } else if (content is FillContent &&
        content.cachedBase64Image != null &&
        content.image != null) {
      final imgToDispose = content.image;
      content.image = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          imgToDispose?.dispose();
        } catch (_) {}
      });
    } else if (content is ShapeStickerContent) {
      _evictContentImages(content.child);
    } else if (content is OffsetContent) {
      _evictContentImages(content.child);
    } else if (content is ClippedContent) {
      _evictContentImages(content.child);
    } else if (content is GroupContent) {
      for (final child in content.children) {
        _evictContentImages(child);
      }
    } else if (content is ClippedHistoryContent) {
      for (final child in content.history) {
        _evictContentImages(child);
      }
    }
  }

  void evictCanvasImages(int index) {
    if (index >= 0 && index < _canvases.length && index != _currentIndex) {
      final canvas = _canvases[index];
      for (final layer in canvas.layers) {
        for (final content in layer.history) {
          _evictContentImages(content);
        }
      }
    }
  }

  void _evictDistantCanvasImages(int centerIndex) {
    if (_canvases.length < 10) return;
    for (int i = 0; i < _canvases.length; i++) {
      if ((i - centerIndex).abs() > 6 && i != centerIndex) {
        final canvas = _canvases[i];
        for (final layer in canvas.layers) {
          for (final content in layer.history) {
            _evictContentImages(content);
          }
        }
      }
    }
  }

  void addFrame() {
    _addNewCanvas(atIndex: _canvases.length);
    AnalyticsService.instance.logFrameAction(
      action: 'add_frame',
      frameIndex: _canvases.length - 1,
      totalFrames: _canvases.length,
    );
  }

  void addFrameAt(int index, {bool isRight = true}) {
    final targetIndex = isRight ? (index + 1) : index;
    _addNewCanvas(atIndex: targetIndex);
    AnalyticsService.instance.logFrameAction(
      action: 'add_frame_at',
      frameIndex: targetIndex,
      totalFrames: _canvases.length,
    );
  }

  Future<void> importVideoFrames(List<String> framePaths) async {
    if (framePaths.isEmpty) return;
    if (_activeSticker != null) {
      stampActiveSticker();
    }

    final String projId = _projectId ?? repository.generateId();
    _projectId ??= projId;

    List<String> effectivePaths = framePaths;
    try {
      final Directory projDir = await repository.getProjectDirectory(projId);
      final Directory assetsDir = Directory('${projDir.path}/assets');
      if (!await assetsDir.exists()) {
        await assetsDir.create(recursive: true);
      }

      final sourceDir = File(framePaths.first).parent;
      if (!sourceDir.path.startsWith(projDir.path) &&
          await sourceDir.exists()) {
        final folderName = sourceDir.uri.pathSegments
            .where((s) => s.isNotEmpty)
            .last;
        final Directory destDir = Directory('${assetsDir.path}/$folderName');
        if (await destDir.exists()) {
          try {
            await destDir.delete(recursive: true);
          } catch (_) {}
        }
        try {
          // Fast atomic directory move (1ms) across directory tree without copying individual files
          await sourceDir.rename(destDir.path);
          effectivePaths = framePaths
              .map((p) => p.replaceFirst(sourceDir.path, destDir.path))
              .toList();
        } catch (_) {
          effectivePaths = framePaths;
        }
      }
    } catch (e) {
      debugPrint('Error relocating video frame directory: $e');
    }

    final int targetStartIndex = _currentIndex.clamp(
      0,
      _canvases.isNotEmpty ? _canvases.length - 1 : 0,
    );

    for (int i = 0; i < effectivePaths.length; i++) {
      final path = effectivePaths[i];
      try {
        final File file = File(path);
        if (!await file.exists()) continue;
        ui.Image? fullImage;
        ui.Image? compactThumb;

        if (i < 6) {
          final Uint8List bytes = await file.readAsBytes();
          if (i <= 2) {
            final ui.Codec fullCodec = await ui.instantiateImageCodec(bytes);
            final ui.FrameInfo fullFi = await fullCodec.getNextFrame();
            fullImage = fullFi.image;
          }

          final (targetW, targetH) = _calculateThumbnailTargetDimensions(
            bytes,
            _aspectRatio,
          );
          final thumbCodec = await ui.instantiateImageCodec(
            bytes,
            targetWidth: targetW,
            targetHeight: targetH,
          );
          final thumbFi = await thumbCodec.getNextFrame();
          compactThumb = thumbFi.image;
        }

        final imageContent = ImageContent(fullImage, imageUrl: path);
        imageContent.startPoint = Offset.zero;
        imageContent.size = Offset.zero;

        final int frameIndex = targetStartIndex + i;

        if (frameIndex < _canvases.length) {
          // Existing frame: assign video frame to dedicated Video Layer without triggering GPU snapshot flood
          final existingCanvas = _canvases[frameIndex];
          existingCanvas.setVideoLayer(
            imageContent,
            updateCanvasSnapshot: false,
            notify: false,
          );
          if (frameIndex < _thumbnails.length) {
            final oldThumb = _thumbnails[frameIndex];
            if (oldThumb != null && oldThumb != compactThumb) {
              try {
                oldThumb.dispose();
              } catch (_) {}
            }
            _thumbnails[frameIndex] = compactThumb;
            if (compactThumb != null) {
              _thumbnailLru.add(frameIndex);
            }
          } else {
            _thumbnails.add(compactThumb);
            if (compactThumb != null) {
              _thumbnailLru.add(frameIndex);
            }
          }
          if (frameIndex < _frameImagePaths.length) {
            _frameImagePaths[frameIndex] = path;
          } else {
            _frameImagePaths.add(path);
          }
        } else {
          // Additional frame: create new canvas frame with dedicated Video Layer and active Drawing layer
          final newCanvas = DrawingController();
          newCanvas.drawConfig.value = newCanvas.drawConfig.value.copyWith(
            strokeWidth: _globalStrokeWidth,
            size: drawingControllerSize,
          );
          _setupCanvasController(newCanvas);

          newCanvas.setVideoLayer(
            imageContent,
            updateCanvasSnapshot: false,
            notify: false,
          );
          _canvases.add(newCanvas);
          _thumbnails.add(compactThumb);
          if (compactThumb != null) {
            _thumbnailLru.add(frameIndex);
          }
          _frameImagePaths.add(path);
        }
      } catch (e) {
        debugPrint('Error importing video frame $path: $e');
      }
    }

    _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    if (_canvases.isNotEmpty) {
      selectCanvas(targetStartIndex.clamp(0, _canvases.length - 1));
    }
    _isDirty = true;
    _dirtyGeneration++;
    notifyListeners();
  }

  void deleteFrame(int index) {
    if (_canvases.length <= 1) return;
    if (_activeSticker != null) {
      if (index != _currentIndex) {
        stampActiveSticker();
      } else {
        _activeSticker = null;
        _clearActiveStickerHistory();
      }
    }
    final controller = _canvases.removeAt(index);
    controller.drawConfig.removeListener(_onDrawConfigChanged);
    controller.dispose();
    final oldThumb = _thumbnails.removeAt(index);
    try {
      oldThumb?.dispose();
    } catch (_) {}
    if (index < _frameImagePaths.length) {
      _frameImagePaths.removeAt(index);
    }
    _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    _thumbnailLru.clear();

    if (_currentIndex >= _canvases.length) {
      _currentIndex = _canvases.length - 1;
    }
    AnalyticsService.instance.logFrameAction(
      action: 'delete_frame',
      frameIndex: index,
      totalFrames: _canvases.length,
    );
    markDirty();
    notifyListeners();
  }

  void reorderFrames(int oldIndex, int newIndex) {
    if (_activeSticker != null) {
      stampActiveSticker();
    }
    if (oldIndex < newIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;

    AnalyticsService.instance.logFrameAction(
      action: 'reorder_frames',
      totalFrames: _canvases.length,
    );

    final controller = _canvases.removeAt(oldIndex);
    _canvases.insert(newIndex, controller);

    final thumb = _thumbnails.removeAt(oldIndex);
    _thumbnails.insert(newIndex, thumb);

    if (oldIndex < _frameImagePaths.length) {
      final path = _frameImagePaths.removeAt(oldIndex);
      _frameImagePaths.insert(newIndex.clamp(0, _frameImagePaths.length), path);
    }

    _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    _thumbnailLru.clear();

    if (_currentIndex == oldIndex) {
      _currentIndex = newIndex;
    } else if (_currentIndex > oldIndex && _currentIndex <= newIndex) {
      _currentIndex -= 1;
    } else if (_currentIndex < oldIndex && _currentIndex >= newIndex) {
      _currentIndex += 1;
    }
    markDirty();
    notifyListeners();
  }

  void applyFramesOrder(List<int> order, int activeIndex) {
    if (_activeSticker != null) {
      stampActiveSticker();
    }
    if (order.length != _canvases.length) return;
    final List<DrawingController> newCanvases = [];
    final List<ui.Image?> newThumbs = [];
    final List<String?> newPaths = [];
    for (final idx in order) {
      newCanvases.add(_canvases[idx]);
      newThumbs.add(_thumbnails[idx]);
      newPaths.add(
        idx < _frameImagePaths.length ? _frameImagePaths[idx] : null,
      );
    }
    _canvases.clear();
    _canvases.addAll(newCanvases);
    _thumbnails.clear();
    _thumbnails.addAll(newThumbs);
    _frameImagePaths.clear();
    _frameImagePaths.addAll(newPaths);
    _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    _thumbnailLru.clear();
    _currentIndex = activeIndex.clamp(0, _canvases.length - 1);
    markDirty();
    notifyListeners();
  }

  void duplicateFrame(int index) async {
    if (_activeSticker != null) {
      stampActiveSticker();
    }
    final source = _canvases[index];
    final duplicated = DrawingController();
    duplicated.backgroundColor = source.backgroundColor;
    duplicated.drawConfig.value = source.drawConfig.value;

    final layersJson = await source.getLayersConfig();
    duplicated.layers.clear();
    for (final lData in layersJson) {
      final lMap = lData;
      final historyData = lMap['history'] as List<dynamic>;
      final List<PaintContent> history = [];
      for (final hData in historyData) {
        final hMap = hData as Map<String, dynamic>;
        final content = decodePaintContent(hMap['type'] as String, hMap);
        if (content != null) {
          await _rehydrateContent(content, hMap);
          history.add(content);
        }
      }
      duplicated.layers.add(
        LayerData(
          id: 'layer_${DateTime.now().millisecondsSinceEpoch}_${math.Random().nextInt(100)}',
          name: lMap['name'] as String,
          isVisible: lMap['isVisible'] as bool,
          isLocked: lMap['isLocked'] as bool,
          isGuide: (lMap['isGuide'] as bool?) ?? false,
          alphaLock: (lMap['alphaLock'] as bool?) ?? false,
          clipToBelow: (lMap['clipToBelow'] as bool?) ?? false,
          opacity: (lMap['opacity'] as num).toDouble(),
          blendMode: BlendMode.values[lMap['blendMode'] as int],
          history: history,
          currentIndex: lMap['currentIndex'] as int,
        ),
      );
    }

    final activeId = source.activeLayer.value?.id;
    if (activeId != null && duplicated.layers.isNotEmpty) {
      duplicated.activeLayer.value = duplicated.layers.firstWhere(
        (l) => l.name == source.activeLayer.value?.name,
        orElse: () => duplicated.layers.first,
      );
    } else if (duplicated.layers.isNotEmpty) {
      duplicated.activeLayer.value = duplicated.layers.first;
    }

    _setupCanvasController(duplicated);
    duplicated.updateSnapshot(includeBackground: false);

    _canvases.insert(index + 1, duplicated);
    _thumbnails.insert(index + 1, null);
    final p = (index < _frameImagePaths.length)
        ? _frameImagePaths[index]
        : null;
    _frameImagePaths.insert(index + 1, p);
    _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    _thumbnailLru.clear();
    _currentIndex = index + 1;
    markDirty();
    notifyListeners();
  }

  /// Generates [betweenCount] smooth in-between frames between [startIndex] and
  /// [endIndex] using [AutoBetweenPlan] without blocking the UI or pre-allocating
  /// eager thumbnails for every generated frame.
  ///
  /// Returns the number of frames generated (0 if indices are invalid).
  Future<int> generateAutoBetweenFrames({
    required int startIndex,
    required int endIndex,
    required int betweenCount,
    TweenEasing easing = TweenEasing.easeInOut,
    bool replaceExistingBetween = false,
    bool fadeUnmatched = true,
  }) async {
    if (_isDisposed || _canvases.length < 2) return 0;
    if (startIndex < 0 ||
        endIndex >= _canvases.length ||
        startIndex >= endIndex ||
        betweenCount < 1) {
      return 0;
    }

    if (_activeSticker != null) {
      stampActiveSticker();
    }

    final DrawingController startCanvas = _canvases[startIndex];
    final DrawingController endCanvas = _canvases[endIndex];

    // Hydrate source keyframes if they carry unloaded images
    if (_canvasNeedsImageHydration(startCanvas)) {
      await _ensureCanvasImagesLoaded(startCanvas);
    }
    if (_canvasNeedsImageHydration(endCanvas)) {
      await _ensureCanvasImagesLoaded(endCanvas);
    }
    if (_isDisposed) return 0;

    final AutoBetweenPlan plan = AutoBetweenPlan.fromCanvases(
      startCanvas,
      endCanvas,
      fadeUnmatched: fadeUnmatched,
    );

    final Size? targetSize =
        startCanvas.drawConfig.value.size ??
        endCanvas.drawConfig.value.size ??
        drawingControllerSize;
    final DrawConfig baseConfig = startCanvas.drawConfig.value;
    final List<DrawingController> generated = [];

    for (int step = 1; step <= betweenCount; step++) {
      final double u = step / (betweenCount + 1);
      final double t = easing.transform(u);

      final DrawingController frame = DrawingController();
      frame.backgroundColor =
          Color.lerp(
            startCanvas.backgroundColor,
            endCanvas.backgroundColor,
            t,
          ) ??
          startCanvas.backgroundColor;
      frame.drawConfig.value = baseConfig.copyWith(
        strokeWidth: _globalStrokeWidth,
        size: targetSize,
      );

      final List<LayerData> layers = plan.buildLayersAt(
        t,
        cloneRasterImages: true,
        frameSeed: step,
      );
      frame.layers
        ..clear()
        ..addAll(layers);

      if (frame.layers.isNotEmpty) {
        frame.activeLayer.value = frame.layers.firstWhere(
          (l) =>
              !l.isLocked &&
              !l.isGuide &&
              l.name != 'Video Layer' &&
              !l.id.startsWith('video_layer_'),
          orElse: () => frame.layers.first,
        );
      }

      _setupCanvasController(frame);
      generated.add(frame);

      // Yield periodically for large batches so UI stays responsive at 60fps
      if (betweenCount > 12 && step % 8 == 0) {
        await Future<void>.delayed(Duration.zero);
        if (_isDisposed) {
          for (final c in generated) {
            c.drawConfig.removeListener(_onDrawConfigChanged);
            c.dispose();
          }
          return 0;
        }
      }
    }

    // Clear previous undo record and any queued lazy thumbnails whose indices will shift
    _clearAutoBetweenUndo();
    _thumbnailQueue.clear();
    _pendingThumbnailLoads.clear();

    final int insertAt = startIndex + 1;
    final int previousIndex = _currentIndex;
    final List<DrawingController> replacedControllers = [];
    final List<String?> replacedPaths = [];

    // Optionally remove existing intermediate frames strictly between start and end
    if (replaceExistingBetween && endIndex > startIndex + 1) {
      final int removeCount = endIndex - startIndex - 1;
      for (int r = 0; r < removeCount; r++) {
        final removed = _canvases.removeAt(insertAt);
        replacedControllers.add(removed);
        if (insertAt < _thumbnails.length) {
          final oldThumb = _thumbnails.removeAt(insertAt);
          try {
            oldThumb?.dispose();
          } catch (_) {}
        }
        if (insertAt < _frameImagePaths.length) {
          replacedPaths.add(_frameImagePaths.removeAt(insertAt));
        } else {
          replacedPaths.add(null);
        }
      }
    }

    // Insert generated frames with null thumbnails (rendered lazily on scroll)
    _canvases.insertAll(insertAt, generated);
    _thumbnails.insertAll(
      insertAt,
      List<ui.Image?>.filled(generated.length, null),
    );
    while (_frameImagePaths.length < _canvases.length - generated.length) {
      _frameImagePaths.add(null);
    }
    _frameImagePaths.insertAll(
      insertAt,
      List<String?>.filled(generated.length, null),
    );

    _lastAutoBetweenUndo = _AutoBetweenUndoRecord(
      insertAt: insertAt,
      insertedControllers: List<DrawingController>.from(generated),
      replacedControllers: replacedControllers,
      replacedPaths: replacedPaths,
      previousIndex: previousIndex,
    );

    _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    _thumbnailLru.clear();
    for (int i = 0; i < _thumbnails.length; i++) {
      if (_thumbnails[i] != null) {
        _thumbnailLru.add(i);
      }
    }

    AnalyticsService.instance.logFrameAction(
      action: 'auto_between',
      frameIndex: startIndex,
      totalFrames: _canvases.length,
    );

    markDirty();
    selectCanvas(insertAt.clamp(0, _canvases.length - 1));
    return generated.length;
  }

  _AutoBetweenUndoRecord? _lastAutoBetweenUndo;

  bool get canUndoLastAutoBetween => _lastAutoBetweenUndo != null;

  void _clearAutoBetweenUndo() {
    final record = _lastAutoBetweenUndo;
    _lastAutoBetweenUndo = null;
    if (record != null) {
      for (final c in record.replacedControllers) {
        c.drawConfig.removeListener(_onDrawConfigChanged);
        c.dispose();
      }
    }
  }

  /// Reverts the most recent [generateAutoBetweenFrames] operation if frames
  /// have not since been structurally reordered or deleted.
  bool undoLastAutoBetween() {
    if (_isDisposed) return false;
    final record = _lastAutoBetweenUndo;
    if (record == null) return false;

    final int insertAt = record.insertAt;
    final int count = record.insertedControllers.length;
    if (insertAt < 0 || insertAt + count > _canvases.length) {
      _clearAutoBetweenUndo();
      return false;
    }
    for (int i = 0; i < count; i++) {
      if (!identical(_canvases[insertAt + i], record.insertedControllers[i])) {
        _clearAutoBetweenUndo();
        return false;
      }
    }

    _lastAutoBetweenUndo = null;
    _thumbnailQueue.clear();
    _pendingThumbnailLoads.clear();

    if (_activeSticker != null) {
      _activeSticker = null;
      _clearActiveStickerHistory();
    }

    for (int i = 0; i < count; i++) {
      final removed = _canvases.removeAt(insertAt);
      removed.drawConfig.removeListener(_onDrawConfigChanged);
      removed.dispose();
      if (insertAt < _thumbnails.length) {
        final thumb = _thumbnails.removeAt(insertAt);
        try {
          thumb?.dispose();
        } catch (_) {}
      }
      if (insertAt < _frameImagePaths.length) {
        _frameImagePaths.removeAt(insertAt);
      }
    }

    if (record.replacedControllers.isNotEmpty) {
      _canvases.insertAll(insertAt, record.replacedControllers);
      _thumbnails.insertAll(
        insertAt,
        List<ui.Image?>.filled(record.replacedControllers.length, null),
      );
      _frameImagePaths.insertAll(insertAt, record.replacedPaths);
    }

    _canvasKeys = _canvases.map((c) => ObjectKey(c)).toList();
    _thumbnailLru.clear();
    for (int i = 0; i < _thumbnails.length; i++) {
      if (_thumbnails[i] != null) {
        _thumbnailLru.add(i);
      }
    }

    markDirty();
    selectCanvas(record.previousIndex.clamp(0, _canvases.length - 1));
    return true;
  }

  void copyFrame(int index) async {
    if (_activeSticker != null && index == _currentIndex) {
      stampActiveSticker();
    }
    final source = _canvases[index];
    final size = source.drawConfig.value.size ?? Size.zero;
    final frameJson = {
      'size': {'width': size.width, 'height': size.height},
      'backgroundColor': source.backgroundColor.value,
      'layers': await source.getLayersConfig(),
      'activeLayerId': source.activeLayer.value?.id,
    };
    GlobalClipboard.instance.copyFrame(frameJson);
    notifyListeners();
  }

  bool get hasClipboardFrame => GlobalClipboard.instance.hasFrameContent;

  void pasteFrame(int index) async {
    final frameData = GlobalClipboard.instance.frameData;
    if (frameData == null) return;
    if (index < 0 || index >= _canvases.length) return;
    if (_activeSticker != null) {
      stampActiveSticker();
    }

    final targetController = _canvases[index];
    final layersData = frameData['layers'] as List<dynamic>? ?? [];

    final List<LayerData> copiedLayers = [];
    for (final lData in layersData) {
      final lMap = lData as Map<String, dynamic>;
      final historyData = lMap['history'] as List<dynamic>? ?? [];
      final List<PaintContent> history = [];
      for (final hData in historyData) {
        final hMap = hData as Map<String, dynamic>;
        final content = decodePaintContent(hMap['type'] as String, hMap);
        if (content != null) {
          await _rehydrateContent(content, hMap);
          history.add(content);
        }
      }
      if (history.isNotEmpty) {
        copiedLayers.add(
          LayerData(
            id: 'layer_${DateTime.now().millisecondsSinceEpoch}_${copiedLayers.length}',
            name: lMap['name'] as String? ?? 'Pasted Layer',
            isVisible: lMap['isVisible'] as bool? ?? true,
            isLocked: false,
            alphaLock: (lMap['alphaLock'] as bool?) ?? false,
            clipToBelow: (lMap['clipToBelow'] as bool?) ?? false,
            opacity: (lMap['opacity'] as num?)?.toDouble() ?? 1.0,
            blendMode: BlendMode.values[(lMap['blendMode'] as int?) ?? 0],
            history: history,
            currentIndex: history.length,
          ),
        );
      }
    }

    if (copiedLayers.isEmpty) return;

    if (targetController.layers.isEmpty) {
      targetController.layers.add(LayerData(id: 'layer_0', name: 'Background'));
    }
    targetController.activeLayer.value ??= targetController.layers.first;

    final bool isTargetEmpty = targetController.layers.every(
      (l) => l.history.isEmpty || l.currentIndex == 0,
    );

    if (isTargetEmpty) {
      targetController.layers.clear();
      targetController.layers.addAll(copiedLayers);
      targetController.activeLayer.value = targetController.layers.first;
    } else {
      if (copiedLayers.length == 1) {
        _ensureWritableActiveLayer(targetController);
        targetController.addContents(copiedLayers.first.history);
      } else {
        for (final cl in copiedLayers.reversed) {
          targetController.layers.insert(0, cl);
        }
        targetController.activeLayer.value = targetController.layers.first;
      }
    }

    targetController.forceRefreshLayers();
    targetController.updateSnapshot(includeBackground: false);
    _currentIndex = index;
    notifyListeners();
  }

  Timer? _stickerSnapshotDebounce;
  bool _stickerRebuildScheduled = false;

  /// Called on every move of a live sticker gesture (rotate handle, drag,
  /// two-finger pinch/rotate). Rendering the full frame snapshot on each
  /// pointer event froze low-end phones, and that snapshot only feeds the
  /// frame thumbnail. So: rebuild the canvas at most once per frame, and
  /// refresh the snapshot once the gesture pauses. Gesture end calls
  /// [updateSnapshot] directly, so the final thumbnail is always exact.
  void updateActiveStickerLive() {
    if (_isDisposed) return;
    if (!_stickerRebuildScheduled) {
      _stickerRebuildScheduled = true;
      final binding = WidgetsBinding.instance;
      binding.scheduleFrameCallback((_) {
        _stickerRebuildScheduled = false;
        if (!_isDisposed) notifyListeners();
      });
      binding.scheduleFrame();
    }
    _stickerSnapshotDebounce?.cancel();
    _stickerSnapshotDebounce = Timer(const Duration(milliseconds: 150), () {
      _stickerSnapshotDebounce = null;
      if (!_isDisposed) updateSnapshot();
    });
  }

  void updateSnapshot() {
    _stickerSnapshotDebounce?.cancel();
    _stickerSnapshotDebounce = null;
    final sticker = _activeSticker;
    if (sticker != null) {
      drawingController.updateSnapshot(
        includeBackground: false,
        additionalDraw: (canvas, size) {
          _drawActiveSticker(canvas, size, sticker);
        },
      );
    } else {
      drawingController.updateSnapshot(includeBackground: false);
    }
    notifyListeners();
  }

  void refresh() {
    notifyListeners();
  }

  void _drawActiveSticker(Canvas canvas, Size size, Object sticker) {
    if (sticker is ActiveTextSticker) {
      final Paint paint = drawingController.drawConfig.value.paint.copyWith()
        ..color = sticker.color;
      final textContent = TextContent.data(
        offset: sticker.offset,
        text: sticker.text,
        scale: sticker.scale,
        rotation: sticker.rotation,
        fontSize: sticker.fontSize,
        isBold: sticker.isBold,
        isItalic: sticker.isItalic,
        isUnderline: sticker.isUnderline,
        textAlign: sticker.textAlign,
        opacity: sticker.opacity,
        fontFamily: sticker.fontFamily,
        flipX: sticker.flipX,
        paint: paint,
      );
      textContent.draw(canvas, size, false);
    } else if (sticker is ActiveShapeSticker) {
      final shapeContent = ShapeStickerContent.data(
        child: sticker.content,
        offset: sticker.offset,
        scale: sticker.scale,
        rotation: sticker.rotation,
        size: sticker.size,
        flipX: sticker.flipX,
        flipY: sticker.flipY,
        topLeftOffset: sticker.topLeftOffset,
        topRightOffset: sticker.topRightOffset,
        bottomRightOffset: sticker.bottomRightOffset,
        bottomLeftOffset: sticker.bottomLeftOffset,
        paint: sticker.content.paint,
      );
      shapeContent.draw(canvas, size, false);
    } else if (sticker is ActiveStraightLineSticker) {
      final PaintContent lineContent;
      if (sticker.type == 'SimpleLine') {
        lineContent = SimpleLine.data(
          startPoint: sticker.startPoint,
          endPoint: sticker.endPoint,
          paint: sticker.paint,
        );
      } else {
        lineContent = StraightLine.data(
          startPoint: sticker.startPoint,
          endPoint: sticker.endPoint,
          paint: sticker.paint,
        );
      }
      lineContent.draw(canvas, size, false);
    } else if (sticker is ActiveFreehandLineSticker) {
      sticker.content.draw(canvas, size, false);
    }
  }

  // Active Sticker Placement Undo / Redo
  bool _isStickerStateDifferent(Object a, Object b) {
    if (a.runtimeType != b.runtimeType) return true;
    if (a is ActiveTextSticker && b is ActiveTextSticker) {
      return a.text != b.text ||
          a.color != b.color ||
          a.fontSize != b.fontSize ||
          a.offset != b.offset ||
          a.scale != b.scale ||
          a.rotation != b.rotation ||
          a.isBold != b.isBold ||
          a.isItalic != b.isItalic ||
          a.isUnderline != b.isUnderline ||
          a.textAlign != b.textAlign ||
          a.opacity != b.opacity ||
          a.fontFamily != b.fontFamily ||
          a.flipX != b.flipX;
    }
    if (a is ActiveShapeSticker && b is ActiveShapeSticker) {
      return a.offset != b.offset ||
          a.scale != b.scale ||
          a.rotation != b.rotation ||
          a.size != b.size ||
          a.flipX != b.flipX ||
          a.flipY != b.flipY ||
          a.topLeftOffset != b.topLeftOffset ||
          a.topRightOffset != b.topRightOffset ||
          a.bottomRightOffset != b.bottomRightOffset ||
          a.bottomLeftOffset != b.bottomLeftOffset ||
          a.transformMode != b.transformMode;
    }
    if (a is ActiveStraightLineSticker && b is ActiveStraightLineSticker) {
      return a.startPoint != b.startPoint || a.endPoint != b.endPoint;
    }
    if (a is ActiveFreehandLineSticker && b is ActiveFreehandLineSticker) {
      if (a.points.length != b.points.length) return true;
      for (int i = 0; i < a.points.length; i++) {
        if (a.points[i] != b.points[i]) return true;
      }
      return false;
    }
    return false;
  }

  Object cloneActiveSticker(Object sticker) {
    if (sticker is ActiveTextSticker) {
      return ActiveTextSticker(
        id: sticker.id,
        text: sticker.text,
        color: sticker.color,
        fontSize: sticker.fontSize,
        offset: sticker.offset,
        scale: sticker.scale,
        rotation: sticker.rotation,
        isBold: sticker.isBold,
        isItalic: sticker.isItalic,
        isUnderline: sticker.isUnderline,
        textAlign: sticker.textAlign,
        opacity: sticker.opacity,
        fontFamily: sticker.fontFamily,
        flipX: sticker.flipX,
      );
    } else if (sticker is ActiveShapeSticker) {
      return ActiveShapeSticker(
        id: sticker.id,
        content: sticker.content,
        size: sticker.size,
        offset: sticker.offset,
        scale: sticker.scale,
        rotation: sticker.rotation,
        flipX: sticker.flipX,
        flipY: sticker.flipY,
        topLeftOffset: sticker.topLeftOffset,
        topRightOffset: sticker.topRightOffset,
        bottomRightOffset: sticker.bottomRightOffset,
        bottomLeftOffset: sticker.bottomLeftOffset,
        transformMode: sticker.transformMode,
        isLassoSelection: sticker.isLassoSelection,
      );
    } else if (sticker is ActiveStraightLineSticker) {
      return ActiveStraightLineSticker(
        id: sticker.id,
        startPoint: sticker.startPoint,
        endPoint: sticker.endPoint,
        paint: sticker.paint.copyWith(),
        type: sticker.type,
      );
    } else if (sticker is ActiveFreehandLineSticker) {
      return ActiveFreehandLineSticker(
        id: sticker.id,
        content: sticker.content.copy(),
      );
    }
    throw ArgumentError('Unknown sticker type: ${sticker.runtimeType}');
  }

  void recordActiveStickerState() {
    final sticker = _activeSticker;
    if (sticker == null) return;

    final newState = cloneActiveSticker(sticker);

    if (_activeStickerHistoryIndex >= 0 &&
        _activeStickerHistoryIndex < _activeStickerHistory.length) {
      final currentState = _activeStickerHistory[_activeStickerHistoryIndex];
      if (!_isStickerStateDifferent(newState, currentState)) {
        return;
      }
    }

    if (_activeStickerHistoryIndex < _activeStickerHistory.length - 1) {
      _activeStickerHistory.removeRange(
        _activeStickerHistoryIndex + 1,
        _activeStickerHistory.length,
      );
    }

    _activeStickerHistory.add(newState);
    _activeStickerHistoryIndex = _activeStickerHistory.length - 1;

    drawingController.refresh();
  }

  void _initActiveStickerHistory(Object sticker) {
    _activeStickerCreatedAt = DateTime.now();
    _activeStickerHistory = [cloneActiveSticker(sticker)];
    _activeStickerHistoryIndex = 0;

    drawingController.onUndo = _undoActiveSticker;
    drawingController.onRedo = _redoActiveSticker;
    drawingController.onCanUndo = _canUndoActiveSticker;
    drawingController.onCanRedo = _canRedoActiveSticker;
    drawingController.refresh();
  }

  void _clearActiveStickerHistory() {
    _activeStickerCreatedAt = null;
    _activeStickerHistory.clear();
    _activeStickerHistoryIndex = -1;

    if (!_isUndoingActiveStickerPlacement) {
      _undoneSticker = null;
      _undoneStickerHistory.clear();
      _undoneStickerHistoryIndex = -1;
    }

    if (_undoneSticker == null) {
      drawingController.onUndo = null;
      drawingController.onRedo = null;
      drawingController.onCanUndo = null;
      drawingController.onCanRedo = null;
    } else {
      drawingController.onUndo = _undoFallback;
      drawingController.onRedo = _redoFallback;
      drawingController.onCanUndo = _canUndoFallback;
      drawingController.onCanRedo = _canRedoFallback;
    }
    drawingController.refresh();
  }

  void _undoActiveSticker() {
    if (_activeStickerHistoryIndex > 0) {
      _activeStickerHistoryIndex--;
      _activeSticker = cloneActiveSticker(
        _activeStickerHistory[_activeStickerHistoryIndex],
      );
      updateSnapshot();
      drawingController.refresh();
      notifyListeners();
    } else if (_activeStickerHistoryIndex == 0) {
      if (_selectionSourceTargetId != null && _selectionSourceLayer != null) {
        if (_selectionSourceLayer!.currentIndex >
            _selectionSourceLayer!.sessionStartIndex) {
          final lastItem = _selectionSourceLayer!
              .history[_selectionSourceLayer!.currentIndex - 1];
          if (lastItem is DeleteContent &&
              lastItem.targetId == _selectionSourceTargetId) {
            _selectionSourceLayer!.currentIndex--;
          }
        }
        _selectionSourceTargetId = null;
        _selectionSourceLayer = null;
      }
      _isUndoingActiveStickerPlacement = true;
      _undoneSticker = _activeSticker;
      _undoneStickerHistory = List.from(_activeStickerHistory);
      _undoneStickerHistoryIndex = _activeStickerHistoryIndex;
      _activeSticker = null;
      _clearActiveStickerHistory();
      _isUndoingActiveStickerPlacement = false;
      updateSnapshot();
      drawingController.refresh();
      notifyListeners();
    }
  }

  void _redoActiveSticker() {
    if (_activeStickerHistoryIndex < _activeStickerHistory.length - 1) {
      _activeStickerHistoryIndex++;
      _activeSticker = cloneActiveSticker(
        _activeStickerHistory[_activeStickerHistoryIndex],
      );
      updateSnapshot();
      drawingController.refresh();
      notifyListeners();
    }
  }

  bool _canUndoActiveSticker() => true;
  bool _canRedoActiveSticker() =>
      _activeStickerHistoryIndex < _activeStickerHistory.length - 1;

  void _undoFallback() {
    drawingController.onUndo = null;
    drawingController.undo();
    _undoneSticker = null;
    _undoneStickerHistory.clear();
    _undoneStickerHistoryIndex = -1;
    _clearActiveStickerHistory();
    notifyListeners();
  }

  void _redoFallback() {
    _activeSticker = _undoneSticker;
    _activeStickerHistory = List.from(_undoneStickerHistory);
    _activeStickerHistoryIndex = _undoneStickerHistoryIndex;
    _undoneSticker = null;
    _undoneStickerHistory.clear();
    _undoneStickerHistoryIndex = -1;

    drawingController.onUndo = _undoActiveSticker;
    drawingController.onRedo = _redoActiveSticker;
    drawingController.onCanUndo = _canUndoActiveSticker;
    drawingController.onCanRedo = _canRedoActiveSticker;
    updateSnapshot();
    drawingController.refresh();
    notifyListeners();
  }

  bool _canUndoFallback() {
    final layer = drawingController.activeLayer.value;
    if (layer == null || layer.isLocked) return false;
    return layer.currentIndex > layer.sessionStartIndex;
  }

  bool _canRedoFallback() => true;

  void _ensureWritableActiveLayer([DrawingController? targetController]) {
    final controller = targetController ?? drawingController;
    if (controller.layers.isEmpty) {
      final newLayer = LayerData(
        id: 'layer_${DateTime.now().millisecondsSinceEpoch}',
        name: 'Drawing',
        isVisible: true,
        isLocked: false,
      );
      controller.layers.add(newLayer);
      controller.activeLayer.value = newLayer;
      return;
    }

    final active = controller.activeLayer.value;
    if (active == null || active.isLocked || !active.isVisible) {
      final unlocked = controller.layers
          .where((l) => !l.isLocked && l.isVisible)
          .firstOrNull;
      if (unlocked != null) {
        controller.activeLayer.value = unlocked;
      } else {
        if (active != null) {
          active.isLocked = false;
          active.isVisible = true;
        } else {
          final newLayer = LayerData(
            id: 'layer_${DateTime.now().millisecondsSinceEpoch}',
            name: 'Drawing',
            isVisible: true,
            isLocked: false,
          );
          controller.layers.insert(0, newLayer);
          controller.activeLayer.value = newLayer;
        }
      }
    }
  }

  // Stamping / confirm active stickers
  void stampActiveSticker() {
    if (_activeSticker == null) return;
    _selectionSourceTargetId = null;
    _selectionSourceLayer = null;
    if (!_hasShownStickerHint) {
      _hasShownStickerHint = true;
      _persistStickerHintShown();
    }
    _ensureWritableActiveLayer();

    if (_activeSticker is ActiveTextSticker) {
      final sticker = _activeSticker as ActiveTextSticker;
      final Paint paint = drawingController.drawConfig.value.paint.copyWith()
        ..color = sticker.color;
      final textContent = TextContent.data(
        offset: sticker.offset,
        text: sticker.text,
        scale: sticker.scale,
        rotation: sticker.rotation,
        fontSize: sticker.fontSize,
        isBold: sticker.isBold,
        isItalic: sticker.isItalic,
        isUnderline: sticker.isUnderline,
        textAlign: sticker.textAlign,
        opacity: sticker.opacity,
        fontFamily: sticker.fontFamily,
        flipX: sticker.flipX,
        paint: paint,
      );
      _activeSticker = null;
      _clearActiveStickerHistory();
      drawingController.addContent(textContent);
      _isTextToolSelected = false;
      _switchToBrushTool();
    } else if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      final shapeContent = ShapeStickerContent.data(
        child: sticker.content,
        offset: sticker.offset,
        scale: sticker.scale,
        rotation: sticker.rotation,
        size: sticker.size,
        flipX: sticker.flipX,
        flipY: sticker.flipY,
        topLeftOffset: sticker.topLeftOffset,
        topRightOffset: sticker.topRightOffset,
        bottomRightOffset: sticker.bottomRightOffset,
        bottomLeftOffset: sticker.bottomLeftOffset,
        paint: sticker.content.paint,
      );
      _activeSticker = null;
      _clearActiveStickerHistory();
      drawingController.addContent(shapeContent);
    } else if (_activeSticker is ActiveStraightLineSticker) {
      final sticker = _activeSticker as ActiveStraightLineSticker;
      final PaintContent lineContent;
      if (sticker.type == 'SimpleLine') {
        lineContent = SimpleLine.data(
          startPoint: sticker.startPoint,
          endPoint: sticker.endPoint,
          paint: sticker.paint,
        );
      } else {
        lineContent = StraightLine.data(
          startPoint: sticker.startPoint,
          endPoint: sticker.endPoint,
          paint: sticker.paint,
        );
      }
      _activeSticker = null;
      _clearActiveStickerHistory();
      drawingController.addContent(lineContent);
    } else if (_activeSticker is ActiveFreehandLineSticker) {
      final sticker = _activeSticker as ActiveFreehandLineSticker;
      _activeSticker = null;
      _clearActiveStickerHistory();
      drawingController.addContent(sticker.content);
    } else {
      _activeSticker = null;
      _clearActiveStickerHistory();
    }
    updateSnapshot();
    notifyListeners();
  }

  void setShapeStickerTransformMode(StickerTransformMode mode) {
    if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      sticker.transformMode = mode;
      updateSnapshot();
      notifyListeners();
    }
  }

  void flipActiveShapeStickerH() {
    if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      sticker.flipX = !sticker.flipX;
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void flipActiveShapeStickerV() {
    if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      sticker.flipY = !sticker.flipY;
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void duplicateActiveShapeSticker() {
    if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      final shapeContent = ShapeStickerContent.data(
        child: sticker.content.copy(),
        offset: sticker.offset,
        scale: sticker.scale,
        rotation: sticker.rotation,
        size: sticker.size,
        flipX: sticker.flipX,
        flipY: sticker.flipY,
        topLeftOffset: sticker.topLeftOffset,
        topRightOffset: sticker.topRightOffset,
        bottomRightOffset: sticker.bottomRightOffset,
        bottomLeftOffset: sticker.bottomLeftOffset,
        paint: sticker.content.paint.copyWith(),
      );
      drawingController.addContent(shapeContent);

      sticker.offset += const Offset(20, 20);
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void rotateActiveShapeSticker90() {
    if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      sticker.rotation += 1.5707963267948966; // 90 degrees in radians
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void centerActiveShapeSticker() {
    if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      final Size canvasSize =
          drawingController.drawConfig.value.size ??
          drawingControllerSize ??
          const Size(500, 500);
      sticker.offset = Offset(canvasSize.width / 2, canvasSize.height / 2);
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void flipActiveTextStickerH() {
    if (_activeSticker is ActiveTextSticker) {
      final sticker = _activeSticker as ActiveTextSticker;
      sticker.flipX = !sticker.flipX;
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void rotateActiveTextSticker90() {
    if (_activeSticker is ActiveTextSticker) {
      final sticker = _activeSticker as ActiveTextSticker;
      sticker.rotation += 1.5707963267948966; // 90 degrees in radians
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void duplicateActiveTextSticker() {
    if (_activeSticker is ActiveTextSticker) {
      final sticker = _activeSticker as ActiveTextSticker;
      final Paint paint = drawingController.drawConfig.value.paint.copyWith()
        ..color = sticker.color;
      final textContent = TextContent.data(
        offset: sticker.offset,
        text: sticker.text,
        scale: sticker.scale,
        rotation: sticker.rotation,
        fontSize: sticker.fontSize,
        isBold: sticker.isBold,
        isItalic: sticker.isItalic,
        isUnderline: sticker.isUnderline,
        textAlign: sticker.textAlign,
        opacity: sticker.opacity,
        fontFamily: sticker.fontFamily,
        flipX: sticker.flipX,
        paint: paint,
      );
      drawingController.addContent(textContent);

      sticker.offset += const Offset(20, 20);
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  bool get canCopyLassoSelection => _activeSticker is ActiveShapeSticker;
  bool get canPasteLassoSelection => GlobalClipboard.instance.hasLassoContent;

  void copyActiveLassoSelection() {
    if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      GlobalClipboard.instance.copyLasso(sticker);
      notifyListeners();
    }
  }

  void clearLassoClipboard() {
    GlobalClipboard.instance.clearLasso();
    notifyListeners();
  }

  Future<bool> pasteLassoSelection() async {
    final clipboardData = GlobalClipboard.instance.lassoData;
    if (clipboardData == null) {
      debugPrint('pasteLassoSelection: clipboardData is null');
      return false;
    }

    if (_activeSticker != null) {
      stampActiveSticker();
    }

    final content = decodePaintContent(
      clipboardData.contentJson['type'] as String,
      clipboardData.contentJson,
    );
    if (content == null) return false;

    await _rehydrateContent(content, clipboardData.contentJson);

    final Size? activeSize =
        drawingController.drawConfig.value.size ?? drawingControllerSize;
    final Size canvasSize = (activeSize != null &&
            activeSize.width > 0 &&
            activeSize.height > 0)
        ? activeSize
        : const Size(1920, 1080);

    final double stickerW = clipboardData.size.width;
    final double stickerH = clipboardData.size.height;
    double safeScale = clipboardData.scale.clamp(0.1, 5.0);

    // If the sticker is larger than the canvas, scale down proportionally so it fits nicely
    final double effW = stickerW * safeScale;
    final double effH = stickerH * safeScale;
    if (effW > canvasSize.width * 0.95 && effW > 0) {
      safeScale = (canvasSize.width * 0.95) / stickerW;
    }
    if (effH > canvasSize.height * 0.95 && effH > 0) {
      safeScale = math.min(safeScale, (canvasSize.height * 0.95) / stickerH);
    }

    final double halfW = (stickerW * safeScale) / 2;
    final double halfH = (stickerH * safeScale) / 2;

    double targetX = clipboardData.offset.dx;
    double targetY = clipboardData.offset.dy;

    // If target offset is outside current canvas or zero, center it
    if (targetX <= 0 ||
        targetX >= canvasSize.width ||
        targetY <= 0 ||
        targetY >= canvasSize.height) {
      targetX = canvasSize.width / 2;
      targetY = canvasSize.height / 2;
    }

    // Keep center strictly within canvas boundaries so it never pastes out-of-bounds
    final double minX = math.min(halfW, canvasSize.width / 2);
    final double maxX = math.max(canvasSize.width - halfW, canvasSize.width / 2);
    final double minY = math.min(halfH, canvasSize.height / 2);
    final double maxY = math.max(canvasSize.height - halfH, canvasSize.height / 2);

    targetX = targetX.clamp(minX, maxX);
    targetY = targetY.clamp(minY, maxY);

    // Clamp corner perspective offsets relative to sticker dimensions to prevent quad inversions
    final safeTopLeft = Offset(
      clipboardData.topLeftOffset.dx.clamp(-stickerW * 0.6, stickerW * 0.6),
      clipboardData.topLeftOffset.dy.clamp(-stickerH * 0.6, stickerH * 0.6),
    );
    final safeTopRight = Offset(
      clipboardData.topRightOffset.dx.clamp(-stickerW * 0.6, stickerW * 0.6),
      clipboardData.topRightOffset.dy.clamp(-stickerH * 0.6, stickerH * 0.6),
    );
    final safeBottomRight = Offset(
      clipboardData.bottomRightOffset.dx.clamp(-stickerW * 0.6, stickerW * 0.6),
      clipboardData.bottomRightOffset.dy.clamp(-stickerH * 0.6, stickerH * 0.6),
    );
    final safeBottomLeft = Offset(
      clipboardData.bottomLeftOffset.dx.clamp(-stickerW * 0.6, stickerW * 0.6),
      clipboardData.bottomLeftOffset.dy.clamp(-stickerH * 0.6, stickerH * 0.6),
    );

    final pastedSticker = ActiveShapeSticker(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: content,
      size: clipboardData.size,
      offset: Offset(targetX, targetY),
      scale: safeScale,
      rotation: clipboardData.rotation,
      flipX: clipboardData.flipX,
      flipY: clipboardData.flipY,
      topLeftOffset: safeTopLeft,
      topRightOffset: safeTopRight,
      bottomRightOffset: safeBottomRight,
      bottomLeftOffset: safeBottomLeft,
      transformMode: clipboardData.transformMode,
      isLassoSelection: true,
    );

    _activeCategory = 'Lasso';
    drawingController.setPaintContent(Lasso());
    _ensureWritableActiveLayer();
    _activeSticker = pastedSticker;
    _initActiveStickerHistory(pastedSticker);
    recordActiveStickerState();
    updateSnapshot();
    drawingController.refresh();
    notifyListeners();
    return true;
  }

  void resetActiveShapeSticker() {
    if (_activeSticker is ActiveShapeSticker) {
      final sticker = _activeSticker as ActiveShapeSticker;
      sticker.resetAll();
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void resetActiveTextSticker() {
    if (_activeSticker is ActiveTextSticker) {
      final sticker = _activeSticker as ActiveTextSticker;
      sticker.resetAll();
      recordActiveStickerState();
      updateSnapshot();
      notifyListeners();
    }
  }

  void deleteActiveSticker() {
    if (_activeSticker != null) {
      if (_activeSticker is ActiveTextSticker) {
        _isTextToolSelected = false;
        _switchToBrushTool();
      }
      _activeSticker = null;
      _clearActiveStickerHistory();
      updateSnapshot();
      notifyListeners();
    }
  }

  // ==========================================
  // SELECT TOOL IMPLEMENTATION (Layer-Aware)
  // ==========================================

  void onSelectPointerDown(Offset canvasPoint) {
    if (_activeSticker != null) {
      stampActiveSticker();
    }
    _selectStartPoint = canvasPoint;
    _setMarquee(null);
    notifyListeners();
  }

  void onSelectPointerMove(Offset canvasPoint) {
    if (_selectStartPoint == null) return;
    final double dist = (canvasPoint - _selectStartPoint!).distance;
    if (dist >= 35.0) {
      final bool appeared = _selectMarqueeRect == null;
      _setMarquee(Rect.fromPoints(_selectStartPoint!, canvasPoint));
      // Rebuild once when the marquee appears; later moves only repaint it.
      if (appeared) notifyListeners();
    }
  }

  void onSelectPointerUp(Offset canvasPoint, BuildContext context) {
    if (_selectStartPoint == null) return;
    final Offset start = _selectStartPoint!;
    final Rect? marquee = _selectMarqueeRect;
    _selectStartPoint = null;
    _setMarquee(null);

    // 1. Prioritize single-element tap at touch-down point
    final bool tappedAtStart = selectElementAt(start, context);
    if (tappedAtStart) {
      notifyListeners();
      return;
    }

    // 2. Prioritize single-element tap at touch-up point (handles finger roll/jitter)
    final bool tappedAtEnd = selectElementAt(canvasPoint, context);
    if (tappedAtEnd) {
      notifyListeners();
      return;
    }

    // 3. Only if neither point hit an element, and user made a deliberate marquee box:
    if (marquee != null && marquee.width >= 35.0 && marquee.height >= 35.0) {
      selectElementsInRect(marquee, context);
    }
    notifyListeners();
  }

  /// Selects an element at the given [tapPos].
  /// Selects element at [tapPos] on the currently active layer.
  /// If the tapped element belongs to another layer, notifies the user without auto-switching layers.
  bool selectElementAt(Offset tapPos, BuildContext context) {
    if (_activeSticker != null) {
      stampActiveSticker();
    }

    final activeLayer = drawingController.activeLayer.value;

    // 1. If active layer is locked, show notification and do NOT select
    if (activeLayer == null || activeLayer.isLocked) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('layerLocked')),
          duration: const Duration(seconds: 2),
        ),
      );
      return false;
    }

    // 2. Active layer is unlocked: inspect ONLY active layer in reverse order (topmost first)
    final history = activeLayer.getEffectiveHistory();
    for (int i = history.length - 1; i >= 0; i--) {
      final item = history[i];
      if (item is Eraser ||
          item is EraserHole ||
          item is EmptyContent ||
          item is StrokeRecolorContent ||
          item is ShapeFillContent ||
          item is DeleteContent)
        continue;
      if (hitTestPaintContent(item, tapPos)) {
        _liftElementToSticker(activeLayer, item);
        return true;
      }
    }

    // 3. Not hit on active layer: check other visible layers (topmost first) to inform the user
    final reversedLayers = drawingController.layers.reversed.toList();
    for (final layer in reversedLayers) {
      if (layer == activeLayer ||
          !layer.isVisible ||
          layer.isGuide ||
          layer.name == 'Video Layer' ||
          layer.id.startsWith('video_layer_'))
        continue;
      final otherHistory = layer.getEffectiveHistory();
      for (int i = otherHistory.length - 1; i >= 0; i--) {
        final item = otherHistory[i];
        if (item is Eraser ||
            item is EraserHole ||
            item is EmptyContent ||
            item is StrokeRecolorContent ||
            item is ShapeFillContent ||
            item is DeleteContent)
          continue;
        if (hitTestPaintContent(item, tapPos)) {
          final layerName = getLocalizedLayerName(context, layer.name);
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.tr('elementOnOtherLayer', {'layer': layerName}),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
          return false;
        }
      }
    }

    return false;
  }

  /// Selects elements inside or intersecting [marqueeRect] on the currently active layer.
  bool selectElementsInRect(Rect marqueeRect, BuildContext context) {
    if (_activeSticker != null) {
      stampActiveSticker();
    }

    final activeLayer = drawingController.activeLayer.value;
    if (activeLayer == null || !activeLayer.isVisible || activeLayer.isLocked) {
      if (activeLayer?.isLocked == true) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('layerLocked')),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return false;
    }

    final history = activeLayer.getEffectiveHistory();
    final List<PaintContent> hitItems = [];
    for (final item in history) {
      if (item is Eraser ||
          item is EraserHole ||
          item is EmptyContent ||
          item is StrokeRecolorContent ||
          item is ShapeFillContent ||
          item is DeleteContent)
        continue;
      if (isContentInOrIntersectsRect(item, marqueeRect)) {
        hitItems.add(item);
      }
    }

    if (hitItems.isEmpty) {
      // Check other visible layers to notify user if items on another layer were enclosed
      final reversedLayers = drawingController.layers.reversed.toList();
      for (final layer in reversedLayers) {
        if (layer == activeLayer ||
            !layer.isVisible ||
            layer.isGuide ||
            layer.name == 'Video Layer' ||
            layer.id.startsWith('video_layer_'))
          continue;
        final otherHistory = layer.getEffectiveHistory();
        for (final item in otherHistory) {
          if (item is Eraser ||
              item is EraserHole ||
              item is EmptyContent ||
              item is StrokeRecolorContent ||
              item is ShapeFillContent ||
              item is DeleteContent)
            continue;
          if (isContentInOrIntersectsRect(item, marqueeRect)) {
            final layerName = getLocalizedLayerName(context, layer.name);
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  context.tr('elementOnOtherLayer', {'layer': layerName}),
                ),
                duration: const Duration(seconds: 2),
              ),
            );
            return false;
          }
        }
      }
      return false;
    }

    if (hitItems.length == 1) {
      _liftElementToSticker(activeLayer, hitItems.first);
      return true;
    }

    // Multiple items: group together
    Rect? combinedBounds;
    for (final item in hitItems) {
      final b = getShapeBounds(item);
      combinedBounds = combinedBounds == null
          ? b
          : combinedBounds.expandToInclude(b);
    }
    if (combinedBounds == null || combinedBounds.isEmpty) return false;

    for (final item in hitItems) {
      drawingController.addContent(DeleteContent(targetId: item.id));
    }

    final group = GroupContent(
      children: hitItems.map((e) => e.copy()).toList(),
      boundsOffset: -combinedBounds.topLeft,
    );

    _activeSticker = ActiveShapeSticker(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: group,
      size: Size(
        math.max(combinedBounds.width, 10.0),
        math.max(combinedBounds.height, 10.0),
      ),
      offset: combinedBounds.center,
      scale: 1.0,
      rotation: 0.0,
      isLassoSelection: false,
    );

    _initActiveStickerHistory(_activeSticker!);
    recordActiveStickerState();
    updateSnapshot();
    drawingController.refresh();
    notifyListeners();
    return true;
  }

  void _liftElementToSticker(LayerData layer, PaintContent item) {
    final bounds = getShapeBounds(item);
    final effectiveHistory = layer.getEffectiveHistory();
    final int itemIndex = effectiveHistory.indexOf(item);
    final List<PaintContent> associatedErasers = [];
    final List<PaintContent> erasersToDelete = [];

    if (itemIndex >= 0) {
      for (int j = itemIndex + 1; j < effectiveHistory.length; j++) {
        final e = effectiveHistory[j];
        if (e is Eraser || e is EraserHole) {
          final eBounds = getShapeBounds(e);
          if (eBounds.overlaps(bounds.inflate(10.0))) {
            associatedErasers.add(e.copy());
            erasersToDelete.add(e);
          }
        }
      }
    }

    for (final e in erasersToDelete) {
      drawingController.addContent(DeleteContent(targetId: e.id));
    }
    drawingController.addContent(DeleteContent(targetId: item.id));

    _selectionSourceTargetId = item.id;
    _selectionSourceLayer = layer;

    if (item is ShapeStickerContent) {
      _activeSticker = ActiveShapeSticker(
        id: item.id,
        content: associatedErasers.isNotEmpty
            ? GroupContent(children: [item.child, ...associatedErasers])
            : item.child,
        offset: item.offset,
        scale: item.scale,
        rotation: item.rotation,
        size: item.size,
        flipX: item.flipX,
        flipY: item.flipY,
        topLeftOffset: item.topLeftOffset,
        topRightOffset: item.topRightOffset,
        bottomRightOffset: item.bottomRightOffset,
        bottomLeftOffset: item.bottomLeftOffset,
        isLassoSelection: false,
      );
    } else if (item is TextContent && associatedErasers.isEmpty) {
      _activeSticker = ActiveTextSticker(
        id: item.id,
        text: item.text,
        color: item.paint.color,
        fontSize: item.fontSize,
        offset: item.offset,
        scale: item.scale,
        rotation: item.rotation,
        fontFamily: item.fontFamily,
        isBold: item.isBold,
        isItalic: item.isItalic,
        isUnderline: item.isUnderline,
        textAlign: item.textAlign,
        opacity: item.opacity,
        flipX: item.flipX,
      );
    } else {
      final double width = math.max(bounds.width, 10.0);
      final double height = math.max(bounds.height, 10.0);

      final PaintContent contentToTransform = associatedErasers.isNotEmpty
          ? GroupContent(children: [item, ...associatedErasers])
          : item;

      _activeSticker = ActiveShapeSticker(
        id: item.id,
        content: OffsetContent(contentToTransform, -bounds.topLeft),
        size: Size(width, height),
        offset: bounds.center,
        scale: 1.0,
        rotation: 0.0,
        flipX: false,
        flipY: false,
        isLassoSelection: false,
      );
    }

    _initActiveStickerHistory(_activeSticker!);
    recordActiveStickerState();
    updateSnapshot();
    drawingController.refresh();
    notifyListeners();
  }

  void addTextSticker(String text, Offset position) {
    if (drawingController.isCurrentLayerLocked) return;
    if (_activeSticker != null) {
      stampActiveSticker();
    }
    drawingController.rulerConfig.value = drawingController.rulerConfig.value
        .copyWith(type: RulerType.none);
    final newSticker = ActiveTextSticker(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: text,
      color: drawingController.drawConfig.value.paint.color,
      fontSize: 24,
      offset: position,
    );
    _activeSticker = newSticker;
    _initActiveStickerHistory(newSticker);
    updateSnapshot();
    notifyListeners();
  }

  /// Import an image / photo directly as an interactive movable/scalable sticker
  void addImageSticker(
    ui.Image image, {
    String imageUrl = '',
    Offset? position,
  }) {
    if (drawingController.isCurrentLayerLocked) return;
    if (_activeSticker != null) {
      stampActiveSticker();
    }
    drawingController.rulerConfig.value = drawingController.rulerConfig.value
        .copyWith(type: RulerType.none);

    final double imgW = image.width.toDouble();
    final double imgH = image.height.toDouble();
    final Size? canvasSize = drawingController.drawConfig.value.size;
    final double maxW = (canvasSize != null && canvasSize.width > 0)
        ? canvasSize.width * 0.6
        : 260.0;
    final double maxH = (canvasSize != null && canvasSize.height > 0)
        ? canvasSize.height * 0.6
        : 260.0;

    double targetW = imgW > 0 ? imgW : 200.0;
    double targetH = imgH > 0 ? imgH : 200.0;

    final double scaleRatio = math.min(
      maxW / (targetW > 0 ? targetW : 1.0),
      maxH / (targetH > 0 ? targetH : 1.0),
    );
    if (scaleRatio < 1.0) {
      targetW *= scaleRatio;
      targetH *= scaleRatio;
    } else if (targetW < 120.0 || targetH < 120.0) {
      final double upScale = math.min(180.0 / targetW, 180.0 / targetH);
      targetW *= upScale;
      targetH *= upScale;
    }

    final Size stickerSize = Size(targetW, targetH);
    final Offset centerPos =
        position ??
        ((canvasSize != null && canvasSize.width > 0 && canvasSize.height > 0)
            ? Offset(canvasSize.width / 2, canvasSize.height / 2)
            : const Offset(180, 240));

    final imageContent = ImageContent.data(
      startPoint: Offset.zero,
      size: Offset(targetW, targetH),
      image: image,
      imageUrl: imageUrl,
      paint: Paint()..isAntiAlias = true,
    );

    final newSticker = ActiveShapeSticker(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: imageContent,
      offset: centerPos,
      size: stickerSize,
    );

    _activeSticker = newSticker;
    _initActiveStickerHistory(newSticker);
    updateSnapshot();
    notifyListeners();
  }

  bool Function(PaintContent) _createInterceptDraw(
    DrawingController controller,
  ) {
    return (content) {
      if (controller.isCurrentLayerLocked) return false;
      if (_activeCategory == 'Select') return true;
      if (_activeSticker != null) {
        stampActiveSticker();
      }
      if (content is Circle && content.radius > 0) {
        final double inflation = content.paint.strokeWidth / 2;
        final actualCenter = content.startFromCenter
            ? content.startPoint
            : content.center;

        Rect bounds;
        if (content.isEllipse) {
          bounds = Rect.fromPoints(
            content.startPoint,
            content.endPoint,
          ).inflate(inflation);
        } else {
          bounds = Rect.fromCircle(
            center: actualCenter,
            radius: content.radius,
          ).inflate(inflation);
        }

        final localContent = Circle.data(
          isEllipse: content.isEllipse,
          startFromCenter: content.startFromCenter,
          center: content.center - bounds.topLeft,
          radius: content.radius,
          startPoint: content.startPoint - bounds.topLeft,
          endPoint: content.endPoint - bounds.topLeft,
          paint: content.paint,
        );

        _activeSticker = ActiveShapeSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: localContent,
          offset: bounds.center,
          size: bounds.size,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is Rectangle &&
          content.startPoint != null &&
          content.endPoint != null) {
        final double inflation = content.paint.strokeWidth / 2;
        final bounds = Rect.fromPoints(
          content.startPoint!,
          content.endPoint!,
        ).inflate(inflation);

        final localContent = Rectangle.data(
          startPoint: content.startPoint! - bounds.topLeft,
          endPoint: content.endPoint! - bounds.topLeft,
          paint: content.paint,
        );

        _activeSticker = ActiveShapeSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: localContent,
          offset: bounds.center,
          size: bounds.size,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is FreehandLine || content is SmoothLine) {
        if (!_enableStickers) return false;
        final List<Offset> points = content is FreehandLine
            ? content.points ?? const []
            : (content as SmoothLine).points;
        if (points.isEmpty) return false;

        _activeSticker = ActiveFreehandLineSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: content,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is SimpleLine) {
        Offset start = content.startPoint ?? Offset.zero;
        Offset end = content.endPoint ?? Offset.zero;

        if (start == end) {
          end = start + const Offset(100, 100);
        }

        _activeSticker = ActiveStraightLineSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          startPoint: start,
          endPoint: end,
          paint: content.paint,
          type: 'SimpleLine',
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is Triangle) {
        final Triangle triangle = content;
        final path = triangle.getPath();
        final bounds = path.getBounds().inflate(triangle.paint.strokeWidth / 2);

        if (bounds.isEmpty) return false;

        final localContent = Triangle.data(
          startPoint: triangle.startPoint - bounds.topLeft,
          A: triangle.A - bounds.topLeft,
          B: triangle.B - bounds.topLeft,
          C: triangle.C - bounds.topLeft,
          paint: triangle.paint,
        );

        _activeSticker = ActiveShapeSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: localContent,
          offset: bounds.center,
          size: bounds.size,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is Heart &&
          content.startPoint != null &&
          content.endPoint != null) {
        final path = content.getPath();
        final bounds = path.getBounds().inflate(content.paint.strokeWidth / 2);

        if (bounds.isEmpty) return false;

        final localContent = Heart.data(
          startPoint: content.startPoint! - bounds.topLeft,
          endPoint: content.endPoint! - bounds.topLeft,
          paint: content.paint,
        );

        _activeSticker = ActiveShapeSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: localContent,
          offset: bounds.center,
          size: bounds.size,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is ImageContent) {
        final ImageContent image = content;
        final Offset start = image.startPoint;
        final Offset end = image.startPoint + image.size;
        final bounds = Rect.fromPoints(
          start,
          end,
        ).inflate(image.paint.strokeWidth / 2);

        if (bounds.isEmpty || bounds.width <= 0 || bounds.height <= 0)
          return false;

        final localContent = ImageContent.data(
          startPoint: Offset.zero,
          size: Offset(bounds.width, bounds.height),
          image: image.image,
          imageUrl: image.imageUrl,
          paint: image.paint,
        );

        _activeSticker = ActiveShapeSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: localContent,
          offset: bounds.center,
          size: bounds.size,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is StraightLine &&
          content.startPoint != null &&
          content.endPoint != null) {
        _activeSticker = ActiveStraightLineSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          startPoint: content.startPoint!,
          endPoint: content.endPoint!,
          paint: content.paint,
          type: 'StraightLine',
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is Lasso) {
        if (_activeSticker != null) {
          stampActiveSticker();
        }

        final drawPath = content.getDrawPath();
        drawPath.path.close();
        final bounds = drawPath.path.getBounds();

        if (bounds.isEmpty || bounds.width < 1 || bounds.height < 1) {
          updateSnapshot();
          drawingController.refresh();
          notifyListeners();
          return true;
        }

        final List<PaintContent> historyCopy = [];
        // EFFECTIVE history: excludes strokes removed by the Select tool
        // (delete / move leave the original in history, hidden by a
        // DeleteContent). Copying the raw history made those deleted or
        // moved strokes reappear inside the lasso selection (user report:
        // "lasso reverts to drawings I've already erased").
        final historySlice =
            controller.activeLayer.value?.getEffectiveHistory() ??
                controller.getHistory.take(controller.currentIndex).toList();

        // 1. Identify the latest active raster state in history
        int latestRasterIndex = -1;
        for (int j = historySlice.length - 1; j >= 0; j--) {
          if (historySlice[j] is SmudgeContent ||
              historySlice[j] is BlurContent) {
            latestRasterIndex = j;
            break;
          }
        }

        // 2. Only inspect history from latestRasterIndex onwards to avoid duplicate raster textures
        final int startIndex = latestRasterIndex >= 0 ? latestRasterIndex : 0;
        for (int j = startIndex; j < historySlice.length; j++) {
          final item = historySlice[j];
          bool overlaps = true;
          // Smudge/Blur store a snapshot image of the WHOLE layer, but their
          // getPath() is only the small brush stroke. Testing that path
          // excluded the snapshot, so on any frame that had been smudged or
          // blurred the lasso copied nothing and silently did nothing.
          // (Reproduced on a Samsung A10.)
          if (item is SmudgeContent || item is BlurContent) {
            historyCopy.add(item.copy());
            continue;
          }
          try {
            final Path p = item.getPath();
            final Rect b = p.getBounds();
            if (!b.isEmpty &&
                !bounds.overlaps(b.inflate(item.paint.strokeWidth / 2))) {
              overlaps = false;
            }
          } catch (_) {
            overlaps = true;
          }

          if (overlaps) {
            historyCopy.add(item.copy());
          }
        }

        if (historyCopy.isEmpty) {
          updateSnapshot();
          drawingController.refresh();
          notifyListeners();
          return true;
        }

        final Paint eraserPaint = Paint()
          ..style = PaintingStyle.fill
          ..blendMode = BlendMode.clear;

        controller.addContent(EraserHole(path: drawPath, paint: eraserPaint));

        final ClippedHistoryContent stickerContent = ClippedHistoryContent(
          historyCopy,
          drawPath,
          bounds,
          canvasSize: controller.drawConfig.value.size ?? drawingControllerSize,
        );

        _activeSticker = ActiveShapeSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: stickerContent,
          offset: bounds.center,
          size: bounds.size,
          isLassoSelection: true,
        );
        updateSnapshot();
        drawingController.refresh();
        notifyListeners();
        return true;
      } else if (content is ShapeStickerContent) {
        _activeSticker = ActiveShapeSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: content.child,
          offset: content.offset,
          scale: content.scale,
          rotation: content.rotation,
          size: content.size,
          flipX: content.flipX,
          flipY: content.flipY,
          topLeftOffset: content.topLeftOffset,
          topRightOffset: content.topRightOffset,
          bottomRightOffset: content.bottomRightOffset,
          bottomLeftOffset: content.bottomLeftOffset,
          isLassoSelection: true,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is GroupContent) {
        if (content.children.isEmpty) return false;

        final bounds = content.getPath().getBounds();
        if (bounds.isEmpty) return false;

        content.boundsOffset = -bounds.topLeft;

        _activeSticker = ActiveShapeSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: content,
          offset: bounds.center,
          size: bounds.size,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      } else if (content is TextContent) {
        _activeSticker = ActiveTextSticker(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          text: content.text,
          color: content.paint.color,
          fontSize: content.fontSize,
          offset: content.offset,
          scale: content.scale,
          rotation: content.rotation,
          fontFamily: content.fontFamily,
          isBold: content.isBold,
          isItalic: content.isItalic,
          isUnderline: content.isUnderline,
          textAlign: content.textAlign,
          opacity: content.opacity,
          flipX: content.flipX,
        );
        updateSnapshot();
        notifyListeners();
        return true;
      }
      return false;
    };
  }

  @override
  void dispose() {
    _isDisposed = true;
    _stickerSnapshotDebounce?.cancel();
    _stickerSnapshotDebounce = null;
    selectMarqueeNotifier.dispose();
    _autoSaveTimer?.cancel();
    _autoSaveTimer = null;
    _thumbnailNotifyDebounce?.cancel();
    _thumbnailNotifyDebounce = null;
    _clearAutoBetweenUndo();
    for (var controller in _canvases) {
      controller.drawConfig.removeListener(_onDrawConfigChanged);
      controller.dispose();
    }
    _thumbnailNotifyDebounce?.cancel();
    _thumbnailNotifyDebounce = null;
    for (final thumb in _thumbnails) {
      try {
        thumb?.dispose();
      } catch (_) {}
    }
    _thumbnails.clear();
    _loadingProgressNotifier.dispose();
    _loadingStatusNotifier.dispose();
    fastScrollNotifier.dispose();
    GlobalToolState.instance.resetToDefaultBrush();
    super.dispose();
  }
}

class _AutoBetweenUndoRecord {
  final int insertAt;
  final List<DrawingController> insertedControllers;
  final List<DrawingController> replacedControllers;
  final List<String?> replacedPaths;
  final int previousIndex;

  const _AutoBetweenUndoRecord({
    required this.insertAt,
    required this.insertedControllers,
    required this.replacedControllers,
    required this.replacedPaths,
    required this.previousIndex,
  });
}
