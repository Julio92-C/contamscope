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
groups_all = json.loads((out / "standard" / "params.json").read_text(encoding="utf-8"))["groups"]
index = pd.read_csv(figs / "figures.csv", dtype=str, keep_default_na=False)
steps = pd.read_csv(out / "filter_steps.csv")
gl = pd.read_csv(out / "groups.csv", keep_default_na=False, na_values=[""])
bg = pd.read_csv(out / "genus_by_group.csv", keep_default_na=False, na_values=[""])
core = pd.read_csv(out / "core.csv", keep_default_na=False, na_values=[""])
rows = []


def check(cid, mine, theirs, tol=1e-6):
    if isinstance(mine, str) or isinstance(theirs, str):
        ok = str(mine) == str(theirs)
    else:
        ok = abs(float(mine) - float(theirs)) <= tol
    rows.append({"id": cid, "independent": mine, "pipeline": theirs, "pass": "TRUE" if ok else "FALSE"})


def present(cid, expected, found):
    """Completeness: the set the engine's CSVs say should be there equals the set the figure data has."""
    check(cid, "|".join(sorted(expected)), "|".join(sorted(found)))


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

d04 = pd.concat([d for _, d in written("04")], ignore_index=True) if any(True for _ in written("04")) else pd.DataFrame()
# completeness (04): every classification in filter_steps.csv is plotted, with every one of its steps
present("04|classifications|present", set(steps["classification"]), set(d04.get("classification", [])))
for cls, st in steps.groupby("classification"):
    got = d04[d04["classification"] == cls] if len(d04) else d04
    present(f"04|{cls}|steps|present", set(st["step"]), set(got.get("step", [])))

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

# completeness (05): every (classification, group) with analysis libraries in groups.csv has bars
d05 = [d for _, d in written("05")]
d05 = pd.concat(d05, ignore_index=True) if d05 else pd.DataFrame(columns=["classification", "group"])
have = gl[gl["libraries"] > 0]
present("05|classification_group|present", {f"{c}/{g}" for c, g in zip(have["classification"], have["group"])},
        {f"{c}/{g}" for c, g in zip(d05["classification"], d05["group"])})

for stem, d in written("07"):
    for cls, sub in d.groupby("classification"):
        ref_core = list(core[core["classification"] == cls]["genus"])[:50]
        check(f"{stem}|{cls}|genera", "|".join(ref_core), "|".join(dict.fromkeys(sub["genus"])))
        g = bg[bg["classification"] == cls].set_index(["genus", "group"])["mean_rel"]
        for r in sub.itertuples():
            check(f"{stem}|{cls}|{r.genus}|{r.group}|pct", 100 * float(g[(r.genus, r.group)]), float(r.pct))

# completeness (07): every classification with core genera has min(50, n_core) x n_groups rows; an empty core has none
d07 = [d for _, d in written("07")]
d07 = pd.concat(d07, ignore_index=True) if d07 else pd.DataFrame(columns=["classification"])
for cls in sorted(set(steps["classification"])):
    n_core = int((core["classification"] == cls).sum())
    check(f"07|{cls}|rows|present", min(50, n_core) * len(groups_all) if n_core else 0, int((d07["classification"] == cls).sum()))

pd.DataFrame(rows, columns=["id", "independent", "pipeline", "pass"]).to_csv(figs / "verify_figures.csv", index=False)
n_fail = sum(r["pass"] == "FALSE" for r in rows)
print(f"{len(rows) - n_fail} of {len(rows)} figure checks passed; {n_fail} failed")
sys.exit(1 if n_fail else 0)
