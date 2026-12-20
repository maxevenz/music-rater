import 'dart:convert';

// ======================================================
// РЕЖИМЫ ГЕНЕРАЦИИ
// ======================================================

enum PlaylistMode {
  classic,
  route,
}

// ======================================================
// ФИЛЬТР ПО ГОЛОСУ
// ======================================================

enum VocalFilter {
  any,
  male,
  female,
  both,
}

// ======================================================
// ФИЛЬТР ИНСТРУМЕНТАЛЬНЫХ КОМПОЗИЦИЙ
// ======================================================

enum InstrumentalFilter {
  any,
  exclude,
  only,
}

// ======================================================
// КОНФИГУРАЦИЯ ПЛЕЙЛИСТА
// ======================================================

class PlaylistConfig {
  final String name;
  final String description;

  final PlaylistMode mode;

  final int trackCount;
  final double minRating;

  final List<String> genres;
  final List<String> languages;

  final VocalFilter vocalFilter;
  final InstrumentalFilter instrumentalFilter;

  // Целевой профиль классического режима

  final Map<String, double> targetMood;

  // Начальный и конечный профили маршрута

  final Map<String, double> startMood;
  final Map<String, double> endMood;

  const PlaylistConfig({
    required this.name,
    this.description = '',

    required this.mode,

    this.trackCount = 20,
    this.minRating = 1.0,

    this.genres = const [],
    this.languages = const [],

    this.vocalFilter = VocalFilter.any,

    this.instrumentalFilter =
        InstrumentalFilter.any,

    this.targetMood = const {},

    this.startMood = const {},
    this.endMood = const {},
  });

  // ======================================================
  // ПРОВЕРКА РЕЖИМА
  // ======================================================

  bool get isClassic => mode == PlaylistMode.classic;

  bool get isRoute => mode == PlaylistMode.route;

  // ======================================================
  // ВАЛИДАЦИЯ ПАРАМЕТРОВ
  // ======================================================

  void validate() {
    if (name.trim().isEmpty) {
      throw const FormatException(
        'Укажите название плейлиста.',
      );
    }

    if (trackCount < 1) {
      throw const FormatException(
        'Количество композиций должно быть больше нуля.',
      );
    }

    if (!minRating.isFinite ||
        minRating < 1 ||
        minRating > 10) {
      throw const FormatException(
        'Минимальная оценка должна быть от 1 до 10.',
      );
    }

    if (isRoute && trackCount < 2) {
      throw const FormatException(
        'Для эмоционального маршрута необходимо '
        'минимум две композиции.',
      );
    }

    if (isRoute &&
        (startMood.isEmpty || endMood.isEmpty)) {
      throw const FormatException(
        'Укажите начальное и конечное настроение.',
      );
    }

    if (isRoute &&
        (startMood.length != endMood.length ||
            !startMood.keys.every(endMood.containsKey))) {
      throw const FormatException(
        'Начальный и конечный профили должны '
        'содержать одинаковые характеристики.',
      );
    }

    if (instrumentalFilter == InstrumentalFilter.only &&
        vocalFilter != VocalFilter.any) {
      throw const FormatException(
        'Инструментальные композиции не имеют вокала.',
      );
    }

    if (instrumentalFilter == InstrumentalFilter.only &&
        languages.isNotEmpty) {
      throw const FormatException(
        'Для инструментальных композиций '
        'нельзя выбрать язык исполнения.',
      );
    }

    _validateMood(targetMood);
    _validateMood(startMood);
    _validateMood(endMood);
  }

  // ======================================================
  // ВАЛИДАЦИЯ ЭМОЦИОНАЛЬНОГО ПРОФИЛЯ
  // ======================================================

  void _validateMood(Map<String, double> mood) {
    const allowedKeys = {
      'chill',
      'sad',
      'energy',
      'fun',
      'dark',
      'romantic',
    };

    for (final entry in mood.entries) {
      if (!allowedKeys.contains(entry.key)) {
        throw FormatException(
          'Неизвестная характеристика: ${entry.key}',
        );
      }

      if (!entry.value.isFinite ||
          entry.value < 0 ||
          entry.value > 5) {
        throw const FormatException(
          'Эмоциональные характеристики '
          'должны находиться в диапазоне от 0 до 5.',
        );
      }
    }
  }

  // ======================================================
  // ПРЕОБРАЗОВАНИЕ ПАРАМЕТРОВ В JSON
  // ======================================================

  Map<String, dynamic> toMap() {
    return {
      'mode': mode.name,
      'trackCount': trackCount,
      'minRating': minRating,
      'genres': genres,
      'languages': languages,
      'vocalFilter': vocalFilter.name,
      'instrumentalFilter': instrumentalFilter.name,
      'targetMood': targetMood,
      'startMood': startMood,
      'endMood': endMood,
    };
  }

  String toJson() {
    return jsonEncode(toMap());
  }

  // ======================================================
  // ВОССТАНОВЛЕНИЕ ПАРАМЕТРОВ ИЗ БАЗЫ ДАННЫХ
  // ======================================================

  factory PlaylistConfig.fromJson({
    required String name,
    required String description,
    required String parameters,
  }) {
    final data =
        jsonDecode(parameters) as Map<String, dynamic>;

    return PlaylistConfig(
      name: name,
      description: description,

      mode: PlaylistMode.values.byName(
        data['mode'] as String,
      ),

      trackCount: data['trackCount'] as int,

      minRating: (data['minRating'] as num).toDouble(),

      genres: List<String>.from(
        data['genres'] ?? [],
      ),

      languages: List<String>.from(
        data['languages'] ?? [],
      ),

      vocalFilter: VocalFilter.values.byName(
        data['vocalFilter'] as String,
      ),

      instrumentalFilter:
          InstrumentalFilter.values.byName(
        data['instrumentalFilter'] as String,
      ),

      targetMood: _parseMood(data['targetMood']),

      startMood: _parseMood(data['startMood']),

      endMood: _parseMood(data['endMood']),
    );
  }

  static Map<String, double> _parseMood(
    dynamic data,
  ) {
    if (data == null) return {};

    return (data as Map<String, dynamic>).map(
      (key, value) => MapEntry(
        key,
        (value as num).toDouble(),
      ),
    );
  }
}

// ======================================================
// МОДЕЛЬ КОМПОЗИЦИИ ДЛЯ АЛГОРИТМА ГЕНЕРАЦИИ
// ======================================================

class PlaylistCandidate {
  final int id;

  final String title;
  final String artist;

  final double rating;

  final String? language;

  final bool isInstrumental;
  final bool male;
  final bool female;

  final List<String> genres;

  final Map<String, double> mood;

  const PlaylistCandidate({
    required this.id,
    required this.title,
    required this.artist,
    required this.rating,
    required this.language,
    required this.isInstrumental,
    required this.male,
    required this.female,
    required this.genres,
    required this.mood,
  });
}