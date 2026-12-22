#!/usr/bin/env python3
"""Адаптация ComposioHQ для Koda: без автоматической установки системных пакетов."""

import argparse
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description="Загрузи видео с YouTube или извлеки звук в MP3")
    parser.add_argument("url", help="Ссылка на видео")
    parser.add_argument("-o", "--output", default=".", help="Папка для сохранения")
    parser.add_argument("-q", "--quality", default="best",
                        choices=["best", "1080p", "720p", "480p", "360p", "worst"])
    parser.add_argument("-f", "--format", default="mp4", choices=["mp4", "webm", "mkv"])
    parser.add_argument("-a", "--audio-only", action="store_true", help="Извлечь только звук")
    args = parser.parse_args()

    cmd = ["yt-dlp", "--no-playlist", "--no-overwrites", "-P", args.output,
           "-o", "%(title)s.%(ext)s", "--print", "after_move:filepath"]
    if args.audio_only:
        cmd.extend(["-x", "--audio-format", "mp3", "--audio-quality", "0"])
    else:
        if args.quality in ("best", "worst"):
            q = args.quality
            selector = f"{q}video+{q}audio/{q}"
        else:
            height = args.quality[:-1]
            selector = f"bestvideo[height<={height}]+bestaudio/best[height<={height}]"
        cmd.extend(["-f", selector, "--merge-output-format", args.format,
                    "--remux-video", args.format])
    try:
        return subprocess.run([*cmd, "--", args.url]).returncode
    except FileNotFoundError:
        parser.error("Не найден yt-dlp. Установи его и проверь PATH.")


if __name__ == "__main__":
    sys.exit(main())
