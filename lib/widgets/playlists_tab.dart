import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:drift/drift.dart' show Variable;

import '../database/app_database.dart';
import '../models/playlist_config.dart';
import '../services/playlist_service.dart';
import '../services/rating_service.dart';
import 'create_playlist_dialog.dart';

// ======================================================
// МОДЕЛЬ СТРОКИ ПЛЕЙЛИСТА
// ======================================================

class PlaylistRow {
  final int id;
  final String name;
  final String description;
  final String mode;
  final DateTime createdAt;

  int trackCount = 0;
  int ratedCount = 0;
  double ratingSum = 0;

  PlaylistRow({
    required this.id,
    required this.name,
    required this.description,
    required this.mode,
    required this.createdAt,
  });

  double? get averageRating {
    if (ratedCount == 0) return null;

    return ratingSum / ratedCount;
  }

  String get modeLabel {
    return mode == 'route'
        ? 'Эмоциональный маршрут'
        : 'Классический';
  }
}

// ======================================================
// ВКЛАДКА ПЛЕЙЛИСТОВ
// ======================================================

class PlaylistsTab extends StatefulWidget {
  final AppDatabase db;
  final int userId;

  const PlaylistsTab({
    super.key,
    required this.db,
    required this.userId,
  });

  @override
  State<PlaylistsTab> createState() =>
      _PlaylistsTabState();
}

class _PlaylistsTabState extends State<PlaylistsTab> {
  late final PlaylistService service;

  late final Stream<List<PlaylistRow>> playlistsStream;

  final searchController = TextEditingController();

  String searchQuery = '';

  @override
  void initState() {
    super.initState();

    service = PlaylistService(
      widget.db,
      userId: widget.userId,
    );

    playlistsStream = watchPlaylistRows();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  // ======================================================
  // ПОЛУЧЕНИЕ ПЛЕЙЛИСТОВ И СТАТИСТИКИ
  // ======================================================

  Stream<List<PlaylistRow>> watchPlaylistRows() {
    final db = widget.db;

    return db.customSelect(
      '''
      SELECT
        p.id AS playlist_id,
        p.name AS playlist_name,
        p.description AS description,
        p.mode AS mode,
        p.created_at AS created_at,

        t.id AS track_id,

        r.arrangement AS arrangement,
        r.lyrics AS lyrics,
        r.vocals AS vocals,
        r.atmosphere AS atmosphere,
        r.retrospect AS retrospect,
        r.soul AS soul,
        r.originality AS originality,
        r.replayability AS replayability

      FROM playlists p

      LEFT JOIN playlist_tracks pt
        ON p.id = pt.playlist_id

      LEFT JOIN tracks t
        ON t.id = pt.track_id
        AND t.user_id = p.user_id

      LEFT JOIN ratings r
        ON r.track_id = t.id

      WHERE p.user_id = ?

      ORDER BY
        p.created_at DESC,
        p.id DESC,
        pt.position ASC
      ''',

      variables: [
        Variable.withInt(widget.userId),
      ],

      readsFrom: {
        db.playlists,
        db.playlistTracks,
        db.tracks,
        db.ratings,
      },
    ).watch().map((rows) {
      final result = <int, PlaylistRow>{};

      for (final row in rows) {
        final id = row.read<int>('playlist_id');

        final playlist = result.putIfAbsent(
          id,

          () => PlaylistRow(
            id: id,

            name: row.read<String>('playlist_name'),

            description:
                row.readNullable<String>('description') ?? '',

            mode: row.read<String>('mode'),

            createdAt: row.read<DateTime>('created_at'),
          ),
        );

        final trackId = row.readNullable<int>('track_id');

        if (trackId == null) continue;

        playlist.trackCount++;

        final scores = <String, int?>{
          for (final key in RatingService.criteriaLabels.keys)
            key: row.readNullable<int>(key),
        };

        final rating = RatingService.calculateRating(scores);

        if (rating != null) {
          playlist.ratingSum += rating;
          playlist.ratedCount++;
        }
      }

      return result.values.toList();
    });
  }

  // ======================================================
  // ФОРМАТИРОВАНИЕ ДАТЫ
  // ======================================================

  String formatDate(DateTime date) {
    final local = date.toLocal();

    final day = local.day.toString().padLeft(2, '0');

    final month = local.month.toString().padLeft(2, '0');

    return '$day.$month.${local.year}';
  }

  // ======================================================
  // СОЗДАНИЕ ПЛЕЙЛИСТА
  // ======================================================

  Future<void> createPlaylist() async {
    final created = await showDialog<bool>(
      context: context,

      barrierDismissible: false,

      builder: (context) => CreatePlaylistDialog(
        service: service,
      ),
    );

    if (!mounted || created != true) return;

    setState(() {
      searchQuery = '';
      searchController.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Плейлист успешно создан'),

        duration: Duration(seconds: 2),
      ),
    );
  }

  // ======================================================
  // УДАЛЕНИЕ ПЛЕЙЛИСТА
  // ======================================================

  Future<void> deletePlaylist(PlaylistRow playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,

      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.delete_outline,
          size: 40,
          color: Colors.redAccent,
        ),

        title: const Text('Удалить плейлист?'),

        content: Text(
          'Плейлист «${playlist.name}» будет удалён.\n\n'
          'Композиции из вашей музыкальной коллекции '
          'останутся без изменений.',
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),

            child: const Text('Отмена'),
          ),

          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),

            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),

            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    try {
      await service.deletePlaylist(playlist.id);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Плейлист удалён'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      showError(error.toString());
    }
  }

  // ======================================================
  // ОБРАБОТКА ОШИБОК
  // ======================================================

  Future<void> showError(String message) async {
    await showDialog<void>(
      context: context,

      builder: (context) => AlertDialog(
        title: const Text('Ошибка'),

        content: SelectableText(message),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),

            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // СТРОКА ПАРАМЕТРОВ
  // ======================================================

  Widget buildParameter(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Expanded(
            flex: 2,

            child: Text(
              label,
              style: const TextStyle(
                color: Colors.grey,
              ),
            ),
          ),

          Expanded(
            flex: 3,

            child: Text(
              value,

              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // ПАРАМЕТРЫ ГЕНЕРАЦИИ
  // ======================================================

  Widget buildParameters(PlaylistConfig config) {
    const vocalLabels = {
      VocalFilter.any: 'Любой',
      VocalFilter.male: 'Мужской',
      VocalFilter.female: 'Женский',
      VocalFilter.both: 'Оба голоса',
    };

    const instrumentalLabels = {
      InstrumentalFilter.any: 'Все композиции',
      InstrumentalFilter.exclude: 'Только с вокалом',
      InstrumentalFilter.only: 'Только инструментальные',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        buildParameter(
          'Режим генерации',
          config.isRoute
              ? 'Эмоциональный маршрут'
              : 'Классический',
        ),

        buildParameter(
          'Запрошено композиций',
          '${config.trackCount}',
        ),

        buildParameter(
          'Минимальная оценка',
          config.minRating.toStringAsFixed(1),
        ),

        buildParameter(
          'Жанры',
          config.genres.isEmpty
              ? 'Любые'
              : config.genres.join(', '),
        ),

        buildParameter(
          'Языки',
          config.languages.isEmpty
              ? 'Без ограничений'
              : config.languages.join(', '),
        ),

        buildParameter(
          'Голос',
          vocalLabels[config.vocalFilter]!,
        ),

        buildParameter(
          'Тип композиции',
          instrumentalLabels[config.instrumentalFilter]!,
        ),
      ],
    );
  }

  // ======================================================
  // ОТОБРАЖЕНИЕ ЭМОЦИОНАЛЬНОГО ПРОФИЛЯ
  // ======================================================

  Widget buildMoodProfile(PlaylistConfig config) {
    final mood = config.isRoute
        ? config.startMood
        : config.targetMood;

    if (mood.isEmpty) {
      return const Text(
        'Без ограничений по настроению',

        style: TextStyle(color: Colors.grey),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            const Expanded(
              flex: 3,

              child: Text(
                'Характеристика',

                style: TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            Expanded(
              child: Text(
                config.isRoute ? 'Начало' : 'Значение',

                textAlign: TextAlign.center,

                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            if (config.isRoute) ...[
              const SizedBox(width: 40),

              const Expanded(
                child: Text(
                  'Конец',

                  textAlign: TextAlign.center,

                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),

        const SizedBox(height: 10),

        ...mood.entries.map((entry) {
          final label =
              RatingService.moodLabels[entry.key] ??
              entry.key;

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),

            child: Row(
              children: [
                Expanded(
                  flex: 3,

                  child: Text(label),
                ),

                Expanded(
                  child: Text(
                    entry.value.toStringAsFixed(0),

                    textAlign: TextAlign.center,

                    style: const TextStyle(
                      color: Colors.greenAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),

                if (config.isRoute) ...[
                  const SizedBox(
                    width: 40,

                    child: Icon(
                      Icons.arrow_forward,
                      size: 18,
                      color: Colors.grey,
                    ),
                  ),

                  Expanded(
                    child: Text(
                      config.endMood[entry.key]!
                          .toStringAsFixed(0),

                      textAlign: TextAlign.center,

                      style: const TextStyle(
                        color: Colors.greenAccent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }

  // ======================================================
  // ПРОСМОТР СОХРАНЁННОГО ПЛЕЙЛИСТА
  // ======================================================

  Future<void> openPlaylist(PlaylistRow row) async {
    try {
      final playlist = await service.getPlaylist(row.id);

      if (playlist == null) {
        throw StateError('Плейлист не найден.');
      }

      final config = service.getPlaylistConfig(playlist);

      final tracks = await service.getPlaylistTracks(
        playlist.id,
      );

      if (!mounted) return;

      await showDialog<void>(
        context: context,

        builder: (dialogContext) => AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.queue_music,
                color: Colors.greenAccent,
                size: 30,
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Text(playlist.name),
              ),
            ],
          ),

          content: SizedBox(
            width: 750,

            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,

                crossAxisAlignment:
                    CrossAxisAlignment.start,

                children: [
                  if (config.description.isNotEmpty) ...[
                    Text(
                      config.description,

                      style: const TextStyle(
                        fontSize: 16,
                        color: Colors.grey,
                      ),
                    ),

                    const SizedBox(height: 16),
                  ],

                  buildParameter(
                    'Дата создания',
                    formatDate(playlist.createdAt),
                  ),

                  buildParameter(
                    'Количество композиций',
                    '${tracks.length}',
                  ),

                  buildParameter(
                    'Средняя оценка',
                    row.averageRating?.toStringAsFixed(2)
                        ?? '—',
                  ),

                  const Divider(height: 32),

                  const Text(
                    'Параметры генерации',

                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 12),

                  buildParameters(config),

                  const Divider(height: 32),

                  Text(
                    config.isRoute
                        ? 'Эмоциональный маршрут'
                        : 'Эмоциональный профиль',

                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 16),

                  buildMoodProfile(config),

                  const Divider(height: 32),

                  const Text(
                    'Последовательность композиций',

                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (tracks.isEmpty)
                    const Text(
                      'В плейлисте не осталось композиций.',
                    ),

                  ...tracks.asMap().entries.map((entry) {
                    final index = entry.key;
                    final track = entry.value;

                    return ListTile(
                      leading: SizedBox(
                        width: 40,

                        child: Text('${index + 1}'),
                      ),

                      title: Text(track.title),

                      subtitle: Text(track.artist),

                      trailing: Text(
                        track.rating.toStringAsFixed(2),

                        style: const TextStyle(
                          color: Colors.greenAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

          actions: [
            OutlinedButton.icon(
              onPressed: tracks.isEmpty
                  ? null
                  : () async {
                      try {
                        final text =
                            service.generateTrackListText(
                          tracks,
                        );

                        await Clipboard.setData(
                          ClipboardData(text: text),
                        );

                        if (!dialogContext.mounted) return;

                        ScaffoldMessenger.of(dialogContext)
                            .showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Список композиций скопирован',
                            ),
                          ),
                        );
                      } catch (error) {
                        if (!mounted) return;

                        showError(
                          'Не удалось скопировать список: '
                          '$error',
                        );
                      }
                    },

              icon: const Icon(Icons.copy),

              label: const Text('Скопировать список'),
            ),

            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext),

              child: const Text('Закрыть'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;

      showError(error.toString());
    }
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
                hintText: 'Поиск по названию или описанию',

                prefixIcon: const Icon(Icons.search),

                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close),

                        onPressed: () {
                          setState(() {
                            searchController.clear();
                            searchQuery = '';
                          });
                        },
                      )
                    : null,

                border: const OutlineInputBorder(),

                isDense: true,
              ),

              onChanged: (value) {
                setState(() {
                  searchQuery = value;
                });
              },
            ),
          ),

          if (searchQuery.trim().isNotEmpty) ...[
            const SizedBox(width: 16),

            Text('Найдено: $resultCount'),
          ],

          const SizedBox(width: 16),

          ElevatedButton.icon(
            onPressed: createPlaylist,

            icon: const Icon(Icons.add),

            label: const Text('Создать плейлист'),

            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.greenAccent,
              foregroundColor: Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // ЗАГОЛОВКИ ТАБЛИЦЫ
  // ======================================================

  Widget buildHeader() {
    return Container(
      color: Colors.white10,

      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),

      child: const DefaultTextStyle(
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),

        child: Row(
          children: [
            SizedBox(
              width: 50,
              child: Text('№'),
            ),

            Expanded(
              flex: 4,
              child: Text('Название'),
            ),

            Expanded(
              flex: 3,
              child: Text('Режим'),
            ),

            Expanded(
              flex: 2,
              child: Text(
                'Треков',
                textAlign: TextAlign.center,
              ),
            ),

            Expanded(
              flex: 2,
              child: Text(
                'Оценка',
                textAlign: TextAlign.center,
              ),
            ),

            Expanded(
              flex: 2,
              child: Text(
                'Дата',
                textAlign: TextAlign.center,
              ),
            ),

            SizedBox(width: 48),
          ],
        ),
      ),
    );
  }

  // ======================================================
  // СТРОКА ПЛЕЙЛИСТА
  // ======================================================

  Widget buildPlaylistRow(
    PlaylistRow playlist,
    int index,
  ) {
    return InkWell(
      hoverColor: Colors.white10,

      onDoubleTap: () => openPlaylist(playlist),

      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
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
              width: 50,
              child: Text('${index + 1}'),
            ),

            Expanded(
              flex: 4,

              child: Column(
                mainAxisAlignment:
                    MainAxisAlignment.center,

                crossAxisAlignment:
                    CrossAxisAlignment.start,

                children: [
                  Text(
                    playlist.name,

                    overflow: TextOverflow.ellipsis,

                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  if (playlist.description.isNotEmpty)
                    Text(
                      playlist.description,

                      maxLines: 1,

                      overflow: TextOverflow.ellipsis,

                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                      ),
                    ),
                ],
              ),
            ),

            Expanded(
              flex: 3,

              child: Text(
                playlist.modeLabel,

                overflow: TextOverflow.ellipsis,

                style: TextStyle(
                  color: playlist.mode == 'route'
                      ? Colors.deepPurpleAccent.shade100
                      : Colors.greenAccent,
                ),
              ),
            ),

            Expanded(
              flex: 2,

              child: Text(
                '${playlist.trackCount}',

                textAlign: TextAlign.center,
              ),
            ),

            Expanded(
              flex: 2,

              child: Text(
                playlist.averageRating
                        ?.toStringAsFixed(2) ??
                    '—',

                textAlign: TextAlign.center,

                style: const TextStyle(
                  color: Colors.greenAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            Expanded(
              flex: 2,

              child: Text(
                formatDate(playlist.createdAt),

                textAlign: TextAlign.center,
              ),
            ),

            SizedBox(
              width: 48,

              child: PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'open') {
                    openPlaylist(playlist);
                  }

                  if (action == 'delete') {
                    deletePlaylist(playlist);
                  }
                },

                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'open',
                    child: Text('Открыть'),
                  ),

                  PopupMenuItem(
                    value: 'delete',

                    child: Text(
                      'Удалить',

                      style: TextStyle(
                        color: Colors.redAccent,
                      ),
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
    return StreamBuilder<List<PlaylistRow>>(
      stream: playlistsStream,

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

        final playlists = snapshot.data!;

        final query = searchQuery.trim().toLowerCase();

        final filtered = playlists.where((playlist) {
          return playlist.name
                  .toLowerCase()
                  .contains(query) ||
              playlist.description
                  .toLowerCase()
                  .contains(query);
        }).toList();

        return Column(
          children: [
            buildSearchPanel(filtered.length),

            if (playlists.isNotEmpty)
              buildHeader(),

            Expanded(
              child: playlists.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment:
                            MainAxisAlignment.center,

                        children: [
                          Icon(
                            Icons.queue_music,
                            size: 80,
                            color: Colors.grey,
                          ),

                          SizedBox(height: 16),

                          Text(
                            'У вас пока нет плейлистов',

                            style: TextStyle(
                              fontSize: 22,
                            ),
                          ),

                          SizedBox(height: 8),

                          Text(
                            'Создайте свою первую '
                            'персональную подборку',

                            style: TextStyle(
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    )
                  : filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'Плейлисты не найдены',
                          ),
                        )
                      : ListView.builder(
                          itemCount: filtered.length,

                          itemExtent: 68,

                          itemBuilder: (context, index) {
                            return buildPlaylistRow(
                              filtered[index],
                              index,
                            );
                          },
                        ),
            ),

            Container(
              color: Colors.white10,

              width: double.infinity,

              padding: const EdgeInsets.all(16),

              child: Text(
                'Всего плейлистов: ${playlists.length}',

                style: const TextStyle(
                  fontSize: 16,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}