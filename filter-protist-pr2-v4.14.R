# Extract an operational protist subset from PR2 v4.14 taxonomy.
# No package dependencies. Input: data frame with parsed rank columns.
# Optional extra_exclude: exact taxon names to remove (e.g. macroalgae).

flag_protist <- function(data, extra_exclude = character()) {
  stopifnot(is.data.frame(data), is.character(extra_exclude))
  # PR2 v4.14 originally used Kingdom; the repository parser uses Domain.
  if (!"Domain" %in% names(data) && "Kingdom" %in% names(data)) {
    data$Domain <- data$Kingdom
  }
  if ("Subdivision" %in% names(data)) {
    stop("Subdivision detected: use the PR2 v5.0.0 script.")
  }
  ranks <- c("Domain", "Supergroup", "Division", "Class",
             "Order", "Family", "Genus", "Species")
  missing <- setdiff(ranks, names(data))
  if (length(missing)) {
    stop("Missing PR2 rank columns: ", paste(missing, collapse = ", "))
  }

  # Normalise taxonomy for matching only; original columns are preserved.
  clean <- function(x) {
    x <- trimws(as.character(x))
    x[is.na(x)] <- ""
    x
  }
  tax <- lapply(data[ranks], clean)
  # Collapse PR2 placeholders to their parent label, where identifiable.
  # For example, unclassified_Metazoa and Metazoa_XX are still Metazoa.
  parent <- function(x) {
    x <- sub("^unclassified_", "", x, ignore.case = TRUE)
    x <- sub("\\*+$", "", x)
    x <- sub("_+$", "", x)
    sub("_X+$", "", x)
  }
  lineage <- lapply(tax, parent)
  any_rank <- function(labels) {
    Reduce(`|`, lapply(lineage, function(x) x %in% labels))
  }

  # Exclude non-nuclear sequences when the PR2 suffix is available.
  organelle <- Reduce(`|`, lapply(tax, function(x) {
    grepl(":(nucl|plas|apic|chrom|mito)$", x, ignore.case = TRUE)
  })) | any_rank(c("Organelle", "Organelles", "Mitochondria", "Mitochondrion",
                  "Chloroplast", "Plastid", "Nucleomorph", "Apicoplast",
                  "Chromatophore"))

  non_protist <- any_rank(c("Metazoa", "Fungi", "Embryophyceae",
                            "Embryophyta", "Bacteria", "Archaea"))
  excluded <- organelle | non_protist | any_rank(extra_exclude) |
    Reduce(`|`, lapply(tax, function(x) x %in% extra_exclude))

  # A sequence must be assigned to Eukaryota and to a useful lineage.
  unresolved <- function(x) {
    tolower(x) %in% c("", "na", "unknown", "unassigned", "unclassified",
                     "uncultured", "eukaryota", "eukaryota_x", "*")
  }
  domain <- lineage$Domain
  supergroup <- lineage$Supergroup
  # If only a mixed lineage (e.g. Opisthokonta) is resolved, membership
  # in protists cannot be established. A more specific rank can resolve it.
  mixed <- c("Obazoa", "Opisthokonta", "Holozoa", "Holomycota",
             "Archaeplastida", "Streptophyta", "Streptophytina")
  specific <- Reduce(`|`, lapply(lineage[-1], function(x) {
    !unresolved(x) & !x %in% mixed
  }))
  # Require a resolved class for Streptophyta to distinguish land plants.
  uncertain <- unresolved(supergroup) | !specific |
    (any_rank("Streptophyta") & (unresolved(lineage$Class) |
      lineage$Class %in% mixed))

  status <- rep("Uncertain", nrow(data))
  status[domain == "Eukaryota" & !uncertain] <- "Yes"
  status[!unresolved(domain) & domain != "Eukaryota"] <- "No"
  status[excluded] <- "No"
  data$is_protist <- status
  data
}

# Keep only putative protists, retaining the original read counts and columns.
filter_protist <- function(data, extra_exclude = character()) {
  data <- flag_protist(data, extra_exclude = extra_exclude)
  data[data$is_protist == "Yes", , drop = FALSE]
}
