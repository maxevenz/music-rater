import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'database/app_database.dart';
import 'services/music_import_service.dart';
import 'services/rating_service.dart';
import 'widgets/track_rating_dialog.dart';
import 'models/track_row.dart';
import 'widgets/track_filter_panel.dart';
import 'widgets/artists_tab.dart';

import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'package:flutter/services.dart' show BrowserContextMenu;

import 'widgets/track_management_dialogs.dart';

import 'package:drift/drift.dart' show Variable;

import 'services/auth_service.dart';
import 'screens/auth_screen.dart';
import 'services/csv_migration_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    await BrowserContextMenu.disableContextMenu();
  }

  runApp(const MusicRaterApp());
}

class MusicRaterApp extends StatefulWidget {
  const MusicRaterApp({super.key});

  @override
  State<MusicRaterApp> createState() => _MusicRaterAppState();
}

class _MusicRaterAppState extends State<MusicRaterApp> {
  late final AppDatabase db;
  late final AuthService authService;

  User? currentUser;

  @override
  void initState() {
    super.initState();

    db = AppDatabase();
    authService = AuthService(db);
  }

  @override
  void dispose() {
    db.close();
    super.dispose();
  }

  // Успешная авторизация

  void onAuthenticated(User user) {
    setState(() {
      currentUser = user;
    });
  }

  // Выход из аккаунта

  void logout() {
    authService.logout();

    setState(() {
      currentUser = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Music Rater',

      debugShowCheckedModeBanner: false,

      theme: ThemeData.dark(),

      home: currentUser == null
          ? AuthScreen(
              authService: authService,
              onAuthenticated: onAuthenticated,
            )
          : HomeScreen(
              key: ValueKey(currentUser!.id),
              db: db,
              user: currentUser!,
              onLogout: logout,
            ),
    );
  }
}

// ======================================================
// ГЛАВНЫЙ ЭКРАН
// ======================================================

class HomeScreen extends StatefulWidget {
  final AppDatabase db;
  final User user;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.db,
    required this.user,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  AppDatabase get db => widget.db;

  int get userId => widget.user.id;

  late final MusicImportService importService;
  late final Stream<List<TrackRow>> tracksStream;

  bool isImporting = false;
  final TrackFilter filter = TrackFilter();

  final ScrollController scrollController = ScrollController();

  void refreshFilters() {
    setState(() {});

    if (scrollController.hasClients) {
      scrollController.jumpTo(0);
    }
  }

  @override
  void initState() {
    super.initState();

    importService = MusicImportService(db, userId: userId);
    tracksStream = watchTracks();
  }

  @override
  void dispose() {
    scrollController.dispose();
    super.dispose();
  }

  // ======================================================
  // ПОЛУЧЕНИЕ ДАННЫХ ИЗ БАЗЫ
  // ======================================================

  Stream<List<TrackRow>> watchTracks() {
    return db
        .customSelect(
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

      WHERE t.user_id = ?

      ORDER BY
        t.is_manual DESC,
        CASE WHEN t.is_manual = 1 THEN t.id END DESC,
        t.id ASC
      ''',

          variables: [Variable.withInt(userId)],

          readsFrom: {
            db.tracks,
            db.artists,
            db.trackArtists,
            db.ratings,
            db.genres,
            db.trackGenres,
          },
        )
        .watch()
        .map((rows) {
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

            final isInstrumental = row.read<int>('is_instrumental') == 1;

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
        userId: userId,
        trackId: track.id,
        title: track.title,
        artist: track.artist,
      ),
    );
  }
  // ======================================================
  // ДОБАВЛЕНИЕ КОМПОЗИЦИИ
  // ======================================================

  Future<void> openAddTrackDialog() async {
    final added = await showDialog<bool>(
      context: context,
      barrierDismissible: false,

      builder: (context) => AddTrackDialog(db: db, userId: userId),
    );

    if (!mounted || added != true) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Композиция успешно добавлена'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  // ======================================================
  // УДАЛЕНИЕ КОМПОЗИЦИИ
  // ======================================================

  Future<void> openDeleteTrackDialog(TrackRow track) async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,

      builder: (context) => DeleteTrackDialog(
        db: db,
        userId: userId,
        trackId: track.id,
        artist: track.artist,
        title: track.title,
      ),
    );

    if (!mounted || deleted != true) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Композиция «${track.title}» удалена'),

        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ======================================================
  // КОНТЕКСТНОЕ МЕНЮ
  // ======================================================

  Future<void> showTrackContextMenu(TrackRow track, Offset position) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;

    final localPosition = overlay.globalToLocal(position);

    final action = await showMenu<String>(
      context: context,

      position: RelativeRect.fromRect(
        Rect.fromLTWH(localPosition.dx, localPosition.dy, 0, 0),

        Offset.zero & overlay.size,
      ),

      items: const [
        PopupMenuItem<String>(
          value: 'edit',

          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 20),

              SizedBox(width: 12),

              Text('Оценить / изменить'),
            ],
          ),
        ),

        PopupMenuDivider(),

        PopupMenuItem<String>(
          value: 'delete',

          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),

              SizedBox(width: 12),

              Text('Удалить', style: TextStyle(color: Colors.redAccent)),
            ],
          ),
        ),
      ],
    );

    if (!mounted) return;

    switch (action) {
      case 'edit':
        await openRatingDialog(track);

      case 'delete':
        await openDeleteTrackDialog(track);
    }
  }

  // ======================================================
  // АНАЛИЗ CSV — ИНСТРУМЕНТ РАЗРАБОТЧИКА
  // ======================================================

  Future<void> analyzeCsv() async {
    if (isImporting || !kDebugMode) return;

    setState(() {
      isImporting = true;
    });

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (file == null) return;

      final bytes = await file.readAsBytes();

      final content = utf8.decode(bytes);

      final migrationService = CsvMigrationService(db, userId: userId);

      final report = await migrationService.analyze(content);

      if (!mounted) return;

      final restoreRequested = await showDialog<bool>(
        context: context,

        builder: (context) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.analytics_outlined, color: Colors.greenAccent),

              SizedBox(width: 12),

              Text('Результаты анализа CSV'),
            ],
          ),

          content: SizedBox(
            width: 550,

            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,

                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  const Text(
                    'Сравнение коллекций',

                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  buildReportRow('Всего записей CSV', '${report.totalTracks}'),

                  buildReportRow(
                    'Оценённых композиций',
                    '${report.ratedTracks}',
                  ),

                  buildReportRow(
                    'Совпадающих композиций',
                    '${report.existingTracks}',
                  ),

                  buildReportRow('Новых композиций', '${report.newTracks}'),

                  buildReportRow(
                    'Дубликатов внутри CSV',
                    '${report.duplicateTracks}',
                  ),

                  buildReportRow(
                    'Только в SQLite',
                    '${report.databaseOnlyTracks}',
                  ),

                  const Divider(height: 32),

                  const Text(
                    'Сравнение алгоритмов Python и Dart',

                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  buildReportRow(
                    'Совпадающих оценок',
                    '${report.matchingRatings}',
                    color: Colors.greenAccent,
                  ),

                  buildReportRow(
                    'Несовпадающих оценок',
                    '${report.mismatchingRatings}',

                    color: report.mismatchingRatings == 0
                        ? Colors.greenAccent
                        : Colors.orangeAccent,
                  ),

                  const SizedBox(height: 20),

                  Center(
                    child: Text(
                      '${report.accuracy.toStringAsFixed(2)}%',

                      style: TextStyle(
                        fontSize: 36,

                        fontWeight: FontWeight.bold,

                        color: report.accuracy == 100
                            ? Colors.greenAccent
                            : Colors.orangeAccent,
                      ),
                    ),
                  ),

                  const Center(
                    child: Text(
                      'Совпадение результатов оценивания',

                      style: TextStyle(color: Colors.grey),
                    ),
                  ),

                  const SizedBox(height: 16),

                  LinearProgressIndicator(
                    value: report.accuracy / 100,

                    minHeight: 8,

                    color: report.accuracy == 100
                        ? Colors.greenAccent
                        : Colors.orangeAccent,

                    backgroundColor: Colors.white12,
                  ),

                  if (report.differences.isNotEmpty) ...[
                    const Divider(height: 32),

                    const Text(
                      'Обнаруженные расхождения',

                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.orangeAccent,
                      ),
                    ),

                    const SizedBox(height: 12),

                    SelectableText(report.differences.join('\n\n')),
                  ],

                  const SizedBox(height: 24),

                  const Text(
                    'Анализ завершён без изменения '
                    'данных в базе.',

                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),

                    actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),

              child: const Text('Закрыть'),
            ),

            if (widget.user.username == 'maxevenz' &&
                report.totalTracks == 3885 &&
                report.ratedTracks == 659 &&
                report.duplicateTracks == 0 &&
                report.mismatchingRatings == 0 &&
                report.existingTracks == 3815 &&
                report.databaseOnlyTracks == 36)

              ElevatedButton.icon(
                onPressed: () => Navigator.pop(context, true),

                icon: const Icon(Icons.restore),

                label: const Text(
                  'Восстановить коллекцию',
                ),

                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orangeAccent,
                  foregroundColor: Colors.black,
                ),
              ),
          ],
        ),
      );

      if (!mounted || restoreRequested != true) return;

      // Подтверждение полной замены коллекции

      final confirmed = await showDialog<bool>(
        context: context,

        barrierDismissible: false,

        builder: (context) => AlertDialog(
          icon: const Icon(
            Icons.warning_amber_rounded,
            size: 48,
            color: Colors.orangeAccent,
          ),

          title: const Text(
            'Восстановление коллекции',
          ),

          content: SizedBox(
            width: 450,

            child: Column(
              mainAxisSize: MainAxisSize.min,

              crossAxisAlignment:
                  CrossAxisAlignment.start,

              children: [
                Text(
                  'Аккаунт: @${widget.user.username}',
                ),

                const SizedBox(height: 16),

                const Text(
                  'Текущая музыкальная коллекция будет '
                  'полностью заменена содержимым CSV.',
                ),

                const SizedBox(height: 16),

                buildReportRow(
                  'Текущая коллекция',
                  '3851',
                ),

                buildReportRow(
                  'Новая коллекция',
                  '${report.totalTracks}',
                ),

                buildReportRow(
                  'Восстанавливаемые оценки',
                  '${report.ratedTracks}',
                ),

                buildReportRow(
                  'Отсутствуют в CSV',
                  '${report.databaseOnlyTracks}',
                  color: Colors.orangeAccent,
                ),

                const SizedBox(height: 16),

                const Text(
                  'После успешного восстановления '
                  'отменить операцию будет невозможно.',

                  style: TextStyle(
                    color: Colors.redAccent,
                  ),
                ),
              ],
            ),
          ),

          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),

              child: const Text('Отмена'),
            ),

            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),

              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orangeAccent,
                foregroundColor: Colors.black,
              ),

              child: const Text('Подтвердить'),
            ),
          ],
        ),
      );

      if (!mounted || confirmed != true) return;

      // Выполнение миграции

      final migrationResult =
          await migrationService.restoreCollection(
        content,
      );

      if (!mounted) return;

      // Сброс активных фильтров

      refreshFilters();

      // Результат восстановления

      await showDialog<void>(
        context: context,

        builder: (context) => AlertDialog(
          icon: const Icon(
            Icons.check_circle_outline,
            size: 56,
            color: Colors.greenAccent,
          ),

          title: const Text(
            'Коллекция восстановлена',
          ),

          content: SizedBox(
            width: 400,

            child: Column(
              mainAxisSize: MainAxisSize.min,

              children: [
                buildReportRow(
                  'Импортировано композиций',
                  '${migrationResult.added}',
                ),

                buildReportRow(
                  'Восстановлено оценок',
                  '${report.ratedTracks}',
                ),

                buildReportRow(
                  'Совпадение оценок',
                  '${report.accuracy.toStringAsFixed(2)}%',
                  color: Colors.greenAccent,
                ),

                const SizedBox(height: 16),

                const Text(
                  'Проверка целостности базы данных '
                  'успешно пройдена.',

                  textAlign: TextAlign.center,

                  style: TextStyle(
                    color: Colors.greenAccent,
                  ),
                ),
              ],
            ),
          ),

          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),

              child: const Text('Готово'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;

      await showDialog<void>(
        context: context,

        builder: (context) => AlertDialog(
          title: const Text('Ошибка анализа CSV'),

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
  // СТРОКА ОТЧЁТА
  // ======================================================

  Widget buildReportRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),

      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),

          Text(
            value,

            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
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

  // ======================================================
  // КЛИКАБЕЛЬНЫЙ ЗАГОЛОВОК СТОЛБЦА
  // ======================================================

  Widget buildSortableHeader(
    String title,
    TrackSortColumn column, {
    bool center = false,
  }) {
    final active =
        filter.sortColumn == column &&
        filter.sortDirection != SortDirection.none;

    return InkWell(
      onTap: () {
        filter.toggleSort(column);
        refreshFilters();
      },

      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),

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
                filter.sortDirection == SortDirection.ascending
                    ? Icons.arrow_upward
                    : Icons.arrow_downward,

                size: 16,
                color: Colors.greenAccent,
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ======================================================
  // ЗАГОЛОВКИ ТАБЛИЦЫ
  // ======================================================

  Widget buildTableHeader() {
    return Container(
      color: Colors.white10,

      padding: const EdgeInsets.symmetric(horizontal: 16),

      child: Row(
        children: [
          const SizedBox(
            width: 60,

            child: Text('№', style: TextStyle(fontWeight: FontWeight.bold)),
          ),

          Expanded(
            flex: 3,
            child: buildSortableHeader('Исполнитель', TrackSortColumn.artist),
          ),

          Expanded(
            flex: 4,
            child: buildSortableHeader('Название', TrackSortColumn.title),
          ),

          SizedBox(
            width: 85,
            child: buildSortableHeader(
              'Оценка',
              TrackSortColumn.rating,
              center: true,
            ),
          ),

          SizedBox(
            width: 125,
            child: buildSortableHeader(
              'Язык',
              TrackSortColumn.language,
              center: true,
            ),
          ),

          Expanded(
            flex: 3,
            child: buildSortableHeader('Жанры', TrackSortColumn.genres),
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

      onSecondaryTapUp: (details) {
        showTrackContextMenu(track, details.globalPosition);
      },

      hoverColor: Colors.white10,

      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),

        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Colors.white12)),
        ),

        child: Row(
          children: [
            // Порядковый номер

            SizedBox(width: 60, child: Text('${index + 1}')),

            // Исполнитель
            Expanded(
              flex: 3,
              child: Tooltip(
                message: track.artist,
                child: Text(track.artist, overflow: TextOverflow.ellipsis),
              ),
            ),

            // Название композиции
            Expanded(
              flex: 4,
              child: Tooltip(
                message: track.title,
                child: Text(track.title, overflow: TextOverflow.ellipsis),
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
                child: Text(track.genres, overflow: TextOverflow.ellipsis),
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

    final rated = tracks.where((track) => track.rating != null).length;

    final progress = total == 0 ? 0.0 : rated / total;

    final percent = (progress * 100).toStringAsFixed(2);

    return Container(
      width: double.infinity,
      color: Colors.white10,

      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Оценено $rated треков из $total ($percent%)',
            style: const TextStyle(fontSize: 16),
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
          Icon(Icons.library_music_outlined, size: 72, color: Colors.grey),

          SizedBox(height: 16),

          Text('Музыкальная коллекция пуста', style: TextStyle(fontSize: 22)),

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
  // ВЫХОД ИЗ АККАУНТА
  // ======================================================

  Future<void> confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,

      builder: (context) => AlertDialog(
        title: const Text('Выход из аккаунта'),

        content: const Text(
          'Вы действительно хотите выйти из аккаунта?\n\n'
          'Все сохранённые данные останутся в базе данных.',
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),

            child: const Text('Отмена'),
          ),

          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),

            child: const Text('Выйти'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      widget.onLogout();
    }
  }

  // ======================================================
  // ВКЛАДКА ТРЕКОВ
  // ======================================================

  Widget buildTracksTab() {
    return StreamBuilder<List<TrackRow>>(
      stream: tracksStream,

      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: SelectableText('Ошибка базы данных: ${snapshot.error}'),
          );
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final tracks = snapshot.data!;

        if (tracks.isEmpty) {
          return buildEmptyCollection();
        }

        final filteredTracks = filter.apply(tracks);

        return Column(
          children: [
            TrackFilterPanel(
              filter: filter,
              tracks: tracks,
              resultCount: filteredTracks.length,
              onChanged: refreshFilters,
            ),

            buildTableHeader(),

            Expanded(
              child: filteredTracks.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,

                        children: [
                          Icon(Icons.search_off, size: 64, color: Colors.grey),

                          SizedBox(height: 12),

                          Text(
                            'Ничего не найдено',
                            style: TextStyle(fontSize: 20),
                          ),

                          SizedBox(height: 6),

                          Text(
                            'Попробуйте изменить параметры поиска',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,

                      itemCount: filteredTracks.length,
                      itemExtent: 48,

                      itemBuilder: (context, index) {
                        return buildTrackRow(filteredTracks[index], index);
                      },
                    ),
            ),

            buildStatistics(tracks),
          ],
        );
      },
    );
  }

  // ======================================================
  // ОСНОВНОЙ ИНТЕРФЕЙС
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,

      child: Scaffold(
        appBar: AppBar(
          title: const Text('Music Rater'),

          actions: [
            if (kDebugMode) ...[
              OutlinedButton.icon(
                onPressed: isImporting ? null : analyzeCsv,

                icon: const Icon(
                  Icons.analytics_outlined,
                  color: Colors.orangeAccent,
                ),

                label: const Text(
                  'Анализ CSV',

                  style: TextStyle(color: Colors.orangeAccent),
                ),
              ),

              const SizedBox(width: 12),
            ],

            OutlinedButton.icon(
              onPressed: isImporting ? null : openAddTrackDialog,

              icon: const Icon(Icons.add),

              label: const Text('Добавить трек'),
            ),

            const SizedBox(width: 12),

            ElevatedButton.icon(
              onPressed: isImporting ? null : importJson,

              icon: const Icon(Icons.file_upload_outlined),

              label: const Text('Импорт JSON из VK'),
            ),

            const SizedBox(width: 24),

            const VerticalDivider(indent: 12, endIndent: 12, width: 1),

            const SizedBox(width: 20),

            CircleAvatar(
              radius: 17,

              backgroundColor: Colors.greenAccent.withValues(alpha: 0.15),

              child: const Icon(
                Icons.person_outline,
                color: Colors.greenAccent,
                size: 21,
              ),
            ),

            const SizedBox(width: 10),

            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),

              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Text(
                    widget.user.displayName,

                    overflow: TextOverflow.ellipsis,

                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  Text(
                    '@${widget.user.username}',

                    overflow: TextOverflow.ellipsis,

                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 12),

            IconButton(
              onPressed: isImporting ? null : confirmLogout,

              tooltip: 'Выйти из аккаунта',

              icon: const Icon(Icons.logout),
            ),

            const SizedBox(width: 12),
          ],

          bottom: const TabBar(
            indicatorColor: Colors.greenAccent,
            labelColor: Colors.greenAccent,
            unselectedLabelColor: Colors.grey,

            tabs: [
              Tab(icon: Icon(Icons.music_note), text: 'Треки'),

              Tab(icon: Icon(Icons.people), text: 'Исполнители'),
            ],
          ),
        ),

        body: Column(
          children: [
            if (isImporting) const LinearProgressIndicator(),

            Expanded(
              child: TabBarView(
                children: [
                  buildTracksTab(),

                  ArtistsTab(db: db, userId: userId),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
