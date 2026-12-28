import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../../premium/presentation/widgets/launch_paywall.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../main.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/analytics_service.dart';
import '../../../../core/services/incoming_file_service.dart';
import '../../../../core/services/rating_strategy_service.dart';
import '../../../../services/addHelper/ad_maniget.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/utils/app_path_provider.dart';
import '../../data/project_repository.dart';
import '../../data/project_bundle_service.dart';
import '../../../../services/addHelper/raster_idle.dart';
import '../../domain/project_model.dart';
import '../../domain/project_sort.dart';
import '../widgets/project_card.dart';
import 'create_project_screen.dart';
import '../../../templates/presentation/screens/templates_screen.dart';
import '../../../templates/presentation/screens/template_detail_screen.dart';
import '../../../templates/data/tutorial_access_service.dart';
import '../../../premium/data/store_region_service.dart';
import '../../../templates/presentation/widgets/tutorial_unlock_sheet.dart';
import '../../../templates/data/tutorials_data.dart';
import '../../../templates/data/tutorial_project_builder.dart';
import '../../../templates/domain/template_model.dart';
import '../../../editor/presentation/screens/editor_screen.dart';
import '../../../../core/widgets/animated_dashed_border.dart';
import '../../../premium/presentation/providers/premium_provider.dart';
import '../../../premium/presentation/screens/premium_screen.dart';
import '../../../premium/presentation/widgets/animated_pro_button.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../whats_new/presentation/whats_new_screen.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  final ProjectRepository repository;

  /// True when arriving straight from the splash or onboarding: opens the
  /// launch Pro screen once (see [LaunchPaywall]).
  final bool showLaunchPaywall;

  const ProjectsScreen({
    super.key,
    required this.repository,
    this.showLaunchPaywall = false,
  });

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen>
    with RouteAware {
  List<ProjectMeta> _projects = [];
  List<TemplateModel> _featuredTemplates = [];
  int _currentTab = 0; // 0: Home, 1: Projects

  // Projects search state
  String _projectSearchQuery = '';
  final TextEditingController _projectSearchController =
      TextEditingController();

  // Projects sort state (own file: the editor rewrites app_preferences.json wholesale)
  static const String _projectSortFileName = 'project_sort.json';
  ProjectSort _projectSort = ProjectSort.lastEdited;
  bool _isOpeningProject = false;
  bool _isBackfillingThumbnails = false;
  final Set<String> _checkedMissingThumbKeys = <String>{};

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.logScreenView(screenName: 'ProjectsScreen');
    _loadData();
    _loadProjectSort();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) IncomingFileService.attach(_onIncomingFile);
    });
    TutorialAccessService.instance.addListener(_onTutorialAccessChanged);
    if (widget.showLaunchPaywall) {
      Future<void>.delayed(LaunchPaywall.openDelay, () async {
        if (!mounted) return;
        await LaunchPaywall.maybeShow(context);
        // After the paywall (like FlipaClip): what's new since the update.
        if (mounted) await WhatsNewScreen.maybeShow(context);
      });
    }
  }

  void _onTutorialAccessChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadProjectSort() async {
    try {
      final dir = await AppPathProvider.getSafeDocumentsDirectory();
      final file = File('${dir.path}/$_projectSortFileName');
      if (!await file.exists()) return;
      final dynamic data = jsonDecode(await file.readAsString());
      final dynamic saved = data is Map ? data['sort'] : null;
      for (final ProjectSort s in ProjectSort.values) {
        if (s.name == saved) {
          if (mounted && s != _projectSort) setState(() => _projectSort = s);
          return;
        }
      }
    } catch (_) {}
  }

  Future<void> _setProjectSort(ProjectSort sort) async {
    if (sort == _projectSort) return;
    setState(() => _projectSort = sort);
    unawaited(AnalyticsService.instance.logProjectsSorted(sortBy: sort.name));
    try {
      final dir = await AppPathProvider.getSafeDocumentsDirectory();
      await File('${dir.path}/$_projectSortFileName')
          .writeAsString(jsonEncode({'sort': sort.name}));
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final modalRoute = ModalRoute.of(context);
    if (modalRoute != null) {
      routeObserver.subscribe(this, modalRoute);
    }
  }

  @override
  void didPopNext() {
    // Top route was popped, returning focus to ProjectsScreen: refresh immediately!
    _loadProjects();
  }

  @override
  void dispose() {
    IncomingFileService.detach(_onIncomingFile);
    routeObserver.unsubscribe(this);
    TutorialAccessService.instance.removeListener(_onTutorialAccessChanged);
    _projectSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    await Future.wait([_loadProjectsInternal(), _loadFeaturedTutorials()]);
    if (mounted) {
      setState(() {});
      RatingStrategyService.recordHomeVisit(context);
    }
  }

  Future<void> _loadProjectsInternal() async {
    final projects = await widget.repository.listProjects();
    _keepStartedTutorialsUnlocked(projects);
    if (mounted) {
      _projects = projects;
      unawaited(_backfillMissingThumbnails(projects));
    }
  }

  Future<void> _loadProjects() async {
    final projects = await widget.repository.listProjects();
    _keepStartedTutorialsUnlocked(projects);
    if (mounted) {
      setState(() {
        _projects = projects;
      });
      unawaited(_backfillMissingThumbnails(projects));
    }
  }

  /// Tutorials the user already started (saved as a project with the
  /// tutorial's name) stay unlocked even if they are Pro lessons.
  void _keepStartedTutorialsUnlocked(List<ProjectMeta> projects) {
    unawaited(
      TutorialAccessService.instance.unlockStartedFromProjectTitles(
        projects.map((p) => p.title),
      ),
    );
  }

  Future<void> _backfillMissingThumbnails(List<ProjectMeta> projects) async {
    if (_isBackfillingThumbnails) return;
    _isBackfillingThumbnails = true;
    try {
      for (final meta in List<ProjectMeta>.from(projects)) {
        if (!mounted) return;
        final bool hasThumb =
            meta.thumbnailPath != null &&
            meta.thumbnailPath!.isNotEmpty &&
            File(meta.thumbnailPath!).existsSync();
        if (hasThumb) continue;

        final String checkKey =
            '${meta.id}_${meta.lastModified.millisecondsSinceEpoch}';
        if (_checkedMissingThumbKeys.contains(checkKey)) continue;
        _checkedMissingThumbKeys.add(checkKey);

        // Yield between projects so list scrolling & touch input stay unblocked.
        await Future<void>.delayed(const Duration(milliseconds: 24));
        if (!mounted) return;

        final ProjectMeta? updated = await widget.repository
            .ensureThumbnailFromSavedState(meta.id);
        if (!mounted || updated == null) continue;

        final int idx = _projects.indexWhere((p) => p.id == updated.id);
        if (idx != -1) {
          setState(() {
            _projects[idx] = updated;
          });
        }
      }
    } finally {
      _isBackfillingThumbnails = false;
    }
  }

  Future<void> _loadFeaturedTutorials() async {
    try {
      final all = await TutorialsData.loadAllTutorials();
      if (mounted) {
        // Pick diverse featured tutorials across categories for Home
        const List<String> ids = [
          'bouncing_ball',
          'squash_and_stretch',
          'walk_cycle',
          'cat_walk',
          'stickman_backflip',
          'water_splash',
          'birthday_cake_loop',
          'two_character_pass',
          'heavy_monster_stomp',
          'shape_morphing',
        ];
        final Map<String, TemplateModel> byId = {for (final t in all) t.id: t};
        _featuredTemplates = [
          for (final id in ids)
            if (byId.containsKey(id)) byId[id]!,
        ];
        if (_featuredTemplates.isEmpty && all.isNotEmpty) {
          _featuredTemplates = all.take(6).toList();
        }
      }
    } catch (e) {
      debugPrint('Error loading featured tutorials: $e');
    }
  }

  Future<void> _createNewProject() async {
    final projectId = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            CreateProjectScreen(repository: widget.repository),
      ),
    );
    if (projectId != null && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => EditorScreen(projectId: projectId),
        ),
      );
      if (mounted) {
        await RatingStrategyService.recordProjectCreated(context);
      }
      if (mounted) {
        await RatingStrategyService.recordReturnedFromEditor(context);
      }
    }
    if (mounted) {
      await _loadProjects();
    }
  }

  Future<void> _openProject(ProjectMeta project) async {
    if (_isOpeningProject) return;
    _isOpeningProject = true;
    try {
      AnalyticsService.instance.logProjectOpened(
        projectId: project.id,
        frameCount: project.frameCount,
      );
      await AdManager.showHistoryInterstitialIfEnabled();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => EditorScreen(projectId: project.id),
        ),
      );
      if (mounted) {
        await RatingStrategyService.recordReturnedFromEditor(context);
        await _loadProjects();
      }
    } finally {
      _isOpeningProject = false;
    }
  }

  Future<void> _openTutorial(TemplateModel template) async {
    AnalyticsService.instance.logTutorialViewed(tutorialTitle: template.name);
    final access = TutorialAccessService.instance;
    // Locked lesson (non-Russian users): straight to the Pro screen; open the
    // lesson only if they got Pro there.
    if (access.isLocked(template) && !StoreRegionService.instance.isRussianUser) {
      final bool unlocked =
          await TutorialUnlockSheet.requestAccess(context, template);
      if (!unlocked || !mounted) return;
    }
    // Locked lessons get the Pro/ad offer instead: no extra interstitial.
    if (!access.isLocked(template)) {
      await AdManager.showTutorialInterstitialIfEnabled();
    }
    if (!mounted) return;
    final projectId = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => TemplateDetailScreen(
          repository: widget.repository,
          template: template,
        ),
      ),
    );
    if (projectId != null && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => EditorScreen(projectId: projectId),
        ),
      );
      if (mounted) {
        await RatingStrategyService.recordReturnedFromEditor(context);
      }
    }
    if (mounted) {
      await _loadProjects();
    }
  }

  Future<void> _openTemplatesLibrary({bool showAd = true}) async {
    if (showAd) {
      await AdManager.showTutorialInterstitialIfEnabled();
      if (!mounted) return;
    }
    final projectId = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => TemplatesScreen(repository: widget.repository),
      ),
    );
    if (projectId != null && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => EditorScreen(projectId: projectId),
        ),
      );
      if (mounted) {
        await RatingStrategyService.recordReturnedFromEditor(context);
      }
    }
    if (mounted) {
      await _loadProjects();
    }
  }

  Future<void> _renameProject(ProjectMeta project) async {
    final newTitle = await AppDialogs.showRenameProjectDialog(
      context,
      initialTitle: project.title,
    );

    if (newTitle != null && newTitle.trim().isNotEmpty) {
      try {
        // One locked read-modify-write: can't overwrite a concurrent editor save.
        await widget.repository.updateProject(
          project.id,
          title: newTitle.trim(),
        );
      } catch (e) {
        debugPrint('Error renaming project: $e');
      }
      _loadProjects();
    }
  }

  Future<void> _duplicateProject(ProjectMeta project) async {
    try {
      final projectData = await widget.repository.loadProject(project.id);
      if (projectData != null) {
        List<int>? thumbnailBytes;
        if (project.thumbnailPath != null) {
          final thumbFile = File(project.thumbnailPath!);
          if (await thumbFile.exists()) {
            thumbnailBytes = await thumbFile.readAsBytes();
          }
        }
        await widget.repository.saveProject(
          projectId: null,
          title: '${project.title} (Copy)',
          state: projectData.state,
          thumbnailBytes: thumbnailBytes,
        );
        AnalyticsService.instance.logProjectDuplicated(projectId: project.id);
      }
    } catch (e) {
      debugPrint('Error duplicating project: $e');
    }
    _loadProjects();
  }

  Future<void> _shareProject(ProjectMeta project) async {
    AppDialogs.showProgressDialog(context, message: context.tr('preparingProject'));
    String? path;
    Object? error;
    try {
      path = await widget.repository.exportProjectBundle(project.id);
    } catch (e) {
      error = e;
      debugPrint('Error exporting project bundle: $e');
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    if (path == null) {
      await AppDialogs.showNoticeDialog(
        context,
        title: context.tr('shareProject'),
        message: error is ProjectBundleException
            ? context.tr(error.code)
            : context.tr('bundleErrorGeneric'),
        isError: true,
      );
      return;
    }
    AnalyticsService.instance.logShareClicked(contentType: 'project_bundle', format: 'clipax');
    await waitForRasterIdle(timeout: const Duration(milliseconds: 500));
    await Share.shareXFiles(
      [XFile(path, mimeType: 'application/zip')],
      subject: project.title,
      text: '${project.title} — Clipax',
    );
  }

  Future<void> _importProject() async {
    String? pickedPath;
    try {
      await waitForRasterIdle(timeout: const Duration(milliseconds: 500));
      final result = await FilePickerPlatform.instance.pickFiles(type: FileType.any);
      if (result.isNotEmpty) pickedPath = result.first.path;
    } catch (e) {
      debugPrint('Import pick failed: $e');
    }
    if (pickedPath == null || !mounted) return;
    await _importFromPath(pickedPath);
  }

  /// "Open with Clipax" from another app. Imports run one after another.
  Future<void> _importQueue = Future<void>.value();

  void _onIncomingFile(String path) {
    _importQueue = _importQueue.then((_) async {
      try {
        if (mounted) await _importFromPath(path);
      } finally {
        await IncomingFileService.deleteCopy(path);
      }
    });
  }

  Future<void> _importFromPath(String pickedPath) async {
    if (!mounted) return;
    AppDialogs.showProgressDialog(context, message: context.tr('importingProject'));
    ProjectMeta? imported;
    Object? error;
    try {
      imported = await widget.repository.importProjectBundle(pickedPath);
    } catch (e) {
      error = e;
      debugPrint('Error importing project bundle: $e');
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    if (imported == null) {
      await AppDialogs.showNoticeDialog(
        context,
        title: context.tr('importProject'),
        message: error is ProjectBundleException
            ? context.tr(error.code)
            : context.tr('bundleErrorGeneric'),
        isError: true,
      );
      return;
    }
    await _loadProjects();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF2A2533),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Text(
          context.tr('projectImported', {'title': imported.title}),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
    );
  }

  Widget _buildImportButton() {
    return Tooltip(
      message: context.tr('importProject'),
      child: Semantics(
        button: true,
        label: context.tr('importProject'),
        child: GestureDetector(
          key: const ValueKey('import_project_button'),
          onTap: _importProject,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: ColorConstants.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.file_download_outlined, size: 17, color: ColorConstants.primary),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteProject(ProjectMeta project) async {
    final confirm = await AppDialogs.showDeleteProjectDialog(
      context,
      title: project.title,
    );

    if (confirm == true) {
      await widget.repository.deleteProject(project.id);
      AnalyticsService.instance.logProjectDeleted(projectId: project.id);
      _loadProjects();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldExit = await AppDialogs.showExitAppDialog(context);
        if (shouldExit) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FC),
        body: SafeArea(
          child: _currentTab == 0 ? _buildHomeTab() : _buildProjectsTab(),
        ),
        bottomNavigationBar: CurvedScoopBottomNavBar(
          currentTab: _currentTab,
          onTabSelected: (index) {
            if (_currentTab != index) {
              setState(() => _currentTab = index);
              _loadProjects();
            }
          },
          onCenterAction: _createNewProject,
        ),
      ),
    );
  }

  // ==========================================
  // HOME TAB
  // ==========================================
  Widget _buildHomeTab() {
    final recentProjects = _projects.take(4).toList();

    return Column(
      children: [
        // 1. Header Row (Brand Title + Get Pro + Settings): fixed at the top,
        // only the content below scrolls.
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
          child: _buildHomeHeader(),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadData,
            color: ColorConstants.primary,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(
                left: 20.0,
                right: 20.0,
                top: 8.0,
                bottom: 96.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 2. Hero Quick-Create Banner
                  _buildHeroBanner(),
                  const SizedBox(height: 22),

                  // 3. Featured Tutorials & Academy Carousel
                  _buildFeaturedTutorialsSection(),
                  const SizedBox(height: 24),

                  // 4. Recent Projects Section
                  _buildRecentProjectsSection(recentProjects),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHomeHeader() {
    final bool isPro = ref.watch(premiumProvider.select((s) => s.isPro));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.ltr,
                children: [
                  const Text(
                    'clip',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: ColorConstants.darkText,
                      letterSpacing: -1.0,
                    ),
                  ),
                  ShaderMask(
                    shaderCallback: (bounds) {
                      return const LinearGradient(
                        colors: [ColorConstants.primary, Color(0xFFFFB038)],
                      ).createShader(bounds);
                    },
                    child: const Text(
                      'ax',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -1.0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: ColorConstants.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${context.tr('whereIdeasTurnIntoMotion')} ✨',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: ColorConstants.mediumText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),

        // Pro button: only for free users (Pro users don't need an upsell).
        if (!isPro) ...[
          AnimatedProButton(
            isPro: isPro,
            onTap: () => PremiumScreen.show(context),
          ),
          const SizedBox(width: 8),
        ],

        // Settings Button
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const SettingsScreen()),
            );
          },
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(
              Icons.settings_outlined,
              color: ColorConstants.darkText,
              size: 20,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroBanner() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF9318), Color(0xFFFF7A1A), Color(0xFFFF5E28)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Background subtle decorative pattern circles
          Positioned(
            right: -20,
            top: -20,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
          ),
          Positioned(
            right: 40,
            bottom: -30,
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),

          // Content
          Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              context.tr('studioCanvas').toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.tr('startAnimating'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            context.tr('startAnimatingSubtitle'),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: 12.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.20),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.draw_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Action buttons row
                Row(
                  children: [
                    // New Project Button
                    GestureDetector(
                      onTap: _createNewProject,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.add_circle_rounded,
                              color: ColorConstants.primary,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              context.tr('newProject'),
                              style: const TextStyle(
                                color: ColorConstants.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Explore Templates Button
                    GestureDetector(
                      onTap: _openTemplatesLibrary,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.40),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              context.tr('templates'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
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
        ],
      ),
    );
  }

  Widget _buildFeaturedTutorialsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Row(
          children: [
            const Icon(
              Icons.school_rounded,
              color: ColorConstants.primary,
              size: 20,
            ),
            const SizedBox(width: 6),
            Text(
              context.tr('animationAcademy'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: ColorConstants.darkText,
                letterSpacing: -0.3,
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () => _openTemplatesLibrary(showAd: false),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: ColorConstants.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.tr('seeAll'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: ColorConstants.primary,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 10,
                      color: ColorConstants.primary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          context.tr('masterAnimationPrinciples'),
          style: const TextStyle(
            fontSize: 12.5,
            color: ColorConstants.mediumText,
          ),
        ),
        const SizedBox(height: 14),

        // Horizontal Carousel
        if (_featuredTemplates.isNotEmpty)
          SizedBox(
            height: 212,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _featuredTemplates.length,
              separatorBuilder: (c, i) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final template = _featuredTemplates[index];
                return _buildFeaturedTutorialCard(template);
              },
            ),
          )
        else
          SizedBox(
            height: 212,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 3,
              separatorBuilder: (c, i) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                return Container(
                  width: 220,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFEEF0F5)),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildFeaturedTutorialCard(TemplateModel template) {
    final canvases = (template.projectState?['canvases'] as List?) ?? [];

    return GestureDetector(
      onTap: () => _openTutorial(template),
      child: Container(
        width: 190,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFEEF0F5), width: 1.0),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1B1D28).withValues(alpha: 0.04),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Preview Canvas Box
            Container(
              height: 105,
              decoration: const BoxDecoration(
                color: Color(0xFFFAFBFD),
                borderRadius: BorderRadius.vertical(top: Radius.circular(19)),
                border: Border(
                  bottom: BorderSide(color: Color(0xFFF1F3F7), width: 1.0),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(19),
                    ),
                    child: TutorialLivePreview(
                      canvases: canvases,
                      placeholder: const Center(
                        child: Icon(
                          Icons.motion_photos_on_rounded,
                          color: ColorConstants.primary,
                          size: 36,
                        ),
                      ),
                    ),
                  ),

                  // Frame count pill
                  PositionedDirectional(
                    top: 8,
                    start: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        context.tr('framesCount', {
                          'count': '${template.frameCount}',
                        }),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),

                  // Difficulty pill
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: _buildDifficultyBadge(template.difficulty),
                  ),

                  // Pro lock (iOS free users only)
                  if (TutorialAccessService.instance.isLocked(template))
                    const PositionedDirectional(
                      bottom: 8,
                      end: 8,
                      child: TutorialLockBadge(),
                    ),
                ],
              ),
            ),

            // Bottom Info
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          template.getLocalizedName(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: ColorConstants.darkText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          template.getLocalizedDescription(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: ColorConstants.mediumText,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.timer_outlined,
                          size: 12,
                          color: ColorConstants.primary,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            context.tr('minutesApprox', {
                              'min': '${template.estimatedMinutes}',
                            }),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: ColorConstants.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          context.tr('practice'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: ColorConstants.primary,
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(color: text, fontSize: 9, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _buildRecentProjectsSection(List<ProjectMeta> recentProjects) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Row(
          children: [
            const Icon(
              Icons.history_rounded,
              color: ColorConstants.primary,
              size: 20,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                context.tr('recentProjects'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ColorConstants.darkText,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _buildImportButton(),
            if (_projects.isNotEmpty) const SizedBox(width: 8),
            if (_projects.isNotEmpty)
              GestureDetector(
                onTap: () {
                  setState(() {
                    _currentTab = 1;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: ColorConstants.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.tr('viewAll'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ColorConstants.primary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 10,
                        color: ColorConstants.primary,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),

        // Recent Projects Content
        if (recentProjects.isEmpty)
          _buildEmptyState()
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: recentProjects.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: MediaQuery.of(context).size.shortestSide >= 600
                  ? (MediaQuery.of(context).size.width >= 900 ? 4 : 3)
                  : 2,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: MediaQuery.of(context).size.shortestSide >= 600
                  ? 0.84
                  : 0.78,
            ),
            itemBuilder: (context, index) {
              final project = recentProjects[index];
              return ProjectCard(
                project: project,
                onTap: () => _openProject(project),
                onRename: () => _renameProject(project),
                onDuplicate: () => _duplicateProject(project),
                onDelete: () => _deleteProject(project),
                onShare: () => _shareProject(project),
              );
            },
          ),
      ],
    );
  }

  // ==========================================
  // PROJECTS TAB (ALL PROJECTS)
  // ==========================================
  Widget _buildProjectsTab() {
    final filteredProjects = sortProjects(
      _projectSort,
      _projectSearchQuery.trim().isEmpty
          ? _projects
          : _projects
                .where(
                  (p) => p.title.toLowerCase().contains(
                    _projectSearchQuery.toLowerCase(),
                  ),
                )
                .toList(),
    );

    return Padding(
      padding: const EdgeInsets.only(left: 20.0, right: 20.0, top: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Expanded(
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('allProjects'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: ColorConstants.darkText,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.tr('animationsInStudio', {
                      'count': '${_projects.length}',
                    }),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: ColorConstants.mediumText,
                    ),
                  ),
                ],
              ),
              ),
              const SizedBox(width: 8),
              _buildImportButton(),
              const SizedBox(width: 8),
              // Quick New Project Button
              GestureDetector(
                onTap: _createNewProject,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: ColorConstants.primary,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add, color: Colors.white, size: 16),
                      const SizedBox(width: 4),
                      Text(
                        context.tr('add'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Search Bar + Sort
          Row(
            children: [
              Expanded(
                child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEEF0F6)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _projectSearchController,
                  onChanged: (val) {
                    setState(() => _projectSearchQuery = val);
                  },
                  decoration: InputDecoration(
                    hintText: context.tr('searchProjects'),
                    hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: ColorConstants.mediumText,
                      size: 20,
                    ),
                    suffixIcon: _projectSearchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.clear_rounded,
                              size: 16,
                              color: Colors.grey,
                            ),
                            onPressed: () {
                              _projectSearchController.clear();
                              setState(() => _projectSearchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 16,
                    ),
                  ),
                ),
              ),
              ),
              const SizedBox(width: 10),
              _buildSortButton(),
            ],
          ),
          const SizedBox(height: 16),

          // Projects grid or empty state
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadProjects,
              color: ColorConstants.primary,
              child: filteredProjects.isEmpty
                  ? SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: _buildEmptyState(
                        isSearching: _projectSearchQuery.trim().isNotEmpty,
                      ),
                    )
                  : GridView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: filteredProjects.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount:
                            MediaQuery.of(context).size.shortestSide >= 600
                            ? (MediaQuery.of(context).size.width >= 900 ? 4 : 3)
                            : 2,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio:
                            MediaQuery.of(context).size.shortestSide >= 600
                            ? 0.84
                            : 0.78,
                      ),
                      itemBuilder: (context, index) {
                        final project = filteredProjects[index];
                        return ProjectCard(
                          project: project,
                          onTap: () => _openProject(project),
                          onRename: () => _renameProject(project),
                          onDuplicate: () => _duplicateProject(project),
                          onDelete: () => _deleteProject(project),
                          onShare: () => _shareProject(project),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // PROJECT SORTING
  // ==========================================
  static const Map<ProjectSort, IconData> _projectSortIcons = {
    ProjectSort.lastEdited: Icons.history_rounded,
    ProjectSort.newest: Icons.fiber_new_rounded,
    ProjectSort.oldest: Icons.hourglass_bottom_rounded,
    ProjectSort.nameAZ: Icons.sort_by_alpha_rounded,
    ProjectSort.nameZA: Icons.sort_by_alpha_rounded,
  };

  static const Map<ProjectSort, String> _projectSortLabelKeys = {
    ProjectSort.lastEdited: 'sortLastEdited',
    ProjectSort.newest: 'sortNewest',
    ProjectSort.oldest: 'sortOldest',
    ProjectSort.nameAZ: 'sortNameAZ',
    ProjectSort.nameZA: 'sortNameZA',
  };

  Widget _buildSortButton() {
    final bool isCustom = _projectSort != ProjectSort.lastEdited;
    return Tooltip(
      message: context.tr('sortBy'),
      child: Material(
        color: isCustom
            ? ColorConstants.primary.withValues(alpha: 0.12)
            : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _showSortSheet,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isCustom
                    ? ColorConstants.primary.withValues(alpha: 0.45)
                    : const Color(0xFFEEF0F6),
              ),
            ),
            child: Icon(
              Icons.swap_vert_rounded,
              size: 22,
              color: isCustom ? ColorConstants.primary : ColorConstants.mediumText,
            ),
          ),
        ),
      ),
    );
  }

  void _showSortSheet() {
    FocusScope.of(context).unfocus();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(left: 12, right: 12, bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 8),
                  child: Text(
                    context.tr('sortBy'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: ColorConstants.darkText,
                    ),
                  ),
                ),
                for (final ProjectSort sort in ProjectSort.values)
                  _buildSortOption(sheetContext, sort),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSortOption(BuildContext sheetContext, ProjectSort sort) {
    final bool selected = sort == _projectSort;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      tileColor: selected ? ColorConstants.primary.withValues(alpha: 0.08) : null,
      leading: Icon(
        _projectSortIcons[sort],
        color: selected ? ColorConstants.primary : ColorConstants.mediumText,
      ),
      title: Text(
        context.tr(_projectSortLabelKeys[sort]!),
        style: TextStyle(
          fontSize: 15,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          color: selected ? ColorConstants.primary : ColorConstants.darkText,
        ),
      ),
      trailing: selected
          ? const Icon(Icons.check_rounded, color: ColorConstants.primary)
          : null,
      onTap: () {
        Navigator.of(sheetContext).pop();
        _setProjectSort(sort);
      },
    );
  }

  Widget _buildEmptyState({bool isSearching = false}) {
    return AnimatedDashedBorder(
      color: const Color(0xFFFFD4A3),
      strokeWidth: 1.5,
      dashLength: 8,
      dashGap: 6,
      borderRadius: 24,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 36.0, horizontal: 20.0),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFFFF7ED),
                ),
                child: Center(
                  child: Icon(
                    isSearching
                        ? Icons.search_off_rounded
                        : Icons.folder_open_outlined,
                    color: const Color(0xFFFFB054),
                    size: 34,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isSearching
                    ? context.tr('noMatchingProjects')
                    : context.tr('noProjectsYet'),
                style: const TextStyle(
                  color: ColorConstants.darkText,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isSearching
                    ? context.tr('tryDifferentKeyword')
                    : context.tr('startCreativeJourney'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ColorConstants.mediumText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
              ),
              if (!isSearching) ...[
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _createNewProject,
                  icon: const Icon(
                    Icons.add_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: Text(
                    context.tr('createAnimation'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// CURVED SCOOPED BOTTOM NAVIGATION BAR
// ============================================================================

class CurvedScoopBottomNavBar extends StatelessWidget {
  final int currentTab;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onCenterAction;

  const CurvedScoopBottomNavBar({
    super.key,
    required this.currentTab,
    required this.onTabSelected,
    required this.onCenterAction,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    const double barHeight = 64.0;
    final double totalHeight = barHeight + bottomPadding;

    return SizedBox(
      height: totalHeight + 12.0,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // 1. Curved Scooped White Background
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: totalHeight,
            child: CustomPaint(
              size: Size(double.infinity, totalHeight),
              painter: _CurvedScoopPainter(
                backgroundColor: Colors.white,
                borderColor: const Color(0xFFEFF1F6),
                scoopRadius: 34.0,
                scoopDepth: 20.0,
                cornerRadius: 24.0,
              ),
            ),
          ),

          // 2. Side Tab Items (Home on left, Projects on right)
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomPadding,
            height: barHeight,
            child: Row(
              children: [
                // Left Tab (Home)
                Expanded(
                  child: _buildNavItem(
                    icon: currentTab == 0
                        ? Icons.home_rounded
                        : Icons.home_outlined,
                    label: context.tr('homeTab'),
                    isSelected: currentTab == 0,
                    onTap: () => onTabSelected(0),
                  ),
                ),

                // Center Spacer for the floating circle
                const SizedBox(width: 84),

                // Right Tab (Projects)
                Expanded(
                  child: _buildNavItem(
                    icon: currentTab == 1
                        ? Icons.folder_rounded
                        : Icons.folder_outlined,
                    label: context.tr('projectsTab'),
                    isSelected: currentTab == 1,
                    onTap: () => onTabSelected(1),
                  ),
                ),
              ],
            ),
          ),

          // 3. Central Protruding Floating Action Button in App Signature Theme
          Positioned(
            top: 0,
            child: GestureDetector(
              onTap: onCenterAction,
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFFF9318),
                      Color(0xFFFF7A1A),
                      Color(0xFFFF5E28),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(Icons.add_rounded, color: Colors.white, size: 30),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final Color itemColor = isSelected
        ? ColorConstants.primary
        : ColorConstants.un_select_color;

    return InkWell(
      onTap: onTap,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 25, color: itemColor),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: itemColor,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              fontSize: 11,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _CurvedScoopPainter extends CustomPainter {
  final Color backgroundColor;
  final Color borderColor;
  final double scoopRadius;
  final double scoopDepth;
  final double cornerRadius;

  _CurvedScoopPainter({
    required this.backgroundColor,
    required this.borderColor,
    required this.scoopRadius,
    required this.scoopDepth,
    required this.cornerRadius,
  });

  Path _createPath(Size size) {
    final path = Path();
    final w = size.width;
    final h = size.height;
    final cX = w / 2;

    final double rCorner = cornerRadius;
    final double rScoop = scoopRadius;
    final double dScoop = scoopDepth;
    final double t = 16.0;

    final double x1 = cX - rScoop - t;
    final double x2 = cX + rScoop + t;

    path.moveTo(0, h);
    path.lineTo(0, rCorner);
    path.quadraticBezierTo(0, 0, rCorner, 0);
    path.lineTo(x1, 0);

    // Smooth entrance into scoop
    path.cubicTo(cX - rScoop, 0, cX - rScoop + 6, dScoop, cX, dScoop);

    // Smooth exit from scoop
    path.cubicTo(cX + rScoop - 6, dScoop, cX + rScoop, 0, x2, 0);

    path.lineTo(w - rCorner, 0);
    path.quadraticBezierTo(w, 0, w, rCorner);
    path.lineTo(w, h);
    path.close();

    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _createPath(size);

    // Draw clean ambient drop shadow
    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.06), 10.0, false);

    // Draw solid white fill
    final fillPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // Draw subtle hairline top border
    final strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _CurvedScoopPainter oldDelegate) {
    return oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.scoopRadius != scoopRadius ||
        oldDelegate.scoopDepth != scoopDepth ||
        oldDelegate.borderColor != borderColor;
  }
}
