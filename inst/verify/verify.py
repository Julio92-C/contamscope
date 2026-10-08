"""Independent re-computation of contamscope's key numbers (pandas; shares no code with the R engine).

Reads <out_dir>/standard (raw tables in the standard format, the sample sheet, the filter settings and the decontam
removals) and <out_dir>/findings.json. It re-applies the filter and recomputes, for every classification and group:
libraries, genera, median reads, top genus and its abundance, the core, the genera shared by all groups but the
last, the high-load shares, and the retained share of tissue reads. Writes verify_results.csv; exit code 1 on any
failure.
Usage: python verify.py <out_dir>
"""
import json
import pathlib
import sys

import pandas as pd

out = pathlib.Path(sys.argv[1])
std = out / "standard"
P = json.loads((std / "params.json").read_text(encoding="utf-8"))
F = {f["id"]: f for f in json.loads((out / "findings.json").read_text(encoding="utf-8"))}
S = pd.read_csv(std / "samples.tsv", sep="\t", dtype=str, keep_default_na=False)
GROUP = {r.sample_code: r.group for r in S.itertuples() if r.group != ""}
rows = []


def check(fid, mine, tol=1e-6):
    f = F.get(fid)
    if f is None or f["value"] is None:
        return
    theirs = f["value"]
    if isinstance(theirs, bool) or isinstance(mine, str) or isinstance(theirs, str):
        ok = str(mine) == str(theirs)
    else:
        ok = abs(float(mine) - float(theirs)) <= tol
    rows.append({"id": fid, "independent": mine, "pipeline": theirs, "pass": "TRUE" if ok else "FALSE"})


def load(stem):
    c = pd.read_csv(std / f"{stem}_counts.tsv", sep="\t", index_col=0)
    lin = pd.read_csv(std / f"{stem}_lineage.tsv", sep="\t", index_col=0, dtype=str, keep_default_na=False)
    lin = lin.where(lin != "", None)
    c.columns = [str(x) for x in c.columns]
    return c, lin.reindex(c.index)


def filtered(c, lin, removed):
    keep = lin["domain"].isin(["Bacteria", "Archaea"])
    c, lin = c[keep], lin[keep]
    c = c.where(c >= P["min_reads_taxon"], 0)
    nz = c.sum(axis=1) > 0
    c, lin = c[nz], lin[nz]
    keep = ~lin["genus"].isin(P["remove_genera"]) & ~lin["genus"].isin(removed) & ~lin["species"].isin(removed)
    return c[keep], lin[keep]


for cid, method in P["methods"].items():
    raw, raw_lin = load(cid)
    tissue = [x for x in raw.columns if x in GROUP]
    removed = [x for x in (std / f"{cid}_removed.txt").read_text(encoding="utf-8").splitlines() if x]
    if method == "precomputed":
        c, lin = filtered(*load(f"{cid}_dec"), [])
    else:
        c, lin = filtered(raw, raw_lin, removed)
    total = raw[tissue].to_numpy().sum()
    check(f"{cid}|steps|retained|pct", round(100 * c[tissue].to_numpy().sum() / max(total, 1), 4), 1e-3)
    depth = c[tissue].sum()
    libs = [x for x in tissue if depth[x] >= P["min_lib_reads"]]
    g = lin["genus"]
    gen = c.loc[g.notna(), libs].groupby(g[g.notna()]).sum()
    gen = gen[gen.sum(axis=1) > 0]
    rel = gen / gen.sum().clip(lower=1)
    sets = {}
    for grp in P["groups"]:
        gl = [x for x in libs if GROUP[x] == grp]
        check(f"{cid}|{grp}|libraries", len(gl))
        present = set(gen.index[(gen[gl] > 0).any(axis=1)]) if gl else set()
        sets[grp] = present
        check(f"{cid}|{grp}|genera", len(present))
        if not gl:
            continue
        check(f"{cid}|{grp}|median_reads", float(depth[gl].median()))
        if len(gen) == 0:
            # the engine emits top-genus findings only when the group has a top genus; if it did, that disagrees
            for suffix in ("top_genus", "top_genus_pct"):
                check(f"{cid}|{grp}|{suffix}", "")
            continue
        mean = rel[gl].mean(axis=1).sort_values(ascending=False, kind="mergesort")
        check(f"{cid}|{grp}|top_genus", mean.index[0])
        check(f"{cid}|{grp}|top_genus_pct", round(100 * float(mean.iloc[0]), 4), 1e-3)
        prefix = f"{cid}|{grp}|high_load_share|"
        for fid in [k for k in F if k.startswith(prefix)]:
            genus = fid[len(prefix):]
            share = float((rel.loc[genus, gl] > P["high_load"]).mean()) if genus in rel.index else 0.0
            check(fid, round(share, 4), 1e-3)
    check(f"{cid}|core", len(set.intersection(*sets.values())))
    check(f"{cid}|shared_all_but_last", len(set.intersection(*[sets[x] for x in P["groups"][:-1]])))

pd.DataFrame(rows, columns=["id", "independent", "pipeline", "pass"]).to_csv(out / "verify_results.csv", index=False)
n_fail = sum(r["pass"] == "FALSE" for r in rows)
print(f"{len(rows) - n_fail} of {len(rows)} checks passed; {n_fail} failed")
sys.exit(1 if n_fail else 0)
