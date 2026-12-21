(() => {
  const selector =
    '[data-audio-id][data-testentitytag="audio"]';

  const sections = new Map();

  document.querySelectorAll(selector).forEach(track => {
    const section = track.closest('section');

    if (!section) return;

    if (!sections.has(section)) {
      sections.set(section, []);
    }

    sections.get(section).push(track);
  });

  const groups = [...sections.values()]
    .sort((a, b) => b.length - a.length);

  if (!groups.length) {
    console.error('Музыкальная коллекция не найдена.');
    return;
  }

  const tracks = groups[0];

  const songs = [];
  const seen = new Set();
  const errors = [];

  let duplicates = 0;
  let withoutDuration = 0;

  for (const track of tracks) {
    const lines = track.innerText
      .split('\n')
      .map(line => line.trim())
      .filter(Boolean);

    // Удаляем продолжительность, только если она есть
    if (
      lines.length >= 3 &&
      /^(?:\d+:)?\d+:\d{2}$/.test(lines.at(-1))
    ) {
      lines.pop();
    } else {
      withoutDuration++;
    }

    // Достаточно названия и исполнителя
    if (lines.length < 2) {
      errors.push(lines);
      continue;
    }

    const title = lines[0];

    const artist = lines
      .slice(1)
      .filter(value =>
        !/^(,|feat\.?|ft\.?)$/i.test(value)
      )
      .join(', ');

    if (!artist || !title) {
      errors.push(lines);
      continue;
    }

    // Проверка дубликатов
    const key = JSON.stringify([
      artist.toLowerCase(),
      title.toLowerCase()
    ]);

    if (seen.has(key)) {
      duplicates++;
      continue;
    }

    seen.add(key);

    songs.push({
      artist,
      title
    });
  }

  console.log('========== VK MUSIC EXPORT ==========');
  console.log('Найдено разделов:', groups.length);
  console.log('Размеры разделов:', groups.map(g => g.length));
  console.log('Всего в коллекции:', tracks.length);
  console.log('Уникальных треков:', songs.length);
  console.log('Без продолжительности:', withoutDuration);
  console.log('Дубликатов:', duplicates);
  console.log('Ошибок обработки:', errors.length);

  console.log('Первые 10 композиций:');
  console.table(songs.slice(0, 10));

  console.log('Последние 10 композиций:');
  console.table(songs.slice(-10));

  if (errors.length > 0) {
    console.warn('Необработанные записи:', errors);
  }

  if (!songs.length) return;

  const confirmed = confirm(
    `Всего композиций: ${tracks.length}\n` +
    `Уникальных: ${songs.length}\n` +
    `Без продолжительности: ${withoutDuration}\n` +
    `Дубликатов: ${duplicates}\n` +
    `Ошибок: ${errors.length}\n\n` +
    `Скачать JSON-файл?`
  );

  if (!confirmed) return;

  const json = JSON.stringify(songs, null, 2);

  const blob = new Blob([json], {
    type: 'application/json;charset=utf-8'
  });

  const url = URL.createObjectURL(blob);

  const link = document.createElement('a');

  link.href = url;
  link.download = 'vk_music_unique.json';

  document.body.appendChild(link);
  link.click();
  link.remove();

  setTimeout(() => URL.revokeObjectURL(url), 1000);

  console.log('Экспорт завершён!');
})();
