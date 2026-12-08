<div align="center">
  <h1>StataEngine — run Stata inside R Markdown</h1>
  <p><strong>Write a <code>{stata}</code> chunk; each result lands right under its command</strong></p>
  <p>Batch execution · output next to commands · noise filtered · figures exported and inserted · syntax highlighting</p>
  <p><em>A Stata language engine for knitr / R Markdown.</em></p>
  <p><a href="README.md">简体中文</a> · <strong>English</strong></p>
</div>

<p align="center">
  <img src="https://img.shields.io/badge/version-0.1.0-blue" alt="version 0.1.0">
  <img src="https://img.shields.io/badge/R-%3E%3D4.0-1989CA" alt="R >= 4.0">
  <img src="https://img.shields.io/badge/knitr-custom%20engine-FF6B00" alt="knitr custom engine">
  <img src="https://img.shields.io/badge/Stata-mp%2Fse%2Fic-1D1D1F" alt="Stata mp/se/ic">
  <img src="https://img.shields.io/badge/License-MIT-8B5CF6" alt="MIT License">
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/hero-dark.svg">
    <img src="assets/hero.svg" width="100%" alt="StataEngine: a Stata chunk in R Markdown on the left, rendered results and an inserted figure on the right">
  </picture>
</p>

StataEngine is a custom language engine for knitr: write `{stata}` chunks in an R Markdown document and it runs the code through your local Stata in batch mode, then weaves the results back in. Each command's output is placed directly below that command, figures from plotting commands are saved and inserted under their own commands, and informational messages such as dataset notes and export receipts are filtered out by default.

- Write `{stata}` chunks as naturally as `{r}` chunks; Stata is discovered automatically or set explicitly
- Output follows its command, with the `. ` prompt replaced by `*>` and a blank line separating code from results
- Noise is filtered and blank runs collapsed, while regression tables and summaries are kept in full
- Plotting commands get an automatic `graph export`; images follow knitr's `fig.path` and are inserted under each command, including commands continued with `///`
- `use_stata_highlight()` enables Stata highlighting in one line, with automatic fallback when pandoc doesn't know `stata`

## Where the name comes from

**StataEngine = Stata + Engine.**

It is an engine, not a new syntax. knitr normally knows R and a few other languages; once this engine is registered, `{stata}` becomes a first-class citizen — knitr hands the code to the engine, the engine runs it through Stata, and the results come back formatted like a lecture note. You keep writing ordinary Stata code; it simply lives alongside R chunks in the same Rmd document.

## Installation

Install from the source tarball:

```r
install.packages("StataEngine_0.1.0.tar.gz", repos = NULL, type = "source")
```

For the development version, use `devtools::install()` or `R CMD INSTALL .` at the repository root.

Requirements: R, knitr, rmarkdown, and a working Stata installation (`stata-mp`, `stata-se` or `stata-ic`).

## Quick start

Load the package and register the engine in the setup chunk; after that `{stata}` chunks just work:

````markdown
```{r setup, include=FALSE}
library(StataEngine)
use_stata_engine()
use_stata_highlight()
```
````

````markdown
```{stata basic}
*- descriptive statistics
sysuse auto, clear
summarize price mpg
tabulate foreign
regress price mpg weight
```
````

After rendering, each command is followed by its own output:

```text
*- descriptive statistics
sysuse auto, clear
summarize price mpg

*>    Variable |        Obs        Mean    Std. dev.       Min        Max
*> -------------+---------------------------------------------------------
*>        price |         74    6165.257    2949.496       3291      15906
*>          mpg |         74     21.2973    5.672503           12          41

tabulate foreign

*>  Car origin |      Freq.     Percent        Cum.
*> -------------+-----------------------------------
*>  Domestic |         52       70.27       70.27
*>   Foreign |         22       29.73      100.00
*> -------------+-----------------------------------
*>      Total |         74      100.00

regress price mpg weight

*>       Source |       SS           df       MS      Number of obs   =         74
*> -------------+----------------------------------   F(2, 71)        =     13.34
*>       Model |   8365671.51         2   4182835.76   Prob > F        =    0.0000
```

With `eval=FALSE`, the chunk shows the code without running Stata.

## How results are placed

Output is split at Stata's command prompts and aligned back to the original chunk: consecutive commands with no output stay in one code block, while a command with output gets its result inserted immediately after it, with a blank line between code and result and between consecutive results. `*-` comment lines and the auto-injected `graph export` are excluded from alignment so nothing shifts.

Informational messages are filtered by default:

- dataset notes such as `(1978 automobile data)`
- export receipts `file ... written in PNG format`
- save receipts `file ... saved`
- histogram bin notes `(bin=8, start=..., width=...)`

Regression results, summary tables and frequency tables are unaffected. Add your own patterns with `stata.output.drop`, or turn filtering off with `stata.output.filter=FALSE`.

There are three log modes: `stata.log="result"` (default, results only), `"full"` (commands and the complete log), and `"none"` (no output at all).

## Syntax highlighting

Add one line to the setup chunk:

```r
use_stata_highlight()
```

It checks the highlight languages supported by the current pandoc: if `stata` is available it is used directly, otherwise the helper falls back to `r` or `text`. The setting applies only to `{stata}` chunks and leaves other engines untouched. You can also pass a language explicitly, e.g. `use_stata_highlight("sas")`, or override a single chunk with `stata.lang="r"`.

```r
stata_highlight_languages()   # list all highlight languages supported by pandoc
```

## Figures: saved and inserted automatically

An automatic `graph export` is appended to plotting commands. Images are named after knitr's `fig.path` (default `figure/`) and the chunk label, and captions use the standard `fig.cap`. When a chunk contains several plotting commands, each figure is inserted below its own command:

````markdown
```{stata auto-figs, fig.cap=c("Price vs mileage", "Histogram of price")}
sysuse auto, clear
twoway scatter price mpg
histogram price
```
````

Commands continued with `///` are recognised too:

````markdown
```{stata multi-line, fig.cap="Multi-line plot", stata.fig.width=2000}
sysuse auto, clear
twoway scatter price mpg, ///
    ti("Car price and mileage") ///
    subti("Drawn by WeChat account RStata") ///
    note("") leg(off)
```
````

Common plotting commands such as `twoway`, `histogram`, `graph bar` and `kdensity` are auto-exported. Use `stata.fig.format`, `stata.fig.width`, `stata.fig.height` and `stata.fig.opts` to control format, size and extra options; set `stata.fig.auto=FALSE` to skip auto-export.

Your own `graph export` commands are collected and inserted as well, and `.gph` files from `graph save` are converted to images afterwards. A figure is never inserted twice just because it was both auto-exported and explicitly saved.

## Chunk options

| Option | Default | Description |
| --- | --- | --- |
| `stata.log` | `result` | `result` / `full` / `none` |
| `stata.path` | auto-detect | Path to the Stata executable |
| `stata.args` | `NULL` | Extra command-line arguments for Stata |
| `stata.output.filter` | `TRUE` | Filter informational messages and collapse blank runs |
| `stata.output.drop` | `NULL` | Extra regular expressions to filter |
| `stata.lang` | `NULL` | Highlight language for this chunk |
| `stata.fig.format` | `png` | Export format |
| `stata.fig.width` | `1600` | Export width in pixels |
| `stata.fig.height` | `NULL` | Export height in pixels |
| `stata.fig.opts` | `NULL` | Extra options passed to `graph export` |
| `stata.fig.auto` | `TRUE` | Whether to inject `graph export` |
| `stata.fig.gph` | `TRUE` | Whether to convert `.gph` to images |
| `fig.path` | `figure/` | Directory for exported images |
| `fig.cap` | `NULL` | Figure caption |
| `out.width` | `NULL` | Display width in the document |
| `stata.keep` | `FALSE` | Keep `.do` and log copies in `stata-debug/` |

`stata.path` can also be supplied through the `STATA_PATH` environment variable. Set `stata.keep=TRUE` to keep the `.do` file and logs for debugging.

## Implementation notes

<details>
<summary>Click to see the code structure</summary>

- `R/engine.R` holds all the logic: `find_stata_path()` locates Stata; `split_stata_blocks()` splits commands at `///` continuations; `is_graph_block()` / `inject_graph_exports()` detect plotting commands and append exports; `stata_log_segments()` splits the log into command → output segments; `stata_engine()` is the engine registered with knitr
- Stata runs in batch mode (`-b do`), with `@@RMD_STATA_BEGIN@@` / `@@RMD_STATA_END@@` markers around the chunk to extract its output. Batch mode exits with code 0 even on errors, so the closing marker is used to detect interruption
- Output cleaning lives in `stata_clean_output()`: strip prompts, add `*>`, filter messages, collapse blank lines
- Figures are mapped back to their commands in two ways: auto-exports use the command index, explicit `graph export` / `graph save` use quoted paths parsed from the chunk. Relying only on before/after file snapshots misses explicit exports on a re-knit, so paths must be parsed from the code
- Markdown is assembled block by block: consecutive commands without figures stay in one code block; a command with a figure breaks the block and the image goes right below that command
- Highlighting uses `knitr::opts_hooks$set(engine = ...)` to set `lang` only for `{stata}` chunks, leaving other engines alone; `stata.lang` provides per-chunk override inside the engine

</details>

## Known limitations

- Requires a local Stata installation; the engine only uses the command-line batch mode of `stata-mp` / `stata-se` / `stata-ic`, not the interactive window
- Stata's batch mode does not return a non-zero exit code on errors, so interruption is reported via the missing end marker
- Highlighting depends on pandoc knowing `stata`; older pandoc versions fall back to `r` or `text`
- Figures are named after chunk labels, so beware of filename collisions when reusing a label in one document

## Credits

- Inspired by knitr's custom language engines and the output style of RStata lecture notes
- Built by the WeChat account **RStata** · rstata_inc@163.com

MIT License
