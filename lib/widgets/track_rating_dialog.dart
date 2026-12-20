import 'package:material_ui/material_ui.dart';
import 'package:drift/drift.dart' show Value;

import '../database/app_database.dart';
import '../services/rating_service.dart';

class TrackRatingDialog extends StatefulWidget {
  final AppDatabase db;
  final int trackId;
  final String title;
  final String artist;

  const TrackRatingDialog({
    super.key,
    required this.db,
    required this.trackId,
    required this.title,
    required this.artist,
  });

  @override
  State<TrackRatingDialog> createState() =>
      _TrackRatingDialogState();
}

class _TrackRatingDialogState extends State<TrackRatingDialog> {
  // ======================================================
  // СОСТОЯНИЕ ДИАЛОГА
  // ======================================================

  bool isLoading = true;
  bool isSaving = false;

  String? errorMessage;

  final Map<String, int?> scores = {
    for (final key in RatingService.criteriaLabels.keys)
      key: null,
  };

  final Map<String, int?> moods = {
    for (final key in RatingService.moodLabels.keys)
      key: null,
  };

  String language = 'rus';

  final otherLanguageController = TextEditingController();

  bool male = false;
  bool female = false;

  final Set<String> selectedGenres = {};

  // ======================================================
  // СПРАВОЧНИК ЖАНРОВ
  // ======================================================

  static const List<String> genres = [
    'abstract',
    'acoustic',
    'alternative',
    'ambient',
    'breakcore',
    'chanson',
    'cloud',
    'country',
    'dance',
    'dark wave',
    'detroit',
    'disco',
    'dnb',
    'dream',
    'drill',
    'electroclash',
    'electronic',
    'emo',
    'experimental',
    'folk',
    'funk',
    'gangsta',
    'grime',
    'grunge',
    'hardcore',
    'hard rock',
    'heavy metal',
    'hip-hop',
    'horrorcore',
    'house',
    'hyperpop',
    'indie',
    'industrial',
    'jazz',
    'latin',
    'lo-fi',
    'melodic',
    'metal',
    'new wave',
    'phonk',
    'plugg',
    'pop',
    'psychedelic',
    'post-punk',
    'progressive',
    'punk',
    'r&b',
    'rage',
    'rap',
    'reggae',
    'rock',
    'rock-n-roll',
    'synth',
    'trap',
    'trip-hop',
    'underground',
    'witch house',
  ];

  @override
  void initState() {
    super.initState();
    loadTrackData();
  }

  @override
  void dispose() {
    otherLanguageController.dispose();
    super.dispose();
  }

  // ======================================================
  // ЗАГРУЗКА СОХРАНЁННЫХ ДАННЫХ
  // ======================================================

  Future<void> loadTrackData() async {
    final db = widget.db;
    final id = widget.trackId;

    try {
      final track = await (db.select(db.tracks)
            ..where((t) => t.id.equals(id)))
          .getSingle();

      final rating = await (db.select(db.ratings)
            ..where((r) => r.trackId.equals(id)))
          .getSingleOrNull();

      final mood = await (db.select(db.moods)
            ..where((m) => m.trackId.equals(id)))
          .getSingleOrNull();

      final genreRows = await db.customSelect(
        '''
        SELECT g.name
        FROM genres g
        INNER JOIN track_genres tg ON g.id = tg.genre_id
        WHERE tg.track_id = $id
        ''',
      ).get();

      if (!mounted) return;

      setState(() {
        male = track.male;
        female = track.female;

        if (track.isInstrumental) {
          language = 'INSTRUMENTAL';
        } else if (track.language == null) {
          language = 'rus';
        } else if (track.language == 'rus' ||
            track.language == 'eng') {
          language = track.language!;
        } else {
          language = 'other';
          otherLanguageController.text = track.language!;
        }

        if (rating != null) {
          scores.addAll({
            'arrangement': rating.arrangement,
            'lyrics': rating.lyrics,
            'vocals': rating.vocals,
            'atmosphere': rating.atmosphere,
            'retrospect': rating.retrospect,
            'soul': rating.soul,
            'originality': rating.originality,
            'replayability': rating.replayability,
          });
        }

        if (mood != null) {
          moods.addAll({
            'chill': mood.chill,
            'sad': mood.sad,
            'energy': mood.energy,
            'fun': mood.fun,
            'dark': mood.dark,
            'love': mood.love,
          });
        }

        for (final row in genreRows) {
          selectedGenres.add(row.read<String>('name'));
        }

        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = 'Ошибка загрузки: $error';
      });
    }
  }

  // ======================================================
  // СОХРАНЕНИЕ ДАННЫХ
  // ======================================================

  Future<void> saveTrackData() async {
    if (isSaving) return;

    final rating = RatingService.calculateRating(scores);

    if (rating == null) {
      showWarning(
        'Выберите хотя бы один основной критерий оценки.',
      );
      return;
    }

    if (language == 'other' &&
        otherLanguageController.text.trim().isEmpty) {
      showWarning('Укажите язык исполнения.');
      return;
    }

    setState(() {
      isSaving = true;
    });

    final db = widget.db;
    final id = widget.trackId;

    final isInstrumental = language == 'INSTRUMENTAL';

    final String? savedLanguage = isInstrumental
        ? null
        : language == 'other'
            ? otherLanguageController.text.trim()
            : language;

    try {
      await db.transaction(() async {
        // Основные характеристики

        final changed = await (db.update(db.tracks)
              ..where((t) => t.id.equals(id)))
            .write(
          TracksCompanion(
            language: Value(savedLanguage),
            isInstrumental: Value(isInstrumental),
            male: Value(isInstrumental ? false : male),
            female: Value(isInstrumental ? false : female),
          ),
        );

        if (changed == 0) {
          throw StateError('Композиция не найдена.');
        }

        // Оценки

        await db.into(db.ratings).insertOnConflictUpdate(
          RatingsCompanion(
            trackId: Value(id),
            arrangement: Value(scores['arrangement']),
            lyrics: Value(scores['lyrics']),
            vocals: Value(scores['vocals']),
            atmosphere: Value(scores['atmosphere']),
            retrospect: Value(scores['retrospect']),
            soul: Value(scores['soul']),
            originality: Value(scores['originality']),
            replayability: Value(scores['replayability']),
          ),
        );

        // Настроение

        await db.into(db.moods).insertOnConflictUpdate(
          MoodsCompanion(
            trackId: Value(id),
            chill: Value(moods['chill']),
            sad: Value(moods['sad']),
            energy: Value(moods['energy']),
            fun: Value(moods['fun']),
            dark: Value(moods['dark']),
            love: Value(moods['love']),
          ),
        );

        // Удаляем предыдущие связи с жанрами

        await (db.delete(db.trackGenres)
              ..where((g) => g.trackId.equals(id)))
            .go();

        // Сохраняем выбранные жанры

        for (final genreName in selectedGenres) {
          final existingGenre = await (db.select(db.genres)
                ..where((g) => g.name.equals(genreName)))
              .getSingleOrNull();

          final genreId = existingGenre?.id ??
              await db.into(db.genres).insert(
                GenresCompanion.insert(name: genreName),
              );

          await db.into(db.trackGenres).insert(
            TrackGenresCompanion.insert(
              trackId: id,
              genreId: genreId,
            ),
          );
        }
      });

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isSaving = false;
      });

      showWarning('Ошибка сохранения: $error');
    }
  }

  // ======================================================
  // СООБЩЕНИЕ ОБ ОШИБКЕ
  // ======================================================

  void showWarning(String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Внимание'),
        content: SelectableText(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('ОК'),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // ЗАГОЛОВОК РАЗДЕЛА
  // ======================================================

  Widget sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(
        top: 16,
        bottom: 8,
      ),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ======================================================
  // КРИТЕРИИ ОЦЕНИВАНИЯ
  // ======================================================

  Widget buildCriteria() {
    return Column(
      children: RatingService.criteriaLabels.entries.map((entry) {
        final key = entry.key;
        final label = entry.value;

        final enabled = scores[key] != null;

        return Row(
          children: [
            Checkbox(
              value: enabled,
              onChanged: (value) {
                setState(() {
                  scores[key] = value == true ? 1 : null;
                });
              },
            ),

            Expanded(
              flex: 3,
              child: Text(label),
            ),

            Expanded(
              flex: 3,
              child: Slider(
                min: 1,
                max: 10,
                divisions: 9,
                value: (scores[key] ?? 1).toDouble(),
                label: '${scores[key] ?? 1}',
                onChanged: enabled
                    ? (value) {
                        setState(() {
                          scores[key] = value.round();
                        });
                      }
                    : null,
              ),
            ),

            SizedBox(
              width: 35,
              child: Text(
                enabled ? '${scores[key]}' : '—',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        );
      }).toList(),
    );
  }

  // ======================================================
  // ЭМОЦИОНАЛЬНЫЕ ХАРАКТЕРИСТИКИ
  // ======================================================

  Widget buildMoods() {
    return Column(
      children: RatingService.moodLabels.entries.map((entry) {
        final key = entry.key;

        return Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(entry.value),
            ),

            Expanded(
              flex: 3,
              child: Slider(
                min: 0,
                max: 5,
                divisions: 5,
                value: (moods[key] ?? 0).toDouble(),
                label: '${moods[key] ?? 0}',
                onChanged: (value) {
                  setState(() {
                    moods[key] = value.round();
                  });
                },
              ),
            ),

            SizedBox(
              width: 35,
              child: Text(
                '${moods[key] ?? 0}',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        );
      }).toList(),
    );
  }

  // ======================================================
  // ЯЗЫК ИСПОЛНЕНИЯ
  // ======================================================

  Widget buildLanguage() {
    const languages = {
      'rus': 'Русский',
      'eng': 'Английский',
      'other': 'Другой',
      'INSTRUMENTAL': 'Инструментальная',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: languages.entries.map((entry) {
            return ChoiceChip(
              label: Text(entry.value),
              selected: language == entry.key,
              onSelected: (selected) {
                if (!selected) return;

                setState(() {
                  language = entry.key;
                });
              },
            );
          }).toList(),
        ),

        if (language == 'other')
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextField(
              controller: otherLanguageController,
              decoration: const InputDecoration(
                labelText: 'Язык исполнения',
                border: OutlineInputBorder(),
              ),
            ),
          ),
      ],
    );
  }

  // ======================================================
  // ГОЛОС ИСПОЛНИТЕЛЯ
  // ======================================================

  Widget buildVocals() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilterChip(
          label: const Text('Мужской'),
          selected: male,
          onSelected: (value) {
            setState(() {
              male = value;
            });
          },
        ),

        FilterChip(
          label: const Text('Женский'),
          selected: female,
          onSelected: (value) {
            setState(() {
              female = value;
            });
          },
        ),
      ],
    );
  }

  // ======================================================
  // ЖАНРЫ
  // ======================================================

  Widget buildGenres() {
    final availableGenres = {
      ...genres,
      ...selectedGenres,
    };

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: availableGenres.map((genre) {
        return FilterChip(
          label: Text(genre),
          selected: selectedGenres.contains(genre),
          onSelected: (selected) {
            setState(() {
              if (selected) {
                selectedGenres.add(genre);
              } else {
                selectedGenres.remove(genre);
              }
            });
          },
        );
      }).toList(),
    );
  }

  // ======================================================
  // ОСНОВНОЙ ИНТЕРФЕЙС
  // ======================================================

  @override
  Widget build(BuildContext context) {
    final rating = RatingService.calculateRating(scores);

    return PopScope(
      canPop: !isSaving,
      child: AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 4),

            Text(
              widget.artist,
              style: const TextStyle(
                fontSize: 16,
                color: Colors.grey,
              ),
            ),

            const SizedBox(height: 12),

            Text(
              'Итоговая оценка: '
              '${rating?.toStringAsFixed(2) ?? "—"}',
              style: const TextStyle(
                fontSize: 20,
                color: Colors.greenAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),

        content: SizedBox(
          width: 750,
          child: isLoading
              ? const Center(
                  child: CircularProgressIndicator(),
                )
              : errorMessage != null
                  ? SelectableText(errorMessage!)
                  : AbsorbPointer(
                      absorbing: isSaving,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            sectionTitle('Критерии оценки'),

                            buildCriteria(),

                            const Divider(height: 28),

                            sectionTitle('Настроение'),

                            buildMoods(),

                            const Divider(height: 28),

                            sectionTitle('Язык исполнения'),

                            buildLanguage(),

                            if (language != 'INSTRUMENTAL') ...[
                              sectionTitle('Голос исполнителя'),
                              buildVocals(),
                            ],

                            const Divider(height: 28),

                            sectionTitle('Жанры'),

                            buildGenres(),

                            const SizedBox(height: 16),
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

          ElevatedButton(
            onPressed: isSaving ||
                    isLoading ||
                    errorMessage != null
                ? null
                : saveTrackData,
            child: Text(
              isSaving ? 'Сохранение...' : 'Сохранить',
            ),
          ),
        ],
      ),
    );
  }
}