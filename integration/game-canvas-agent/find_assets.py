#!/usr/bin/env python3
"""Read a game's existing asset manifest; this is not a Game Canvas search."""
from __future__ import annotations
import argparse
import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent / 'game'
sys.path.insert(0, str(REPO / 'shared' / 'components'))
import manifest as asset_manifest


def find(game_dir: Path, query: str, limit: int = 5) -> dict:
    if not query.strip():
        raise ValueError('query must not be empty')
    if not 1 <= limit <= 20:
        raise ValueError('limit must be between 1 and 20')
    game_dir = game_dir.resolve(strict=True)
    root = (game_dir / 'gen-contents').resolve(strict=True)
    if not root.is_relative_to(game_dir):
        raise ValueError('asset directory escapes game directory')
    path = (root / 'manifest.json').resolve(strict=True)
    if not path.is_relative_to(root):
        raise ValueError('manifest escapes asset directory')
    try:
        data = asset_manifest.load(path)
    except AttributeError as exc:
        raise ValueError('invalid manifest structure') from exc
    if not isinstance(data, dict) or not isinstance(data.get('assets'), list):
        raise ValueError('invalid manifest structure')
    identity = data.get('game')
    if not isinstance(identity, str) or not identity.strip() or identity != game_dir.name:
        raise ValueError('manifest game does not match the selected game directory')
    terms = query.casefold().split()
    matches = []
    warnings = ['Canvas was not searched; this manifest may omit newer or unregistered assets.']
    for item in asset_manifest.query(data):
        if not isinstance(item, dict):
            warnings.append('Manifest contains an unreadable asset record; results may be incomplete.')
            continue
        fields = [item.get(k) for k in ('asset_id', 'file', 'category', 'locked_reason', 'source_iteration')]
        text = ' '.join(x for x in fields if isinstance(x, str)).casefold()
        if not all(term in text for term in terms):
            continue
        file = item.get('file')
        target = (root / file).resolve() if isinstance(file, str) else None
        safe = target is not None and target.is_relative_to(root)
        matches.append({
            'id': item.get('asset_id'), 'status': item.get('status'),
            'category': item.get('category'), 'path': str(target) if safe else None,
            'file_available': target.is_file() if safe else False,
            'source_iteration': item.get('source_iteration'),
            'recorded_reason': item['locked_reason'][:240] if isinstance(item.get('locked_reason'), str) else None,
            'locked_date': item.get('locked_date'),
        })
        if not safe:
            warnings.append('A matching asset has a missing or unsafe path.')
    return {'game': identity, 'source': str(path), 'last_updated': data.get('last_updated'),
            'coverage': 'partial', 'query': query, 'match_count': len(matches),
            'has_more': len(matches) > limit, 'results': matches[:limit],
            'warnings': list(dict.fromkeys(warnings))}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game-dir', type=Path, required=True, help='selected game context directory')
    parser.add_argument('--query', required=True, help='literal words to find in asset metadata')
    parser.add_argument('--limit', type=int, default=5)
    args = parser.parse_args()
    try:
        result = find(args.game_dir, args.query, args.limit)
    except (OSError, ValueError, TypeError, json.JSONDecodeError) as exc:
        print(json.dumps({'error': str(exc), 'canvas_searched': False}, ensure_ascii=False), file=sys.stderr)
        return 2
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
