// Part A2: Custom Drift table screen for StudyNotes.
// Run: flutter run -d edge --web-port=5000 -t lib/w12/study_notes_main.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';
import 'providers.dart';

void main() {
  runApp(
    const ProviderScope(
      child: MaterialApp(
        title: 'Study Notes (Drift)',
        home: StudyNotesScreen(),
      ),
    ),
  );
}

class StudyNotesScreen extends ConsumerWidget {
  const StudyNotesScreen({super.key});

  Future<({String title, String? body})?> _showNoteDialog(
    BuildContext context, {
    String initialTitle = '',
    String? initialBody,
    required String dialogTitle,
  }) {
    final titleController = TextEditingController(text: initialTitle);
    final bodyController = TextEditingController(text: initialBody ?? '');
    String? errorText;

    return showDialog<({String title, String? body})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(dialogTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: 'Title',
                  errorText: errorText,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: bodyController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Body (optional)',
                  alignLabelWithHint: true,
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
              onPressed: () {
                final title = titleController.text.trim();
                if (title.isEmpty || title.length > 80) {
                  setState(() {
                    errorText = 'Title must be 1 to 80 characters.';
                  });
                  return;
                }
                final bodyText = bodyController.text.trim();
                Navigator.pop(context, (
                  title: title,
                  body: bodyText.isEmpty ? null : bodyText,
                ));
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(studyNotesProvider);
    final db = ref.read(databaseProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Study Notes')),
      body: notes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Database error: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Text('No study notes yet. Tap + to add one.'),
            );
          }
          return ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final StudyNote note = list[i];
              return ListTile(
                leading: IconButton(
                  tooltip: note.isPinned ? 'Unpin note' : 'Pin note',
                  icon: Icon(
                    note.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                    color: note.isPinned ? Colors.amber.shade800 : null,
                  ),
                  onPressed: () => db.setPinned(note.id, !note.isPinned),
                ),
                title: Text(
                  note.title,
                  style: TextStyle(
                    fontWeight:
                        note.isPinned ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
                subtitle: note.body != null ? Text(note.body!) : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit note',
                      icon: const Icon(Icons.edit),
                      onPressed: () async {
                        final result = await _showNoteDialog(
                          context,
                          dialogTitle: 'Edit study note',
                          initialTitle: note.title,
                          initialBody: note.body,
                        );
                        if (result != null) {
                          await db.updateStudyNote(
                            note.id,
                            result.title,
                            result.body,
                          );
                        }
                      },
                    ),
                    IconButton(
                      tooltip: 'Delete note',
                      icon: const Icon(Icons.delete),
                      onPressed: () => db.deleteStudyNote(note.id),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add study note',
        onPressed: () async {
          final result = await _showNoteDialog(
            context,
            dialogTitle: 'Add study note',
          );
          if (result != null) {
            await db.addStudyNote(result.title, body: result.body);
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}
