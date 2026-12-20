// ======================================================
// МОДЕЛЬ СТАТИСТИКИ ИСПОЛНИТЕЛЯ
// ======================================================

class ArtistRow {
  final int id;
  final String name;

  final int totalTracks;
  final int ratedTracks;

  final double? averageRating;

  const ArtistRow({
    required this.id,
    required this.name,
    required this.totalTracks,
    required this.ratedTracks,
    required this.averageRating,
  });

  // Количество неоценённых композиций

  int get unratedTracks => totalTracks - ratedTracks;

  // Прогресс оценивания от 0 до 1

  double get progress {
    if (totalTracks == 0) return 0.0;

    return ratedTracks / totalTracks;
  }

  // Прогресс в процентах

  double get progressPercent => progress * 100;

  // Все ли композиции оценены

  bool get isFullyRated =>
      totalTracks > 0 && ratedTracks == totalTracks;

  // Наличие хотя бы одной оценки

  bool get hasRatings => ratedTracks > 0;

  // Поиск исполнителя

  bool matchesSearch(String query) {
    final normalizedQuery = query.trim().toLowerCase();

    if (normalizedQuery.isEmpty) return true;

    return name.toLowerCase().contains(normalizedQuery);
  }
}

// ======================================================
// СТОЛБЦЫ СОРТИРОВКИ
// ======================================================

enum ArtistSortColumn {
  name,
  averageRating,
  ratedTracks,
  totalTracks,
  progress,
}

// ======================================================
// ФИЛЬТРЫ ИСПОЛНИТЕЛЕЙ
// ======================================================

enum ArtistRatingFilter {
  all,
  rated,
  unrated,
  partiallyRated,
  fullyRated,
}

// ======================================================
// ПАРАМЕТРЫ ПОИСКА И СОРТИРОВКИ
// ======================================================

class ArtistFilter {
  String searchQuery = '';

  ArtistRatingFilter ratingFilter =
      ArtistRatingFilter.all;

  ArtistSortColumn? sortColumn =
      ArtistSortColumn.averageRating;

  bool ascending = false;

  // ====================================================
  // ПРИМЕНЕНИЕ ФИЛЬТРОВ
  // ====================================================

  List<ArtistRow> apply(List<ArtistRow> artists) {
    final result = artists.where((artist) {
      if (!artist.matchesSearch(searchQuery)) {
        return false;
      }

      switch (ratingFilter) {
        case ArtistRatingFilter.all:
          return true;

        case ArtistRatingFilter.rated:
          return artist.hasRatings;

        case ArtistRatingFilter.unrated:
          return !artist.hasRatings;

        case ArtistRatingFilter.partiallyRated:
          return artist.hasRatings &&
              !artist.isFullyRated;

        case ArtistRatingFilter.fullyRated:
          return artist.isFullyRated;
      }
    }).toList();

    if (sortColumn != null) {
      result.sort(_compareArtists);
    }

    return result;
  }

  // ====================================================
  // СРАВНЕНИЕ ИСПОЛНИТЕЛЕЙ
  // ====================================================

  int _compareArtists(ArtistRow a, ArtistRow b) {
    int comparison = 0;

    switch (sortColumn) {
      case ArtistSortColumn.name:
        comparison = a.name
            .toLowerCase()
            .compareTo(b.name.toLowerCase());

      case ArtistSortColumn.averageRating:
        if (a.averageRating == null &&
            b.averageRating == null) {
          return a.name
              .toLowerCase()
              .compareTo(b.name.toLowerCase());
        }

        if (a.averageRating == null) return 1;
        if (b.averageRating == null) return -1;

        comparison = a.averageRating!
            .compareTo(b.averageRating!);

        // При одинаковой средней оценке выше
        // располагается исполнитель с большим
        // количеством оценённых композиций.

        if (comparison == 0) {
          final countComparison = b.ratedTracks
              .compareTo(a.ratedTracks);

          if (countComparison != 0) {
            return countComparison;
          }
        }

      case ArtistSortColumn.ratedTracks:
        comparison = a.ratedTracks
            .compareTo(b.ratedTracks);

      case ArtistSortColumn.totalTracks:
        comparison = a.totalTracks
            .compareTo(b.totalTracks);

      case ArtistSortColumn.progress:
        comparison = a.progress.compareTo(b.progress);

      case null:
        return 0;
    }

    if (comparison == 0) {
      return a.name
          .toLowerCase()
          .compareTo(b.name.toLowerCase());
    }

    return ascending ? comparison : -comparison;
  }

  // ====================================================
  // ПЕРЕКЛЮЧЕНИЕ СОРТИРОВКИ
  // ====================================================

  void toggleSort(ArtistSortColumn column) {
    if (sortColumn != column) {
      sortColumn = column;
      ascending = true;
      return;
    }

    if (ascending) {
      ascending = false;
    } else {
      sortColumn = null;
      ascending = true;
    }
  }

  // ====================================================
  // СБРОС ПАРАМЕТРОВ
  // ====================================================

  void reset() {
    searchQuery = '';

    ratingFilter = ArtistRatingFilter.all;

    sortColumn = ArtistSortColumn.averageRating;
    ascending = false;
  }

  bool get hasActiveFilters {
    return searchQuery.trim().isNotEmpty ||
        ratingFilter != ArtistRatingFilter.all ||
        sortColumn != ArtistSortColumn.averageRating ||
        ascending;
  }
}