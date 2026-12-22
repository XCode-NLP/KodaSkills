---
name: video-downloader
description: "Используй, когда нужно скачать отдельное видео с YouTube, выбрать качество и контейнер MP4, WebM или MKV либо сохранить только звуковую дорожку в MP3."
license: Apache-2.0
compatibility: "Нужны Python 3 и yt-dlp в PATH. Для объединения потоков, смены контейнера и извлечения звука нужны FFmpeg и ffprobe."
metadata:
  author: ComposioHQ
  source: https://github.com/ComposioHQ/awesome-claude-skills
  tags: [youtube, видео, аудио, yt-dlp, ffmpeg]
---

# Загрузка видео с YouTube

Уточни ссылку на отдельное видео, папку назначения и желаемое качество. Если передана ссылка только на плейлист, попроси выбрать ролик. Проверь доступность `yt-dlp`, `ffmpeg` и `ffprobe`. В отличие от исходной версии, скрипт не устанавливает пакеты автоматически.

## Запуск

Используй `scripts/download_video.py` из папки навыка. В примерах замени `$SKILL_DIR` абсолютным путём к этой папке, а `VIDEO_ID` — идентификатором ролика.

```bash
# Лучшее доступное качество, MP4
python3 "$SKILL_DIR/scripts/download_video.py" "https://www.youtube.com/watch?v=VIDEO_ID"

# До 1080p, MP4
python3 "$SKILL_DIR/scripts/download_video.py" "https://www.youtube.com/watch?v=VIDEO_ID" -q 1080p

# До 720p, WebM, в указанную папку
python3 "$SKILL_DIR/scripts/download_video.py" "https://www.youtube.com/watch?v=VIDEO_ID" -q 720p -f webm -o "$HOME/Downloads"

# Только звук, MP3
python3 "$SKILL_DIR/scripts/download_video.py" "https://www.youtube.com/watch?v=VIDEO_ID" -a
```

## Параметры

- `-q`, `--quality`: `best` (по умолчанию), `1080p`, `720p`, `480p`, `360p` или `worst`. Число ограничивает высоту кадра сверху, а не гарантирует точное разрешение.
- `-f`, `--format`: `mp4` (по умолчанию), `webm` или `mkv`. Смена контейнера не перекодирует потоки. Если кодеки несовместимы с контейнером, предложи другой формат.
- `-a`, `--audio-only`: извлеки звук в MP3. Параметры видео при этом не применяются.
- `-o`, `--output`: папка назначения. По умолчанию используется текущая рабочая папка. Имя файла формируется из заголовка видео.

`yt-dlp` получает сведения о видео, выбирает потоки и при необходимости объединяет их с помощью FFmpeg. В высоком качестве загрузка занимает больше времени и места. Проверь код завершения и итоговый путь, прежде чем сообщать об успехе. Если файл с таким именем уже есть, не перезаписывай его без согласования.
