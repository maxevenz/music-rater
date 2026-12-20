import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../database/app_database.dart';
import '../services/music_import_service.dart';

// ======================================================
// ДИАЛОГ ДОБАВЛЕНИЯ КОМПОЗИЦИИ
// ======================================================

class AddTrackDialog extends StatefulWidget {
  final AppDatabase db;

  const AddTrackDialog({
    super.key,
    required this.db,
  });

  @override
  State<AddTrackDialog> createState() =>
      _AddTrackDialogState();
}

class _AddTrackDialogState extends State<AddTrackDialog> {
  final artistController = TextEditingController();
  final titleController = TextEditingController();

  final formKey = GlobalKey<FormState>();

  bool isSaving = false;
  String? errorMessage;

  @override
  void dispose() {
    artistController.dispose();
    titleController.dispose();
    super.dispose();
  }

  // ======================================================
  // СОХРАНЕНИЕ КОМПОЗИЦИИ
  // ======================================================

  Future<void> saveTrack() async {
    if (isSaving) return;

    if (!formKey.currentState!.validate()) return;

    setState(() {
      isSaving = true;
      errorMessage = null;
    });

    try {
      final artist = artistController.text.trim();
      final title = titleController.text.trim();

      final service = MusicImportService(widget.db);

      final content = jsonEncode([
        {
          'artist': artist,
          'title': title,
        },
      ]);

      final result = await service.importJson(content);

      if (!mounted) return;

      if (result.added == 0) {
        setState(() {
          isSaving = false;
          errorMessage =
              'Такая композиция уже присутствует в коллекции.';
        });

        return;
      }

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isSaving = false;
        errorMessage = 'Ошибка добавления: $error';
      });
    }
  }

  // ======================================================
  // ИНТЕРФЕЙС
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !isSaving,

      child: AlertDialog(
        title: const Text('Добавить композицию'),

        content: SizedBox(
          width: 450,

          child: SingleChildScrollView(
            child: Form(
              key: formKey,

              child: Column(
                mainAxisSize: MainAxisSize.min,

                crossAxisAlignment:
                    CrossAxisAlignment.start,

                children: [
                  TextFormField(
                    controller: artistController,

                    autofocus: true,
                    enabled: !isSaving,

                    textInputAction: TextInputAction.next,

                    decoration: const InputDecoration(
                      labelText: 'Исполнитель',
                      hintText: 'Например, Nirvana',
                      helperText:
                          'Несколько исполнителей через запятую',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person_outline),
                    ),

                    validator: (value) {
                      if (value == null ||
                          value.trim().isEmpty) {
                        return 'Укажите исполнителя';
                      }

                      if (value.split(',').every(
                            (name) => name.trim().isEmpty,
                          )) {
                        return 'Некорректное имя исполнителя';
                      }

                      return null;
                    },
                  ),

                  const SizedBox(height: 20),

                  TextFormField(
                    controller: titleController,

                    enabled: !isSaving,

                    textInputAction: TextInputAction.done,

                    onFieldSubmitted: (_) => saveTrack(),

                    decoration: const InputDecoration(
                      labelText: 'Название композиции',
                      hintText:
                          'Например, Come As You Are',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.music_note),
                    ),

                    validator: (value) {
                      if (value == null ||
                          value.trim().isEmpty) {
                        return 'Укажите название композиции';
                      }

                      return null;
                    },
                  ),

                  if (errorMessage != null) ...[
                    const SizedBox(height: 16),

                    Text(
                      errorMessage!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),

        actions: [
          TextButton(
            onPressed: isSaving
                ? null
                : () => Navigator.pop(context, false),

            child: const Text('Отмена'),
          ),

          ElevatedButton.icon(
            onPressed: isSaving ? null : saveTrack,

            icon: const Icon(Icons.add),

            label: Text(
              isSaving ? 'Добавление...' : 'Добавить',
            ),
          ),
        ],
      ),
    );
  }
}

// ======================================================
// ДИАЛОГ УДАЛЕНИЯ КОМПОЗИЦИИ
// ======================================================

class DeleteTrackDialog extends StatefulWidget {
  final AppDatabase db;
  final int trackId;
  final String artist;
  final String title;

  const DeleteTrackDialog({
    super.key,
    required this.db,
    required this.trackId,
    required this.artist,
    required this.title,
  });

  @override
  State<DeleteTrackDialog> createState() =>
      _DeleteTrackDialogState();
}

class _DeleteTrackDialogState
    extends State<DeleteTrackDialog> {
  bool isDeleting = false;

  String? errorMessage;

  // ======================================================
  // УДАЛЕНИЕ КОМПОЗИЦИИ
  // ======================================================

  Future<void> deleteTrack() async {
    if (isDeleting) return;

    setState(() {
      isDeleting = true;
      errorMessage = null;
    });

    try {
      final db = widget.db;

      final deleted = await (
        db.delete(db.tracks)
          ..where((track) => track.id.equals(widget.trackId))
      ).go();

      if (deleted == 0) {
        throw StateError('Композиция не найдена.');
      }

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isDeleting = false;
        errorMessage = 'Ошибка удаления: $error';
      });
    }
  }

  // ======================================================
  // ИНТЕРФЕЙС
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !isDeleting,

      child: AlertDialog(
        icon: const Icon(
          Icons.delete_outline,
          color: Colors.redAccent,
          size: 40,
        ),

        title: const Text('Удалить композицию?'),

        content: SizedBox(
          width: 400,

          child: Column(
            mainAxisSize: MainAxisSize.min,

            children: [
              Text(
                '${widget.artist} — ${widget.title}',

                textAlign: TextAlign.center,

                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 16),

              const Text(
                'Композиция и все связанные с ней оценки '
                'и характеристики будут удалены из вашей '
                'коллекции.',

                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 12),

              const Text(
                'Это действие нельзя отменить.',

                textAlign: TextAlign.center,

                style: TextStyle(
                  color: Colors.redAccent,
                ),
              ),

              if (errorMessage != null) ...[
                const SizedBox(height: 16),

                Text(
                  errorMessage!,
                  style: const TextStyle(
                    color: Colors.redAccent,
                  ),
                ),
              ],
            ],
          ),
        ),

        actions: [
          TextButton(
            onPressed: isDeleting
                ? null
                : () => Navigator.pop(context, false),

            child: const Text('Отмена'),
          ),

          ElevatedButton(
            onPressed: isDeleting ? null : deleteTrack,

            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),

            child: Text(
              isDeleting ? 'Удаление...' : 'Удалить',
            ),
          ),
        ],
      ),
    );
  }
}