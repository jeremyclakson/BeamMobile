#!/usr/bin/env python3
"""Split a directory into <2GB chunks for GitHub Release upload, with a JSON manifest.

No compression: game assets are mostly already-compressed zip/dds/dae, so splitting
raw bytes is fast and lossless. Every file fits wholly inside one chunk (max file < chunk size).
"""
import json
import os
import sys

CHUNK_LIMIT = 1900 * 1024 * 1024  # 1.8 GiB, safely under GitHub's 2 GB per-asset limit


def main():
    if len(sys.argv) < 3:
        print("usage: split_game.py <src_dir> <out_dir>")
        sys.exit(2)
    src = os.path.abspath(sys.argv[1])
    out = os.path.abspath(sys.argv[2])
    os.makedirs(out, exist_ok=True)

    files = []
    for root, _, names in os.walk(src):
        for name in sorted(names):
            full = os.path.join(root, name)
            rel = os.path.relpath(full, src).replace("\\", "/")
            files.append((rel, full, os.path.getsize(full)))
    files.sort(key=lambda x: x[0])
    print(f"files={len(files)} total={sum(f[2] for f in files)/1048576:.1f} MB")

    chunks = []          # list of dicts {name, size, files:[rel...]}
    manifest_files = {}  # rel -> {size, chunk, offset}
    cur_idx = -1
    cur_used = 0
    cur_file = None

    def new_chunk():
        nonlocal cur_idx, cur_used, cur_file
        if cur_file:
            cur_file.close()
            cur_file = None
        cur_idx += 1
        cur_used = 0
        name = f"game.part{cur_idx+1:02d}.bin"
        chunks.append({"name": name, "size": 0, "files": []})
        cur_file = open(os.path.join(out, name), "wb")

    for rel, full, size in files:
        if size > CHUNK_LIMIT:
            print(f"ERROR: file too large for one chunk: {rel} ({size})")
            sys.exit(3)
        if cur_idx < 0 or cur_used + size > CHUNK_LIMIT:
            new_chunk()
        offset = cur_used
        with open(full, "rb") as f:
            while True:
                buf = f.read(8 * 1024 * 1024)
                if not buf:
                    break
                cur_file.write(buf)
        cur_used += size
        chunks[-1]["size"] = cur_used
        chunks[-1]["files"].append(rel)
        manifest_files[rel] = {"size": size, "chunk": cur_idx + 1, "offset": offset}

    if cur_file:
        cur_file.close()

    manifest = {
        "format": "beammobile-game-split-v1",
        "chunkLimit": CHUNK_LIMIT,
        "chunkSizeBytes": CHUNK_LIMIT,
        "totalFiles": len(files),
        "totalBytes": sum(f[2] for f in files),
        "chunks": chunks,
        "files": manifest_files,
    }
    with open(os.path.join(out, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
    print(f"chunks={len(chunks)}")
    for c in chunks:
        print(f"  {c['name']}  {c['size']/1048576:.1f} MB  files={len(c['files'])}")


if __name__ == "__main__":
    main()
