import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'database/app_database.dart';
import 'services/music_import_service.dart';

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
  // ПОЛУЧЕНИЕ КОЛЛЕКЦИИ ИЗ БАЗЫ ДАННЫХ
  // ======================================================

  Stream<List<TrackRow>> watchTracks() {
    return db.customSelect(
      '''
      SELECT
        t.id AS track_id,
        t.title AS track_title,
        a.name AS artist_name
      FROM tracks t
      LEFT JOIN track_artists ta ON t.id = ta.track_id
      LEFT JOIN artists a ON ta.artist_id = a.id
      ORDER BY t.id ASC, ta.position ASC
      ''',
      readsFrom: {
        db.tracks,
        db.artists,
        db.trackArtists,
      },
    ).watch().map((rows) {
      final result = <int, TrackRow>{};

      for (final row in rows) {
        final id = row.read<int>('track_id');
        final title = row.read<String>('track_title');
        final artist = row.readNullable<String>('artist_name');

        final track = result.putIfAbsent(
          id,
          () => TrackRow(
            id: id,
            title: title,
            artists: [],
          ),
        );

        if (artist != null) {
          track.artists.add(artist);
        }
      }

      return result.values.toList();
    });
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
  // ИНТЕРФЕЙС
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

                return Column(
                  children: [
                    // Заголовки таблицы
                    Container(
                      color: Colors.white10,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      child: const Row(
                        children: [
                          SizedBox(
                            width: 65,
                            child: Text(
                              '№',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Исполнитель',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'Название',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Список композиций
                    Expanded(
                      child: ListView.builder(
                        itemCount: tracks.length,
                        itemExtent: 48,
                        itemBuilder: (context, index) {
                          final track = tracks[index];

                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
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
                                  width: 65,
                                  child: Text('${index + 1}'),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    track.artists.join(', '),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    track.title,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),

                    // Нижняя панель
                    Container(
                      width: double.infinity,
                      color: Colors.white10,
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Всего треков: ${tracks.length}',
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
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
  final List<String> artists;

  TrackRow({
    required this.id,
    required this.title,
    required this.artists,
  });
}