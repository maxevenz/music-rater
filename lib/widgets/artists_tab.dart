import 'package:material_ui/material_ui.dart';

import '../database/app_database.dart';
import '../models/artist_row.dart';
import '../services/artist_service.dart';
import '../services/rating_service.dart';
import 'track_rating_dialog.dart';

class ArtistsTab extends StatefulWidget {
  final AppDatabase db;

  const ArtistsTab({
    super.key,
    required this.db,
  });

  @override
  State<ArtistsTab> createState() => _ArtistsTabState();
}

class _ArtistsTabState extends State<ArtistsTab> {
  late final ArtistService artistService;
  late final Stream<List<ArtistRow>> artistsStream;

  final ArtistFilter filter = ArtistFilter();

  final TextEditingController searchController =
      TextEditingController();

  final ScrollController scrollController =
      ScrollController();

  @override
  void initState() {
    super.initState();

    artistService = ArtistService(widget.db);
    artistsStream = artistService.watchArtists();
  }

  @override
  void dispose() {
    searchController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  // ======================================================
  // ОБНОВЛЕНИЕ ФИЛЬТРОВ
  // ======================================================

  void refreshFilters() {
    setState(() {});

    if (scrollController.hasClients) {
      scrollController.jumpTo(0);
    }
  }

  void resetFilters() {
    searchController.clear();
    filter.reset();
    refreshFilters();
  }

  // ======================================================
  // ДИАЛОГ СО СПИСКОМ ТРЕКОВ ИСПОЛНИТЕЛЯ
  // ======================================================

  Future<void> openArtistTracks(ArtistRow artist) async {
    final db = widget.db;

    final tracksStream = db.customSelect(
      '''
      SELECT
        t.id AS track_id,
        t.title AS track_title,

        r.arrangement AS arrangement,
        r.lyrics AS lyrics,
        r.vocals AS vocals,
        r.atmosphere AS atmosphere,
        r.retrospect AS retrospect,
        r.soul AS soul,
        r.originality AS originality,
        r.replayability AS replayability,

        (
          SELECT GROUP_CONCAT(name, ', ')
          FROM (
            SELECT a.name AS name
            FROM track_artists ta2
            INNER JOIN artists a
              ON a.id = ta2.artist_id
            WHERE ta2.track_id = t.id
            ORDER BY ta2.position
          )
        ) AS all_artists

      FROM tracks t

      INNER JOIN track_artists ta
        ON t.id = ta.track_id

      LEFT JOIN ratings r
        ON t.id = r.track_id

      WHERE ta.artist_id = ${artist.id}

      ORDER BY t.id ASC
      ''',

      readsFrom: {
        db.tracks,
        db.trackArtists,
        db.artists,
        db.ratings,
      },
    ).watch();

    await showDialog<void>(
      context: context,

      builder: (dialogContext) => AlertDialog(
        title: Text(artist.name),

        content: SizedBox(
          width: 650,
          height: 500,

          child: StreamBuilder(
            stream: tracksStream,

            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return SelectableText(
                  'Ошибка: ${snapshot.error}',
                );
              }

              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(),
                );
              }

              final rows = snapshot.data!;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Text(
                    'Всего композиций: ${rows.length}',
                    style: const TextStyle(
                      color: Colors.grey,
                    ),
                  ),

                  const SizedBox(height: 12),

                  const Divider(),

                  Expanded(
                    child: ListView.builder(
                      itemCount: rows.length,

                      itemBuilder: (context, index) {
                        final row = rows[index];

                        final trackId =
                            row.read<int>('track_id');

                        final title =
                            row.read<String>('track_title');

                        final allArtists =
                            row.readNullable<String>(
                              'all_artists',
                            ) ??
                            artist.name;

                        final scores = <String, int?>{
                          for (final key in
                              RatingService.criteriaLabels.keys)
                            key: row.readNullable<int>(key),
                        };

                        final rating =
                            RatingService.calculateRating(
                              scores,
                            );

                        return InkWell(
                          onDoubleTap: () {
                            showDialog<bool>(
                              context: context,
                              barrierDismissible: false,

                              builder: (context) =>
                                  TrackRatingDialog(
                                db: db,
                                trackId: trackId,
                                title: title,
                                artist: allArtists,
                              ),
                            );
                          },

                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),

                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: Colors.white12,
                                ),
                              ),
                            ),

                            child: Row(
                              children: [
                                SizedBox(
                                  width: 45,
                                  child: Text('${index + 1}'),
                                ),

                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,

                                    children: [
                                      Text(
                                        title,
                                        overflow:
                                            TextOverflow.ellipsis,
                                      ),

                                      if (allArtists != artist.name)
                                        Text(
                                          allArtists,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),

                                const SizedBox(width: 12),

                                Text(
                                  rating?.toStringAsFixed(2) ?? '—',

                                  style: TextStyle(
                                    color: rating != null
                                        ? Colors.greenAccent
                                        : Colors.grey,

                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // ПАНЕЛЬ ПОИСКА
  // ======================================================

  Widget buildSearchPanel(int resultCount) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 12,
      ),

      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: searchController,

              decoration: InputDecoration(
                hintText: 'Поиск исполнителя',

                prefixIcon: const Icon(Icons.search),

                suffixIcon: filter.searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close),

                        onPressed: () {
                          searchController.clear();
                          filter.searchQuery = '';
                          refreshFilters();
                        },
                      )
                    : null,

                border: const OutlineInputBorder(),
                isDense: true,
              ),

              onChanged: (value) {
                filter.searchQuery = value;
                refreshFilters();
              },
            ),
          ),

          if (filter.searchQuery.trim().isNotEmpty ||
              filter.ratingFilter != ArtistRatingFilter.all) ...[
            const SizedBox(width: 16),

            Text('Найдено: $resultCount'),
          ],

          const SizedBox(width: 20),

          DropdownButton<ArtistRatingFilter>(
            value: filter.ratingFilter,

            items: const [
              DropdownMenuItem(
                value: ArtistRatingFilter.all,
                child: Text('Все исполнители'),
              ),

              DropdownMenuItem(
                value: ArtistRatingFilter.rated,
                child: Text('С оценками'),
              ),

              DropdownMenuItem(
                value: ArtistRatingFilter.unrated,
                child: Text('Без оценок'),
              ),

              DropdownMenuItem(
                value: ArtistRatingFilter.partiallyRated,
                child: Text('Частично оценённые'),
              ),

              DropdownMenuItem(
                value: ArtistRatingFilter.fullyRated,
                child: Text('Полностью оценённые'),
              ),
            ],

            onChanged: (value) {
              if (value == null) return;

              filter.ratingFilter = value;
              refreshFilters();
            },
          ),

          const SizedBox(width: 12),

          IconButton(
            tooltip: 'Сбросить фильтры',

            onPressed:
                filter.hasActiveFilters ? resetFilters : null,

            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // СОРТИРУЕМЫЕ ЗАГОЛОВКИ
  // ======================================================

  Widget buildHeader(
    String title,
    ArtistSortColumn column, {
    bool center = true,
  }) {
    final active = filter.sortColumn == column;

    return InkWell(
      onTap: () {
        filter.toggleSort(column);
        refreshFilters();
      },

      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),

        child: Row(
          mainAxisAlignment: center
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,

          children: [
            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,

                style: TextStyle(
                  fontWeight: FontWeight.bold,

                  color: active ? Colors.greenAccent : null,
                ),
              ),
            ),

            if (active) ...[
              const SizedBox(width: 4),

              Icon(
                filter.ascending
                    ? Icons.arrow_upward
                    : Icons.arrow_downward,

                color: Colors.greenAccent,
                size: 16,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget buildTableHeader() {
    return Container(
      color: Colors.white10,

      padding: const EdgeInsets.symmetric(horizontal: 16),

      child: Row(
        children: [
          const SizedBox(
            width: 60,
            child: Text('№'),
          ),

          Expanded(
            flex: 4,
            child: buildHeader(
              'Исполнитель',
              ArtistSortColumn.name,
              center: false,
            ),
          ),

          Expanded(
            flex: 2,
            child: buildHeader(
              'Средняя оценка',
              ArtistSortColumn.averageRating,
            ),
          ),

          Expanded(
            flex: 2,
            child: buildHeader(
              'Оценено',
              ArtistSortColumn.ratedTracks,
            ),
          ),

          Expanded(
            flex: 2,
            child: buildHeader(
              'Всего треков',
              ArtistSortColumn.totalTracks,
            ),
          ),

          Expanded(
            flex: 3,
            child: buildHeader(
              'Прогресс',
              ArtistSortColumn.progress,
            ),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // СТРОКА ИСПОЛНИТЕЛЯ
  // ======================================================

  Widget buildArtistRow(ArtistRow artist, int index) {
    return InkWell(
      onDoubleTap: () => openArtistTracks(artist),

      hoverColor: Colors.white10,

      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),

        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: Colors.white12,
            ),
          ),
        ),

        child: Row(
          children: [
            SizedBox(
              width: 60,
              child: Text('${index + 1}'),
            ),

            Expanded(
              flex: 4,
              child: Text(
                artist.name,
                overflow: TextOverflow.ellipsis,
              ),
            ),

            Expanded(
              flex: 2,

              child: Text(
                artist.averageRating?.toStringAsFixed(2) ?? '—',

                textAlign: TextAlign.center,

                style: TextStyle(
                  color: artist.hasRatings
                      ? Colors.greenAccent
                      : Colors.grey,

                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            Expanded(
              flex: 2,

              child: Text(
                '${artist.ratedTracks}',
                textAlign: TextAlign.center,
              ),
            ),

            Expanded(
              flex: 2,

              child: Text(
                '${artist.totalTracks}',
                textAlign: TextAlign.center,
              ),
            ),

            Expanded(
              flex: 3,

              child: Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: artist.progress,

                      minHeight: 6,

                      backgroundColor: Colors.white12,

                      color: artist.isFullyRated
                          ? Colors.greenAccent
                          : Colors.deepPurpleAccent,
                    ),
                  ),

                  const SizedBox(width: 12),

                  SizedBox(
                    width: 65,

                    child: Text(
                      '${artist.progressPercent.toStringAsFixed(1)}%',

                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ======================================================
  // ОСНОВНОЙ ИНТЕРФЕЙС
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ArtistRow>>(
      stream: artistsStream,

      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: SelectableText(
              'Ошибка: ${snapshot.error}',
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        final artists = snapshot.data!;
        final filteredArtists = filter.apply(artists);

        final fullyRated = artists
            .where((artist) => artist.isFullyRated)
            .length;

        return Column(
          children: [
            buildSearchPanel(filteredArtists.length),

            buildTableHeader(),

            Expanded(
              child: filteredArtists.isEmpty
                  ? const Center(
                      child: Text(
                        'Исполнители не найдены',
                        style: TextStyle(fontSize: 20),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,

                      itemCount: filteredArtists.length,
                      itemExtent: 52,

                      itemBuilder: (context, index) {
                        return buildArtistRow(
                          filteredArtists[index],
                          index,
                        );
                      },
                    ),
            ),

            Container(
              width: double.infinity,
              color: Colors.white10,

              padding: const EdgeInsets.all(16),

              child: Text(
                'Всего исполнителей: ${artists.length}'
                '     •     '
                'Полностью оценено: $fullyRated',

                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        );
      },
    );
  }
}