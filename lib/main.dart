import 'package:material_ui/material_ui.dart';
import 'database/app_database.dart';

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
      home: const DatabaseTestScreen(),
    );
  }
}

class DatabaseTestScreen extends StatefulWidget {
  const DatabaseTestScreen({super.key});

  @override
  State<DatabaseTestScreen> createState() =>
      _DatabaseTestScreenState();
}

class _DatabaseTestScreenState extends State<DatabaseTestScreen> {
  final AppDatabase db = AppDatabase();

  Future<void> addTestTrack() async {
    await db.into(db.tracks).insert(
      TracksCompanion.insert(
        title: 'Test Track',
      ),
    );
  }

  Future<void> deleteTestTracks() async {
    await (db.delete(db.tracks)
          ..where((track) => track.title.equals('Test Track')))
        .go();
  }

  @override
  void dispose() {
    db.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Music Rater — Database Test'),
        centerTitle: true,
      ),
      body: Center(
        child: StreamBuilder<List<Track>>(
          stream: db.select(db.tracks).watch(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return SelectableText(
                'Ошибка БД: ${snapshot.error}',
              );
            }

            if (!snapshot.hasData) {
              return const CircularProgressIndicator();
            }

            final tracks = snapshot.data!;

            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: Colors.green,
                  size: 64,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Database connected successfully!',
                  style: TextStyle(fontSize: 24),
                ),
                const SizedBox(height: 16),
                Text(
                  'Количество треков: ${tracks.length}',
                  style: const TextStyle(fontSize: 20),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: addTestTrack,
                  child: const Text('Добавить тестовый трек'),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: deleteTestTracks,
                  child: const Text('Удалить тестовые треки'),
                ),
                const SizedBox(height: 24),
                for (final track in tracks)
                  Text('${track.id}. ${track.title}'),
              ],
            );
          },
        ),
      ),
    );
  }
}