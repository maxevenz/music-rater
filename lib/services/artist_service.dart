import '../database/app_database.dart';
import '../models/artist_row.dart';
import 'rating_service.dart';

import 'package:drift/drift.dart' as drift;

class ArtistService {
  final AppDatabase db;
  final int userId;

  ArtistService(this.db, {required this.userId});

  // ======================================================
  // ПОЛУЧЕНИЕ СТАТИСТИКИ ИСПОЛНИТЕЛЕЙ
  // ======================================================

  Stream<List<ArtistRow>> watchArtists() {
    return db
        .customSelect(
          '''
      SELECT
        a.id AS artist_id,
        a.name AS artist_name,
        ta.track_id AS track_id,

        r.arrangement AS arrangement,
        r.lyrics AS lyrics,
        r.vocals AS vocals,
        r.atmosphere AS atmosphere,
        r.retrospect AS retrospect,
        r.soul AS soul,
        r.originality AS originality,
        r.replayability AS replayability

            FROM artists a

      INNER JOIN track_artists ta
        ON a.id = ta.artist_id

      INNER JOIN tracks t
        ON ta.track_id = t.id

      LEFT JOIN ratings r
        ON ta.track_id = r.track_id

      WHERE t.user_id = ?

      ORDER BY a.name COLLATE NOCASE
      ''',

          variables: [drift.Variable.withInt(userId)],

          readsFrom: {db.artists, db.trackArtists, db.tracks, db.ratings},
        )
        .watch()
        .map((rows) {
          final statistics = <int, _ArtistStatistics>{};

          for (final row in rows) {
            final artistId = row.read<int>('artist_id');
            final artistName = row.read<String>('artist_name');

            final artist = statistics.putIfAbsent(
              artistId,
              () => _ArtistStatistics(id: artistId, name: artistName),
            );

            artist.totalTracks++;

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

            if (rating != null) {
              artist.ratedTracks++;
              artist.ratingSum += rating;
            }
          }

          return statistics.values.map((artist) {
            final average = artist.ratedTracks > 0
                ? artist.ratingSum / artist.ratedTracks
                : null;

            return ArtistRow(
              id: artist.id,
              name: artist.name,
              totalTracks: artist.totalTracks,
              ratedTracks: artist.ratedTracks,
              averageRating: average,
            );
          }).toList();
        });
  }
}

// ======================================================
// ВСПОМОГАТЕЛЬНЫЙ КЛАСС ДЛЯ НАКОПЛЕНИЯ СТАТИСТИКИ
// ======================================================

class _ArtistStatistics {
  final int id;
  final String name;

  int totalTracks = 0;
  int ratedTracks = 0;

  double ratingSum = 0;

  _ArtistStatistics({required this.id, required this.name});
}
