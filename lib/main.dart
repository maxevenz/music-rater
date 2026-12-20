import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'database/app_database.dart';
import 'services/music_import_service.dart';
import 'services/rating_service.dart';
import 'widgets/track_rating_dialog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MusicRaterApp());
}

class MusicRaterApp extends StatelessWidget {
  const MusicRaterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Music Rater',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const HomeScreen(),
    );
  }
}

// ======================================================
// ГЛАВНЫЙ ЭКРАН
// ======================================================

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final AppDatabase db = AppDatabase();

  late final MusicImportService importService;
  late final Stream<List<TrackRow>> tracksStream;

  bool isImporting = false;

  @override
  void initState() {
    super.initState();

    importService = MusicImportService(db);
    tracksStream = watchTracks();
  }

  @override
  void dispose() {
    db.close();
    super.dispose();
  }

  // ======================================================
  // ПОЛУЧЕНИЕ ДАННЫХ ИЗ БАЗЫ
  // ======================================================

  Stream<List<TrackRow>> watchTracks() {
    return db.customSelect(
      '''
      SELECT
        t.id AS track_id,
        t.title AS track_title,
        t.language AS language,
        t.is_instrumental AS is_instrumental,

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
            FROM track_artists ta
            INNER JOIN artists a
              ON a.id = ta.artist_id
            WHERE ta.track_id = t.id
            ORDER BY ta.position
          )
        ) AS artists,

        (
          SELECT GROUP_CONCAT(name, ', ')
          FROM (
            SELECT g.name AS name
            FROM track_genres tg
            INNER JOIN genres g
              ON g.id = tg.genre_id
            WHERE tg.track_id = t.id
            ORDER BY g.name
          )
        ) AS genres

      FROM tracks t

      LEFT JOIN ratings r
        ON r.track_id = t.id

      ORDER BY t.id ASC
      ''',
      readsFrom: {
        db.tracks,
        db.artists,
        db.trackArtists,
        db.ratings,
        db.genres,
        db.trackGenres,
      },
    ).watch().map((rows) {
      return rows.map((row) {
        final scores = <String, int?>{
          'arrangement': row.readNullable<int>('arrangement'),
          'lyrics': row.readNullable<int>('lyrics'),
          'vocals': row.readNullable<int>('vocals'),
          'atmosphere': row.readNullable<int>('atmosphere'),
          'retrospect': row.readNullable<int>('retrospect'),
          'soul': row.readNullable<int>('soul'),
          'originality': row.readNullable<int>('originality'),
          'replayability': row.readNullable<int>('replayability'),
        };

        final rating = RatingService.calculateRating(scores);

        final isInstrumental =
            row.read<int>('is_instrumental') == 1;

        return TrackRow(
          id: row.read<int>('track_id'),
          title: row.read<String>('track_title'),
          artist: row.readNullable<String>('artists') ?? '',
          rating: rating,
          language: isInstrumental
              ? 'INSTRUMENTAL'
              : row.readNullable<String>('language') ?? '',
          genres: row.readNullable<String>('genres') ?? '',
        );
      }).toList();
    });
  }

  // ======================================================
  // ОТКРЫТИЕ ДИАЛОГА ОЦЕНИВАНИЯ
  // ======================================================

  Future<void> openRatingDialog(TrackRow track) async {
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => TrackRatingDialog(
        db: db,
        trackId: track.id,
        title: track.title,
        artist: track.artist,
      ),
    );
  }

  // ======================================================
  // ИМПОРТ JSON
  // ======================================================

  Future<void> importJson() async {
    if (isImporting) return;

    setState(() {
      isImporting = true;
    });

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (file == null) return;

      final bytes = await file.readAsBytes();
      final content = utf8.decode(bytes);

      final result = await importService.importJson(content);

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Импорт завершён'),
          content: Text(
            'Обработано: ${result.total}\n'
            'Добавлено: ${result.added}\n'
            'Дополнено: ${result.updated}\n'
            'Пропущено: ${result.skipped}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('ОК'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Ошибка импорта'),
          content: SelectableText(error.toString()),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Закрыть'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isImporting = false;
        });
      }
    }
  }

  // ======================================================
  // ЗАГОЛОВКИ ТАБЛИЦЫ
  // ======================================================

  Widget buildTableHeader() {
    const headerStyle = TextStyle(
      fontWeight: FontWeight.bold,
    );

    return Container(
      color: Colors.white10,
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      child: const Row(
        children: [
          SizedBox(
            width: 60,
            child: Text('№', style: headerStyle),
          ),

          Expanded(
            flex: 3,
            child: Text(
              'Исполнитель',
              style: headerStyle,
            ),
          ),

          Expanded(
            flex: 4,
            child: Text(
              'Название',
              style: headerStyle,
            ),
          ),

          SizedBox(
            width: 85,
            child: Text(
              'Оценка',
              style: headerStyle,
              textAlign: TextAlign.center,
            ),
          ),

          SizedBox(
            width: 125,
            child: Text(
              'Язык',
              style: headerStyle,
              textAlign: TextAlign.center,
            ),
          ),

          Expanded(
            flex: 3,
            child: Text(
              'Жанры',
              style: headerStyle,
            ),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // ОТДЕЛЬНАЯ СТРОКА ТАБЛИЦЫ
  // ======================================================

  Widget buildTrackRow(TrackRow track, int index) {
    return InkWell(
      onDoubleTap: () => openRatingDialog(track),
      hoverColor: Colors.white10,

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
            // Порядковый номер

            SizedBox(
              width: 60,
              child: Text('${index + 1}'),
            ),

            // Исполнитель

            Expanded(
              flex: 3,
              child: Tooltip(
                message: track.artist,
                child: Text(
                  track.artist,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),

            // Название композиции

            Expanded(
              flex: 4,
              child: Tooltip(
                message: track.title,
                child: Text(
                  track.title,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),

            // Итоговая оценка

            SizedBox(
              width: 85,
              child: Text(
                track.rating?.toStringAsFixed(2) ?? '—',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: track.rating != null
                      ? Colors.greenAccent
                      : Colors.grey,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            // Язык

            SizedBox(
              width: 125,
              child: Text(
                track.language,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
            ),

            // Жанры

            Expanded(
              flex: 3,
              child: Tooltip(
                message: track.genres,
                child: Text(
                  track.genres,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ======================================================
  // СТАТИСТИКА ОЦЕНИВАНИЯ
  // ======================================================

  Widget buildStatistics(List<TrackRow> tracks) {
    final total = tracks.length;

    final rated = tracks
        .where((track) => track.rating != null)
        .length;

    final progress = total == 0 ? 0.0 : rated / total;

    final percent = (progress * 100).toStringAsFixed(2);

    return Container(
      width: double.infinity,
      color: Colors.white10,

      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Оценено $rated треков из $total ($percent%)',
            style: const TextStyle(
              fontSize: 16,
            ),
          ),

          const SizedBox(height: 10),

          LinearProgressIndicator(
            value: progress,
            minHeight: 5,
            color: Colors.greenAccent,
            backgroundColor: Colors.white12,
          ),
        ],
      ),
    );
  }

  // ======================================================
  // ПУСТАЯ КОЛЛЕКЦИЯ
  // ======================================================

  Widget buildEmptyCollection() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.library_music_outlined,
            size: 72,
            color: Colors.grey,
          ),

          SizedBox(height: 16),

          Text(
            'Музыкальная коллекция пуста',
            style: TextStyle(fontSize: 22),
          ),

          SizedBox(height: 8),

          Text(
            'Импортируйте JSON-файл из VK Музыки',
            style: TextStyle(color: Colors.grey),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Music Rater'),

        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: ElevatedButton.icon(
              onPressed: isImporting ? null : importJson,
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Импорт JSON из VK'),
            ),
          ),
        ],
      ),

      body: Column(
        children: [
          if (isImporting)
            const LinearProgressIndicator(),

          Expanded(
            child: StreamBuilder<List<TrackRow>>(
              stream: tracksStream,

              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: SelectableText(
                      'Ошибка базы данных: ${snapshot.error}',
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final tracks = snapshot.data!;

                if (tracks.isEmpty) {
                  return buildEmptyCollection();
                }

                return Column(
                  children: [
                    buildTableHeader(),

                    Expanded(
                      child: ListView.builder(
                        itemCount: tracks.length,
                        itemExtent: 48,

                        itemBuilder: (context, index) {
                          return buildTrackRow(
                            tracks[index],
                            index,
                          );
                        },
                      ),
                    ),

                    buildStatistics(tracks),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ======================================================
// МОДЕЛЬ СТРОКИ ТАБЛИЦЫ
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
}