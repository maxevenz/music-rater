import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' show Value;

import '../database/app_database.dart';

// ======================================================
// ИСКЛЮЧЕНИЯ АВТОРИЗАЦИИ
// ======================================================

class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}

// ======================================================
// СЕРВИС АВТОРИЗАЦИИ
// ======================================================

class AuthService {
  final AppDatabase db;

  AuthService(this.db);

  User? _currentUser;

  User? get currentUser => _currentUser;

  bool get isLoggedIn => _currentUser != null;

  // Параметры хеширования паролей

  static final _algorithm = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 600000,
    bits: 256,
  );

  // ======================================================
  // ГЕНЕРАЦИЯ СОЛИ
  // ======================================================

  List<int> _generateSalt() {
    final random = Random.secure();

    return List<int>.generate(
      16,
      (_) => random.nextInt(256),
    );
  }

  // ======================================================
  // ХЕШИРОВАНИЕ ПАРОЛЯ
  // ======================================================

  Future<List<int>> _hashPassword(
    String password,
    List<int> salt,
  ) async {
    final secretKey = await _algorithm.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );

    return secretKey.extractBytes();
  }

  // ======================================================
  // СРАВНЕНИЕ ХЕШЕЙ
  // ======================================================

  bool _hashesEqual(List<int> first, List<int> second) {
    if (first.length != second.length) return false;

    int difference = 0;

    for (int i = 0; i < first.length; i++) {
      difference |= first[i] ^ second[i];
    }

    return difference == 0;
  }

  // ======================================================
  // ПРОВЕРКА ЗАНЯТОСТИ ЛОГИНА
  // ======================================================

  Future<bool> usernameExists(String username) async {
    final normalizedUsername =
        username.trim().toLowerCase();

    final user = await (db.select(db.users)
          ..where(
            (u) => u.username.equals(normalizedUsername),
          ))
        .getSingleOrNull();

    return user != null;
  }

  // ======================================================
  // ПРОВЕРКА НАЛИЧИЯ СТАРОЙ КОЛЛЕКЦИИ
  // ======================================================

  Future<bool> hasUnassignedTracks() async {
    final tracks = await (db.select(db.tracks)
          ..where((t) => t.userId.isNull())
          ..limit(1))
        .get();

    return tracks.isNotEmpty;
  }

  // ======================================================
  // ВОЗМОЖНОСТЬ ПЕРЕНОСА СТАРОЙ КОЛЛЕКЦИИ
  // ======================================================

  Future<bool> canClaimCollection() async {
    final users = await (db.select(db.users)
          ..limit(1))
        .get();

    if (users.isNotEmpty) return false;

    return hasUnassignedTracks();
  }

  // ======================================================
  // РЕГИСТРАЦИЯ
  // ======================================================

  Future<User> register({
    required String username,
    required String displayName,
    required String password,
    bool claimExistingCollection = false,
  }) async {
    final normalizedUsername =
        username.trim().toLowerCase();

    final normalizedDisplayName = displayName.trim();

    // Проверка логина

    if (normalizedUsername.length < 3) {
      throw const AuthException(
        'Логин должен содержать минимум 3 символа.',
      );
    }

    if (normalizedUsername.length > 30) {
      throw const AuthException(
        'Логин должен содержать не более 30 символов.',
      );
    }

    final usernamePattern = RegExp(
      r'^[a-z0-9_]+$',
    );

    if (!usernamePattern.hasMatch(normalizedUsername)) {
      throw const AuthException(
        'Логин может содержать только латинские буквы, '
        'цифры и нижнее подчёркивание.',
      );
    }

    // Проверка отображаемого имени

    if (normalizedDisplayName.isEmpty) {
      throw const AuthException(
        'Укажите отображаемое имя.',
      );
    }

    if (normalizedDisplayName.length > 50) {
      throw const AuthException(
        'Имя должно содержать не более 50 символов.',
      );
    }

    // Проверка пароля

    if (password.length < 8) {
      throw const AuthException(
        'Пароль должен содержать минимум 8 символов.',
      );
    }

    if (password.trim().isEmpty) {
      throw const AuthException(
        'Пароль не может состоять только из пробелов.',
      );
    }

    if (await usernameExists(normalizedUsername)) {
      throw const AuthException(
        'Пользователь с таким логином уже существует.',
      );
    }

    // Генерация соли и хеша

    final salt = _generateSalt();

    final hash = await _hashPassword(
      password,
      salt,
    );

    // Создание пользователя в рамках транзакции

    final user = await db.transaction(() async {
      if (await usernameExists(normalizedUsername)) {
        throw const AuthException(
          'Пользователь с таким логином уже существует.',
        );
      }

      if (claimExistingCollection) {
        final allowed = await canClaimCollection();

        if (!allowed) {
          throw const AuthException(
            'Перенос существующей коллекции недоступен.',
          );
        }
      }

      final userId = await db.into(db.users).insert(
        UsersCompanion.insert(
          username: normalizedUsername,
          displayName: normalizedDisplayName,
          passwordHash: base64Encode(hash),
          passwordSalt: base64Encode(salt),
        ),
      );

      // Перенос существующей коллекции

      if (claimExistingCollection) {
        await (db.update(db.tracks)
              ..where((t) => t.userId.isNull()))
            .write(
          TracksCompanion(
            userId: Value(userId),
          ),
        );
      }

      return (db.select(db.users)
            ..where((u) => u.id.equals(userId)))
          .getSingle();
    });

    // Автоматический вход после регистрации

    _currentUser = user;

    return user;
  }

  // ======================================================
  // АВТОРИЗАЦИЯ
  // ======================================================

  Future<User> login({
    required String username,
    required String password,
  }) async {
    final normalizedUsername =
        username.trim().toLowerCase();

    if (normalizedUsername.isEmpty || password.isEmpty) {
      throw const AuthException(
        'Введите логин и пароль.',
      );
    }

    final user = await (db.select(db.users)
          ..where(
            (u) => u.username.equals(normalizedUsername),
          ))
        .getSingleOrNull();

    if (user == null) {
      throw const AuthException(
        'Неверный логин или пароль.',
      );
    }

    final salt = base64Decode(user.passwordSalt);

    final storedHash = base64Decode(user.passwordHash);

    final enteredHash = await _hashPassword(
      password,
      salt,
    );

    if (!_hashesEqual(storedHash, enteredHash)) {
      throw const AuthException(
        'Неверный логин или пароль.',
      );
    }

    _currentUser = user;

    return user;
  }

  // ======================================================
  // ВЫХОД ИЗ АККАУНТА
  // ======================================================

  void logout() {
    _currentUser = null;
  }
}