// ======================================================
// МОДЕЛЬ СТРОКИ МУЗЫКАЛЬНОЙ КОЛЛЕКЦИИ
// ======================================================

class TrackRow {
  final int id;
  final String title;
  final String artist;
  final double? rating;
  final String language;
  final String genres;

  const TrackRow({
    required this.id,
    required this.title,
    required this.artist,
    required this.rating,
    required this.language,
    required this.genres,
  });

  // Наличие оценки
  bool get isRated => rating != null;

  // Инструментальная композиция
  bool get isInstrumental =>
      language == 'INSTRUMENTAL';

  // Список отдельных жанров
  List<String> get genreList {
    if (genres.isEmpty) return [];

    return genres
        .split(',')
        .map((genre) => genre.trim())
        .where((genre) => genre.isNotEmpty)
        .toList();
  }

  // Поиск по названию и исполнителю
  bool matchesSearch(String query) {
    final normalizedQuery = query.trim().toLowerCase();

    if (normalizedQuery.isEmpty) return true;

    return artist.toLowerCase().contains(normalizedQuery) ||
        title.toLowerCase().contains(normalizedQuery);
  }
}

// ======================================================
// СТОЛБЦЫ СОРТИРОВКИ
// ======================================================

enum TrackSortColumn {
  artist,
  title,
  rating,
  language,
  genres,
}

// ======================================================
// НАПРАВЛЕНИЕ СОРТИРОВКИ
// ======================================================

enum SortDirection {
  none,
  ascending,
  descending,
}

// ======================================================
// ФИЛЬТР ПО НАЛИЧИЮ ОЦЕНКИ
// ======================================================

enum RatingFilter {
  all,
  rated,
  unrated,
}

// ======================================================
// ПАРАМЕТРЫ ФИЛЬТРАЦИИ И СОРТИРОВКИ
// ======================================================

class TrackFilter {
  String searchQuery = '';

  String? selectedGenre;
  String? selectedLanguage;

  double minRating = 1;
  double maxRating = 10;

  RatingFilter ratingFilter = RatingFilter.all;

  TrackSortColumn? sortColumn;
  SortDirection sortDirection = SortDirection.none;

  // ====================================================
  // ПРИМЕНЕНИЕ ФИЛЬТРОВ
  // ====================================================

  List<TrackRow> apply(List<TrackRow> tracks) {
    final result = tracks.where((track) {
      // Поиск

      if (!track.matchesSearch(searchQuery)) {
        return false;
      }

      // Фильтрация по жанру

      if (selectedGenre != null &&
          !track.genreList.contains(selectedGenre)) {
        return false;
      }

      // Фильтрация по языку

      if (selectedLanguage != null &&
          track.language != selectedLanguage) {
        return false;
      }

      // Фильтрация по наличию оценки

      if (ratingFilter == RatingFilter.rated &&
          !track.isRated) {
        return false;
      }

      if (ratingFilter == RatingFilter.unrated &&
          track.isRated) {
        return false;
      }

      // Фильтрация по диапазону оценок

      if (minRating > 1 || maxRating < 10) {
        final rating = track.rating;

        if (rating == null ||
            rating < minRating ||
            rating > maxRating) {
          return false;
        }
      }

      return true;
    }).toList();

    // Сортировка результата

    if (sortColumn != null &&
        sortDirection != SortDirection.none) {
      result.sort(_compareTracks);
    }

    return result;
  }

  // ====================================================
  // СРАВНЕНИЕ КОМПОЗИЦИЙ
  // ====================================================

  int _compareTracks(TrackRow a, TrackRow b) {
    int comparison = 0;

    switch (sortColumn) {
      case TrackSortColumn.artist:
        comparison = a.artist
            .toLowerCase()
            .compareTo(b.artist.toLowerCase());

      case TrackSortColumn.title:
        comparison = a.title
            .toLowerCase()
            .compareTo(b.title.toLowerCase());

      case TrackSortColumn.rating:
        // Неоценённые треки помещаем в конец списка
        // независимо от направления сортировки.

        if (a.rating == null && b.rating == null) {
          return a.id.compareTo(b.id);
        }

        if (a.rating == null) return 1;
        if (b.rating == null) return -1;

        comparison = a.rating!.compareTo(b.rating!);

      case TrackSortColumn.language:
        comparison = a.language
            .toLowerCase()
            .compareTo(b.language.toLowerCase());

      case TrackSortColumn.genres:
        comparison = a.genres
            .toLowerCase()
            .compareTo(b.genres.toLowerCase());

      case null:
        return 0;
    }

    // При одинаковых значениях сохраняем порядок ID

    if (comparison == 0) {
      return a.id.compareTo(b.id);
    }

    return sortDirection == SortDirection.ascending
        ? comparison
        : -comparison;
  }

  // ====================================================
  // ПЕРЕКЛЮЧЕНИЕ СОРТИРОВКИ
  // ====================================================

  void toggleSort(TrackSortColumn column) {
    if (sortColumn != column) {
      sortColumn = column;
      sortDirection = SortDirection.ascending;
      return;
    }

    switch (sortDirection) {
      case SortDirection.none:
        sortDirection = SortDirection.ascending;

      case SortDirection.ascending:
        sortDirection = SortDirection.descending;

      case SortDirection.descending:
        sortDirection = SortDirection.none;
        sortColumn = null;
    }
  }

  // ====================================================
  // СБРОС ВСЕХ ФИЛЬТРОВ
  // ====================================================

  void reset() {
    searchQuery = '';

    selectedGenre = null;
    selectedLanguage = null;

    minRating = 1;
    maxRating = 10;

    ratingFilter = RatingFilter.all;

    sortColumn = null;
    sortDirection = SortDirection.none;
  }

  // ====================================================
  // ПРОВЕРКА НАЛИЧИЯ АКТИВНЫХ ФИЛЬТРОВ
  // ====================================================

  bool get hasActiveFilters {
    return searchQuery.trim().isNotEmpty ||
        selectedGenre != null ||
        selectedLanguage != null ||
        minRating > 1 ||
        maxRating < 10 ||
        ratingFilter != RatingFilter.all ||
        sortDirection != SortDirection.none;
  }
}