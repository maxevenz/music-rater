import 'package:material_ui/material_ui.dart';

import '../models/playlist_config.dart';
import '../services/playlist_generator.dart';
import '../services/playlist_service.dart';
import '../services/rating_service.dart';

class CreatePlaylistDialog extends StatefulWidget {
  final PlaylistService service;

  const CreatePlaylistDialog({
    super.key,
    required this.service,
  });

  @override
  State<CreatePlaylistDialog> createState() =>
      _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState
    extends State<CreatePlaylistDialog> {

  // ======================================================
  // СОСТОЯНИЕ ДИАЛОГА
  // ======================================================

  final nameController = TextEditingController();

  final descriptionController = TextEditingController();

  final countController = TextEditingController(
    text: '20',
  );

  PlaylistMode mode = PlaylistMode.classic;

  VocalFilter vocalFilter = VocalFilter.any;

  InstrumentalFilter instrumentalFilter =
      InstrumentalFilter.any;

  double minRating = 1;

  bool isLoading = true;
  bool isGenerating = false;

  String? loadingError;

  int ratedTracksCount = 0;

  List<String> availableGenres = [];
  List<String> availableLanguages = [];

  final Set<String> selectedGenres = {};
  final Set<String> selectedLanguages = {};

  final Set<String> enabledMoods = {};

  final Map<String, double> targetMood = {
    for (final key in RatingService.moodLabels.keys)
      key: 0.0,
  };

  final Map<String, double> startMood = {
    for (final key in RatingService.moodLabels.keys)
      key: 0.0,
  };

  final Map<String, double> endMood = {
    for (final key in RatingService.moodLabels.keys)
      key: 0.0,
  };

  bool get isRoute => mode == PlaylistMode.route;

  @override
  void initState() {
    super.initState();
    loadAvailableData();
  }

  @override
  void dispose() {
    nameController.dispose();
    descriptionController.dispose();
    countController.dispose();

    super.dispose();
  }

  // ======================================================
  // ЗАГРУЗКА ДОСТУПНЫХ ДАННЫХ
  // ======================================================

  Future<void> loadAvailableData() async {
    try {
      final candidates =
          await widget.service.loadCandidates();

      final genres = <String>{};
      final languages = <String>{};

      for (final track in candidates) {
        genres.addAll(track.genres);

        if (!track.isInstrumental &&
            track.language != null &&
            track.language!.isNotEmpty) {
          languages.add(track.language!);
        }
      }

      if (!mounted) return;

      setState(() {
        availableGenres = genres.toList()..sort();

        availableLanguages = languages.toList()..sort();

        ratedTracksCount = candidates.length;

        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        loadingError = error.toString();
        isLoading = false;
      });
    }
  }

  // ======================================================
  // ПОЛУЧЕНИЕ ВЫБРАННЫХ ХАРАКТЕРИСТИК
  // ======================================================

  Map<String, double> selectedMoodValues(
    Map<String, double> mood,
  ) {
    return {
      for (final key in enabledMoods)
        key: mood[key]!,
    };
  }

  // ======================================================
  // ФОРМИРОВАНИЕ КОНФИГУРАЦИИ
  // ======================================================

  PlaylistConfig buildConfig() {
    final count = int.tryParse(
      countController.text.trim(),
    );

    if (count == null || count < 1) {
      throw const FormatException(
        'Укажите корректное количество композиций.',
      );
    }

    return PlaylistConfig(
      name: nameController.text.trim(),

      description: descriptionController.text.trim(),

      mode: mode,

      trackCount: count,

      minRating: minRating,

      genres: selectedGenres.toList(),

      languages: selectedLanguages.toList(),

      vocalFilter: vocalFilter,

      instrumentalFilter: instrumentalFilter,

      targetMood: isRoute
          ? const {}
          : selectedMoodValues(targetMood),

      startMood: isRoute
          ? selectedMoodValues(startMood)
          : const {},

      endMood: isRoute
          ? selectedMoodValues(endMood)
          : const {},
    );
  }

  // ======================================================
  // ОТОБРАЖЕНИЕ СООБЩЕНИЯ
  // ======================================================

  Future<void> showMessage(
    String title,
    String message,
  ) async {
    await showDialog<void>(
      context: context,

      builder: (context) => AlertDialog(
        title: Text(title),

        content: SelectableText(message),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),

            child: const Text('ОК'),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // ПРЕДВАРИТЕЛЬНЫЙ ПРОСМОТР
  // ======================================================

  Future<bool> showPreview(
    PlaylistConfig config,
    PlaylistGenerationResult result,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,

      barrierDismissible: false,

      builder: (context) => AlertDialog(
        title: Text(config.name),

        content: SizedBox(
          width: 650,
          height: 480,

          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,

            children: [
              Text(
                config.isRoute
                    ? 'Эмоциональный маршрут'
                    : 'Классический плейлист',

                style: const TextStyle(
                  color: Colors.greenAccent,
                ),
              ),

              const SizedBox(height: 12),

              Text(
                'Композиций: ${result.generatedCount}',
              ),

              Text(
                'Средняя оценка: '
                '${result.averageRating?.toStringAsFixed(2) ?? "—"}',
              ),

              if (!result.isComplete) ...[
                const SizedBox(height: 12),

                Text(
                  'По выбранным параметрам найдено '
                  '${result.availableCount} композиций '
                  'из запрошенных ${result.requestedCount}.',

                  style: const TextStyle(
                    color: Colors.orangeAccent,
                  ),
                ),
              ],

              const Divider(height: 28),

              Expanded(
                child: ListView.builder(
                  itemCount: result.tracks.length,

                  itemBuilder: (context, index) {
                    final track = result.tracks[index];

                    return ListTile(
                      leading: SizedBox(
                        width: 38,

                        child: Text('${index + 1}'),
                      ),

                      title: Text(
                        track.title,
                        overflow: TextOverflow.ellipsis,
                      ),

                      subtitle: Text(
                        track.artist,
                        overflow: TextOverflow.ellipsis,
                      ),

                      trailing: Text(
                        track.rating.toStringAsFixed(2),

                        style: const TextStyle(
                          color: Colors.greenAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              false,
            ),

            child: const Text('Изменить параметры'),
          ),

          ElevatedButton.icon(
            onPressed: () => Navigator.pop(
              context,
              true,
            ),

            icon: const Icon(Icons.save_outlined),

            label: Text(
              result.isComplete
                  ? 'Сохранить'
                  : 'Сохранить укороченный плейлист',
            ),
          ),
        ],
      ),
    );

    return confirmed ?? false;
  }

  // ======================================================
  // ГЕНЕРАЦИЯ И СОХРАНЕНИЕ
  // ======================================================

  Future<void> generatePlaylist() async {
    if (isGenerating) return;

    setState(() {
      isGenerating = true;
    });

    try {
      final config = buildConfig();

      config.validate();

      final result =
          await widget.service.generatePlaylist(config);

      if (!mounted) return;

      if (result.isEmpty) {
        await showMessage(
          'Недостаточно композиций',

          config.isRoute && result.availableCount == 1
              ? 'Для эмоционального маршрута необходимо '
                  'минимум две подходящие композиции.'
              : 'Не найдено подходящих композиций. '
                  'Попробуйте изменить параметры фильтрации '
                  'или оценить больше треков.',
        );

        return;
      }

      final confirmed = await showPreview(
        config,
        result,
      );

      if (!mounted || !confirmed) return;

      await widget.service.savePlaylist(
        config: config,
        result: result,
      );

      if (!mounted) return;

      Navigator.pop(context, true);
    } on FormatException catch (error) {
      if (!mounted) return;

      await showMessage(
        'Проверьте параметры',
        error.message,
      );
    } catch (error) {
      if (!mounted) return;

      await showMessage(
        'Ошибка генерации',
        error.toString(),
      );
    } finally {
      if (mounted) {
        setState(() {
          isGenerating = false;
        });
      }
    }
  }

  // ======================================================
  // ЗАГОЛОВКИ РАЗДЕЛОВ
  // ======================================================

  Widget sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(
        top: 20,
        bottom: 12,
      ),

      child: Text(
        title,

        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ======================================================
  // ОСНОВНАЯ ИНФОРМАЦИЯ
  // ======================================================

  Widget buildBasicInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Text(
          'Доступно оценённых композиций: '
          '$ratedTracksCount',

          style: const TextStyle(
            color: Colors.greenAccent,
          ),
        ),

        const SizedBox(height: 20),

        TextField(
          controller: nameController,

          decoration: const InputDecoration(
            labelText: 'Название плейлиста',

            hintText: 'Например, Ночная поездка',

            prefixIcon: Icon(Icons.queue_music),

            border: OutlineInputBorder(),
          ),
        ),

        const SizedBox(height: 16),

        TextField(
          controller: descriptionController,

          minLines: 2,
          maxLines: 4,

          decoration: const InputDecoration(
            labelText: 'Описание',

            hintText: 'Необязательное описание плейлиста',

            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  // ======================================================
  // ВЫБОР РЕЖИМА
  // ======================================================

  Widget buildModeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,

          children: [
            ChoiceChip(
              label: const Text('Классический'),

              selected: mode == PlaylistMode.classic,

              onSelected: (selected) {
                if (!selected) return;

                setState(() {
                  mode = PlaylistMode.classic;
                });
              },
            ),

            ChoiceChip(
              label: const Text(
                'Эмоциональный маршрут',
              ),

              selected: mode == PlaylistMode.route,

              onSelected: (selected) {
                if (!selected) return;

                setState(() {
                  mode = PlaylistMode.route;
                });
              },
            ),
          ],
        ),

        const SizedBox(height: 12),

        Text(
          isRoute
              ? 'Последовательность композиций с постепенным '
                  'изменением эмоциональных характеристик.'
              : 'Подбор композиций по заданным параметрам '
                  'и желаемому настроению.',

          style: const TextStyle(
            color: Colors.grey,
          ),
        ),
      ],
    );
  }

  // ======================================================
  // КОЛИЧЕСТВО И МИНИМАЛЬНАЯ ОЦЕНКА
  // ======================================================

  Widget buildParameters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        SizedBox(
          width: 260,

          child: TextField(
            controller: countController,

            keyboardType: TextInputType.number,

            decoration: const InputDecoration(
              labelText: 'Количество композиций',

              border: OutlineInputBorder(),
            ),
          ),
        ),

        const SizedBox(height: 20),

        Text(
          'Минимальная оценка: '
          '${minRating.toStringAsFixed(1)}',
        ),

        Slider(
          min: 1,
          max: 10,
          divisions: 90,

          value: minRating,

          label: minRating.toStringAsFixed(1),

          onChanged: (value) {
            setState(() {
              minRating = (value * 10).round() / 10;
            });
          },
        ),
      ],
    );
  }

  // ======================================================
  // ФИЛЬТРАЦИЯ ПО ЖАНРАМ И ЯЗЫКАМ
  // ======================================================

  Widget buildFilterChips({
    required List<String> available,
    required Set<String> selected,
  }) {
    if (available.isEmpty) {
      return const Text(
        'Нет доступных значений',

        style: TextStyle(color: Colors.grey),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,

      children: available.map((item) {
        return FilterChip(
          label: Text(item),

          selected: selected.contains(item),

          onSelected: (value) {
            setState(() {
              if (value) {
                selected.add(item);
              } else {
                selected.remove(item);
              }
            });
          },
        );
      }).toList(),
    );
  }

  // ======================================================
  // ВОКАЛ
  // ======================================================

  Widget buildVocalFilter() {
    const labels = {
      VocalFilter.any: 'Любой',
      VocalFilter.male: 'Мужской',
      VocalFilter.female: 'Женский',
      VocalFilter.both: 'Оба голоса',
    };

    return Wrap(
      spacing: 8,
      runSpacing: 8,

      children: labels.entries.map((entry) {
        return ChoiceChip(
          label: Text(entry.value),

          selected: vocalFilter == entry.key,

          onSelected: (selected) {
            if (!selected) return;

            setState(() {
              vocalFilter = entry.key;
            });
          },
        );
      }).toList(),
    );
  }

  // ======================================================
  // ИНСТРУМЕНТАЛЬНЫЕ КОМПОЗИЦИИ
  // ======================================================

  Widget buildInstrumentalFilter() {
    const labels = {
      InstrumentalFilter.any: 'Все композиции',
      InstrumentalFilter.exclude: 'Только с вокалом',
      InstrumentalFilter.only: 'Только инструментальные',
    };

    return Wrap(
      spacing: 8,
      runSpacing: 8,

      children: labels.entries.map((entry) {
        return ChoiceChip(
          label: Text(entry.value),

          selected: instrumentalFilter == entry.key,

          onSelected: (selected) {
            if (!selected) return;

            setState(() {
              instrumentalFilter = entry.key;

              if (instrumentalFilter ==
                  InstrumentalFilter.only) {
                vocalFilter = VocalFilter.any;

                selectedLanguages.clear();
              }
            });
          },
        );
      }).toList(),
    );
  }

  // ======================================================
  // ОТДЕЛЬНЫЙ ПОЛЗУНОК НАСТРОЕНИЯ
  // ======================================================

  Widget buildMoodSlider({
    required String key,
    required Map<String, double> values,
    required bool enabled,
  }) {
    return Row(
      children: [
        Expanded(
          child: Slider(
            min: 0,
            max: 5,
            divisions: 5,

            value: values[key] ?? 0,

            label: (values[key] ?? 0)
                .toStringAsFixed(0),

            onChanged: enabled
                ? (value) {
                    setState(() {
                      values[key] = value.roundToDouble();
                    });
                  }
                : null,
          ),
        ),

        SizedBox(
          width: 26,

          child: Text(
            enabled
                ? (values[key] ?? 0).toStringAsFixed(0)
                : '—',

            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  // ======================================================
  // ЭМОЦИОНАЛЬНЫЕ ХАРАКТЕРИСТИКИ
  // ======================================================

  Widget buildMoodSettings() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Text(
          isRoute
              ? 'Отметьте характеристики и задайте их '
                  'значения в начале и конце маршрута.'
              : 'Отметьте характеристики, которые необходимо '
                  'учитывать при подборе композиций.',

          style: const TextStyle(
            color: Colors.grey,
          ),
        ),

        const SizedBox(height: 16),

        Row(
          children: [
            const SizedBox(width: 200),

            Expanded(
              child: Text(
                isRoute ? 'Начало' : 'Желаемое значение',

                textAlign: TextAlign.center,

                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            if (isRoute)
              const Expanded(
                child: Text(
                  'Конец',

                  textAlign: TextAlign.center,

                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(height: 8),

        ...RatingService.moodLabels.entries.map((entry) {
          final key = entry.key;

          final enabled = enabledMoods.contains(key);

          return Row(
            children: [
              SizedBox(
                width: 200,

                child: Row(
                  children: [
                    Checkbox(
                      value: enabled,

                      onChanged: (value) {
                        setState(() {
                          if (value == true) {
                            enabledMoods.add(key);
                          } else {
                            enabledMoods.remove(key);
                          }
                        });
                      },
                    ),

                    Expanded(
                      child: Text(entry.value),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: buildMoodSlider(
                  key: key,

                  values: isRoute
                      ? startMood
                      : targetMood,

                  enabled: enabled,
                ),
              ),

              if (isRoute)
                Expanded(
                  child: buildMoodSlider(
                    key: key,
                    values: endMood,
                    enabled: enabled,
                  ),
                ),
            ],
          );
        }),
      ],
    );
  }

  // ======================================================
  // СОДЕРЖИМОЕ ФОРМЫ
  // ======================================================

  Widget buildForm() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        mainAxisSize: MainAxisSize.min,

        children: [
          buildBasicInfo(),

          sectionTitle('Режим генерации'),

          buildModeSelector(),

          const Divider(height: 32),

          sectionTitle('Основные параметры'),

          buildParameters(),

          const Divider(height: 24),

          sectionTitle('Тип композиции'),

          buildInstrumentalFilter(),

          if (instrumentalFilter !=
              InstrumentalFilter.only) ...[
            sectionTitle('Голос исполнителя'),

            buildVocalFilter(),

            sectionTitle('Языки исполнения'),

            buildFilterChips(
              available: availableLanguages,
              selected: selectedLanguages,
            ),
          ],

          sectionTitle('Жанры'),

          buildFilterChips(
            available: availableGenres,
            selected: selectedGenres,
          ),

          const SizedBox(height: 10),

          const Text(
            'Если жанры или языки не выбраны, '
            'ограничения по ним не применяются.',

            style: TextStyle(
              color: Colors.grey,
              fontSize: 13,
            ),
          ),

          const Divider(height: 32),

          sectionTitle(
            isRoute
                ? 'Эмоциональный маршрут'
                : 'Желаемое настроение',
          ),

          buildMoodSettings(),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  // ======================================================
  // ОСНОВНОЙ ИНТЕРФЕЙС
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !isGenerating,

      child: AlertDialog(
        title: const Row(
          children: [
            Icon(
              Icons.playlist_add,
              color: Colors.greenAccent,
              size: 30,
            ),

            SizedBox(width: 12),

            Expanded(
              child: Text('Создание плейлиста'),
            ),
          ],
        ),

        content: SizedBox(
          width: 800,

          child: isLoading
              ? const Center(
                  child: CircularProgressIndicator(),
                )
              : loadingError != null
                  ? SelectableText(loadingError!)
                  : AbsorbPointer(
                      absorbing: isGenerating,
                      child: buildForm(),
                    ),
        ),

        actions: [
          TextButton(
            onPressed: isGenerating
                ? null
                : () => Navigator.pop(context, false),

            child: const Text('Отмена'),
          ),

          ElevatedButton.icon(
            onPressed: isLoading ||
                    isGenerating ||
                    loadingError != null
                ? null
                : generatePlaylist,

            icon: const Icon(Icons.auto_awesome),

            label: Text(
              isGenerating
                  ? 'Генерация...'
                  : 'Сформировать плейлист',
            ),

            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.greenAccent,
              foregroundColor: Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}