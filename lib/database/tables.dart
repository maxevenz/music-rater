import 'package:drift/drift.dart';

// ======================================================
// ПОЛЬЗОВАТЕЛИ
// ======================================================

class Users extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get username => text().unique()();

  TextColumn get displayName => text()();

  TextColumn get passwordHash => text()();

  TextColumn get passwordSalt => text()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

// tracks

class Tracks extends Table {
  IntColumn get id => integer().autoIncrement()();

  // Владелец композиции
  IntColumn get userId => integer().nullable().references(
    Users,
    #id,
    onDelete: KeyAction.cascade,
  )();

  TextColumn get title => text()();

  TextColumn get language => text().nullable()();

  BoolColumn get isInstrumental =>
      boolean().withDefault(const Constant(false))();

  BoolColumn get male => boolean().withDefault(const Constant(false))();

  BoolColumn get female => boolean().withDefault(const Constant(false))();

  // Добавлена ли композиция вручную
  BoolColumn get isManual => boolean().withDefault(const Constant(false))();
}

// artists

class Artists extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text().unique()();
}

// track/artist relationship

class TrackArtists extends Table {
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();

  IntColumn get artistId =>
      integer().references(Artists, #id, onDelete: KeyAction.cascade)();

  IntColumn get position => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {trackId, artistId};
}

// genres

class Genres extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text().unique()();
}

// track/genre relationship

class TrackGenres extends Table {
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();

  IntColumn get genreId =>
      integer().references(Genres, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column> get primaryKey => {trackId, genreId};
}

// ratings

class Ratings extends Table {
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();

  IntColumn get arrangement => integer().nullable()();
  IntColumn get lyrics => integer().nullable()();
  IntColumn get vocals => integer().nullable()();
  IntColumn get atmosphere => integer().nullable()();
  IntColumn get retrospect => integer().nullable()();
  IntColumn get soul => integer().nullable()();
  IntColumn get originality => integer().nullable()();
  IntColumn get replayability => integer().nullable()();

  @override
  Set<Column> get primaryKey => {trackId};
}

// moods

class Moods extends Table {
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();

  IntColumn get chill => integer().nullable()();
  IntColumn get sad => integer().nullable()();
  IntColumn get energy => integer().nullable()();
  IntColumn get fun => integer().nullable()();
  IntColumn get dark => integer().nullable()();
  IntColumn get romantic => integer().nullable()();

  @override
  Set<Column> get primaryKey => {trackId};
}

// ======================================================
// ПЛЕЙЛИСТЫ
// ======================================================

class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();

  // Владелец плейлиста

  IntColumn get userId =>
      integer().references(Users, #id, onDelete: KeyAction.cascade)();

  // Название плейлиста

  TextColumn get name => text()();

  // Пользовательское описание

  TextColumn get description => text().nullable()();

  // Режим генерации:
  // classic — классический
  // route — эмоциональный маршрут

  TextColumn get mode => text()();

  // Параметры генерации в формате JSON

  TextColumn get parameters => text()();

  // Дата и время создания

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

// ======================================================
// КОМПОЗИЦИИ ПЛЕЙЛИСТОВ
// ======================================================

class PlaylistTracks extends Table {
  IntColumn get playlistId =>
      integer().references(Playlists, #id, onDelete: KeyAction.cascade)();

  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();

  // Позиция композиции в плейлисте

  IntColumn get position => integer()();

  // Запрет повторения одной композиции
  // внутри одного плейлиста

  @override
  Set<Column> get primaryKey => {playlistId, trackId};

  // Уникальность позиции внутри плейлиста

  @override
  List<Set<Column>> get uniqueKeys => [
    {playlistId, position},
  ];
}
