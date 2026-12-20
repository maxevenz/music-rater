import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Users,
    Tracks,
    Artists,
    TrackArtists,
    Genres,
    TrackGenres,
    Ratings,
    Moods,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  // Текущая версия структуры базы данных

  @override
  int get schemaVersion => 2;

  // ======================================================
  // СОЗДАНИЕ И ОБНОВЛЕНИЕ БАЗЫ ДАННЫХ
  // ======================================================

  @override
  MigrationStrategy get migration => MigrationStrategy(
        // Первоначальное создание базы данных

        onCreate: (Migrator m) async {
          await m.createAll();
        },

        // Обновление существующей базы данных

        onUpgrade: (Migrator m, int from, int to) async {
          await transaction(() async {
            // Миграция с версии 1 на версию 2

            if (from < 2) {
              // Создание таблицы пользователей

              await m.createTable(users);

              // Добавление владельца композиции

              await m.addColumn(
                tracks,
                tracks.userId,
              );

              // Добавление признака ручного ввода

              await m.addColumn(
                tracks,
                tracks.isManual,
              );
            }

            // Проверка ссылочной целостности

            final violations = await customSelect(
              'PRAGMA foreign_key_check',
            ).get();

            if (violations.isNotEmpty) {
              throw StateError(
                'Нарушена ссылочная целостность базы данных.',
              );
            }
          });
        },

        // Настройки при каждом открытии БД

        beforeOpen: (details) async {
          await customStatement(
            'PRAGMA foreign_keys = ON',
          );
        },
      );

  // ======================================================
  // ПОДКЛЮЧЕНИЕ К SQLITE
  // ======================================================

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'music_rater',

      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.dart.js'),
      ),
    );
  }
}