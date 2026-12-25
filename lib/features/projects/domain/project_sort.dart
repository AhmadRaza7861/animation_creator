import 'project_model.dart';

/// Sort orders for the "All Projects" tab. Persisted by [Enum.name], so keep
/// the names stable.
enum ProjectSort { lastEdited, newest, oldest, nameAZ, nameZA }

/// Returns a sorted copy of [projects]; the input list is never reordered.
/// Ties fall back to most recently edited first.
List<ProjectMeta> sortProjects(ProjectSort sort, List<ProjectMeta> projects) {
  final List<ProjectMeta> sorted = List<ProjectMeta>.of(projects);
  int lastEditedDesc(ProjectMeta a, ProjectMeta b) =>
      b.lastModified.compareTo(a.lastModified);
  int withTieBreak(int c, ProjectMeta a, ProjectMeta b) =>
      c != 0 ? c : lastEditedDesc(a, b);

  switch (sort) {
    case ProjectSort.lastEdited:
      sorted.sort(lastEditedDesc);
    case ProjectSort.newest:
      sorted.sort((a, b) => withTieBreak(b.createdAt.compareTo(a.createdAt), a, b));
    case ProjectSort.oldest:
      sorted.sort((a, b) => withTieBreak(a.createdAt.compareTo(b.createdAt), a, b));
    case ProjectSort.nameAZ:
      sorted.sort((a, b) => withTieBreak(naturalCompare(a.title, b.title), a, b));
    case ProjectSort.nameZA:
      sorted.sort((a, b) => withTieBreak(naturalCompare(b.title, a.title), a, b));
  }
  return sorted;
}

final RegExp _chunk = RegExp(r'\d+|\D+');

/// Case-insensitive "natural" order, so "Scene 2" comes before "Scene 10".
int naturalCompare(String a, String b) {
  final List<String> ca =
      _chunk.allMatches(a.trim().toLowerCase()).map((m) => m.group(0)!).toList();
  final List<String> cb =
      _chunk.allMatches(b.trim().toLowerCase()).map((m) => m.group(0)!).toList();
  for (int i = 0; i < ca.length && i < cb.length; i++) {
    final BigInt? na = BigInt.tryParse(ca[i]);
    final BigInt? nb = BigInt.tryParse(cb[i]);
    final int c =
        (na != null && nb != null) ? na.compareTo(nb) : ca[i].compareTo(cb[i]);
    if (c != 0) return c;
  }
  return ca.length.compareTo(cb.length);
}
