"""Independent check of contamscope figure data (pandas; shares no code with the R engine).

Recomputes figures 04 (reads removed), 05 (top genera per group) and 07 (core heatmap) from the engine's CSVs in
<out_dir> (filter_steps.csv, genus_by_group.csv, core.csv, standard/params.json) and compares them with the data
CSVs listed in <figures_dir>/figures.csv. Writes <figures_dir>/verify_figures.csv; exit code 1 on any failure.
Usage: python verify_figures.py <out_dir> <figures_dir>
"""
import json
import pathlib
import sys

import pandas as pd

out = pathlib.Path(sys.argv[1])
figs = pathlib.Path(sys.argv[2])
N = int(json.loads((out / "standard" / "params.json").read_text(encoding="utf-8"))["top_n"])
index = pd.read_csv(figs / "figures.csv", dtype=str, keep_default_na=False)
steps = pd.read_csv(out / "filter_steps.csv")
bg = pd.read_csv(out / "genus_by_group.csv", keep_default_na=False, na_values=[""])
core = pd.read_csv(out / "core.csv", keep_default_na=False, na_values=[""])
rows = []


def check(cid, mine, theirs, tol=1e-6):
    if isinstance(mine, str) or isinstance(theirs, str):
        ok = str(mine) == str(theirs)
    else:
        ok = abs(float(mine) - float(theirs)) <= tol
    rows.append({"id": cid, "independent": mine, "pipeline": theirs, "pass": "TRUE" if ok else "FALSE"})


def written(fid):
    sel = index[(index["id"] == fid) & (index["status"] == "written")]
    for r in sel.itertuples():
        stem = r.file[:-4]
        yield stem, pd.read_csv(figs / r.data_file, keep_default_na=False, na_values=[""])


for stem, d in written("04"):
    for cls, sub in d.groupby("classification"):
        ref = steps[steps["classification"] == cls].set_index("step")["pct"]
        for r in sub.itertuples():
            check(f"{stem}|{cls}|{r.step}|pct", float(ref[r.step]), float(r.pct))
        check(f"{stem}|{cls}|sum_pct", 100.0, float(sub["pct"].sum()))

for stem, d in written("05"):
    for (cls, grp), sub in d.groupby(["classification", "group"]):
        g = bg[(bg["classification"] == cls) & (bg["group"] == grp)]
        top = g.sort_values("mean_rel", ascending=False, kind="mergesort").head(N)
        top = top[top["mean_rel"] > 0]
        mine = sub[sub["genus"] != "Other"]
        check(f"{stem}|{cls}|{grp}|genera", "|".join(sorted(top["genus"])), "|".join(sorted(mine["genus"])))
        ref = dict(zip(top["genus"], 100 * top["mean_rel"]))
        for r in mine.itertuples():
            check(f"{stem}|{cls}|{grp}|{r.genus}|pct", ref.get(r.genus, float("nan")), float(r.pct))
        other = 100 * g.loc[~g["genus"].isin(top["genus"]), "mean_rel"].sum()
        check(f"{stem}|{cls}|{grp}|Other|pct", other, float(sub.loc[sub["genus"] == "Other", "pct"].sum()))

for stem, d in written("07"):
    for cls, sub in d.groupby("classification"):
        ref_core = list(core[core["classification"] == cls]["genus"])[:50]
        check(f"{stem}|{cls}|genera", "|".join(ref_core), "|".join(dict.fromkeys(sub["genus"])))
        g = bg[bg["classification"] == cls].set_index(["genus", "group"])["mean_rel"]
        for r in sub.itertuples():
            check(f"{stem}|{cls}|{r.genus}|{r.group}|pct", 100 * float(g[(r.genus, r.group)]), float(r.pct))

pd.DataFrame(rows, columns=["id", "independent", "pipeline", "pass"]).to_csv(figs / "verify_figures.csv", index=False)
n_fail = sum(r["pass"] == "FALSE" for r in rows)
print(f"{len(rows) - n_fail} of {len(rows)} figure checks passed; {n_fail} failed")
sys.exit(1 if n_fail else 0)
