import 'dart:math';

import '../models/playlist_config.dart';

// ======================================================
// РЕЗУЛЬТАТ ГЕНЕРАЦИИ ПЛЕЙЛИСТА
// ======================================================

class PlaylistGenerationResult {
  final List<PlaylistCandidate> tracks;
  final int requestedCount;
  final int availableCount;

  const PlaylistGenerationResult({
    required this.tracks,
    required this.requestedCount,
    required this.availableCount,
  });

  int get generatedCount => tracks.length;

  bool get isComplete => generatedCount == requestedCount;

  bool get isEmpty => tracks.isEmpty;

  double? get averageRating {
    if (tracks.isEmpty) return null;

    final sum = tracks.fold<double>(
      0,
      (total, track) => total + track.rating,
    );

    return sum / tracks.length;
  }
}

// ======================================================
// ГЕНЕРАТОР ПЕРСОНАЛИЗИРОВАННЫХ ПЛЕЙЛИСТОВ
// ======================================================

class PlaylistGenerator {
  // ====================================================
  // ОСНОВНОЙ МЕТОД ГЕНЕРАЦИИ
  // ====================================================

  static PlaylistGenerationResult generate({
    required List<PlaylistCandidate> candidates,
    required PlaylistConfig config,
  }) {
    // Проверка параметров

    config.validate();

    // Исключение повторяющихся идентификаторов

    final uniqueCandidates = <int, PlaylistCandidate>{
      for (final track in candidates) track.id: track,
    };

    // Предварительная фильтрация

    final filtered = _filterCandidates(
      uniqueCandidates.values.toList(),
      config,
    );

    final availableCount = filtered.length;

    // Если подходящих композиций нет

    if (filtered.isEmpty) {
      return PlaylistGenerationResult(
        tracks: const [],
        requestedCount: config.trackCount,
        availableCount: 0,
      );
    }

    // Для маршрута требуется минимум два трека

    if (config.isRoute && availableCount < 2) {
      return PlaylistGenerationResult(
        tracks: const [],
        requestedCount: config.trackCount,
        availableCount: availableCount,
      );
    }

    // Определяем фактическую длину плейлиста

    final count = min(
      config.trackCount,
      availableCount,
    );

    final List<PlaylistCandidate> result;

    // Выбор алгоритма

    switch (config.mode) {
      case PlaylistMode.classic:
        result = _generateClassic(
          candidates: filtered,
          targetMood: config.targetMood,
          count: count,
        );

      case PlaylistMode.route:
        result = _generateRoute(
          candidates: filtered,
          startMood: config.startMood,
          endMood: config.endMood,
          count: count,
        );
    }

    return PlaylistGenerationResult(
      tracks: List.unmodifiable(result),
      requestedCount: config.trackCount,
      availableCount: availableCount,
    );
  }

  // ====================================================
  // ПРЕДВАРИТЕЛЬНАЯ ФИЛЬТРАЦИЯ
  // ====================================================

  static List<PlaylistCandidate> _filterCandidates(
    List<PlaylistCandidate> candidates,
    PlaylistConfig config,
  ) {
    final requiredMoodKeys = config.isClassic
        ? config.targetMood.keys
        : config.startMood.keys;

    return candidates.where((track) {
      // Минимальная пользовательская оценка

      if (track.rating < config.minRating) {
        return false;
      }

      // Фильтрация по жанрам
      // Достаточно совпадения хотя бы одного жанра

      if (config.genres.isNotEmpty) {
        final matchesGenre = track.genres.any(
          (genre) => config.genres.contains(genre),
        );

        if (!matchesGenre) return false;
      }

      // Фильтрация инструментальных композиций

      switch (config.instrumentalFilter) {
        case InstrumentalFilter.any:
          break;

        case InstrumentalFilter.exclude:
          if (track.isInstrumental) return false;

        case InstrumentalFilter.only:
          if (!track.isInstrumental) return false;
      }

      // Фильтрация по языку исполнения

      if (config.languages.isNotEmpty) {
        if (track.isInstrumental ||
            !config.languages.contains(track.language)) {
          return false;
        }
      }

      // Фильтрация по голосу

      if (config.vocalFilter != VocalFilter.any &&
          track.isInstrumental) {
        return false;
      }

      switch (config.vocalFilter) {
        case VocalFilter.any:
          break;

        case VocalFilter.male:
          if (!track.male) return false;

        case VocalFilter.female:
          if (!track.female) return false;

        case VocalFilter.both:
          if (!track.male || !track.female) {
            return false;
          }
      }

      // Проверка наличия необходимых эмоциональных данных

      for (final key in requiredMoodKeys) {
        final value = track.mood[key];

        if (value == null ||
            !value.isFinite ||
            value < 0 ||
            value > 5) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  // ====================================================
  // ЕВКЛИДОВО РАССТОЯНИЕ
  // ====================================================

  static double calculateDistance(
    Map<String, double> trackMood,
    Map<String, double> targetMood,
  ) {
    double sum = 0;

    for (final entry in targetMood.entries) {
      final actualValue = trackMood[entry.key];

      if (actualValue == null) {
        return double.infinity;
      }

      final difference = actualValue - entry.value;

      sum += difference * difference;
    }

    return sqrt(sum);
  }

  // ====================================================
  // ЛИНЕЙНАЯ ИНТЕРПОЛЯЦИЯ
  // ====================================================

  static Map<String, double> interpolateMood({
    required Map<String, double> startMood,
    required Map<String, double> endMood,
    required double progress,
  }) {
    if (!progress.isFinite ||
        progress < 0 ||
        progress > 1) {
      throw ArgumentError(
        'Прогресс должен находиться в диапазоне от 0 до 1.',
      );
    }

    final result = <String, double>{};

    for (final key in startMood.keys) {
      final start = startMood[key]!;
      final end = endMood[key];

      if (end == null) {
        throw ArgumentError(
          'Отсутствует конечное значение для $key.',
        );
      }

      result[key] = start + (end - start) * progress;
    }

    return result;
  }

  // ====================================================
  // КЛАССИЧЕСКИЙ РЕЖИМ
  // ====================================================

  static List<PlaylistCandidate> _generateClassic({
    required List<PlaylistCandidate> candidates,
    required Map<String, double> targetMood,
    required int count,
  }) {
    final sorted = List<PlaylistCandidate>.from(
      candidates,
    );

    // Предварительно рассчитываем расстояния

    final distances = <int, double>{
      for (final track in sorted)
        track.id: calculateDistance(
          track.mood,
          targetMood,
        ),
    };

    sorted.sort((a, b) {
      final distanceA = distances[a.id]!;
      final distanceB = distances[b.id]!;

      // Основной критерий — близость настроения

      final distanceComparison =
          distanceA.compareTo(distanceB);

      if (distanceComparison != 0) {
        return distanceComparison;
      }

      // Дополнительный критерий — оценка пользователя

      final ratingComparison =
          b.rating.compareTo(a.rating);

      if (ratingComparison != 0) {
        return ratingComparison;
      }

      // Стабильный порядок при полном совпадении

      return a.id.compareTo(b.id);
    });

    return sorted.take(count).toList();
  }

  // ====================================================
  // ЭМОЦИОНАЛЬНЫЙ МАРШРУТ
  // ====================================================

  static List<PlaylistCandidate> _generateRoute({
    required List<PlaylistCandidate> candidates,
    required Map<String, double> startMood,
    required Map<String, double> endMood,
    required int count,
  }) {
    final remaining = List<PlaylistCandidate>.from(
      candidates,
    );

    final result = <PlaylistCandidate>[];

    for (int i = 0; i < count; i++) {
      // Относительная позиция внутри маршрута

      final progress = i / (count - 1);

      // Целевой эмоциональный профиль текущей позиции

      final targetMood = interpolateMood(
        startMood: startMood,
        endMood: endMood,
        progress: progress,
      );

      int bestIndex = -1;

      double bestDistance = double.infinity;

      // Поиск наиболее подходящей композиции

      for (int j = 0; j < remaining.length; j++) {
        final candidate = remaining[j];

        final distance = calculateDistance(
          candidate.mood,
          targetMood,
        );

        if (bestIndex == -1 ||
            distance < bestDistance) {
          bestIndex = j;
          bestDistance = distance;
          continue;
        }

        // При одинаковом расстоянии выбираем
        // композицию с более высокой оценкой

        if (distance == bestDistance) {
          final currentBest = remaining[bestIndex];

          if (candidate.rating > currentBest.rating ||
              (candidate.rating == currentBest.rating &&
                  candidate.id < currentBest.id)) {
            bestIndex = j;
          }
        }
      }

      if (bestIndex == -1) break;

      // Добавляем выбранную композицию в плейлист
      // и исключаем из дальнейшего рассмотрения

      result.add(
        remaining.removeAt(bestIndex),
      );
    }

    return result;
  }
}