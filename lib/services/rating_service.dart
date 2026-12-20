class RatingService {
  // Веса основных критериев
  static const Map<String, double> weights = {
    'arrangement': 1.0,
    'lyrics': 1.0,
    'vocals': 1.0,
    'atmosphere': 1.0,
    'soul': 1.0,
    'originality': 1.0,
    'replayability': 1.0,
  };

  // Названия критериев
  static const Map<String, String> criteriaLabels = {
    'arrangement': 'Музыка / аранжировка',
    'lyrics': 'Текст',
    'vocals': 'Вокал / флоу',
    'atmosphere': 'Атмосфера',
    'retrospect': 'Эмоциональное ретроспективное восприятие',
    'soul': 'Душа',
    'originality': 'Оригинальность',
    'replayability': 'Переслушиваемость',
  };

  // Названия эмоциональных характеристик
  static const Map<String, String> moodLabels = {
    'chill': 'Расслабляющая',
    'sad': 'Грустная',
    'energy': 'Энергичная',
    'fun': 'Весёлая',
    'dark': 'Мрачная',
    'romantic': 'Романтическая',
  };

  // ======================================================
  // ВЫЧИСЛЕНИЕ БАЗОВОЙ ОЦЕНКИ
  // ======================================================

  static double? calculateBaseRating(
    Map<String, int?> scores,
  ) {
    double weightedSum = 0;
    double totalWeight = 0;

    for (final entry in weights.entries) {
      final score = scores[entry.key];

      if (score == null) continue;

      if (score < 1 || score > 10) {
        throw ArgumentError(
          'Оценка должна находиться в диапазоне от 1 до 10.',
        );
      }

      weightedSum += score * entry.value;
      totalWeight += entry.value;
    }

    if (totalWeight == 0) {
      return null;
    }

    return weightedSum / totalWeight;
  }

  // ======================================================
  // РЕТРОСПЕКТИВНЫЙ БОНУС
  // ======================================================

  static double calculateRetrospectBonus(int? score) {
    if (score == null) return 0.0;

    if (score < 1 || score > 10) {
      throw ArgumentError(
        'Ретроспективная оценка должна быть от 1 до 10.',
      );
    }

    if (score == 1) return 0.0;

    final bonus = (score - 1) / 9;

    return double.parse(bonus.toStringAsFixed(3));
  }

  // ======================================================
  // ВЫЧИСЛЕНИЕ ИТОГОВОЙ ОЦЕНКИ
  // ======================================================

  static double? calculateRating(
    Map<String, int?> scores,
  ) {
    final baseRating = calculateBaseRating(scores);

    if (baseRating == null) {
      return null;
    }

    final bonus = calculateRetrospectBonus(
      scores['retrospect'],
    );

    final adjustedBonus = bonus * (1 - baseRating / 10);

    final finalRating = baseRating + adjustedBonus;

    return _roundToTwoDecimals(finalRating);
  }

  // ======================================================
  // ОКРУГЛЕНИЕ ДО ДВУХ ЗНАКОВ
  // С УЧЁТОМ ОКРУГЛЕНИЯ PYTHON К ЧЁТНОМУ
  // ======================================================

  static double _roundToTwoDecimals(double value) {
    final eighths = value * 8;

    if (eighths == eighths.truncateToDouble() &&
        eighths.toInt().isOdd) {
      final lower = (value * 100).floor();

      return (lower.isEven ? lower : lower + 1) / 100;
    }

    return double.parse(value.toStringAsFixed(2));
  }
}