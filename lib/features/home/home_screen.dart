import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/database.dart';
import '../../providers/providers.dart';
import '../calibration/calibration_screen.dart';
import '../categories/categories_screen.dart';
import '../settings/settings_screen.dart';

/// Root scaffold hosting the four top-level destinations.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _tabs = [
    HomeTab(),
    CalibrationScreen(),
    CategoriesScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.checklist_outlined),
              selectedIcon: Icon(Icons.checklist),
              label: 'Tasks'),
          NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights),
              label: 'Calibration'),
          NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder),
              label: 'Categories'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings'),
        ],
      ),
      floatingActionButton: _index == 0
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/task'),
              icon: const Icon(Icons.add),
              label: const Text('New task'),
            )
          : null,
    );
  }
}

enum _TaskFilter { open, resolved, all }

class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({super.key});

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  _TaskFilter _filter = _TaskFilter.open;

  @override
  Widget build(BuildContext context) {
    final tasksAsync = ref.watch(tasksProvider);
    final categoriesAsync = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('CalibraTodo'),
        actions: [
          PopupMenuButton<_TaskFilter>(
            initialValue: _filter,
            icon: const Icon(Icons.filter_list),
            onSelected: (f) => setState(() => _filter = f),
            itemBuilder: (context) => const [
              PopupMenuItem(value: _TaskFilter.open, child: Text('Open')),
              PopupMenuItem(
                  value: _TaskFilter.resolved, child: Text('Resolved')),
              PopupMenuItem(value: _TaskFilter.all, child: Text('All')),
            ],
          ),
        ],
      ),
      body: tasksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (tasks) {
          final categories =
              categoriesAsync.asData?.value ?? const <Category>[];
          return _TaskList(
            allTasks: tasks,
            categories: categories,
            filter: _filter,
          );
        },
      ),
    );
  }
}

/// Renders tasks grouped by category, with hierarchical nesting inside groups.
class _TaskList extends ConsumerWidget {
  const _TaskList({
    required this.allTasks,
    required this.categories,
    required this.filter,
  });

  final List<Task> allTasks;
  final List<Category> categories;
  final _TaskFilter filter;

  bool _matchesFilter(Task t) {
    switch (filter) {
      case _TaskFilter.open:
        return t.status == 'open';
      case _TaskFilter.resolved:
        return t.status == 'resolved';
      case _TaskFilter.all:
        return true;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = allTasks.where(_matchesFilter).toList();
    if (visible.isEmpty) {
      return const _EmptyState();
    }

    final visibleIds = visible.map((t) => t.id).toSet();
    final childrenByParent = <String?, List<Task>>{};
    for (final t in visible) {
      // A task is a display root if it has no parent, or its parent is not
      // itself visible under the current filter (so it isn't orphaned).
      final effectiveParent =
          (t.parentId != null && visibleIds.contains(t.parentId))
              ? t.parentId
              : null;
      childrenByParent.putIfAbsent(effectiveParent, () => []).add(t);
    }

    final catName = {for (final c in categories) c.id: c.name};
    final catColor = {for (final c in categories) c.id: Color(c.color)};

    // Group display-root tasks by category.
    final roots = childrenByParent[null] ?? const <Task>[];
    final byCategory = <String?, List<Task>>{};
    for (final t in roots) {
      byCategory.putIfAbsent(t.categoryId, () => []).add(t);
    }

    final sectionKeys = byCategory.keys.toList()
      ..sort((a, b) {
        final an = a == null ? '~' : (catName[a] ?? '~');
        final bn = b == null ? '~' : (catName[b] ?? '~');
        return an.toLowerCase().compareTo(bn.toLowerCase());
      });

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        for (final catId in sectionKeys) ...[
          _CategoryHeader(
            label: catId == null ? 'Uncategorized' : (catName[catId] ?? '?'),
            color: catId == null ? null : catColor[catId],
          ),
          for (final task in byCategory[catId]!)
            _TaskTile(
              task: task,
              childrenByParent: childrenByParent,
              depth: 0,
            ),
        ],
      ],
    );
  }
}

class _CategoryHeader extends StatelessWidget {
  const _CategoryHeader({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color ?? Theme.of(context).colorScheme.outlineVariant,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label.toUpperCase(),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  letterSpacing: 0.8,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({
    required this.task,
    required this.childrenByParent,
    required this.depth,
  });

  final Task task;
  final Map<String?, List<Task>> childrenByParent;
  final int depth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final children = childrenByParent[task.id] ?? const <Task>[];
    final resolved = task.status == 'resolved';
    final theme = Theme.of(context);
    final due = DateTime.fromMillisecondsSinceEpoch(task.dueAt);
    final pct = (task.probability * 100).round();

    Widget outcomeIcon() {
      if (!resolved) return const SizedBox.shrink();
      final ok = task.outcome == true;
      return Icon(
        ok ? Icons.check_circle : Icons.cancel,
        color: ok ? Colors.green : theme.colorScheme.error,
        size: 20,
      );
    }

    final tile = Padding(
      padding: EdgeInsets.only(left: 8.0 + depth * 20, right: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        onTap: () => context.push('/task?id=${task.id}'),
        leading: _ProbabilityBadge(percent: pct, dimmed: resolved),
        title: Text(
          task.title,
          style: resolved
              ? theme.textTheme.bodyLarge
                  ?.copyWith(decoration: TextDecoration.lineThrough)
              : theme.textTheme.bodyLarge,
        ),
        subtitle: Text(
          resolved
              ? '${task.outcome == true ? "Completed" : "Missed"} · was $pct%'
              : 'Due ${_friendlyDate(due)}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            outcomeIcon(),
            if (!resolved) ...[
              IconButton(
                tooltip: 'Mark completed',
                icon: const Icon(Icons.check),
                color: Colors.green,
                onPressed: () => _resolve(context, ref, true),
              ),
              IconButton(
                tooltip: 'Mark not completed',
                icon: const Icon(Icons.close),
                color: theme.colorScheme.error,
                onPressed: () => _resolve(context, ref, false),
              ),
            ],
            _TaskMenu(task: task),
          ],
        ),
      ),
    );

    if (children.isEmpty) return tile;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        for (final child in children)
          _TaskTile(
            task: child,
            childrenByParent: childrenByParent,
            depth: depth + 1,
          ),
      ],
    );
  }

  Future<void> _resolve(
      BuildContext context, WidgetRef ref, bool outcome) async {
    final notes = await _promptOutcomeNotes(context, outcome);
    if (notes == null) return; // cancelled
    await ref
        .read(databaseProvider)
        .resolveTask(task.id, outcome, notes.isEmpty ? null : notes);
  }
}

class _TaskMenu extends ConsumerWidget {
  const _TaskMenu({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      onSelected: (value) async {
        final db = ref.read(databaseProvider);
        switch (value) {
          case 'edit':
            context.push('/task?id=${task.id}');
          case 'subtask':
            context.push('/task?parent=${task.id}');
          case 'reopen':
            await db.reopenTask(task.id);
          case 'delete':
            await db.softDeleteTask(task.id);
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'edit', child: Text('Edit')),
        const PopupMenuItem(value: 'subtask', child: Text('Add subtask')),
        if (task.status == 'resolved')
          const PopupMenuItem(value: 'reopen', child: Text('Reopen')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
  }
}

class _ProbabilityBadge extends StatelessWidget {
  const _ProbabilityBadge({required this.percent, required this.dimmed});

  final int percent;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = dimmed ? scheme.surfaceContainerHighest : scheme.primaryContainer;
    final fg = dimmed ? scheme.onSurfaceVariant : scheme.onPrimaryContainer;
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Text(
        '$percent%',
        style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.task_alt,
                size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text('No tasks here yet',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Tap "New task" to add one and forecast your chance of finishing it.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

String _friendlyDate(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(d.year, d.month, d.day);
  final diff = target.difference(today).inDays;
  if (diff == 0) return 'today';
  if (diff == 1) return 'tomorrow';
  if (diff == -1) return 'yesterday';
  return DateFormat.MMMd().format(d);
}

/// Shows a dialog collecting optional outcome notes. Returns the notes string
/// (possibly empty) on confirm, or null if the user cancelled.
Future<String?> _promptOutcomeNotes(BuildContext context, bool completed) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(completed ? 'Completed 🎉' : 'Not completed'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('What led to this outcome? Anything unexpected? (optional)'),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            autofocus: true,
            maxLines: 4,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Outcome notes',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
