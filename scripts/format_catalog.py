#!/usr/bin/env python3
"""Formats config/models.catalog.json (and the app's bundled copy) in its hand-written
style: short or scalar-only objects and arrays on one line, everything else expanded.
    scripts/format_catalog.py [files...]   (default: both catalog copies)"""
import json
import os
import sys


def scalar(v):
    return not isinstance(v, (dict, list))


def inline(v):
    if isinstance(v, list):
        return "[" + ", ".join(json.dumps(x, ensure_ascii=False) for x in v) + "]"
    if not v:
        return "{}"
    return "{ " + ", ".join(f"{json.dumps(k, ensure_ascii=False)}: {json.dumps(x, ensure_ascii=False)}" for k, x in v.items()) + " }"


def fmt(v, ind, key, parent_array):
    if scalar(v):
        return json.dumps(v, ensure_ascii=False)
    items = v if isinstance(v, list) else list(v.values())
    if all(scalar(x) for x in items):
        s = inline(v)
        key_len = len(key) + 4 if key else 0
        short_params = key == "params" and len(v) <= 5
        if isinstance(v, list) or parent_array or ind + key_len + len(s) <= 76 or short_params:
            return s
    pad = " " * (ind + 2)
    if isinstance(v, list):
        return "[\n" + ",\n".join(pad + fmt(x, ind + 2, None, True) for x in v) + "\n" + " " * ind + "]"
    body = ",\n".join(f"{pad}{json.dumps(k, ensure_ascii=False)}: {fmt(x, ind + 2, k, False)}" for k, x in v.items())
    return "{\n" + body + "\n" + " " * ind + "}"


root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
files = sys.argv[1:] or [os.path.join(root, "config/models.catalog.json"),
                         os.path.join(root, "app/assets/config/models.catalog.json")]
for path in files:
    with open(path) as f:
        data = json.load(f)
    with open(path, "w") as f:
        f.write(fmt(data, 0, None, False) + "\n")
