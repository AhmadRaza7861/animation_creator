import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../projects/data/project_repository.dart';
import 'editor_controller.dart';

final projectRepositoryProvider = Provider<ProjectRepository>((ref) {
  return ProjectRepository();
});

final editorControllerProvider = ChangeNotifierProvider.autoDispose.family<EditorController, String?>((ref, projectId) {
  final repo = ref.watch(projectRepositoryProvider);
  final controller = EditorController(repository: repo, projectId: projectId);
  return controller;
});
