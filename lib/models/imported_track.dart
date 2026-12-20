class ImportedTrack {
  final String title;
  final List<String> artists;
  final List<String> genres;

  final String? language;
  final bool isInstrumental;
  final bool male;
  final bool female;

  // Оценки
  final int? arrangement;
  final int? lyrics;
  final int? vocals;
  final int? atmosphere;
  final int? retrospect;
  final int? soul;
  final int? originality;
  final int? replayability;

  // Настроение
  final int? chill;
  final int? sad;
  final int? energy;
  final int? fun;
  final int? dark;
  final int? love;

  // Исходная итоговая оценка для проверки миграции
  final double? originalRating;

  const ImportedTrack({
    required this.title,
    required this.artists,
    required this.genres,
    required this.language,
    required this.isInstrumental,
    required this.male,
    required this.female,
    this.arrangement,
    this.lyrics,
    this.vocals,
    this.atmosphere,
    this.retrospect,
    this.soul,
    this.originality,
    this.replayability,
    this.chill,
    this.sad,
    this.energy,
    this.fun,
    this.dark,
    this.love,
    this.originalRating,
  });

  factory ImportedTrack.fromMap(Map<String, String> data) {
    final title = data['title']?.trim() ?? '';
    final artists = _splitValues(data['artist']);
    final genres = _splitValues(data['genre']);

    if (title.isEmpty || artists.isEmpty) {
      throw const FormatException(
        'Отсутствует название трека или исполнитель.',
      );
    }

    final rawLanguage = data['language']?.trim() ?? '';

    final isInstrumental =
        rawLanguage.toUpperCase() == 'INSTRUMENTAL';

    final language = isInstrumental || rawLanguage.isEmpty
        ? null
        : rawLanguage;

    return ImportedTrack(
      title: title,
      artists: artists,
      genres: genres,
      language: language,
      isInstrumental: isInstrumental,

      male: _parseBool(data['male']),
      female: _parseBool(data['female']),

      // Оценки от 1 до 10
      arrangement: _parseScore(data, 'arrangement', 1, 10),
      lyrics: _parseScore(data, 'lyrics', 1, 10),
      vocals: _parseScore(data, 'vocals', 1, 10),
      atmosphere: _parseScore(data, 'atmosphere', 1, 10),
      retrospect: _parseScore(data, 'retrospect', 1, 10),
      soul: _parseScore(data, 'soul', 1, 10),
      originality: _parseScore(data, 'originality', 1, 10),
      replayability: _parseScore(data, 'replayability', 1, 10),

      // Настроение от 0 до 5
      chill: _parseScore(data, 'chill', 0, 5),
      sad: _parseScore(data, 'sad', 0, 5),
      energy: _parseScore(data, 'energy', 0, 5),
      fun: _parseScore(data, 'fun', 0, 5),
      dark: _parseScore(data, 'dark', 0, 5),
      love: _parseScore(data, 'love', 0, 5),

      originalRating: _parseRating(data['rating']),
    );
  }

  // Разделение исполнителей и жанров
  static List<String> _splitValues(String? value) {
    if (value == null || value.trim().isEmpty) {
      return [];
    }

    return value
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();
  }

  // Преобразование числовых оценок
  static int? _parseScore(
    Map<String, String> data,
    String key,
    int min,
    int max,
  ) {
    final raw = data[key]?.trim();

    if (raw == null || raw.isEmpty) {
      return null;
    }

    final number = double.tryParse(raw);

    if (number == null ||
        !number.isFinite ||
        number != number.truncateToDouble() ||
        number < min ||
        number > max) {
      throw FormatException(
        'Некорректное значение $key: $raw '
        'для трека ${data['title']}',
      );
    }

    return number.toInt();
  }

  // Преобразование итоговой оценки
  static double? _parseRating(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    final rating = double.tryParse(value.trim());

    if (rating == null ||
        !rating.isFinite ||
        rating < 1 ||
        rating > 10) {
      throw FormatException(
        'Некорректная итоговая оценка: $value',
      );
    }

    return rating;
  }

  // Преобразование логических значений
  static bool _parseBool(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'true':
      case '1':
      case '1.0':
        return true;

      case 'false':
      case '0':
      case '0.0':
      case '':
      case null:
        return false;

      default:
        throw FormatException(
          'Некорректное логическое значение: $value',
        );
    }
  }

  // Наличие хотя бы одной оценки
  bool get hasRatings => [
        arrangement,
        lyrics,
        vocals,
        atmosphere,
        retrospect,
        soul,
        originality,
        replayability,
      ].any((value) => value != null);

  // Наличие эмоциональных характеристик
  bool get hasMoods => [
        chill,
        sad,
        energy,
        fun,
        dark,
        love,
      ].any((value) => value != null);
}