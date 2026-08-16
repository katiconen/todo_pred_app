import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../data/database.dart';
import '../../providers/providers.dart';

/// Create or edit a task. [taskId] null means a new task; [initialParentId]
/// pre-selects a parent when adding a subtask.
class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({super.key, this.taskId, this.initialParentId});

  final String? taskId;
  final String? initialParentId;

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  final _titleController = TextEditingController();
  final _reasoningController = TextEditingController();
  final _outcomeNotesController = TextEditingController();

  double _probability = 0.5;
  String? _categoryId;
  String? _parentId;
  late DateTime _dueAt;

  Task? _existing;
  bool _loading = true;

  bool get _isEditing => widget.taskId != null;
  bool get _isResolved => _existing?.status == 'resolved';

  @override
  void initState() {
    super.initState();
    _dueAt = _endOfToday();
    _parentId = widget.initialParentId;
    _load();
  }

  Future<void> _load() async {
    if (widget.taskId != null) {
      final task = await ref.read(databaseProvider).getTaskById(widget.taskId!);
      if (task != null) {
        _existing = task;
        _titleController.text = task.title;
        _reasoningController.text = task.predictionReasoning ?? '';
        _outcomeNotesController.text = task.outcomeNotes ?? '';
        _probability = task.probability;
        _categoryId = task.categoryId;
        _parentId = task.parentId;
        _dueAt = DateTime.fromMillisecondsSinceEpoch(task.dueAt);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _reasoningController.dispose();
    _outcomeNotesController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _dueAt =
          DateTime(picked.year, picked.month, picked.day, 23, 59));
    }
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a title')),
      );
      return;
    }

    final db = ref.read(databaseProvider);
    final now = DateTime.now().millisecondsSinceEpoch;
    final reasoning = _reasoningController.text.trim();

    if (_existing == null) {
      await db.saveTaskCompanion(TasksCompanion.insert(
        id: const Uuid().v4(),
        title: title,
        parentId: Value(_parentId),
        categoryId: Value(_categoryId),
        predictionReasoning:
            Value(reasoning.isEmpty ? null : reasoning),
        probability: _probability,
        predictedAt: now,
        createdAt: now,
        dueAt: _dueAt.millisecondsSinceEpoch,
        updatedAt: now,
      ));
    } else {
      await db.saveTaskCompanion(TasksCompanion(
        id: Value(_existing!.id),
        title: Value(title),
        parentId: Value(_parentId),
        categoryId: Value(_categoryId),
        predictionReasoning:
            Value(reasoning.isEmpty ? null : reasoning),
        // Predictions stay editable until resolved; re-stamp predictedAt then.
        probability: Value(_probability),
        predictedAt: _isResolved
            ? Value(_existing!.predictedAt)
            : Value(now),
        createdAt: Value(_existing!.createdAt),
        dueAt: Value(_dueAt.millisecondsSinceEpoch),
        status: Value(_existing!.status),
        outcome: Value(_existing!.outcome),
        outcomeNotes: Value(_isResolved
            ? (_outcomeNotesController.text.trim().isEmpty
                ? null
                : _outcomeNotesController.text.trim())
            : _existing!.outcomeNotes),
        resolvedAt: Value(_existing!.resolvedAt),
        sortIndex: Value(_existing!.sortIndex),
        updatedAt: Value(now),
      ));
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider).asData?.value ?? const [];
    final allTasks = ref.watch(tasksProvider).asData?.value ?? const [];

    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final parentCandidates = _eligibleParents(allTasks);
    final pct = (_probability * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit task' : 'New task'),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _titleController,
            autofocus: !_isEditing,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Task',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          Text('Chance of completing: $pct%',
              style: Theme.of(context).textTheme.titleMedium),
          Slider(
            value: _probability,
            min: 0,
            max: 1,
            divisions: 100,
            label: '$pct%',
            onChanged: _isResolved
                ? null
                : (v) => setState(() => _probability = v),
          ),
          if (_isResolved)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Resolved — the forecast is locked.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            initialValue: _categoryId,
            decoration: const InputDecoration(
              labelText: 'Category',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem(value: null, child: Text('None')),
              for (final c in categories)
                DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (v) => setState(() => _categoryId = v),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            initialValue:
                parentCandidates.any((t) => t.id == _parentId) ? _parentId : null,
            decoration: const InputDecoration(
              labelText: 'Parent task (for nesting)',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem(value: null, child: Text('None (top level)')),
              for (final t in parentCandidates)
                DropdownMenuItem(value: t.id, child: Text(t.title)),
            ],
            onChanged: (v) => setState(() => _parentId = v),
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: Theme.of(context).colorScheme.outline),
              borderRadius: BorderRadius.circular(4),
            ),
            leading: const Padding(
              padding: EdgeInsets.only(left: 12),
              child: Icon(Icons.event),
            ),
            title: const Text('Due'),
            subtitle: Text(DateFormat.yMMMEd().format(_dueAt)),
            trailing: const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Icon(Icons.edit_calendar),
            ),
            onTap: _pickDueDate,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _reasoningController,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Reasoning for this forecast (optional)',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          if (_isResolved) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _outcomeNotesController,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Outcome notes',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Save task'),
          ),
        ],
      ),
    );
  }

  /// Parents may be any task except this one and its descendants (no cycles).
  List<Task> _eligibleParents(List<Task> all) {
    final selfId = _existing?.id;
    if (selfId == null) {
      return all.where((t) => t.status == 'open').toList();
    }
    final banned = <String>{selfId};
    bool changed = true;
    while (changed) {
      changed = false;
      for (final t in all) {
        if (t.parentId != null &&
            banned.contains(t.parentId) &&
            !banned.contains(t.id)) {
          banned.add(t.id);
          changed = true;
        }
      }
    }
    return all.where((t) => !banned.contains(t.id)).toList();
  }
}

DateTime _endOfToday() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, 23, 59);
}
