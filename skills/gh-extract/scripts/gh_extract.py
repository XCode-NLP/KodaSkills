#!/usr/bin/env python3
"""Получение публичных файлов GitHub без внешних зависимостей."""

import argparse
import tempfile
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import quote, unquote, urlsplit
from urllib.request import urlopen


def candidates(url):
    parsed = urlsplit(url)
    parts = [unquote(part) for part in parsed.path.strip('/').split('/')]
    if parsed.scheme != 'https' or parsed.netloc != 'github.com' or len(parts) < 2:
        raise ValueError('Ожидается https://github.com/владелец/репозиторий')
    if any(not p or p in ('.', '..') or any(c in p for c in '/\\:\x00') for p in parts):
        raise ValueError('Недопустимый путь')
    owner, repo, *rest = parts
    if not rest:
        rest = ['tree', 'HEAD']
    if len(rest) < 2 or rest[0] not in ('blob', 'tree'):
        raise ValueError('Нужна ссылка на репозиторий, tree или blob')
    kind, ref, *path = rest
    if kind == 'blob' and not path:
        raise ValueError('Не указан файл')
    names = [path.pop()] if kind == 'blob' else ['README.md', 'SKILL.md', 'README.txt']
    for name in names:
        raw_path = '/'.join(quote(p, safe='') for p in [owner, repo, ref, *path, name])
        yield 'https://raw.githubusercontent.com/' + raw_path, name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('url')
    parser.add_argument('--save', action='store_true')
    args = parser.parse_args()
    try:
        for url, name in candidates(args.url):
            try:
                with urlopen(url, timeout=20) as response:
                    data = response.read(10 * 1024 * 1024 + 1)
            except HTTPError as error:
                if error.code == 404:
                    continue
                raise
            if len(data) > 10 * 1024 * 1024:
                parser.error('Размер файла превышает 10 МБ')
            if args.save:
                target = Path(tempfile.mkdtemp(prefix='gh-extract-')) / name
                target.write_bytes(data)
                print(target)
            else:
                print(data.decode('utf-8'), end='')
            return
        parser.error('Файл не найден или недоступен публично')
    except UnicodeDecodeError:
        parser.error('Для двоичного файла используй --save')
    except (ValueError, URLError, OSError) as error:
        parser.error(str(error))


if __name__ == '__main__':
    main()
