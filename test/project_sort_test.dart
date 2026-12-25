import 'package:flutter_test/flutter_test.dart';
import 'package:dummy/features/projects/domain/project_model.dart';
import 'package:dummy/features/projects/domain/project_sort.dart';

ProjectMeta p(String title, int created, int edited) => ProjectMeta(
      id: title,
      title: title,
      createdAt: DateTime(2026, 1, created),
      lastModified: DateTime(2026, 2, edited),
    );

void main() {
  final list = [
    p('Scene 10', 1, 5),
    p('scene 2', 3, 9),
    p('Apple', 2, 1),
    p('Zebra', 4, 7),
  ];
  List<String> titles(ProjectSort s) => sortProjects(s, list).map((e) => e.title).toList();

  test('last edited: newest edit first', () {
    expect(titles(ProjectSort.lastEdited), ['scene 2', 'Zebra', 'Scene 10', 'Apple']);
  });
  test('newest / oldest by creation date', () {
    expect(titles(ProjectSort.newest), ['Zebra', 'scene 2', 'Apple', 'Scene 10']);
    expect(titles(ProjectSort.oldest), ['Scene 10', 'Apple', 'scene 2', 'Zebra']);
  });
  test('name A-Z / Z-A is natural and case-insensitive', () {
    expect(titles(ProjectSort.nameAZ), ['Apple', 'scene 2', 'Scene 10', 'Zebra']);
    expect(titles(ProjectSort.nameZA), ['Zebra', 'Scene 10', 'scene 2', 'Apple']);
  });
  test('input list is not reordered', () {
    sortProjects(ProjectSort.nameAZ, list);
    expect(list.first.title, 'Scene 10');
  });
  test('naturalCompare edge cases', () {
    expect(naturalCompare('a', 'a'), 0);
    expect(naturalCompare('', 'a') < 0, isTrue);
    expect(naturalCompare('x99999999999999999999999', 'x100000000000000000000000') < 0, isTrue);
  });
  test('every sort has a stable persisted name', () {
    expect(ProjectSort.values.map((e) => e.name),
        ['lastEdited', 'newest', 'oldest', 'nameAZ', 'nameZA']);
  });
}
