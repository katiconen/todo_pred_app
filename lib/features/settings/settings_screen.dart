import 'dart:convert';
import 'dart:io' show File, Platform;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/backup.dart';
import '../../providers/providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _SectionHeader('Data & sync'),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Export backup'),
            subtitle: const Text('Save all data to a JSON file'),
            onTap: () => _export(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Import & merge'),
            subtitle: const Text('Load a backup; newer records win'),
            onTap: () => _import(context, ref),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'To sync between your devices: export on one, transfer the file, '
              'and import on the other. Merging keeps the most recently edited '
              'version of each record.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          const Divider(height: 32),
          const _SectionHeader('About'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('CalibraTodo'),
            subtitle: Text(
                'A local-first todo + forecasting tracker. No account, no cloud.'),
          ),
        ],
      ),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final db = ref.read(databaseProvider);
      final data = await exportDatabase(db);
      final jsonStr = encodeBackup(data);
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final stamp = DateFormat('yyyyMMdd-HHmm').format(DateTime.now());
      final fileName = 'calibratodo-backup-$stamp.json';

      String? savedTo;
      if (Platform.isAndroid || Platform.isIOS) {
        savedTo = await FilePicker.saveFile(
          dialogTitle: 'Save backup',
          fileName: fileName,
          bytes: bytes,
        );
      } else {
        final path = await FilePicker.saveFile(
          dialogTitle: 'Save backup',
          fileName: fileName,
        );
        if (path != null) {
          await File(path).writeAsBytes(bytes);
          savedTo = path;
        }
      }

      messenger.showSnackBar(SnackBar(
        content: Text(savedTo == null ? 'Export cancelled' : 'Backup saved'),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await FilePicker.pickFiles(withData: true);
      if (result == null || result.files.isEmpty) return;
      final bytes = result.files.single.bytes;
      if (bytes == null) {
        messenger.showSnackBar(
            const SnackBar(content: Text('Could not read file')));
        return;
      }
      final data = decodeBackup(utf8.decode(bytes));
      final report = await importIntoDatabase(ref.read(databaseProvider), data);
      messenger.showSnackBar(SnackBar(content: Text(report.toString())));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Import failed: $e')));
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              letterSpacing: 0.8,
            ),
      ),
    );
  }
}
