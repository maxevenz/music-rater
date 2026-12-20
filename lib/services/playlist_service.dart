import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/playlist_config.dart';
import 'playlist_generator.dart';
import 'rating_service.dart';

// ======================================================
// СЕРВИС УПРАВЛЕНИЯ ПЛЕЙЛИСТАМИ
// ======================================================

class PlaylistService {
  final AppDatabase db;
  final int userId;

  PlaylistService(
    this.db, {
    required this.userId,
  });

  // ====================================================
  // ПОЛУЧЕНИЕ КОМПОЗИЦИЙ ИЗ БАЗЫ ДАННЫХ
  // ====================================================

  Future<List<PlaylistCandidate>> loadCandidates() async {
    final rows = await db.customSelect(
      '''
      SELECT
        t.id AS track_id,
        t.title AS track_title,
        t.language AS language,
        t.is_instrumental AS is_instrumental,
        t.male AS male,
        t.female AS female,

        r.arrangement AS arrangement,
        r.lyrics AS lyrics,
        r.vocals AS vocals,
        r.atmosphere AS atmosphere,
        r.retrospect AS retrospect,
        r.soul AS soul,
        r.originality AS originality,
        r.replayability AS replayability,

        m.track_id AS mood_track_id,
        m.chill AS chill,
        m.sad AS sad,
        m.energy AS energy,
        m.fun AS fun,
        m.dark AS dark,
        m.romantic AS romantic,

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

      INNER JOIN ratings r
        ON t.id = r.track_id

      LEFT JOIN moods m
        ON t.id = m.track_id

      WHERE t.user_id = ?

      ORDER BY t.id ASC
      ''',

      variables: [
        Variable.withInt(userId),
      ],
    ).get();

    final candidates = <PlaylistCandidate>[];

    for (final row in rows) {
      // Получение индивидуальных оценок

      final scores = <String, int?>{
        for (final key in RatingService.criteriaLabels.keys)
          key: row.readNullable<int>(key),
      };

      // Вычисление итоговой оценки

      final rating = RatingService.calculateRating(scores);

      // Пропускаем неоценённые композиции

      if (rating == null) continue;

      // Получение эмоциональных характеристик

      final hasMoodData =
          row.readNullable<int>('mood_track_id') != null;

      final mood = <String, double>{};

      if (hasMoodData) {
        for (final key in RatingService.moodLabels.keys) {
          mood[key] =
              (row.readNullable<int>(key) ?? 0).toDouble();
        }
      }

      // Получение жанров

      final rawGenres =
          row.readNullable<String>('genres') ?? '';

      final genres = rawGenres
          .split(',')
          .map((genre) => genre.trim())
          .where((genre) => genre.isNotEmpty)
          .toList();

      // Создание объекта кандидата

      candidates.add(
        PlaylistCandidate(
          id: row.read<int>('track_id'),

          title: row.read<String>('track_title'),

          artist:
              row.readNullable<String>('artists') ?? '',

          rating: rating,

          language:
              row.readNullable<String>('language'),

          isInstrumental:
              row.read<int>('is_instrumental') == 1,

          male: row.read<int>('male') == 1,

          female: row.read<int>('female') == 1,

          genres: genres,

          mood: mood,
        ),
      );
    }

    return candidates;
  }

  // ====================================================
  // ГЕНЕРАЦИЯ ПЛЕЙЛИСТА
  // ====================================================

  Future<PlaylistGenerationResult> generatePlaylist(
    PlaylistConfig config,
  ) async {
    config.validate();

    final candidates = await loadCandidates();

    return PlaylistGenerator.generate(
      candidates: candidates,
      config: config,
    );
  }

  // ====================================================
  // СОХРАНЕНИЕ ПЛЕЙЛИСТА
  // ====================================================

  Future<int> savePlaylist({
    required PlaylistConfig config,
    required PlaylistGenerationResult result,
  }) async {
    config.validate();

    if (result.tracks.isEmpty) {
      throw const FormatException(
        'Невозможно сохранить пустой плейлист.',
      );
    }

    if (config.isRoute && result.tracks.length < 2) {
      throw const FormatException(
        'Эмоциональный маршрут должен содержать '
        'минимум две композиции.',
      );
    }

    final ids = result.tracks
        .map((track) => track.id)
        .toSet();

    if (ids.length != result.tracks.length) {
      throw const FormatException(
        'Плейлист содержит повторяющиеся композиции.',
      );
    }

    return db.transaction(() async {
      // Проверка принадлежности треков пользователю

      final userTracks = await (
        db.selectOnly(db.tracks)
          ..addColumns([db.tracks.id])
          ..where(db.tracks.userId.equals(userId))
      ).get();

      final availableIds = userTracks
          .map((row) => row.read(db.tracks.id)!)
          .toSet();

      if (!availableIds.containsAll(ids)) {
        throw StateError(
          'Некоторые композиции недоступны '
          'в текущей коллекции.',
        );
      }

      // Создание плейлиста

      final playlistId = await db.into(db.playlists).insert(
        PlaylistsCompanion.insert(
          userId: userId,

          name: config.name.trim(),

          description: Value(
            config.description.trim().isEmpty
                ? null
                : config.description.trim(),
          ),

          mode: config.mode.name,

          parameters: config.toJson(),
        ),
      );

      // Сохранение последовательности композиций

      await db.batch((batch) {
        for (int i = 0; i < result.tracks.length; i++) {
          final track = result.tracks[i];

          batch.insert(
            db.playlistTracks,

            PlaylistTracksCompanion(
              playlistId: Value(playlistId),
              trackId: Value(track.id),
              position: Value(i),
            ),
          );
        }
      });

      return playlistId;
    });
  }

  // ====================================================
  // ПОЛУЧЕНИЕ ПЛЕЙЛИСТОВ ПОЛЬЗОВАТЕЛЯ
  // ====================================================

  Stream<List<Playlist>> watchPlaylists() {
    return (db.select(db.playlists)
          ..where(
            (playlist) =>
                playlist.userId.equals(userId),
          )
          ..orderBy([
            (playlist) => OrderingTerm.desc(
                  playlist.createdAt,
                ),
            (playlist) => OrderingTerm.desc(
                  playlist.id,
                ),
          ]))
        .watch();
  }

  // ====================================================
  // ПОЛУЧЕНИЕ КОНКРЕТНОГО ПЛЕЙЛИСТА
  // ====================================================

  Future<Playlist?> getPlaylist(int playlistId) {
    return (db.select(db.playlists)
          ..where(
            (playlist) =>
                playlist.id.equals(playlistId) &
                playlist.userId.equals(userId),
          ))
        .getSingleOrNull();
  }

  // ====================================================
  // ПОЛУЧЕНИЕ КОМПОЗИЦИЙ ПЛЕЙЛИСТА
  // ====================================================

  Future<List<PlaylistCandidate>> getPlaylistTracks(
    int playlistId,
  ) async {
    final playlist = await getPlaylist(playlistId);

    if (playlist == null) {
      throw StateError(
        'Плейлист не найден или недоступен.',
      );
    }

    final links = await (db.select(db.playlistTracks)
          ..where(
            (link) =>
                link.playlistId.equals(playlistId),
          )
          ..orderBy([
            (link) => OrderingTerm.asc(
                  link.position,
                ),
          ]))
        .get();

    final candidates = await loadCandidates();

    final candidatesById = <int, PlaylistCandidate>{
      for (final track in candidates)
        track.id: track,
    };

    final tracks = <PlaylistCandidate>[];

    for (final link in links) {
      final track = candidatesById[link.trackId];

      if (track != null) {
        tracks.add(track);
      }
    }

    return tracks;
  }

  // ====================================================
  // ВОССТАНОВЛЕНИЕ ПАРАМЕТРОВ ГЕНЕРАЦИИ
  // ====================================================

  PlaylistConfig getPlaylistConfig(Playlist playlist) {
    return PlaylistConfig.fromJson(
      name: playlist.name,
      description: playlist.description ?? '',
      parameters: playlist.parameters,
    );
  }

  // ====================================================
  // УДАЛЕНИЕ ПЛЕЙЛИСТА
  // ====================================================

  Future<void> deletePlaylist(int playlistId) async {
    final deleted = await (db.delete(db.playlists)
          ..where(
            (playlist) =>
                playlist.id.equals(playlistId) &
                playlist.userId.equals(userId),
          ))
        .go();

    if (deleted == 0) {
      throw StateError(
        'Плейлист не найден или недоступен.',
      );
    }
  }

  // ====================================================
  // ПОЛУЧЕНИЕ ДОСТУПНЫХ ЖАНРОВ
  // ====================================================

  Future<List<String>> getAvailableGenres() async {
    final rows = await db.customSelect(
      '''
      SELECT DISTINCT g.name AS name

      FROM genres g

      INNER JOIN track_genres tg
        ON g.id = tg.genre_id

      INNER JOIN tracks t
        ON tg.track_id = t.id

      INNER JOIN ratings r
        ON r.track_id = t.id

      WHERE t.user_id = ?

      ORDER BY g.name ASC
      ''',

      variables: [
        Variable.withInt(userId),
      ],
    ).get();

    return rows
        .map((row) => row.read<String>('name'))
        .toList();
  }

  // ====================================================
  // ПОЛУЧЕНИЕ ДОСТУПНЫХ ЯЗЫКОВ
  // ====================================================

  Future<List<String>> getAvailableLanguages() async {
    final rows = await db.customSelect(
      '''
      SELECT DISTINCT t.language AS language

      FROM tracks t

      INNER JOIN ratings r
        ON r.track_id = t.id

      WHERE t.user_id = ?
        AND t.language IS NOT NULL
        AND t.language != ''
        AND t.is_instrumental = 0

      ORDER BY t.language ASC
      ''',

      variables: [
        Variable.withInt(userId),
      ],
    ).get();

    return rows
        .map((row) => row.read<String>('language'))
        .toList();
  }

  // ====================================================
  // КОЛИЧЕСТВО ДОСТУПНЫХ ОЦЕНЁННЫХ КОМПОЗИЦИЙ
  // ====================================================

  Future<int> getRatedTracksCount() async {
    final candidates = await loadCandidates();

    return candidates.length;
  }

  // ====================================================
  // ФОРМИРОВАНИЕ ТЕКСТОВОГО СПИСКА КОМПОЗИЦИЙ
  // ====================================================

  String generateTrackListText(
    List<PlaylistCandidate> tracks,
  ) {
    return tracks
        .map(
          (track) => '${track.artist} — ${track.title}',
        )
        .join('\n');
  }
}