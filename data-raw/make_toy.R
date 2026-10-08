# Builds inst/extdata/toy (synthetic). Run from the repo root:
#   "/c/Program Files/R/R-4.5.0/bin/Rscript.exe" data-raw/make_toy.R
set.seed(20261007)
out <- "inst/extdata/toy"
dir.create(out, recursive = TRUE, showWarnings = FALSE)
L <- function(p, c, o, f, g) paste("Bacteria", p, c, o, f, g, sep = ";")
lin <- c(
  Staphylococcus = L("Bacillota", "Bacilli", "Bacillales", "Staphylococcaceae", "Staphylococcus"),
  Streptococcus = L("Bacillota", "Bacilli", "Lactobacillales", "Streptococcaceae", "Streptococcus"),
  Corynebacterium = L("Actinomycetota", "Actinomycetes", "Mycobacteriales", "Corynebacteriaceae", "Corynebacterium"),
  Veillonella = L("Bacillota", "Negativicutes", "Veillonellales", "Veillonellaceae", "Veillonella"),
  Prevotella = L("Bacteroidota", "Bacteroidia", "Bacteroidales", "Prevotellaceae", "Prevotella"),
  Haemophilus = L("Pseudomonadota", "Gammaproteobacteria", "Pasteurellales", "Pasteurellaceae", "Haemophilus"),
  Moraxella = L("Pseudomonadota", "Gammaproteobacteria", "Pseudomonadales", "Moraxellaceae", "Moraxella"),
  Neisseria = L("Pseudomonadota", "Betaproteobacteria", "Neisseriales", "Neisseriaceae", "Neisseria"),
  Rothia = L("Actinomycetota", "Actinomycetes", "Micrococcales", "Micrococcaceae", "Rothia"),
  Gemella = L("Bacillota", "Bacilli", "Bacillales", "Gemellaceae", "Gemella"),
  Fusobacterium = L("Fusobacteriota", "Fusobacteriia", "Fusobacteriales", "Fusobacteriaceae", "Fusobacterium"),
  Leptotrichia = L("Fusobacteriota", "Fusobacteriia", "Fusobacteriales", "Leptotrichiaceae", "Leptotrichia"),
  Actinomyces = L("Actinomycetota", "Actinomycetes", "Actinomycetales", "Actinomycetaceae", "Actinomyces"),
  Acinetobacter = L("Pseudomonadota", "Gammaproteobacteria", "Pseudomonadales", "Moraxellaceae", "Acinetobacter"),
  Escherichia = L("Pseudomonadota", "Gammaproteobacteria", "Enterobacterales", "Enterobacteriaceae", "Escherichia"),
  Ralstonia = L("Pseudomonadota", "Betaproteobacteria", "Burkholderiales", "Burkholderiaceae", "Ralstonia"),
  Bradyrhizobium = L("Pseudomonadota", "Alphaproteobacteria", "Hyphomicrobiales", "Nitrobacteraceae", "Bradyrhizobium"),
  Lactobacillus = L("Bacillota", "Bacilli", "Lactobacillales", "Lactobacillaceae", "Lactobacillus"),
  Methylobacterium = L("Pseudomonadota", "Alphaproteobacteria", "Hyphomicrobiales", "Methylobacteriaceae", "Methylobacterium"),
  Sphingomonas = L("Pseudomonadota", "Alphaproteobacteria", "Sphingomonadales", "Sphingomonadaceae", "Sphingomonas"),
  unassigned = "unassigned")

# ---- libraries -------------------------------------------------------------------------------------------
pat <- sprintf("P%02d", 1:20)
lib <- rbind(data.frame(patient = pat[1:16], group = "Normal"),
             data.frame(patient = pat[5:16], group = "Low"),
             data.frame(patient = c(rep(pat[1], 8), pat[2:17]), group = "High"),
             data.frame(patient = pat[11:20], group = "Cancer"))
idx <- ave(seq_len(nrow(lib)), lib$patient, lib$group, FUN = seq_along)
lib$sample_code <- sprintf("%s_%s_%d", lib$patient, substr(lib$group, 1, 1), idx)
pn <- as.integer(sub("P", "", lib$patient))
lib$batch <- ifelse(lib$group == "Cancer" | (lib$group == "High" & lib$patient %in% pat[12:17]), "B4",
                    c("B1", "B2", "B3")[(seq_len(nrow(lib)) %% 3) + 1])
lib$dna_conc <- round(stats::runif(nrow(lib), 2, 30), 1)
lib$site <- ifelse(seq_len(nrow(lib)) %% 2 == 0, "Trachea", "Segmental")
lib$outcome <- ifelse(lib$group == "High", ifelse(pn %% 2 == 0, "Progressive", "Regressive"), NA)
lib$sex <- ifelse(pn %% 3 == 0, "F", "M")
lib$smoking <- ifelse(pn %% 2 == 0, "Current", "Former")
lib$is_control <- FALSE
lib$control_type <- NA
ctrl <- data.frame(patient = NA, group = NA, sample_code = sprintf("CTRL_%d", 1:8), batch = rep(c("B1", "B2", "B3", "B4"), 2),
                   dna_conc = NA, site = NA, outcome = NA, sex = NA, smoking = NA, is_control = TRUE,
                   control_type = rep(c("extraction", "PCR", "no-template", "paraffin"), 2))
sheet <- rbind(lib, ctrl[, names(lib)])

# ---- composition -------------------------------------------------------------------------------------
base_w <- c(Staphylococcus = .25, Streptococcus = .15, Corynebacterium = .08, Veillonella = .04, Prevotella = .04,
            Haemophilus = .02, Moraxella = .04, Neisseria = .03, Rothia = .02, Gemella = .02, Fusobacterium = .01,
            Leptotrichia = .01, Actinomyces = .01)
tissue_p <- function(r) {
  w <- base_w
  oral <- c("Veillonella", "Prevotella", "Leptotrichia")
  if (r$group == "Low") w[oral] <- w[oral] * 4
  if (r$group == "Cancer") w[c("Staphylococcus", "Streptococcus")] <- w[c("Staphylococcus", "Streptococcus")] * 2
  w["Acinetobacter"] <- 0.01 * r$dna_conc                                     # (b) tissue-like
  w["Escherichia"] <- if (r$group == "High" && r$batch == "B4") 0.9 else 0.005 # (d) batch artefact
  if (r$group == "High" && r$patient == "P01") w["Haemophilus"] <- 0.45        # (c) one patient
  if (r$group == "Cancer") w["Bradyrhizobium"] <- 0.3
  if (r$group == "Normal") w["Lactobacillus"] <- 0.003
  contam <- 0.5 * 2 / (r$dna_conc + 2)                                        # (a) reagent DNA
  c(w / sum(w) * (1 - contam - 0.05), Ralstonia = contam, unassigned = 0.05)
}
control_p <- c(Ralstonia = .5, Acinetobacter = .3, Staphylococcus = .1, Escherichia = .05, Streptococcus = .03,
               unassigned = .02)
feats <- c(names(base_w), "Acinetobacter", "Escherichia", "Bradyrhizobium", "Lactobacillus", "Ralstonia", "unassigned")

draw <- function(codes, depth) {
  m <- matrix(0, length(feats), length(codes), dimnames = list(feats, codes))
  for (k in codes) {
    r <- sheet[sheet$sample_code == k, ]
    p <- if (r$is_control) control_p else tissue_p(r)
    x <- stats::rmultinom(1, round(depth * exp(stats::rnorm(1, 0, 0.3))), p)[, 1]
    m[names(x), k] <- x
  }
  m
}

variant <- function(m, classifier, reference) {
  tax <- lin[rownames(m)]
  if (reference == "R2") {                     # broad reference names part of the unassigned reads
    u <- m["unassigned", ]; env <- round(u * 0.6)
    m <- rbind(m, Methylobacterium = round(env / 2), Sphingomonas = env - round(env / 2))
    m["unassigned", ] <- u - env
    tax <- lin[rownames(m)]
  }
  if (classifier == "B") {                     # k-mer classifier: family-level Bradyrhizobium, Veillonella under-called
    tax["Bradyrhizobium"] <- sub(";Bradyrhizobium$", ";", tax["Bradyrhizobium"])
    v <- m["Veillonella", ]; half <- round(v / 2)
    m <- rbind(m, Veillonellaceae_unclassified = half)
    m["Veillonella", ] <- v - half
    tax <- c(tax, Veillonellaceae_unclassified = sub(";Veillonella$", ";", lin[["Veillonella"]]))
  }
  data.frame(feature = rownames(m), taxonomy = unname(tax[rownames(m)]), m, check.names = FALSE)
}

long_libs <- c(lib$sample_code[lib$group == "Normal"][1:10], lib$sample_code[lib$group == "Low"][1:8],
               lib$sample_code[lib$group %in% c("High", "Cancer")], sprintf("CTRL_%d", 1:4))
platforms <- list(short = list(depth = 6000, libs = sheet$sample_code), long = list(depth = 2500, libs = long_libs))
for (pl in names(platforms)) {
  m <- draw(platforms[[pl]]$libs, platforms[[pl]]$depth)
  for (cl in c("A", "B")) for (rf in c("R1", "R2")) {
    utils::write.table(variant(m, cl, rf), file.path(out, sprintf("counts_%s_%s_%s.tsv", pl, cl, rf)),
                       sep = "\t", quote = FALSE, row.names = FALSE)
  }
}
utils::write.table(sheet, file.path(out, "sample_sheet.tsv"), sep = "\t", quote = FALSE, row.names = FALSE, na = "")
cat("toy dataset written to", out, "\n")
