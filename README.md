# Protist and phytoplankton extraction from PR2 taxonomy

This repository provides R functions to extract protist reads from 18S rRNA gene metabarcoding datasets, assign phytoplankton groups based on the [PR2 database](https://pr2-database.org/), and identify putatively phototrophic taxa. The resulting tables can be used to calculate the relative read abundance of eukaryotic phytoplankton within the protist community.

## Supported PR2 versions

| Step | PR2 v4.14 (8 ranks) | PR2 v5.0.0 (9 ranks) |
| --- | --- | --- |
| Parse taxonomy | [`parse-tax-pr2-v4.14.R`](parse-tax-pr2-v4.14.R) | [`parse-tax-pr2-v5.0.0.R`](parse-tax-pr2-v5.0.0.R) |
| Extract protists | [`filter-protist-pr2-v4.14.R`](filter-protist-pr2-v4.14.R) | [`filter-protist-pr2-v5.0.0.R`](filter-protist-pr2-v5.0.0.R) |
| Assign phytoplankton groups | [`phyto-tax-pr2-v4.14.R`](phyto-tax-pr2-v4.14.R) | [`phyto-tax-pr2-v5.0.0.R`](phyto-tax-pr2-v5.0.0.R) |
| Flag phytoplankton (detailed) | [`flag-phyto-pr2-v4.14.R`](flag-phyto-pr2-v4.14.R) | [`flag-phyto-pr2-5.0.0.R`](flag-phyto-pr2-5.0.0.R) |
| Flag phytoplankton (simplified) | [`flag-phyto-pr2-v4.14-simplified.R`](flag-phyto-pr2-v4.14-simplified.R) | [`flag-phyto-pr2-5.0.0-simplified.R`](flag-phyto-pr2-5.0.0-simplified.R) |

Later PR2 v5 releases use the nine-rank structure, but taxonomic names and trophic assignments may change. Check compatibility before applying these scripts to newer versions.

## Input and requirements

The input is a data frame containing ASV/OTU identifiers, taxonomic assignments and read counts. It may be in wide format (one row per ASV/OTU and one read-count column per sample) or long format (one row per ASV/OTU and sample). The taxonomy must follow the corresponding PR2 release.

Install and load the packages required by the existing parsing and phytoplankton classification functions:

```r
# install.packages(c("dplyr", "stringr", "purrr", "tidyr"))
library(dplyr)
library(stringr)
library(purrr)
```

The protist filtering functions use base R only. Run the examples from the repository directory. Source only one version of each function, since the functions have the same names across versions.

## 1. Parse PR2 taxonomy

If taxonomy is already parsed, skip `parse_pr2_taxonomy()`. Column names must be capitalized as below; the v4.14 parser uses `Domain` instead of the original PR2 name `Kingdom`.

- PR2 v4.14: `Domain`, `Supergroup`, `Division`, `Class`, `Order`, `Family`, `Genus`, `Species`.
- PR2 v5.0.0: `Domain`, `Supergroup`, `Division`, `Subdivision`, `Class`, `Order`, `Family`, `Genus`, `Species`.

The supplied parsing functions expect a column named `taxonomy`, with ranks separated by `|` in v4.14 and `;` in v5.0.0. These are the formats expected by the supplied scripts, not universal delimiters across all PR2 exports. Adapt the delimiter if necessary. Check that the parsed ranks are correct before proceeding.

## 2. Extract protists

`flag_protist()` adds an `is_protist` column (`Yes`, `No`, `Uncertain`) without removing records. By default, `filter_protist()` retains only records marked `Yes`, preserving read counts, taxonomy and other input columns. Users can optionally retain records marked `Uncertain` with `include_uncertain = TRUE`. The flag column is retained for transparency.

The operational definition of the protist community used in this repository follows four mandatory filtering steps:

1. Retain only sequences assigned to `Eukaryota` at the `Domain` level.
2. Exclude all sequences assigned to `Streptophyta`, `Metazoa` or `Fungi`, regardless of their taxonomic rank. This excludes all streptophytes, including unicellular lineages.
3. Exclude non-nuclear sequences identified by PR2 organelle suffixes: nucleomorphs (`:nucl`), plastids (`:plas`), apicoplasts (`:apic`), chromatophores (`:chrom`) and mitochondria (`:mito`).
4. Exclude unclassified eukaryotes at the `Supergroup` level (R `NA`, literal `"NA"`, empty values and equivalent unresolved labels, including `Eukaryota_X`).

The lineage and organelle exclusions are checked across all parsed taxonomic ranks in both PR2 versions. PR2 placeholders derived from excluded lineages (e.g. `Metazoa_XX`) are also excluded. Missing or unresolved assignments below the Supergroup level are not, by themselves, a reason for exclusion.

### Treatment of uncertain taxonomic assignments

Sequences assigned to broad lineages containing both protists and non-target organisms (e.g. Opisthokonta, Obazoa, Holozoa, Holomycota and Archaeplastida), without a more specific assignment distinguishing their affiliation, are flagged as `Uncertain`. These sequences are excluded by default to minimize the potential inclusion of non-protist reads in the denominator used to calculate phytoplankton relative read abundance. Users may optionally retain uncertain assignments depending on the objectives of their study. The four mandatory exclusions apply in both modes.

| `is_protist` | Meaning | Retained by default |
| --- | --- | --- |
| `Yes` | Putative protist under the operational criteria | Yes |
| `No` | Meets one or more mandatory or additional exclusion criteria | No |
| `Uncertain` | Eligible eukaryotic sequence with ambiguous protist affiliation | No |

Including uncertain assignments may retain genuine protist reads, but may also introduce non-protist reads. Report the chosen filtering option when comparing samples or datasets. In PR2 v5.0.0, Opisthokonta is a division within Obazoa; the rules account for both taxonomic structures.

Phototrophic, heterotrophic, mixotrophic and parasitic protists are retained regardless of trophic mode, including ciliates, choanoflagellates and Syndiniales.

This is a taxonomy-based operational subset for marine metabarcoding analyses, not a definitive classification of unicellular or planktonic organisms. All Streptophyta are excluded by default; other algal groups, including Rhodophyta, may contain multicellular taxa and are not excluded by default. Additional lineages can be removed using `extra_exclude` with a documented, study-specific list, for example:

```r
# Default filtering
protists <- filter_protist(data)

# Optional inclusive filtering
protists_inclusive <- filter_protist(data, include_uncertain = TRUE)

# Optional additional exclusions (adapt to the ecological scope)
protists <- filter_protist(data, extra_exclude = c("Phaeophyceae", "Florideophyceae"))
```

Review excluded and uncertain reads before calculating relative read abundances. If organelle suffixes were stripped upstream, use nuclear-18S-specific reference assignments or remove organellar sequences before this step. The denominator is therefore the total read count of this operationally defined protist subset, rather than a direct estimate of the abundance of protist cells.

## 3. Assign phytoplankton groups and flag phytoplankton

`phyto_tax()` adds the `taxo_phyto` column, and `flag_phyto()` adds the `is_phyto` column. The detailed flaggers return `Yes`, `No` and `Uncertain` and attempt to distinguish known non-phototrophic Dinophyceae from putative phototrophs. The simplified flaggers return `Yes` and `No`, treating all Dinophyceae as phytoplankton, including heterotrophic or mixotrophic members. Both approaches use additional rules for non-phototrophic lineages. These are provisional taxonomic classifications, not direct measurements of trophic mode. Review the rules and choose the version appropriate to the research question.

The existing flaggers expect the taxonomy rank columns to be contiguous and in the order shown above. The examples below enforce this order. Run either the detailed or simplified flagger, not both in succession.

### Complete workflow: PR2 v5.0.0

```r
source("parse-tax-pr2-v5.0.0.R")
source("filter-protist-pr2-v5.0.0.R")
source("phyto-tax-pr2-v5.0.0.R")
source("flag-phyto-pr2-5.0.0.R")
# Alternative: source("flag-phyto-pr2-5.0.0-simplified.R")

data <- parse_pr2_taxonomy(data) # Skip if already parsed

# Inspect protist assignments and extract the protist table
flagged <- flag_protist(data)
table(flagged$is_protist, useNA = "ifany")
protists <- filter_protist(data)

# Assign phytoplankton groups; retain all protists for the denominator
ranks <- c("Domain", "Supergroup", "Division", "Subdivision", "Class",
           "Order", "Family", "Genus", "Species")
protists <- protists %>% relocate(all_of(ranks))
if (nrow(protists) > 0) {
  protists <- protists %>% phyto_tax() %>% flag_phyto()
} else {
  protists$taxo_phyto <- character(0)
  protists$is_phyto <- character(0)
}
phytoplankton <- protists %>% filter(is_phyto == "Yes")
```

### Complete workflow: PR2 v4.14

```r
source("parse-tax-pr2-v4.14.R")
source("filter-protist-pr2-v4.14.R")
source("phyto-tax-pr2-v4.14.R")
source("flag-phyto-pr2-v4.14.R")
# Alternative: source("flag-phyto-pr2-v4.14-simplified.R")

data <- parse_pr2_taxonomy(data) # Skip if already parsed

flagged <- flag_protist(data)
table(flagged$is_protist, useNA = "ifany")
protists <- filter_protist(data)

ranks <- c("Domain", "Supergroup", "Division", "Class",
           "Order", "Family", "Genus", "Species")
protists <- protists %>% relocate(all_of(ranks))
if (nrow(protists) > 0) {
  protists <- protists %>% phyto_tax() %>% flag_phyto()
} else {
  protists$taxo_phyto <- character(0)
  protists$is_phyto <- character(0)
}
phytoplankton <- protists %>% filter(is_phyto == "Yes")
```

## 4. Calculate the relative read abundance of phytoplankton

For each sample:

**Phytoplankton (% of protist reads) = 100 × phytoplankton reads / total protist reads.**

The denominator includes all retained protist reads, including heterotrophs and records with uncertain phytoplankton affiliation. Records with `is_protist == "Uncertain"` are excluded by default and contribute only if `include_uncertain = TRUE` is used. Only `is_phyto == "Yes"` contributes to the numerator. The same denominator can be used for each phytoplankton group. A sample with protist reads but no phytoplankton reads has a value of 0%; a sample without protist reads has an undefined percentage (`NA`). Use non-negative, finite read counts, not counts already normalized to phytoplankton alone.

### Wide-format table

Specify the sample columns explicitly, so numeric metadata are not mistaken for read counts.

```r
sample_cols <- c("Sample_1", "Sample_2", "Sample_3") # Replace with sample IDs
stopifnot(all(sample_cols %in% names(protists)), !anyDuplicated(sample_cols))
stopifnot(all(vapply(data[sample_cols], function(x) {
  is.numeric(x) && all(is.finite(x) & x >= 0)
}, logical(1))))

protist_reads <- colSums(protists[sample_cols])
phyto_reads <- colSums(phytoplankton[sample_cols])

phyto_summary <- data.frame(
  sample = sample_cols,
  protist_reads = unname(protist_reads),
  phyto_reads = unname(phyto_reads),
  phyto_percent = ifelse(protist_reads > 0,
                         100 * phyto_reads / protist_reads, NA_real_)
)
```

Relative read abundance of individual phytoplankton groups (as a percentage of all protist reads):

```r
library(tidyr)
phyto_groups <- phytoplankton %>%
  select(taxo_phyto, all_of(sample_cols)) %>%
  pivot_longer(all_of(sample_cols), names_to = "sample", values_to = "reads") %>%
  group_by(sample, taxo_phyto) %>%
  summarise(group_reads = sum(reads), .groups = "drop") %>%
  complete(sample = sample_cols, taxo_phyto, fill = list(group_reads = 0)) %>%
  left_join(select(phyto_summary, sample, protist_reads), by = "sample") %>%
  mutate(group_percent = ifelse(protist_reads > 0,
                                 100 * group_reads / protist_reads, NA_real_))
```

### Long-format table

Assuming the input has columns named `sample` and `reads` (adapt to your data). Sample IDs are taken from the original table to retain samples with zero protist reads.

```r
stopifnot(is.numeric(data$reads), all(is.finite(data$reads) & data$reads >= 0),
          !anyNA(data$sample))
phyto_summary <- data %>% distinct(sample) %>%
  left_join(protists %>%
    group_by(sample) %>%
    summarise(protist_reads = sum(reads),
              phyto_reads = sum(reads[is_phyto %in% "Yes"]), .groups = "drop"),
    by = "sample") %>%
  mutate(protist_reads = coalesce(protist_reads, 0),
         phyto_reads = coalesce(phyto_reads, 0),
         phyto_percent = ifelse(protist_reads > 0,
                                100 * phyto_reads / protist_reads, NA_real_))
```

### Interpretation and limitations

These percentages describe the relative contribution of assigned 18S rRNA gene reads, not the relative abundance of cells, carbon biomass or primary production. Variation in rRNA gene copy number, DNA extraction, primer bias and taxonomic assignment can affect comparisons across taxa and samples. Cyanobacteria are not captured by this eukaryotic phytoplankton workflow. Record the PR2 version, marker region, filtering rules and phytoplankton flagger when reporting results. The detailed flagger's `Uncertain` assignments are not included in the numerator but remain in the denominator.

## References and resources

- Guillou et al. (2013). The Protist Ribosomal Reference database (PR2): a catalog of unicellular eukaryote Small Sub-Unit rRNA sequences with curated taxonomy. *Nucleic Acids Research*, 41(D1), D597–D604. https://doi.org/10.1093/nar/gks1160
- [PR2 database structure and organelle nomenclature](https://pr2-database.org/documentation/pr2-structure/)
- [PR2 nine-rank taxonomy](https://pr2-database.org/documentation/pr2-taxonomy-9-levels/)

## Acknowledgements

This repository was created under the framework of the EU-project [MARCO-BOLO](https://marcobolo-project.eu/). The MARCO-BOLO project is funded by the European Union under the Horizon Europe Programme, Grant Agreement No. 101082021 (MARCO-BOLO). Views and opinions expressed are however those of the author(s) only and do not necessarily reflect those of the European Union or the European Research Executive Agency (REA). Neither the European Union nor the granting authority can be held responsible for them.

UK participants in MARCO-BOLO are supported by the UKRI’s Horizon Europe Guarantee under the Grant No. 10068180 (MS); No. 10063994 (MBA); No. 10048178 (NOC).

![Fig1](https://raw.githubusercontent.com/pcjunger/eDNA-EOVs-HABs/main/figures_readme/MARCO-BOLO_logo_col.png)
