"""Synthetic shotgun fixtures for contamscope tests (no real data). Run from the repo root."""
import os

D = "inst/extdata/shotgun"
os.makedirs(f"{D}/kraken2", exist_ok=True)
os.makedirs(f"{D}/metaphlan_profiles", exist_ok=True)


def kreport(rows, eight=False):
    out = []
    for pct, clade, direct, rank, taxid, depth, name in rows:
        name = "  " * depth + name
        cols = [f"{pct:6.2f}", str(clade), str(direct)] + (["0", "0"] if eight else []) + [rank, str(taxid), name]
        out.append("\t".join(cols))
    return "\n".join(out) + "\n"


ECO = [(0, 0, 0, "P", 1224, 0, "Pseudomonadota"), (0, 0, 0, "C", 1236, 1, "Gammaproteobacteria"),
       (0, 0, 0, "O", 91347, 2, "Enterobacterales"), (0, 0, 0, "F", 543, 3, "Enterobacteriaceae")]
STR = [(0, 0, 0, "P", 1239, 0, "Bacillota"), (0, 0, 0, "C", 91061, 1, "Bacilli"),
       (0, 0, 0, "O", 186826, 2, "Lactobacillales"), (0, 0, 0, "F", 1300, 3, "Streptococcaceae")]


def shift(rows, k, total):
    return [(total, total, d, r, t, depth + k, n) for _, _, d, r, t, depth, n in rows]


# S1: 10 unclassified, Escherichia 30 (genus) + E. coli 50, human 5, virus 5 (standard 6 columns)
s1 = ([(10, 10, 10, "U", 0, 0, "unclassified"), (90, 90, 0, "R", 1, 0, "root"),
       (85, 85, 0, "R1", 131567, 1, "cellular organisms"), (80, 80, 0, "D", 2, 2, "Bacteria")]
      + shift(ECO, 3, 80) + [(80, 80, 30, "G", 561, 7, "Escherichia"), (50, 50, 50, "S", 562, 8, "Escherichia coli"),
                             (5, 5, 0, "D", 2759, 2, "Eukaryota"), (5, 5, 0, "P", 7711, 3, "Chordata"),
                             (5, 5, 0, "G", 9605, 4, "Homo"), (5, 5, 5, "S", 9606, 5, "Homo sapiens"), (5, 5, 5, "R1", 10239, 1, "Viruses")])   # 2025 NCBI: an acellular root
# S2: 5 unclassified, Escherichia 60, Streptococcus 35 (8 columns, --report-minimizer-data)
s2 = ([(5, 5, 5, "U", 0, 0, "unclassified"), (95, 95, 0, "R", 1, 0, "root"), (95, 95, 0, "D", 2, 1, "Bacteria")]
      + shift(ECO, 2, 60) + [(60, 60, 60, "G", 561, 6, "Escherichia")]
      + shift(STR, 2, 35) + [(35, 35, 35, "G", 1301, 6, "Streptococcus")])
# C1 (control): a Bracken report (bracken -w writes no unclassified row): Streptococcus gordonii 80
c1 = ([(80, 80, 0, "R", 1, 0, "root"), (80, 80, 0, "D", 2, 1, "Bacteria")]
      + shift(STR, 2, 80) + [(80, 80, 0, "G", 1301, 6, "Streptococcus"), (80, 80, 80, "S", 1302, 7, "Streptococcus gordonii")])
open(f"{D}/kraken2/S1.kraken2.report.txt", "w", newline="\n").write(kreport(s1))
open(f"{D}/kraken2/S2.kraken2.report.txt", "w", newline="\n").write(kreport(s2, eight=True))
open(f"{D}/kraken2/C1.bracken.kreport", "w", newline="\n").write(kreport(c1))

# taxpasta (taxprofiler) merged table with the same counts
E = "cellular organisms;Bacteria;Pseudomonadota;Gammaproteobacteria;Enterobacterales;Enterobacteriaceae;Escherichia"
ER = "cellular root;domain;phylum;class;order;family;genus"
S = "cellular organisms;Bacteria;Bacillota;Bacilli;Lactobacillales;Streptococcaceae;Streptococcus"
tp = [["taxonomy_id", "name", "rank", "lineage", "rank_lineage", "S1", "S2", "C1"],
      ["0", "unclassified", "no rank", "", "", "10", "5", "20"],
      ["561", "Escherichia", "genus", E, ER, "30", "60", "0"],
      ["562", "Escherichia coli", "species", E + ";Escherichia coli", ER + ";species", "50", "0", "0"],
      ["1301", "Streptococcus", "genus", S, ER, "0", "35", "0"],
      ["1302", "Streptococcus gordonii", "species", S + ";Streptococcus gordonii", ER + ";species", "0", "0", "80"],
      ["9606", "Homo sapiens", "species",
       "cellular organisms;Eukaryota;Opisthokonta;Metazoa;Chordata;Mammalia;Primates;Hominidae;Homo;Homo sapiens",
       "cellular root;domain;clade;kingdom;phylum;class;order;family;genus;species", "5", "0", "0"],
      ["10239", "Viruses", "acellular root", "Viruses", "acellular root", "5", "0", "0"]]
open(f"{D}/taxpasta_kraken2.tsv", "w", newline="\n").write("\n".join("\t".join(r) for r in tp) + "\n")

# taxpasta from MetaPhlAn: cumulative values at every rank (x 1e6), t__ rows merged into taxid 0
tm = [["taxonomy_id", "name", "rank", "lineage", "rank_lineage", "S1", "S2"],
      ["0", "", "", "", "", "900000", "600000"],
      ["2", "Bacteria", "domain", "cellular organisms;Bacteria", "cellular root;domain", "900000", "950000"],
      ["561", "Escherichia", "genus", E, ER, "900000", "600000"],
      ["562", "Escherichia coli", "species", E + ";Escherichia coli", ER + ";species", "900000", "600000"],
      ["1301", "Streptococcus", "genus", S, ER, "0", "350000"],
      ["1302", "Streptococcus gordonii", "species", S + ";Streptococcus gordonii", ER + ";species", "0", "350000"]]
open(f"{D}/taxpasta_metaphlan.tsv", "w", newline="\n").write("\n".join("\t".join(r) for r in tm) + "\n")

# MetaPhlAn merged relative abundances (%)
EC = "k__Bacteria|p__Pseudomonadota|c__Gammaproteobacteria|o__Enterobacterales|f__Enterobacteriaceae|g__Escherichia"
SG = "k__Bacteria|p__Bacillota|c__Bacilli|o__Lactobacillales|f__Streptococcaceae|g__Streptococcus"
mm = ["#mpa_vJun23_CHOCOPhlAnSGB_202403", "clade_name\tNCBI_tax_id\tS1_profile\tS2_profile\tC1_profile",
      "UNCLASSIFIED\t-1\t10.0\t5.0\t20.0",
      "k__Bacteria\t2\t90.0\t95.0\t80.0",
      f"{EC}\t2|1224|1236|91347|543|561\t90.0\t60.0\t0.0",
      f"{EC}|s__Escherichia_coli\t2|1224|1236|91347|543|561|562\t90.0\t60.0\t0.0",
      f"{EC}|s__Escherichia_coli|t__SGB10068\t2|1224|1236|91347|543|561|562|\t90.0\t60.0\t0.0",
      f"{SG}\t2|1239|91061|186826|1300|1301\t0.0\t35.0\t80.0",
      f"{SG}|s__Streptococcus_gordonii\t2|1239|91061|186826|1300|1301|1302\t0.0\t35.0\t80.0"]
open(f"{D}/metaphlan_merged.tsv", "w", newline="\n").write("\n".join(mm) + "\n")


def profile(sample, rows):
    head = ["#mpa_vJun23_CHOCOPhlAnSGB_202403", f"#/usr/bin/metaphlan {sample}.fastq -t rel_ab_w_read_stats",
            "#SampleID\tMetaphlan_Analysis", "#estimated_reads_mapped_to_known_clades:900",
            "#clade_name\tclade_taxid\trelative_abundance\tcoverage\testimated_number_of_reads_from_the_clade"]
    return "\n".join(head + ["\t".join(map(str, r)) for r in rows]) + "\n"


open(f"{D}/metaphlan_profiles/S1.metaphlan_profile.txt", "w", newline="\n").write(profile("S1", [
    ("UNCLASSIFIED", -1, 10.0, "-", 100), ("k__Bacteria", 2, 90.0, "-", 900),
    (f"{EC}|s__Escherichia_coli", "2|562", 90.0, "-", 900), (f"{EC}|s__Escherichia_coli|t__SGB10068", "2|562|", 90.0, "-", 900)]))
open(f"{D}/metaphlan_profiles/C1.metaphlan_profile.txt", "w", newline="\n").write(profile("C1", [
    ("UNCLASSIFIED", -1, 20.0, "-", 250), ("k__Bacteria", 2, 80.0, "-", 1000),
    (f"{SG}|s__Streptococcus_gordonii", "2|1302", 80.0, "-", 1000)]))
print("fixtures written")
