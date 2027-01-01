#!/usr/bin/env python3
"""Create jbeam-only vehicle zips (preserving internal paths) from BeamNG content/vehicles.

Keeps only .jbeam entries so the Android engine can parse all vehicles/lua without
shipping proprietary executables, models (.dae) or textures (.dds).
"""
import json
import os
import sys
import zipfile

KEEP_EXT = ".jbeam"


def main():
    if len(sys.argv) < 3:
        print("usage: trim_assets.py <src_vehicles_dir> <out_data_dir>")
        sys.exit(2)
    src = os.path.abspath(sys.argv[1])
    out = os.path.abspath(sys.argv[2])
    veh_out = os.path.join(out, "vehicles")
    os.makedirs(veh_out, exist_ok=True)

    zips = sorted(f for f in os.listdir(src) if f.lower().endswith(".zip"))
    kept = 0
    total_bytes = 0
    for f in zips:
        p = os.path.join(src, f)
        try:
            z = zipfile.ZipFile(p)
        except Exception as e:
            print(f"[skip] {f}: {e}")
            continue
        jbeams = [i for i in z.infolist()
                  if i.filename.lower().endswith(KEEP_EXT) and not i.is_dir()]
        if not jbeams:
            continue
        dst = os.path.join(veh_out, f)
        with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as o:
            for i in jbeams:
                o.writestr(i.filename, z.read(i.filename))
        sz = os.path.getsize(dst)
        kept += 1
        total_bytes += sz
        print(f"  {f:45s} {len(jbeams):3d} jbeams  {sz/1024:7.1f} KB")
    z.close()

    info = {
        "source": "BeamNG.drive v0.11.0.1 content/vehicles (jbeam data only)",
        "note": "Only .jbeam files extracted; executables/models/textures excluded.",
        "vehicleArchives": kept,
        "totalBytes": total_bytes,
    }
    with open(os.path.join(out, "assets-info.json"), "w", encoding="utf-8") as fp:
        json.dump(info, fp, ensure_ascii=False, indent=1)
    print(f"DONE: {kept} archives, {total_bytes/1048576:.1f} MB -> {veh_out}")


if __name__ == "__main__":
    main()
