import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../projects/data/project_repository.dart';
import '../../../projects/data/project_thumbnail_helper.dart';
import '../../data/tutorial_access_service.dart';
import '../../data/tutorial_project_builder.dart';
import '../widgets/tutorial_unlock_sheet.dart';
import '../../domain/template_model.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/app_back_button.dart';
import '../../../../core/widgets/app_dialogs.dart';

class TemplateDetailScreen extends StatefulWidget {
  final ProjectRepository repository;
  final TemplateModel template;

  const TemplateDetailScreen({
    super.key,
    required this.repository,
    required this.template,
  });

  @override
  State<TemplateDetailScreen> createState() => _TemplateDetailScreenState();
}

class _TemplateDetailScreenState extends State<TemplateDetailScreen> {
  int _currentFrameIndex = 0;
  Timer? _animationTimer;
  bool _isPlaying = true;
  double _playbackSpeed = 1.0; // 0.5x, 1.0x, 2.0x
  bool _showOnionSkin = false;
  TemplateMode _selectedMode = TemplateMode.drawAccordingTemplate;
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    _startAnimationLoop();
    TutorialAccessService.instance.addListener(_onAccessChanged);
  }

  @override
  void dispose() {
    _animationTimer?.cancel();
    TutorialAccessService.instance.removeListener(_onAccessChanged);
    super.dispose();
  }

  void _onAccessChanged() {
    if (mounted) setState(() {});
  }

  bool get _isLocked => TutorialAccessService.instance.isLocked(widget.template);

  /// Start button: locked Pro lessons open the unlock sheet first, then
  /// continue straight into the lesson once unlocked.
  Future<void> _onStartPressed() async {
    if (_isLocked) {
      final bool unlocked =
          await TutorialUnlockSheet.requestAccess(context, widget.template);
      if (!mounted || !unlocked || _isLocked) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF059669),
          content: Text(context.tr('tutUnlockedToast')),
          duration: const Duration(seconds: 2),
        ),
      );
    }
    await _startLesson();
  }

  void _startAnimationLoop() {
    _animationTimer?.cancel();
    if (widget.template.frameCount <= 1) return;

    final int intervalMs = (140 / _playbackSpeed).round().clamp(40, 500);
    _animationTimer = Timer.periodic(Duration(milliseconds: intervalMs), (timer) {
      if (mounted && _isPlaying) {
        setState(() {
          _currentFrameIndex = (_currentFrameIndex + 1) % widget.template.frameCount;
        });
      }
    });
  }

  void _togglePlayPause() {
    setState(() {
      _isPlaying = !_isPlaying;
    });
  }

  void _stepForward() {
    setState(() {
      _isPlaying = false;
      _currentFrameIndex = (_currentFrameIndex + 1) % widget.template.frameCount;
    });
  }

  void _stepBackward() {
    setState(() {
      _isPlaying = false;
      _currentFrameIndex = (_currentFrameIndex - 1 + widget.template.frameCount) % widget.template.frameCount;
    });
  }

  void _setSpeed(double speed) {
    setState(() {
      _playbackSpeed = speed;
    });
    _startAnimationLoop();
  }

  void _cycleSpeed() {
    if (_playbackSpeed == 1.0) {
      _setSpeed(2.0);
    } else if (_playbackSpeed == 2.0) {
      _setSpeed(0.5);
    } else {
      _setSpeed(1.0);
    }
  }

  Future<void> _startLesson() async {
    if (_isCreating) return;
    setState(() => _isCreating = true);

    try {
      AppDialogs.showProgressDialog(
        context,
        message: context.tr('openingLesson', {'name': widget.template.getLocalizedName(context)}),
      );

      // 1. Prepare genuine vector project state
      Map<String, dynamic> baseState = widget.template.projectState != null
          ? Map<String, dynamic>.from(widget.template.projectState!)
          : TutorialProjectBuilder.buildProjectForTutorial(
              widget.template.id,
              widget.template.name,
              widget.template.frameCount,
            );

      // Keep the lesson at its native 360x202.5 size. The editor scales it
      // to the REAL canvas size when the project opens
      // (EditorController.checkAndScaleLegacyCanvasSize). Pre-scaling to
      // the screen width here broke tablets, landscape and split screen:
      // the editor canvas is smaller than the screen there, the stencil was
      // never rescaled again and its shapes landed in the wrong place.

      Map<String, dynamic> stateToSave;

      if (_selectedMode == TemplateMode.drawAccordingTemplate) {
        // Guided Stencil Mode:
        // - layer_0: Stencil Guide (the lesson artwork at 0.28 opacity, locked, isGuide)
        // - layer_1: Fresh Active Drawing Layer ('Your Drawing', unlocked, active)
        final canvasesList = (baseState['canvases'] as List<dynamic>?) ?? [];
        final updatedCanvases = [];

        for (final c in canvasesList) {
          final cMap = Map<String, dynamic>.from(c as Map<String, dynamic>);
          final layers = (cMap['layers'] as List<dynamic>?) ?? [];
          final updatedLayers = [];

          for (final l in layers) {
            final lMap = Map<String, dynamic>.from(l as Map<String, dynamic>);
            // Convert base artwork layer to locked semi-transparent stencil guide
            lMap['name'] = 'Stencil Guide';
            lMap['opacity'] = 0.28;
            lMap['isLocked'] = true;
            lMap['isGuide'] = true; // Excluded from export
            updatedLayers.add(lMap);
          }

          // Add fresh empty active drawing layer for the student
          updatedLayers.add({
            'id': 'layer_1',
            'name': 'Your Drawing',
            'isVisible': true,
            'isLocked': false,
            'isGuide': false,
            'opacity': 1.0,
            'blendMode': BlendMode.srcOver.index,
            'currentIndex': 0,
            'history': <Map<String, dynamic>>[],
          });

          cMap['layers'] = updatedLayers;
          cMap['activeLayerId'] = 'layer_1';
          updatedCanvases.add(cMap);
        }

        stateToSave = Map<String, dynamic>.from(baseState);
        stateToSave['canvases'] = updatedCanvases;
      } else {
        // Full Template Mode: Load complete editable artwork on layer_0
        stateToSave = Map<String, dynamic>.from(baseState);
      }

      stateToSave['enableStickers'] = false;

      // 2. Generate preview thumbnail & save project in local repository
      final initialThumb = await ProjectThumbnailHelper.renderFromState(stateToSave);
      final newProjectId = await widget.repository.saveProject(
        title: widget.template.name,
        state: stateToSave,
        thumbnailBytes: initialThumb,
      );

      if (mounted) {
        Navigator.pop(context); // Dismiss loading dialog
        Navigator.pop(context, newProjectId);
      }
    } catch (e) {
      debugPrint('Error starting tutorial lesson: $e');
      if (mounted) {
        Navigator.pop(context);
        setState(() => _isCreating = false);
      }
    }
  }

  Map<String, dynamic>? _getDisplayCanvas(Map<String, dynamic>? rawCanvas) {
    if (rawCanvas == null) return null;
    if (_selectedMode == TemplateMode.useTemplate) return rawCanvas;

    final cMap = Map<String, dynamic>.from(rawCanvas);
    final layers = (cMap['layers'] as List<dynamic>?) ?? [];
    final updatedLayers = [];

    for (final l in layers) {
      final lMap = Map<String, dynamic>.from(l as Map<String, dynamic>);
      lMap['opacity'] = 0.32;
      updatedLayers.add(lMap);
    }
    cMap['layers'] = updatedLayers;
    return cMap;
  }

  @override
  Widget build(BuildContext context) {
    final rawCanvas = widget.template.getCanvasForFrame(_currentFrameIndex);
    final activeCanvas = _getDisplayCanvas(rawCanvas);
    final int prevIdx =
        (_currentFrameIndex - 1 + widget.template.frameCount) %
            (widget.template.frameCount > 0 ? widget.template.frameCount : 1);
    final Map<String, dynamic>? ghostCanvas =
        (_showOnionSkin && widget.template.frameCount > 1)
            ? widget.template.getCanvasForFrame(prevIdx)
            : null;

    final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: const AppBackButton(),
        title: Text(
          widget.template.getLocalizedName(context),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: ColorConstants.darkText,
            fontWeight: FontWeight.w900,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
        actions: [
          Container(
            margin: const EdgeInsetsDirectional.only(end: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: ColorConstants.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.timer_outlined, size: 13, color: ColorConstants.primary),
                const SizedBox(width: 4),
                Text(
                  context.tr('minutesApprox', {'min': '${widget.template.estimatedMinutes}'}),
                  style: const TextStyle(
                    color: ColorConstants.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isTablet ? 780 : double.infinity),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.symmetric(
                horizontal: isTablet ? 36.0 : 18.0,
                vertical: isTablet ? 16.0 : 12.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Interactive Studio Playback Stage
                  _buildStudioPlaybackStage(activeCanvas, ghostCanvas),
                  const SizedBox(height: 16),

                  // 2. Overview / Principle Description Card
                  _buildLessonOverviewCard(),
                  // Animator's Coach Tip card hidden for now (kept for later).
                  // if (widget.template.animatorsTip.isNotEmpty ||
                  //     widget.template.recommendedTools.isNotEmpty) ...[
                  //   const SizedBox(height: 12),
                  //   _buildAnimatorsCoachCard(),
                  // ],
                  const SizedBox(height: 16),

                  // 3. Film-Strip Frame Scrubber
                  _buildFrameScrubberStrip(),
                  const SizedBox(height: 18),

                  // 4. Learning Mode Selector (Guided Stencil vs Full Template)
                  _buildLearningModeSelector(),
                  const SizedBox(height: 24),

                  // 5. Start Action Button
                  Padding(
                    padding: const EdgeInsets.only(bottom: 24.0),
                    child: PrimaryButton(
                      text: _isLocked
                          ? context.tr('tutUnlockToStart')
                          : _selectedMode == TemplateMode.drawAccordingTemplate
                              ? context.tr('startGuidedPractice')
                              : context.tr('loadArtworkInStudio'),
                      icon: _isLocked ? Icons.lock_rounded : Icons.draw_rounded,
                      height: isTablet ? 58 : 54,
                      borderRadius: 16,
                      onPressed: _onStartPressed,
                      isLoading: _isCreating,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 1. Interactive Studio Playback Stage
  Widget _buildStudioPlaybackStage(
    Map<String, dynamic>? activeCanvas,
    Map<String, dynamic>? ghostCanvas,
  ) {
    final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;
    return Container(
      width: double.infinity,
      height: isTablet ? 380 : 240,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFEEF0F5),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1B1D28).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Stack(
          children: [
            // Clean Vector Canvas Preview (with optional Onion Skin previous frame)
            Positioned.fill(
              child: CustomPaint(
                painter: TutorialVectorPainter(
                  canvasData: activeCanvas,
                  ghostCanvasData: ghostCanvas,
                  showGrid: false,
                ),
              ),
            ),

            // Top Bar: Category Tag & Mode Badge
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: ColorConstants.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        widget.template.getLocalizedCategory(context).toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: ColorConstants.primary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _selectedMode == TemplateMode.drawAccordingTemplate
                          ? const Color(0xFF1E1B24)
                          : ColorConstants.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _selectedMode == TemplateMode.drawAccordingTemplate
                          ? '✏️ ${context.tr('stencilGuide').toUpperCase()}'
                          : '🎨 ${context.tr('editableArt').toUpperCase()}',
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Bottom Playback Floating Control Bar (Stable anchored layout)
            Positioned(
              bottom: 10,
              left: 10,
              right: 10,
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Transport Buttons: Step Back, Play/Pause, Step Forward
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Step Back Button
                        IconButton(
                          icon: const Icon(Icons.skip_previous_rounded, size: 20, color: ColorConstants.darkText),
                          onPressed: _stepBackward,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          splashRadius: 16,
                        ),
                        const SizedBox(width: 2),

                        // Play/Pause Button
                        GestureDetector(
                          onTap: _togglePlayPause,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: ColorConstants.primary,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: ColorConstants.primary.withValues(alpha: 0.3),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Icon(
                              _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),

                        // Step Forward Button
                        IconButton(
                          icon: const Icon(Icons.skip_next_rounded, size: 20, color: ColorConstants.darkText),
                          onPressed: _stepForward,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          splashRadius: 16,
                        ),
                      ],
                    ),

                    // Frame Indicator Pill (compact, centered, tabular figures)
                    Flexible(
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 72),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          context.tr('frameIndexLabel', {
                            'current': '${_currentFrameIndex + 1}',
                            'total': '${widget.template.frameCount}',
                          }),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: ColorConstants.darkText,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),

                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Onion Skin Preview Toggle
                        Tooltip(
                          message: context.tr('onionSkinPreview'),
                          child: GestureDetector(
                            onTap: () => setState(() => _showOnionSkin = !_showOnionSkin),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                              decoration: BoxDecoration(
                                color: _showOnionSkin
                                    ? const Color(0xFF3B82F6)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _showOnionSkin
                                      ? const Color(0xFF3B82F6)
                                      : const Color(0xFFE2E8F0),
                                  width: 1.0,
                                ),
                              ),
                              child: Icon(
                                Icons.layers_rounded,
                                size: 14,
                                color: _showOnionSkin ? Colors.white : ColorConstants.darkText,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),

                        // Playback Speed Toggle Pill (0.5x / 1.0x / 2.0x)
                        GestureDetector(
                          onTap: _cycleSpeed,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 50),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            decoration: BoxDecoration(
                              color: _playbackSpeed != 1.0
                                  ? ColorConstants.primary
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _playbackSpeed != 1.0
                                    ? ColorConstants.primary
                                    : const Color(0xFFE2E8F0),
                                width: 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.speed_rounded,
                                  size: 13,
                                  color: _playbackSpeed != 1.0 ? Colors.white : ColorConstants.darkText,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${_playbackSpeed}x',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: _playbackSpeed != 1.0 ? Colors.white : ColorConstants.darkText,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 2. Overview & Principle Card
  Widget _buildLessonOverviewCard() {
    final localizedDesc = widget.template.getLocalizedDescription(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEEF0F5), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1B1D28).withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildDifficultyBadge(widget.template.difficulty),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${widget.template.frameCount} ${context.tr('frames')} • 12 FPS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ColorConstants.mediumText,
                  ),
                ),
              ),
            ],
          ),
          if (localizedDesc.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              localizedDesc,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: ColorConstants.darkText,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // 2B. Animator's Pro Tip & Recommended Clipax Tools (currently not shown)
  // ignore: unused_element
  Widget _buildAnimatorsCoachCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF4),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: ColorConstants.primary.withValues(alpha: 0.25),
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb_rounded, size: 17, color: ColorConstants.primary),
              const SizedBox(width: 6),
              Text(
                context.tr('animatorsCoachTip'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: ColorConstants.darkText,
                ),
              ),
            ],
          ),
          if (widget.template.animatorsTip.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              widget.template.animatorsTip,
              style: const TextStyle(
                fontSize: 12.5,
                color: ColorConstants.mediumText,
                height: 1.35,
              ),
            ),
          ],
          if (widget.template.recommendedTools.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '${context.tr('suggestedTools')}:',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: ColorConstants.darkText,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final String tool in widget.template.recommendedTools)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Text(
                            tool,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: ColorConstants.primaryDark,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // 3. Film-Strip Frame Scrubber
  Widget _buildFrameScrubberStrip() {
    final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;
    final double itemSize = isTablet ? 78 : 68;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.movie_creation_outlined, size: 18, color: ColorConstants.primary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.tr('filmStripBreakdown'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: ColorConstants.darkText,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              context.tr('tapFrameToInspect'),
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.grey.shade500,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: itemSize + 4,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: widget.template.frameCount,
            itemBuilder: (context, index) {
              final isCurrent = index == _currentFrameIndex;
              final bool isKeyFrame = widget.template.keyFrameNumbers.contains(index + 1);
              final rawFrameCanvas = widget.template.getCanvasForFrame(index);
              final frameCanvas = _getDisplayCanvas(rawFrameCanvas);

              return GestureDetector(
                onTap: () {
                  setState(() {
                    _currentFrameIndex = index;
                    _isPlaying = false;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: itemSize,
                  height: itemSize,
                  margin: EdgeInsetsDirectional.only(end: isTablet ? 12 : 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isCurrent
                          ? ColorConstants.primary
                          : (isKeyFrame
                              ? ColorConstants.primary.withValues(alpha: 0.45)
                              : const Color(0xFFE2E8F0)),
                      width: isCurrent ? 2.2 : (isKeyFrame ? 1.4 : 1.0),
                    ),
                    boxShadow: isCurrent
                        ? [
                            BoxShadow(
                              color: ColorConstants.primary.withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : [],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: TutorialVectorPainter(
                              canvasData: frameCanvas,
                              showGrid: false,
                            ),
                          ),
                        ),
                        Positioned(
                          top: 3,
                          left: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: isCurrent ? ColorConstants.primary : Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '#${index + 1}',
                              style: const TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        if (isKeyFrame)
                          Positioned(
                            bottom: 3,
                            right: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: ColorConstants.primary,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                context.tr('keyPoseBadge'),
                                style: const TextStyle(
                                  fontSize: 7.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // 4. Learning Mode Selector
  Widget _buildLearningModeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('choosePracticeMode'),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: ColorConstants.darkText,
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Guided Stencil Mode (Recommended)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedMode = TemplateMode.drawAccordingTemplate;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _selectedMode == TemplateMode.drawAccordingTemplate
                          ? ColorConstants.primary.withValues(alpha: 0.06)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _selectedMode == TemplateMode.drawAccordingTemplate
                            ? ColorConstants.primary
                            : const Color(0xFFE2E8F0),
                        width: _selectedMode == TemplateMode.drawAccordingTemplate ? 2.0 : 1.0,
                      ),
                      boxShadow: _selectedMode == TemplateMode.drawAccordingTemplate
                          ? [
                              BoxShadow(
                                color: ColorConstants.primary.withValues(alpha: 0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : [],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.edit_note_rounded,
                              size: 20,
                              color: _selectedMode == TemplateMode.drawAccordingTemplate
                                  ? ColorConstants.primary
                                  : ColorConstants.mediumText,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                context.tr('guidedStencil'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: _selectedMode == TemplateMode.drawAccordingTemplate
                                    ? ColorConstants.primary
                                    : ColorConstants.darkText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.tr('guidedStencilDesc'),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Colors.grey.shade600,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Full Template Option
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedMode = TemplateMode.useTemplate;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _selectedMode == TemplateMode.useTemplate
                          ? ColorConstants.primary.withValues(alpha: 0.06)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _selectedMode == TemplateMode.useTemplate
                            ? ColorConstants.primary
                            : const Color(0xFFE2E8F0),
                        width: _selectedMode == TemplateMode.useTemplate ? 2.0 : 1.0,
                      ),
                      boxShadow: _selectedMode == TemplateMode.useTemplate
                          ? [
                              BoxShadow(
                                color: ColorConstants.primary.withValues(alpha: 0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : [],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.layers_rounded,
                              size: 20,
                              color: _selectedMode == TemplateMode.useTemplate
                                  ? ColorConstants.primary
                                  : ColorConstants.mediumText,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                context.tr('fullArtwork'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: _selectedMode == TemplateMode.useTemplate
                                    ? ColorConstants.primary
                                    : ColorConstants.darkText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.tr('fullArtworkDesc'),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Colors.grey.shade600,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDifficultyBadge(TutorialDifficulty difficulty) {
    Color bg;
    Color text;
    String label;

    switch (difficulty) {
      case TutorialDifficulty.beginner:
        bg = const Color(0xFFE8F5E9);
        text = const Color(0xFF2E7D32);
        label = context.tr('beginner');
        break;
      case TutorialDifficulty.intermediate:
        bg = ColorConstants.primaryLight;
        text = ColorConstants.primaryDark;
        label = context.tr('medium');
        break;
      case TutorialDifficulty.advanced:
        bg = const Color(0xFFFFEBEE);
        text = const Color(0xFFC62828);
        label = context.tr('master');
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: text,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

