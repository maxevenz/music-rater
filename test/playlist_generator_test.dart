import 'package:flutter_test/flutter_test.dart';

import 'package:music_rater/models/playlist_config.dart';
import 'package:music_rater/services/playlist_generator.dart';

// ======================================================
// СОЗДАНИЕ ТЕСТОВОЙ КОМПОЗИЦИИ
// ======================================================

PlaylistCandidate createTrack({
  required int id,
  required double chill,
  required double energy,
  double rating = 8.0,
  String genre = 'rock',
  String? language = 'eng',
  bool instrumental = false,
  bool male = true,
  bool female = false,
}) {
  return PlaylistCandidate(
    id: id,
    title: 'Track $id',
    artist: 'Artist $id',
    rating: rating,
    language: instrumental ? null : language,
    isInstrumental: instrumental,
    male: instrumental ? false : male,
    female: instrumental ? false : female,
    genres: [genre],

    mood: {
      'chill': chill,
      'sad': 0.0,
      'energy': energy,
      'fun': 0.0,
      'dark': 0.0,
      'romantic': 0.0,
    },
  );
}

// ======================================================
// ОСНОВНЫЕ ТЕСТЫ
// ======================================================

void main() {
  // Искусственная музыкальная коллекция

  final tracks = [
    createTrack(
      id: 1,
      chill: 5,
      energy: 0,
      rating: 7,
    ),

    createTrack(
      id: 2,
      chill: 4,
      energy: 1,
      rating: 8,
    ),

    createTrack(
      id: 3,
      chill: 3,
      energy: 2,
      rating: 9,
      genre: 'pop',
      language: 'rus',
    ),

    createTrack(
      id: 4,
      chill: 2,
      energy: 3,
      rating: 6,
      genre: 'pop',
      male: false,
      female: true,
    ),

    createTrack(
      id: 5,
      chill: 1,
      energy: 4,
      rating: 10,
      genre: 'electronic',
      instrumental: true,
    ),

    createTrack(
      id: 6,
      chill: 0,
      energy: 5,
      rating: 9,
      genre: 'electronic',
      male: true,
      female: true,
    ),
  ];

  // ====================================================
  // МАТЕМАТИЧЕСКИЕ ФУНКЦИИ
  // ====================================================

  group('Математические функции', () {
    test('01. Расстояние между одинаковыми векторами', () {
      final distance =
          PlaylistGenerator.calculateDistance(
        {
          'chill': 3,
          'energy': 4,
        },
        {
          'chill': 3,
          'energy': 4,
        },
      );

      expect(distance, 0.0);
    });

    test('02. Расстояние между различными векторами', () {
      final distance =
          PlaylistGenerator.calculateDistance(
        {
          'chill': 0,
          'energy': 0,
        },
        {
          'chill': 3,
          'energy': 4,
        },
      );

      expect(distance, 5.0);
    });

    test('03. Линейная интерполяция', () {
      final result =
          PlaylistGenerator.interpolateMood(
        startMood: {
          'chill': 5,
          'energy': 0,
        },

        endMood: {
          'chill': 0,
          'energy': 5,
        },

        progress: 0.5,
      );

      expect(result['chill'], 2.5);
      expect(result['energy'], 2.5);
    });
  });

  // ====================================================
  // АЛГОРИТМЫ ГЕНЕРАЦИИ
  // ====================================================

  group('Алгоритмы генерации', () {
    test('04. Классическая генерация', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks,

        config: const PlaylistConfig(
          name: 'Спокойный плейлист',
          mode: PlaylistMode.classic,
          trackCount: 2,

          targetMood: {
            'chill': 5,
            'energy': 0,
          },
        ),
      );

      expect(result.generatedCount, 2);
      expect(result.tracks[0].id, 1);
      expect(result.tracks[1].id, 2);
      expect(result.isComplete, isTrue);
    });

    test('05. Эмоциональный маршрут', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks.reversed.toList(),

        config: const PlaylistConfig(
          name: 'От спокойствия к энергии',
          mode: PlaylistMode.route,
          trackCount: 6,

          startMood: {
            'chill': 5,
            'energy': 0,
          },

          endMood: {
            'chill': 0,
            'energy': 5,
          },
        ),
      );

      final ids = result.tracks
          .map((track) => track.id)
          .toList();

      expect(ids, [1, 2, 3, 4, 5, 6]);
    });

    test('06. Отсутствие дубликатов', () {
      final result = PlaylistGenerator.generate(
        candidates: [
          ...tracks,
          tracks.first,
          tracks.last,
        ],

        config: const PlaylistConfig(
          name: 'Без повторений',
          mode: PlaylistMode.classic,
          trackCount: 8,
        ),
      );

      final ids = result.tracks
          .map((track) => track.id)
          .toList();

      expect(ids.length, 6);
      expect(ids.toSet().length, ids.length);
    });
  });

  // ====================================================
  // ФИЛЬТРАЦИЯ
  // ====================================================

  group('Фильтрация композиций', () {
    test('07. Минимальная оценка', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks,

        config: const PlaylistConfig(
          name: 'Высокие оценки',
          mode: PlaylistMode.classic,
          minRating: 9,
          trackCount: 10,
        ),
      );

      expect(result.generatedCount, 3);

      expect(
        result.tracks.every(
          (track) => track.rating >= 9,
        ),
        isTrue,
      );
    });

    test('08. Фильтрация по жанру', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks,

        config: const PlaylistConfig(
          name: 'Rock',
          mode: PlaylistMode.classic,
          genres: ['rock'],
          trackCount: 10,
        ),
      );

      expect(result.generatedCount, 2);

      expect(
        result.tracks.every(
          (track) => track.genres.contains('rock'),
        ),
        isTrue,
      );
    });

    test('09. Фильтрация по языку', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks,

        config: const PlaylistConfig(
          name: 'Русскоязычные',
          mode: PlaylistMode.classic,
          languages: ['rus'],
          trackCount: 10,
        ),
      );

      expect(result.generatedCount, 1);
      expect(result.tracks.first.id, 3);
    });

    test('14. Инструментальные композиции', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks,

        config: const PlaylistConfig(
          name: 'Instrumental',
          mode: PlaylistMode.classic,

          instrumentalFilter:
              InstrumentalFilter.only,
        ),
      );

      expect(result.generatedCount, 1);
      expect(result.tracks.first.id, 5);
    });

    test('15. Фильтрация по вокалу', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks,

        config: const PlaylistConfig(
          name: 'Смешанный вокал',
          mode: PlaylistMode.classic,
          vocalFilter: VocalFilter.both,
        ),
      );

      expect(result.generatedCount, 1);
      expect(result.tracks.first.id, 6);
    });
  });

  // ====================================================
  // ГРАНИЧНЫЕ СЛУЧАИ
  // ====================================================

  group('Граничные случаи', () {
    test('10. Недостаточно композиций', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks,

        config: const PlaylistConfig(
          name: 'Длинный плейлист',
          mode: PlaylistMode.classic,
          trackCount: 100,
        ),
      );

      expect(result.generatedCount, 6);
      expect(result.requestedCount, 100);
      expect(result.isComplete, isFalse);
    });

    test('11. Нет подходящих композиций', () {
      final result = PlaylistGenerator.generate(
        candidates: tracks,

        config: const PlaylistConfig(
          name: 'Пустой плейлист',
          mode: PlaylistMode.classic,
          genres: ['jazz'],
        ),
      );

      expect(result.isEmpty, isTrue);
      expect(result.averageRating, isNull);
    });

    test('12. Приоритет пользовательской оценки', () {
      final candidates = [
        createTrack(
          id: 1,
          chill: 3,
          energy: 2,
          rating: 6,
        ),

        createTrack(
          id: 2,
          chill: 3,
          energy: 2,
          rating: 10,
        ),
      ];

      final result = PlaylistGenerator.generate(
        candidates: candidates,

        config: const PlaylistConfig(
          name: 'Приоритет оценки',
          mode: PlaylistMode.classic,
          trackCount: 1,

          targetMood: {
            'chill': 3,
            'energy': 2,
          },
        ),
      );

      expect(result.tracks.first.id, 2);
    });

    test('13. Некорректные параметры маршрута', () {
      expect(
        () => PlaylistGenerator.generate(
          candidates: tracks,

          config: const PlaylistConfig(
            name: 'Некорректный маршрут',
            mode: PlaylistMode.route,
            trackCount: 1,

            startMood: {
              'chill': 5,
            },

            endMood: {
              'chill': 0,
            },
          ),
        ),

        throwsFormatException,
      );
    });
  });
}