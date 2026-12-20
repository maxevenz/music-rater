import 'dart:convert';
import 'package:csv/csv.dart';

class MusicParser {
  // Чтение музыкальной коллекции из JSON
  static List<Map<String, String>> parseJson(String content) {
    final data = jsonDecode(_removeBom(content));

    if (data is! List) {
      throw const FormatException(
        'JSON должен содержать список треков.',
      );
    }

    final tracks = <Map<String, String>>[];

    for (int i = 0; i < data.length; i++) {
      final item = data[i];

      if (item is! Map ||
          item['artist'] is! String ||
          item['title'] is! String) {
        throw FormatException(
          'Некорректная запись JSON №${i + 1}.',
        );
      }

      final artist = (item['artist'] as String).trim();
      final title = (item['title'] as String).trim();

      if (artist.isEmpty || title.isEmpty) {
        throw FormatException(
          'Отсутствует исполнитель или название в записи №${i + 1}.',
        );
      }

      tracks.add({
        'artist': artist,
        'title': title,
      });
    }

    return tracks;
  }

  // Чтение музыкальной коллекции из CSV
  static List<Map<String, String>> parseCsv(String content) {
    final rows = Csv(
      fieldDelimiter: ',',
      dynamicTyping: false,
      skipEmptyLinesGreedy: true,
    ).decode(_removeBom(content));

    if (rows.isEmpty) {
      throw const FormatException('CSV-файл пуст.');
    }

    final headers = rows.first
        .map((value) => value.toString().trim().toLowerCase())
        .toList();

    if (!headers.contains('artist') ||
        !headers.contains('title')) {
      throw const FormatException(
        'В CSV отсутствуют столбцы artist или title.',
      );
    }

    if (headers.toSet().length != headers.length) {
      throw const FormatException(
        'В CSV обнаружены повторяющиеся названия столбцов.',
      );
    }

    final tracks = <Map<String, String>>[];

    for (int i = 1; i < rows.length; i++) {
      final row = rows[i];

      if (row.length != headers.length) {
        throw FormatException(
          'Некорректное количество полей в записи №${i + 1}.',
        );
      }

      final track = <String, String>{};

      for (int j = 0; j < headers.length; j++) {
        track[headers[j]] = row[j]?.toString().trim() ?? '';
      }

      if (track['artist']!.isEmpty || track['title']!.isEmpty) {
        throw FormatException(
          'Отсутствует исполнитель или название в записи №${i + 1}.',
        );
      }

      tracks.add(track);
    }

    return tracks;
  }

  // Удаление служебного символа UTF-8 BOM
  static String _removeBom(String content) {
    return content.replaceFirst(RegExp(r'^\uFEFF'), '');
  }
}