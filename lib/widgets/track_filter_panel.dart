import 'package:material_ui/material_ui.dart';

import '../models/track_row.dart';

class TrackFilterPanel extends StatefulWidget {
  final TrackFilter filter;
  final List<TrackRow> tracks;
  final int resultCount;
  final VoidCallback onChanged;

  const TrackFilterPanel({
    super.key,
    required this.filter,
    required this.tracks,
    required this.resultCount,
    required this.onChanged,
  });

  @override
  State<TrackFilterPanel> createState() =>
      _TrackFilterPanelState();
}

class _TrackFilterPanelState extends State<TrackFilterPanel> {
  late final TextEditingController searchController;

  bool showFilters = false;

  TrackFilter get filter => widget.filter;

  @override
  void initState() {
    super.initState();

    searchController = TextEditingController(
      text: filter.searchQuery,
    );
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  // ======================================================
  // ПОЛУЧЕНИЕ ДОСТУПНЫХ ЖАНРОВ
  // ======================================================

  List<String> get availableGenres {
    final genres = <String>{};

    for (final track in widget.tracks) {
      genres.addAll(track.genreList);
    }

    return genres.toList()..sort();
  }

  // ======================================================
  // ПОЛУЧЕНИЕ ДОСТУПНЫХ ЯЗЫКОВ
  // ======================================================

  List<String> get availableLanguages {
    final languages = <String>{};

    for (final track in widget.tracks) {
      if (track.language.isNotEmpty) {
        languages.add(track.language);
      }
    }

    return languages.toList()..sort();
  }

  // ======================================================
  // СБРОС ФИЛЬТРОВ
  // ======================================================

  void resetFilters() {
    searchController.clear();
    filter.reset();

    widget.onChanged();
  }

  // ======================================================
  // СТРОКА ПОИСКА
  // ======================================================

  Widget buildSearchBar() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: searchController,

            decoration: InputDecoration(
              hintText: 'Поиск по исполнителю или названию',

              prefixIcon: const Icon(Icons.search),

              suffixIcon: filter.searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Очистить поиск',
                      onPressed: () {
                        searchController.clear();
                        filter.searchQuery = '';
                        widget.onChanged();
                      },
                    )
                  : null,

              border: const OutlineInputBorder(),

              isDense: true,
            ),

            onChanged: (value) {
              filter.searchQuery = value;
              widget.onChanged();
            },
          ),
        ),

        if (filter.searchQuery.trim().isNotEmpty ||
            filter.selectedGenre != null ||
            filter.selectedLanguage != null ||
            filter.ratingFilter != RatingFilter.all ||
            filter.minRating > 1 ||
            filter.maxRating < 10) ...[
          const SizedBox(width: 16),

          Text(
            'Найдено: ${widget.resultCount}',
            style: const TextStyle(
              fontSize: 15,
            ),
          ),
        ],

        const SizedBox(width: 16),

        OutlinedButton.icon(
          onPressed: () {
            setState(() {
              showFilters = !showFilters;
            });
          },

          icon: Icon(
            showFilters
                ? Icons.expand_less
                : Icons.tune,
          ),

          label: const Text('Фильтры'),
        ),

        const SizedBox(width: 8),

        IconButton(
          tooltip: 'Сбросить поиск, фильтры и сортировку',

          onPressed: filter.hasActiveFilters
              ? resetFilters
              : null,

          icon: const Icon(Icons.restart_alt),
        ),
      ],
    );
  }

  // ======================================================
  // ФИЛЬТР ПО ЖАНРУ
  // ======================================================

  Widget buildGenreFilter() {
    final genres = availableGenres;

    return SizedBox(
      width: 220,

      child: DropdownButton<String>(
        isExpanded: true,

        value: genres.contains(filter.selectedGenre)
            ? filter.selectedGenre
            : null,

        hint: const Text('Все жанры'),

        items: [
          const DropdownMenuItem<String>(
            value: null,
            child: Text('Все жанры'),
          ),

          ...genres.map(
            (genre) => DropdownMenuItem<String>(
              value: genre,
              child: Text(genre),
            ),
          ),
        ],

        onChanged: (value) {
          filter.selectedGenre = value;
          widget.onChanged();
        },
      ),
    );
  }

  // ======================================================
  // ФИЛЬТР ПО ЯЗЫКУ
  // ======================================================

  Widget buildLanguageFilter() {
    final languages = availableLanguages;

    return SizedBox(
      width: 220,

      child: DropdownButton<String>(
        isExpanded: true,

        value: languages.contains(filter.selectedLanguage)
            ? filter.selectedLanguage
            : null,

        hint: const Text('Все языки'),

        items: [
          const DropdownMenuItem<String>(
            value: null,
            child: Text('Все языки'),
          ),

          ...languages.map(
            (language) => DropdownMenuItem<String>(
              value: language,

              child: Text(
                language == 'INSTRUMENTAL'
                    ? 'Инструментальные'
                    : language,
              ),
            ),
          ),
        ],

        onChanged: (value) {
          filter.selectedLanguage = value;
          widget.onChanged();
        },
      ),
    );
  }

  // ======================================================
  // ФИЛЬТР ПО НАЛИЧИЮ ОЦЕНКИ
  // ======================================================

  Widget buildRatingFilter() {
    return SizedBox(
      width: 240,

      child: DropdownButton<RatingFilter>(
        isExpanded: true,

        value: filter.ratingFilter,

        items: const [
          DropdownMenuItem(
            value: RatingFilter.all,
            child: Text('Все композиции'),
          ),

          DropdownMenuItem(
            value: RatingFilter.rated,
            child: Text('Только оценённые'),
          ),

          DropdownMenuItem(
            value: RatingFilter.unrated,
            child: Text('Только неоценённые'),
          ),
        ],

        onChanged: (value) {
          if (value == null) return;

          filter.ratingFilter = value;

          if (value == RatingFilter.unrated) {
            filter.minRating = 1;
            filter.maxRating = 10;
          }

          widget.onChanged();
        },
      ),
    );
  }

  // ======================================================
  // ДИАПАЗОН ОЦЕНОК
  // ======================================================

  Widget buildRatingRange() {
    final enabled =
        filter.ratingFilter != RatingFilter.unrated;

    return SizedBox(
      width: 350,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Text(
            'Оценка: '
            '${filter.minRating.toStringAsFixed(1)} — '
            '${filter.maxRating.toStringAsFixed(1)}',

            style: TextStyle(
              color: enabled ? null : Colors.grey,
            ),
          ),

          RangeSlider(
            min: 1,
            max: 10,
            divisions: 90,

            values: RangeValues(
              filter.minRating,
              filter.maxRating,
            ),

            labels: RangeLabels(
              filter.minRating.toStringAsFixed(1),
              filter.maxRating.toStringAsFixed(1),
            ),

            onChanged: enabled
                ? (values) {
                    filter.minRating =
                        (values.start * 10).round() / 10;

                    filter.maxRating =
                        (values.end * 10).round() / 10;

                    widget.onChanged();
                  }
                : null,
          ),
        ],
      ),
    );
  }

  // ======================================================
  // РАСШИРЕННАЯ ПАНЕЛЬ ФИЛЬТРОВ
  // ======================================================

  Widget buildAdvancedFilters() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Divider(),

          const SizedBox(height: 12),

          Wrap(
            spacing: 28,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,

            children: [
              buildGenreFilter(),
              buildLanguageFilter(),
              buildRatingFilter(),
              buildRatingRange(),
            ],
          ),
        ],
      ),
    );
  }

  // ======================================================
  // ОСНОВНОЙ ИНТЕРФЕЙС
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 12,
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          buildSearchBar(),

          if (showFilters)
            buildAdvancedFilters(),
        ],
      ),
    );
  }
}