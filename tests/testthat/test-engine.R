test_that("命令块识别正确", {
  is_graph_block <- get("is_graph_block", asNamespace("StataEngine"))
  expect_true(is_graph_block("twoway scatter price mpg"))
  expect_true(is_graph_block("  tw ///\nscatter price mpg"))
  expect_false(is_graph_block("graph export \"a.png\", replace"))
  expect_false(is_graph_block("sysuse auto, clear"))
})

test_that("高亮语言检测与设置", {
  langs <- stata_highlight_languages()
  expect_type(langs, "character")
  lang <- use_stata_highlight()
  expect_true(lang %in% c("stata", "r", "text"))
  expect_identical(use_stata_highlight("sas"), "sas")
})

test_that("knit 输出包含结果、图片与空行", {
  skip_if_not(nzchar(find_stata_path()), "本机未安装 Stata")

  td <- tempfile("stataengin-test-")
  dir.create(td)
  input <- file.path(td, "test.Rmd")
  output <- file.path(td, "test.md")
  writeLines(c(
    "---", "title: test", "---", "",
    "```{r setup, include=FALSE}",
    "library(StataEngine)",
    "use_stata_engine()",
    "use_stata_highlight()",
    "knitr::opts_chunk$set(fig.path = 'figure/')",
    "```", "",
    "```{stata multi}",
    "*- 描述统计",
    "sysuse auto, clear",
    "summarize price mpg",
    "tabulate foreign",
    "regress price mpg weight",
    "```", "",
    "```{stata figs, fig.cap=c('图一','图二')}",
    "sysuse auto, clear",
    "twoway scatter price mpg",
    "histogram price",
    "```"
  ), input, useBytes = TRUE)
  knitr::knit(input, output, quiet = TRUE)

  md <- paste(readLines(output, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  expect_match(md, "\\*> .*Variable.*Obs")
  expect_match(md, "\\*> .*Car origin")
  expect_match(md, "\\*> .*Coefficient")
  expect_match(md, "!\\[图一\\]")
  expect_match(md, "!\\[图二\\]")
  expect_match(md, "summarize price mpg\n\n\\*> .*Variable")
  expect_no_match(md, "1978 automobile data|written in PNG format|@@RMD_STATA")
})
