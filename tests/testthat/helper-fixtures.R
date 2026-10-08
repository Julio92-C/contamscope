# Small pipeline-format fixtures, written once per session to tempdir()
fx_dir <- function() {
  d <- file.path(tempdir(), "cs_fixtures")
  if (dir.exists(d)) return(d)
  w <- function(path, rows) {
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
    writeLines(vapply(rows, paste, "", collapse = "\t"), path)
  }
  w(file.path(d, "samples.tsv"), list(
    c("code", "grp", "ctrl", "pt", "bt", "dna"),
    c("S1", "N", "FALSE", "P1", "B1", "10"), c("S2", "N", "FALSE", "P2", "B1", "12"),
    c("S3", "T", "FALSE", "P1", "B2", "5"), c("S4", "T", "FALSE", "P2", "B2", "6"),
    c("C1", "", "TRUE", "", "B1", ""), c("C2", "", "TRUE", "", "B2", "")))
  asv <- list(c("ASV_ID", "S1", "S2", "S3", "S4", "C1", "C2"),
              c("a1", "100", "80", "50", "40", "0", "0"), c("a2", "30", "20", "60", "70", "5", "0"),
              c("a3", "0", "0", "0", "0", "40", "30"), c("a4", "500", "400", "300", "200", "10", "10"))
  w(file.path(d, "amp/dada2/ASV_table.tsv"), asv)
  w(file.path(d, "amp/decontam/decontaminated.tsv"), asv[-4])
  w(file.path(d, "amp/dada2/ASV_tax_species.user.tsv"), list(
    c("ASV_ID", "Kingdom", "Phylum", "Class", "Order", "Family", "Genus", "Species", "confidence"),
    c("a1", "Bacteria", "Bacillota", "Bacilli", "Bacillales", "Staphylococcaceae", "Staphylococcus", "hominis", "1"),
    c("a2", "Bacteria", "Bacillota", "Bacilli", "Lactobacillales", "Streptococcaceae", "Streptococcus", "", "1"),
    c("a3", "Bacteria", "Pseudomonadota", "Gammaproteobacteria", "Pseudomonadales", "Moraxellaceae", "Acinetobacter", "", "1"),
    c("a4", "Bacteria", "", "", "", "", "", "", "0.5")))
  w(file.path(d, "amp/kraken2/ASV_tax.ehomd.kraken2.tsv"), list(
    c("ASV_ID", "D", "P", "C", "O", "F", "G", "S", "lowest_match"),
    c("a1", "", "", "", "", "", "", "", "Staphylococcus hominis (taxid 15)"),
    c("a2", "", "", "", "", "", "", "", "Haemophilus (taxid 21)"),
    c("a3", "", "", "", "", "", "", "", "unclassified (taxid 0)"),
    c("a4", "", "", "", "", "", "", "", "unclassified (taxid 0)")))
  w(file.path(d, "amp/kraken2/ASV_tax.ehomd.kraken2.report.txt"), list(
    c(" 10.00", "10", "10", "U", "0", "unclassified"), c(" 90.00", "90", "0", "R", "1", "root"),
    c(" 90.00", "90", "0", "D", "2", "  Bacteria"), c(" 60.00", "60", "0", "P", "10", "    Bacillota"),
    c(" 60.00", "60", "0", "C", "11", "      Bacilli"), c(" 60.00", "60", "0", "O", "12", "        Bacillales"),
    c(" 60.00", "60", "0", "F", "13", "          Staphylococcaceae"),
    c(" 60.00", "60", "0", "G", "14", "            Staphylococcus"),
    c(" 60.00", "60", "60", "S", "15", "              Staphylococcus hominis"),
    c(" 30.00", "30", "0", "P", "20", "    Pseudomonadota"), c(" 30.00", "30", "30", "G", "21", "      Haemophilus")))
  w(file.path(d, "wf/abundance_table_species.tsv"), list(
    c("tax", "S1", "S2", "S3", "C1", "total"),
    c("Bacteria;Bacteria_none;Bacillota;Bacilli;Bacillales;Staphylococcaceae;Staphylococcus;Staphylococcus hominis", "50", "40", "30", "0", "120"),
    c("Bacteria;Bacteria_none;Pseudomonadota;Gammaproteobacteria;Enterobacterales;Enterobacteriaceae;Escherichia;Escherichia coli", "5", "3", "2", "60", "70"),
    c("Unclassified", "10", "10", "10", "10", "40")))
  w(file.path(d, "generic/counts.tsv"), list(
    c("feature", "taxonomy", "S1", "S2", "S3", "S4", "C1", "C2"),
    c("f1", "d__Bacteria;p__Bacillota;c__Bacilli;o__Bacillales;f__Staphylococcaceae;g__Staphylococcus;s__Staphylococcus hominis", "10", "20", "30", "40", "0", "1"),
    c("f2", "d__Bacteria;p__Bacillota;c__Bacilli;o__Bacillales;f__Staphylococcaceae;g__Staphylococcus;s__Staphylococcus hominis", "1", "1", "1", "1", "0", "0"),
    c("f3", "d__Bacteria;p__Pseudomonadota;c__;o__;f__;g__Ralstonia;s__", "5", "5", "5", "5", "50", "40")))
  writeLines(paste0('{"id":"t","format":"Biological Observation Matrix 1.0.0","type":"OTU table",',
    '"matrix_type":"sparse","shape":[2,2],',
    '"rows":[{"id":"o1","metadata":{"taxonomy":["k__Bacteria","p__Bacillota","c__Bacilli","o__Bacillales",',
    '"f__Staphylococcaceae","g__Staphylococcus","s__"]}},{"id":"o2","metadata":null}],',
    '"columns":[{"id":"S1","metadata":null},{"id":"S2","metadata":null}],',
    '"data":[[0,0,5],[0,1,7],[1,1,3]]}'), file.path(d, "toy.biom"))
  w(file.path(d, "html/dada2/ASV_table.tsv"), asv)
  writeLines(c("<!DOCTYPE html>", "<html><body>Not found</body></html>"),
             file.path(d, "html/dada2/ASV_tax_species.user.tsv"))
  d
}

fx_config <- function(classifications, extra = list()) {
  d <- fx_dir()
  cfg <- utils::modifyList(list(project = "fx", sample_sheet = "samples.tsv",
    columns = list(sample_code = "code", group = "grp", is_control = "ctrl", patient = "pt", batch = "bt", dna_conc = "dna"),
    groups = c("N", "T"), classifications = classifications,
    filter = list(min_reads_taxon = 1, min_lib_reads = 10)), extra)
  path <- tempfile(tmpdir = d, fileext = ".yml")
  yaml::write_yaml(cfg, path)
  path
}
