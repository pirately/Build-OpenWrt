#!/usr/bin/env python3
"""Generated rules are authoritative; keep private runtime credentials."""
import sys
from pathlib import Path
import yaml
source, target = map(Path, sys.argv[1:])
a, b = (yaml.safe_load(p.read_text()) for p in (source, target))
for key in ('secret', 'proxy-providers', 'proxies'):
    if key in b:
        a[key] = b[key]
# Preserve private URLs for matching providers, without resurrecting deleted providers.
for key, value in a.get('rule-providers', {}).items():
    old = b.get('rule-providers', {}).get(key, {})
    if 'url' in old:
        value['url'] = old['url']
target.write_text(yaml.safe_dump(a, allow_unicode=True, sort_keys=False))
