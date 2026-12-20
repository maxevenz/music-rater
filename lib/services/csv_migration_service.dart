import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/imported_track.dart';
import 'music_parser.dart';
import 'rating_service.dart';

import 'package:flutter/foundation.dart' show debugPrint;
import 'music_import_service.dart';

// ======================================================
// РЕЗУЛЬТАТ ПРЕДВАРИТЕЛЬНОГО АНАЛИЗА CSV
// ======================================================

class MigrationReport {
  final int totalTracks;
  final int ratedTracks;
  final int existingTracks;
  final int newTracks;
  final int duplicateTracks;
  final int matchingRatings;
  final int mismatchingRatings;
  final int databaseOnlyTracks;

  final List<String> differences;

  const MigrationReport({
    required this.totalTracks,
    required this.ratedTracks,
    required this.existingTracks,
    required this.newTracks,
    required this.duplicateTracks,
    required this.matchingRatings,
    required this.mismatchingRatings,
    required this.databaseOnlyTracks,
    required this.differences,
  });

  double get accuracy {
    if (ratedTracks == 0) return 0;

    return matchingRatings / ratedTracks * 100;
  }
}

// ======================================================
// СЕРВИС МИГРАЦИИ CSV
// ======================================================

class CsvMigrationService {
  final AppDatabase db;
  final int userId;

  CsvMigrationService(this.db, {required this.userId});

  // ====================================================
  // СОЗДАНИЕ УНИКАЛЬНОГО КЛЮЧА КОМПОЗИЦИИ
  // ====================================================

  String _createTrackKey(String title, List<String> artists) {
    final normalizedArtists =
        artists.map((artist) => artist.trim().toLowerCase()).toList()..sort();

    return jsonEncode([title.trim().toLowerCase(), normalizedArtists]);
  }

  // ====================================================
  // ЗАГРУЗКА СУЩЕСТВУЮЩЕЙ КОЛЛЕКЦИИ
  // ====================================================

  Future<Set<String>> _loadExistingTrackKeys() async {
    final rows = await db
        .customSelect(
          '''
      SELECT
        t.id AS track_id,
        t.title AS track_title,
        a.name AS artist_name

      FROM tracks t

      LEFT JOIN track_artists ta
        ON t.id = ta.track_id

      LEFT JOIN artists a
        ON a.id = ta.artist_id

      WHERE t.user_id = ?

      ORDER BY t.id, ta.position
      ''',

          variables: [Variable.withInt(userId)],
        )
        .get();

    final titles = <int, String>{};
    final artists = <int, List<String>>{};

    for (final row in rows) {
      final id = row.read<int>('track_id');

      titles[id] = row.read<String>('track_title');

      final artist = row.readNullable<String>('artist_name');

      if (artist != null) {
        artists.putIfAbsent(id, () => []).add(artist);
      }
    }

    return {
      for (final entry in titles.entries)
        _createTrackKey(entry.value, artists[entry.key] ?? []),
    };
  }

  // ====================================================
  // ПРЕДВАРИТЕЛЬНЫЙ АНАЛИЗ CSV
  // ====================================================

  Future<MigrationReport> analyze(String content) async {
    final rows = MusicParser.parseCsv(content);

    final existingKeys = await _loadExistingTrackKeys();

    final csvKeys = <String>{};

    final differences = <String>[];

    int ratedTracks = 0;
    int existingTracks = 0;
    int newTracks = 0;
    int duplicateTracks = 0;

    int matchingRatings = 0;
    int mismatchingRatings = 0;

    for (int i = 0; i < rows.length; i++) {
      final ImportedTrack track;

      try {
        track = ImportedTrack.fromMap(rows[i]);
      } on FormatException catch (error) {
        throw FormatException('Запись CSV №${i + 2}: ${error.message}');
      }

      final key = _createTrackKey(track.title, track.artists);

      // Проверка совпадений между коллекциями

      if (!csvKeys.add(key)) {
        duplicateTracks++;
      } else if (existingKeys.contains(key)) {
        existingTracks++;
      } else {
        newTracks++;
      }

      // Проверка исходных оценок Python

      final originalRating = track.originalRating;

      if (originalRating == null) continue;

      ratedTracks++;

      final scores = <String, int?>{
        'arrangement': track.arrangement,
        'lyrics': track.lyrics,
        'vocals': track.vocals,
        'atmosphere': track.atmosphere,
        'retrospect': track.retrospect,
        'soul': track.soul,
        'originality': track.originality,
        'replayability': track.replayability,
      };

      final calculatedRating = RatingService.calculateRating(scores);

      // Допуск для погрешности представления double

      if (calculatedRating != null &&
          (calculatedRating - originalRating).abs() < 0.000001) {
        matchingRatings++;
      } else {
        mismatchingRatings++;

        differences.add(
          '${track.artists.join(", ")} — ${track.title}\n'
          'Python: ${originalRating.toStringAsFixed(2)} | '
          'Dart: ${calculatedRating?.toStringAsFixed(2) ?? "—"}',
        );
      }
    }

    // Композиции, которые присутствуют только в SQLite

    final databaseOnlyKeys = existingKeys.difference(csvKeys);

    final csvOnlyKeys = csvKeys.difference(existingKeys);

    final databaseOnlyTracks = databaseOnlyKeys.length;

    // Детальная диагностика расхождений

    String formatTrackKey(String key) {
      final decoded = jsonDecode(key) as List<dynamic>;

      final title = decoded[0] as String;

      final artists = List<String>.from(decoded[1]);

      return '${artists.join(", ")} — $title';
    }

    debugPrint('');
    debugPrint('========== ТОЛЬКО В SQLITE ==========');

    int index = 1;

    for (final key in databaseOnlyKeys) {
      debugPrint('$index. ${formatTrackKey(key)}');
      index++;
    }

    debugPrint('');
    debugPrint('========== ТОЛЬКО В CSV ==========');

    index = 1;

    for (final key in csvOnlyKeys) {
      debugPrint('$index. ${formatTrackKey(key)}');
      index++;
    }

    debugPrint('');
    debugPrint('========== КОНЕЦ АНАЛИЗА ==========');

    return MigrationReport(
      totalTracks: rows.length,
      ratedTracks: ratedTracks,
      existingTracks: existingTracks,
      newTracks: newTracks,
      duplicateTracks: duplicateTracks,
      matchingRatings: matchingRatings,
      mismatchingRatings: mismatchingRatings,
      databaseOnlyTracks: databaseOnlyTracks,
      differences: differences,
    );
  }
    // ======================================================
  // ПОЛНОЕ ВОССТАНОВЛЕНИЕ КОЛЛЕКЦИИ ИЗ CSV
  // ======================================================

  Future<ImportResult> restoreCollection(
    String content,
  ) async {
    // Предварительная проверка исходного файла

    final report = await analyze(content);

    if (report.totalTracks != 3885) {
      throw StateError(
        'Ожидалось 3885 композиций. '
        'Обнаружено: ${report.totalTracks}.',
      );
    }

    if (report.ratedTracks != 659) {
      throw StateError(
        'Ожидалось 659 оценённых композиций. '
        'Обнаружено: ${report.ratedTracks}.',
      );
    }

    if (report.duplicateTracks != 0) {
      throw StateError(
        'В CSV обнаружены дубликаты.',
      );
    }

    if (report.mismatchingRatings != 0) {
      throw StateError(
        'Обнаружены расхождения в вычислении оценок.',
      );
    }

    // Все изменения выполняются в одной транзакции

    return db.transaction(() async {
      // Проверка пользователя

      final user = await (db.select(db.users)
            ..where((u) => u.id.equals(userId)))
          .getSingleOrNull();

      if (user == null || user.username != 'maxevenz') {
        throw StateError(
          'Миграция доступна только владельцу '
          'исходной коллекции.',
        );
      }

      // Проверка наличия сохранённых плейлистов

      final playlists = await (db.select(db.playlists)
            ..where((p) => p.userId.equals(userId))
            ..limit(1))
          .get();

      if (playlists.isNotEmpty) {
        throw StateError(
          'Миграция остановлена: '
          'у пользователя существуют плейлисты.',
        );
      }

      // Проверка исходного состояния коллекции

      final previousTracks = await (
        db.selectOnly(db.tracks)
          ..addColumns([db.tracks.id])
          ..where(db.tracks.userId.equals(userId))
      ).get();

      if (previousTracks.length != 3851) {
        throw StateError(
          'Исходная коллекция изменилась. '
          'Ожидалась 3851 композиция, '
          'обнаружено: ${previousTracks.length}.',
        );
      }

      // Проверка включения внешних ключей

      final foreignKeys = await db.customSelect(
        'PRAGMA foreign_keys',
      ).getSingle();

      if (foreignKeys.read<int>('foreign_keys') != 1) {
        throw StateError(
          'Контроль внешних ключей отключён.',
        );
      }

      // Удаление прежней коллекции пользователя

      final deleted = await (db.delete(db.tracks)
            ..where((t) => t.userId.equals(userId)))
          .go();

      if (deleted != previousTracks.length) {
        throw StateError(
          'Не удалось полностью заменить коллекцию.',
        );
      }

      // Импорт актуальной коллекции из CSV

      final importService = MusicImportService(
        db,
        userId: userId,
      );

      final result = await importService.importCsv(
        content,
      );

      // Проверка результатов импорта

      if (result.added != report.totalTracks ||
          result.skipped != 0 ||
          result.updated != 0) {
        throw StateError(
          'Количество импортированных композиций '
          'не соответствует исходному CSV.',
        );
      }

      // Проверка фактически сохранённых данных

      final verification = await db.customSelect(
        '''
        SELECT
          COUNT(t.id) AS total_tracks,
          COUNT(r.track_id) AS rated_tracks

        FROM tracks t

        LEFT JOIN ratings r
          ON r.track_id = t.id

        WHERE t.user_id = ?
        ''',

        variables: [
          Variable.withInt(userId),
        ],
      ).getSingle();

      final totalTracks =
          verification.read<int>('total_tracks');

      final ratedTracks =
          verification.read<int>('rated_tracks');

      if (totalTracks != report.totalTracks) {
        throw StateError(
          'Ошибка проверки количества композиций.',
        );
      }

      if (ratedTracks != report.ratedTracks) {
        throw StateError(
          'Ошибка проверки количества оценок. '
          'Ожидалось: ${report.ratedTracks}, '
          'получено: $ratedTracks.',
        );
      }

      // Проверка ссылочной целостности

      final violations = await db.customSelect(
        'PRAGMA foreign_key_check',
      ).get();

      if (violations.isNotEmpty) {
        throw StateError(
          'Обнаружено нарушение ссылочной целостности.',
        );
      }

      // Подтверждение транзакции

      return result;
    });
  }
}
