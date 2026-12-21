"""Independent re-computation of contamscope's key numbers (pandas; shares no code with the R engine).

Reads <out_dir>/standard (raw tables in the standard format, the sample sheet, the filter settings and the decontam
removals) and <out_dir>/findings.json. It re-applies the filter and recomputes, for every classification and group:
libraries, patients, genera, median reads, top genus and its abundance, the core, the genera shared by all groups
but the last, the high-load shares, and every read-accounting step as a share of sample reads (and that the
reported steps add up to 100%). Composition is computed per patient, not per library: each patient's libraries are
averaged into one profile first, so a patient who gave nine libraries does not weigh nine times. It does not
recompute decontam scores, the robustness verdicts or the per-patient checks.
Writes verify_results.csv; exit code 1 on any failure.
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
PATIENT = {r.sample_code: r.patient for r in S.itertuples()}
rows = []


def pat_key(lib):
    """The column a library collapses into: its patient, or itself when the patient is unknown."""
    p = PATIENT.get(lib, "")
    return f"p:{p}" if p != "" else f".lib:{lib}"


def by_patient(rel, cols):
    """One column per patient, holding the mean of that patient's libraries."""
    sub = rel.reindex(columns=cols)
    return sub.T.groupby([pat_key(c) for c in cols], sort=True).mean().T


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


def reads_where(c, keep, cols):
    return reads(c[keep], cols)


def nonbacterial(c, lin, a, sample_libs, shotgun):
    """Reads that are not Bacteria/Archaea; split into unclassified, host and other for shotgun tables."""
    allr = reads(c, sample_libs) - reads(a[0], sample_libs)
    if not shotgun:
        return {"non-bacterial / unassigned": allr}
    un = reads_where(c, lin["domain"].isin(["unassigned"]), sample_libs)
    host = reads_where(c, ~lin["domain"].isin(["Bacteria", "Archaea", "unassigned"]) & lin["phylum"].isin(["Chordata"]), sample_libs)
    return {"unclassified": un, "host": host, "other non-bacterial": allr - un - host}


def lib_floor(lib):
    """The depth floor for one library: one number for every group, or one per group."""
    m = P["min_lib_reads"]
    if not isinstance(m, dict):
        return float(m)
    g = GROUP.get(lib)
    if g in m:
        return float(m[g])
    return float(m["default"]) if "default" in m else max(float(v) for v in m.values())


def stages(c, lin, removed):
    """The filter stages: prokaryotes, taxon read minimum, named taxa, decontam removals."""
    keep = lin["domain"].isin(["Bacteria", "Archaea"])
    a = (c[keep], lin[keep])
    b = a[0].where(a[0] >= P["min_reads_taxon"], 0)
    nz = b.sum(axis=1) > 0
    b = (b[nz], a[1][nz])
    # genus and species are named separately: a genus may hold both a removed commensal and a kept pathogen
    keep = ~b[1]["genus"].isin(P["remove_genera"]) & ~b[1]["species"].isin(P.get("remove_species", []))
    g = (b[0][keep], b[1][keep])
    # decontam removals name genera, species or (at ASV level) the table's own rows
    keep = ~g[1]["genus"].isin(removed) & ~g[1]["species"].isin(removed) & ~g[0].index.isin(removed)
    return a, b, g, (g[0][keep], g[1][keep])


def reads(c, cols):
    return float(c.reindex(columns=cols, fill_value=0).to_numpy().sum())


for cid, method in P["methods"].items():
    raw, raw_lin = load(cid)
    sample_libs = [x for x in raw.columns if x in GROUP]
    removed = [x for x in (std / f"{cid}_removed.txt").read_text(encoding="utf-8").splitlines() if x]
    total = reads(raw, sample_libs)
    shotgun = bool(P.get("shotgun", {}).get(cid, False))
    if method == "precomputed":
        dec = load(f"{cid}_dec")
        a, b, _, filt = stages(*dec, [])
        removed_reads = {"decontam (precomputed)": total - reads(dec[0], sample_libs),
                         **nonbacterial(dec[0], dec[1], a, sample_libs, shotgun),
                         "taxon below read minimum": reads(a[0], sample_libs) - reads(b[0], sample_libs),
                         "removed genera": reads(b[0], sample_libs) - reads(filt[0], sample_libs)}
    else:
        a, b, g2, filt = stages(raw, raw_lin, removed)
        removed_reads = {**nonbacterial(raw, raw_lin, a, sample_libs, shotgun),
                         "taxon below read minimum": reads(a[0], sample_libs) - reads(b[0], sample_libs),
                         "removed genera": reads(b[0], sample_libs) - reads(g2[0], sample_libs),
                         "decontam": reads(g2[0], sample_libs) - reads(filt[0], sample_libs)}
        if P.get("scrub", {}).get(cid, False):
            # SCRuB is a model fit, not recomputed here: check it only removed reads from samples and left the
            # controls alone, then account for what it removed
            sc = load(f"{cid}_scrub")
            pre = filt[0].reindex(index=sc[0].index, columns=sc[0].columns, fill_value=0)
            ctl = [x for x in sc[0].columns if x not in GROUP]
            ok = bool(sc[0].index.isin(filt[0].index).all() and (sc[0] <= pre).all().all()
                      and (sc[0][ctl] == pre[ctl]).all().all())
            rows.append({"id": f"{cid}|scrub_only_removes", "independent": True, "pipeline": ok,
                         "pass": "TRUE" if ok else "FALSE"})
            removed_reads["SCRuB"] = reads(filt[0], sample_libs) - reads(sc[0], sample_libs)
            filt = sc
    c, lin = filt
    depth = c.reindex(columns=sample_libs, fill_value=0).sum()
    libs = [x for x in sample_libs if depth[x] >= lib_floor(x)]
    removed_reads["libraries below depth"] = reads(c, [x for x in sample_libs if x not in libs])
    removed_reads["retained"] = reads(c, libs)
    for step, n in removed_reads.items():
        check(f"{cid}|steps|{step}|pct", round(100 * n / max(total, 1), 4), 1e-3)
    reported = [f["value"] for k, f in F.items() if k.startswith(f"{cid}|steps|") and k.endswith("|pct")]
    if reported:
        ok = abs(sum(reported) - 100) <= 1e-2
        rows.append({"id": f"{cid}|steps|sum_pct", "independent": 100, "pipeline": round(sum(reported), 4),
                     "pass": "TRUE" if ok else "FALSE"})
    g = lin["genus"]
    gen = c.loc[g.notna(), libs].groupby(g[g.notna()]).sum()
    gen = gen[gen.sum(axis=1) > 0]
    rel = gen / gen.sum().clip(lower=1)
    sets = {}
    for grp in P["groups"]:
        gl = [x for x in libs if GROUP[x] == grp]
        check(f"{cid}|{grp}|libraries", len(gl))
        check(f"{cid}|{grp}|patients", len({PATIENT[x] for x in gl if PATIENT.get(x, "") != ""}))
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
        # collapse to one column per patient before averaging, so the group mean is a mean over people
        pm = by_patient(rel, gl)
        mean = pm.mean(axis=1).sort_values(ascending=False, kind="mergesort")
        check(f"{cid}|{grp}|top_genus", mean.index[0])
        check(f"{cid}|{grp}|top_genus_pct", round(100 * float(mean.iloc[0]), 4), 1e-3)
        prefix = f"{cid}|{grp}|high_load_share|"
        for fid in [k for k in F if k.startswith(prefix)]:
            genus = fid[len(prefix):]
            share = float((pm.loc[genus] > P["high_load"]).mean()) if genus in pm.index else 0.0
            check(fid, round(share, 4), 1e-3)
    check(f"{cid}|core", len(set.intersection(*sets.values())))
    check(f"{cid}|shared_all_but_last", len(set.intersection(*[sets[x] for x in P["groups"][:-1]])))

pd.DataFrame(rows, columns=["id", "independent", "pipeline", "pass"]).to_csv(out / "verify_results.csv", index=False)
n_fail = sum(r["pass"] == "FALSE" for r in rows)
print(f"{len(rows) - n_fail} of {len(rows)} checks passed; {n_fail} failed")
sys.exit(1 if n_fail else 0)
