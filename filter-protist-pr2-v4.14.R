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
    sub("(_X+)+$", "", x)
  }
  lineage <- lapply(tax, parent)
  any_rank <- function(labels) {
    Reduce(`|`, lapply(lineage, function(x) x %in% labels))
  }

  # Exclude non-nuclear sequences using PR2 organelle suffixes.
  # Also catch suffixes followed by an unresolved-rank placeholder.
  organelle <- Reduce(`|`, lapply(tax, function(x) {
    grepl(":(nucl|plas|apic|chrom|mito)($|_)", x, ignore.case = TRUE)
  }))

  # Operational protist definition: exclude these entire lineages.
  non_protist <- any_rank(c("Streptophyta", "Metazoa", "Fungi"))
  excluded <- organelle | non_protist | any_rank(extra_exclude) |
    Reduce(`|`, lapply(tax, function(x) x %in% extra_exclude))

  # Mandatory exclusions: non-Eukaryota or unclassified Supergroup.
  unresolved <- function(x) {
    tolower(x) %in% c("", "na", "n/a", "unknown", "unassigned",
                     "unclassified", "uncultured", "eukaryota", "*") |
      grepl("^_?X+(_X+)*$", x, ignore.case = TRUE)
  }
  eligible <- tax$Domain == "Eukaryota" &
    !unresolved(lineage$Supergroup) & !excluded

  # Broad lineages containing protists and excluded organisms.
  # Flag as uncertain if no more specific lineage is identified.
  mixed <- c("Obazoa", "Opisthokonta", "Holozoa", "Holomycota",
             "Archaeplastida", "Streptophytina")
  specific <- Reduce(`|`, lapply(lineage[-1], function(x) {
    !unresolved(x) & !x %in% mixed
  }))
  uncertain <- any_rank(mixed) & !specific

  status <- rep("No", nrow(data))
  status[eligible & !uncertain] <- "Yes"
  status[eligible & uncertain] <- "Uncertain"
  data$is_protist <- status
  data
}

# By default, keep only putative protists. Optionally retain uncertain
# assignments, but never records meeting mandatory exclusion criteria.
filter_protist <- function(data, extra_exclude = character(),
                           include_uncertain = FALSE) {
  stopifnot(is.logical(include_uncertain), length(include_uncertain) == 1L,
            !is.na(include_uncertain))
  data <- flag_protist(data, extra_exclude = extra_exclude)
  keep <- if (include_uncertain) c("Yes", "Uncertain") else "Yes"
  data[data$is_protist %in% keep, , drop = FALSE]
}
