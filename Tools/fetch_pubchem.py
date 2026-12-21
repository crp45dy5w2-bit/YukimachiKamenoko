#!/usr/bin/env python3
"""drugs_source.json の薬について、PubChem から構造（2D・3D の SDF）と分子式・分子量を取ってきて、
アプリに入れる YukimachiKamenoko/Drugs.json を作る。

使い方:  python3 Tools/fetch_pubchem.py
（PubChem は1秒に5回までなので、ゆっくり取ってくる）
"""
import json, os, sys, time, urllib.parse, urllib.request, urllib.error

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Tools", "drugs_source.json")
OUT = os.path.join(ROOT, "YukimachiKamenoko", "Drugs.json")
BASE = "https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound"


def get(url):
    for attempt in range(4):
        try:
            time.sleep(0.25)
            req = urllib.request.Request(url, headers={"User-Agent": "YukimachiKamenoko-builder"})
            with urllib.request.urlopen(req, timeout=30) as r:
                return r.read().decode("utf-8")
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            time.sleep(1.5 * (attempt + 1))
        except Exception:
            time.sleep(1.5 * (attempt + 1))
    return None


def main():
    src = json.load(open(SRC, encoding="utf-8"))
    out = []
    for d in src:
        name = urllib.parse.quote(d["en"])
        cids = get(f"{BASE}/name/{name}/cids/TXT")
        if not cids:
            print("見つからない:", d["en"], file=sys.stderr)
            continue
        cid = int(cids.split()[0])
        props = json.loads(get(f"{BASE}/cid/{cid}/property/MolecularFormula,MolecularWeight,IUPACName,Title/JSON"))
        p = props["PropertyTable"]["Properties"][0]
        sdf2 = get(f"{BASE}/cid/{cid}/SDF?record_type=2d")
        sdf3 = get(f"{BASE}/cid/{cid}/SDF?record_type=3d")
        # SDF の最初の分子（M  END まで）だけ残す
        cut = lambda s: s.split("M  END")[0] + "M  END\n" if s else None
        out.append({**d, "cid": cid, "title": p.get("Title", d["en"]),
                    "formula": p["MolecularFormula"], "weight": float(p["MolecularWeight"]),
                    "iupac": p.get("IUPACName", ""), "mol2d": cut(sdf2), "mol3d": cut(sdf3)})
        print(f"{d['ja']:<16} CID {cid:<10} {p['MolecularFormula']:<14} 3D:{'あり' if sdf3 else 'なし'}")
    json.dump(out, open(OUT, "w", encoding="utf-8"), ensure_ascii=False, indent=0)
    print(f"\n{len(out)} 件 → {OUT}  ({os.path.getsize(OUT) // 1024} KB)")


if __name__ == "__main__":
    main()
