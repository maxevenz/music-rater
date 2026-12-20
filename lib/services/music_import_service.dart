import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/imported_track.dart';
import 'music_parser.dart';

// Результат импорта
class ImportResult {
  final int added;
  final int updated;
  final int skipped;

  const ImportResult({
    required this.added,
    required this.updated,
    required this.skipped,
  });

  int get total => added + updated + skipped;
}

class MusicImportService {
  final AppDatabase db;

  MusicImportService(this.db);

  // ======================================================
  // ИМПОРТ JSON
  // ======================================================

  Future<ImportResult> importJson(String content) async {
    final rows = MusicParser.parseJson(content);

    final tracks = rows
        .map(ImportedTrack.fromMap)
        .toList();

    return _importTracks(tracks);
  }

  // ======================================================
  // ИМПОРТ CSV
  // ======================================================

  Future<ImportResult> importCsv(String content) async {
    final rows = MusicParser.parseCsv(content);

    final tracks = rows
        .map(ImportedTrack.fromMap)
        .toList();

    return _importTracks(tracks);
  }

  // ======================================================
  // ОСНОВНОЙ АЛГОРИТМ ИМПОРТА
  // ======================================================

  Future<ImportResult> _importTracks(
    List<ImportedTrack> tracks,
  ) async {
    return db.transaction(() async {
      int added = 0;
      int updated = 0;
      int skipped = 0;

      // Загружаем существующие справочники
      final existingArtists = await db.select(db.artists).get();
      final existingGenres = await db.select(db.genres).get();

      final artistCache = <String, int>{
        for (final artist in existingArtists)
          artist.name: artist.id,
      };

      final genreCache = <String, int>{
        for (final genre in existingGenres)
          genre.name: genre.id,
      };

      // Загружаем существующие композиции
      final existingTracks = await _loadExistingTracks();

      // Определяем треки с заполненными характеристиками
      final detailedTracks = await _loadDetailedTrackIds();

      for (final track in tracks) {
        final key = _createTrackKey(
          track.title,
          track.artists,
        );

        final existingId = existingTracks[key];

        if (track.originalRating != null &&
            !track.hasRatings) {
          throw FormatException(
            'У трека "${track.title}" есть итоговая оценка, '
            'но отсутствуют исходные критерии.',
          );
        }

        final hasDetails = _hasDetails(track);

        int trackId;

        // Проверка дубликатов
        if (existingId != null) {
          if (detailedTracks.contains(existingId) ||
              !hasDetails) {
            skipped++;
            continue;
          }

          trackId = existingId;

          await (db.update(db.tracks)
                ..where((t) => t.id.equals(trackId)))
              .write(
            TracksCompanion(
              language: Value(track.language),
              isInstrumental: Value(track.isInstrumental),
              male: Value(track.male),
              female: Value(track.female),
            ),
          );

          updated++;
        } else {
          // Создание нового трека
          trackId = await db.into(db.tracks).insert(
            TracksCompanion.insert(
              title: track.title,
              language: Value(track.language),
              isInstrumental: Value(track.isInstrumental),
              male: Value(track.male),
              female: Value(track.female),
            ),
          );

          existingTracks[key] = trackId;

          await _saveArtists(
            trackId,
            track.artists,
            artistCache,
          );

          added++;
        }

        // Сохранение жанров
        await _saveGenres(
          trackId,
          track.genres,
          genreCache,
        );

        // Сохранение оценок
        if (track.hasRatings) {
          await _saveRatings(trackId, track);
        }

        // Сохранение настроения
        if (track.hasMoods) {
          await _saveMoods(trackId, track);
        }

        if (hasDetails) {
          detailedTracks.add(trackId);
        }
      }

      return ImportResult(
        added: added,
        updated: updated,
        skipped: skipped,
      );
    });
  }

  // ======================================================
  // СОХРАНЕНИЕ ИСПОЛНИТЕЛЕЙ
  // ======================================================

  Future<void> _saveArtists(
    int trackId,
    List<String> artists,
    Map<String, int> cache,
  ) async {
    for (int i = 0; i < artists.length; i++) {
      final name = artists[i];

      int? artistId = cache[name];

      if (artistId == null) {
        artistId = await db.into(db.artists).insert(
          ArtistsCompanion.insert(name: name),
        );

        cache[name] = artistId;
      }

      await db.into(db.trackArtists).insert(
        TrackArtistsCompanion.insert(
          trackId: trackId,
          artistId: artistId,
          position: Value(i),
        ),
      );
    }
  }

  // ======================================================
  // СОХРАНЕНИЕ ЖАНРОВ
  // ======================================================

  Future<void> _saveGenres(
    int trackId,
    List<String> genres,
    Map<String, int> cache,
  ) async {
    for (final name in genres) {
      int? genreId = cache[name];

      if (genreId == null) {
        genreId = await db.into(db.genres).insert(
          GenresCompanion.insert(name: name),
        );

        cache[name] = genreId;
      }

      await db.into(db.trackGenres).insert(
        TrackGenresCompanion.insert(
          trackId: trackId,
          genreId: genreId,
        ),
      );
    }
  }

  // ======================================================
  // СОХРАНЕНИЕ ОЦЕНОК
  // ======================================================

  Future<void> _saveRatings(
    int trackId,
    ImportedTrack track,
  ) async {
    await db.into(db.ratings).insert(
      RatingsCompanion(
        trackId: Value(trackId),
        arrangement: Value(track.arrangement),
        lyrics: Value(track.lyrics),
        vocals: Value(track.vocals),
        atmosphere: Value(track.atmosphere),
        retrospect: Value(track.retrospect),
        soul: Value(track.soul),
        originality: Value(track.originality),
        replayability: Value(track.replayability),
      ),
    );
  }

  // ======================================================
  // СОХРАНЕНИЕ НАСТРОЕНИЯ
  // ======================================================

  Future<void> _saveMoods(
    int trackId,
    ImportedTrack track,
  ) async {
    await db.into(db.moods).insert(
      MoodsCompanion(
        trackId: Value(trackId),
        chill: Value(track.chill),
        sad: Value(track.sad),
        energy: Value(track.energy),
        fun: Value(track.fun),
        dark: Value(track.dark),
        love: Value(track.love),
      ),
    );
  }

  // ======================================================
  // ЗАГРУЗКА СУЩЕСТВУЮЩИХ КОМПОЗИЦИЙ
  // ======================================================

  Future<Map<String, int>> _loadExistingTracks() async {
    final tracks = await db.select(db.tracks).get();
    final artists = await db.select(db.artists).get();
    final links = await db.select(db.trackArtists).get();

    final artistNames = <int, String>{
      for (final artist in artists)
        artist.id: artist.name,
    };

    final artistsByTrack = <int, List<String>>{};

    links.sort(
      (a, b) => a.position.compareTo(b.position),
    );

    for (final link in links) {
      final name = artistNames[link.artistId];

      if (name != null) {
        artistsByTrack
            .putIfAbsent(link.trackId, () => [])
            .add(name);
      }
    }

    final result = <String, int>{};

    for (final track in tracks) {
      final key = _createTrackKey(
        track.title,
        artistsByTrack[track.id] ?? [],
      );

      result[key] = track.id;
    }

    return result;
  }

  // ======================================================
  // ОПРЕДЕЛЕНИЕ ЗАПОЛНЕННЫХ ТРЕКОВ
  // ======================================================

  Future<Set<int>> _loadDetailedTrackIds() async {
    final ratings = await db.select(db.ratings).get();
    final moods = await db.select(db.moods).get();
    final genres = await db.select(db.trackGenres).get();
    final tracks = await db.select(db.tracks).get();

    return {
      for (final rating in ratings) rating.trackId,
      for (final mood in moods) mood.trackId,
      for (final genre in genres) genre.trackId,
      for (final track in tracks)
        if (track.language != null ||
            track.isInstrumental ||
            track.male ||
            track.female)
          track.id,
    };
  }

  // Проверка наличия характеристик
  bool _hasDetails(ImportedTrack track) {
    return track.hasRatings ||
        track.hasMoods ||
        track.genres.isNotEmpty ||
        track.language != null ||
        track.isInstrumental ||
        track.male ||
        track.female;
  }

  // Формирование ключа для поиска дубликатов
  String _createTrackKey(
    String title,
    List<String> artists,
  ) {
    final normalizedArtists = artists
        .map((artist) => artist.trim().toLowerCase())
        .toList()
      ..sort();

    return jsonEncode([
      title.trim().toLowerCase(),
      normalizedArtists,
    ]);
  }
}