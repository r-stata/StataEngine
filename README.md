<div align="center">
  <h1>StataEngine：在 R Markdown 里直接跑 Stata</h1>
  <p><strong>写一个 <code>{stata}</code> 代码块，结果就贴在对应命令下面</strong></p>
  <p>批量执行 · 结果紧跟命令 · 提示自动过滤 · 图片自动导出插入 · 语法高亮</p>
  <p><em>A Stata language engine for knitr / R Markdown.</em></p>
  <p><strong>简体中文</strong> · <a href="README.en.md">English</a></p>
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
    <img src="assets/hero.svg" width="100%" alt="StataEngine：左边是 Rmd 里的 stata 代码块，右边是渲染后紧跟命令的结果与自动插入的图片">
  </picture>
</p>

StataEngine 是 knitr 的一个自定义语言引擎：在 R Markdown 文档里写 `{stata}` 代码块，它就把代码交给本机 Stata 批量执行，再把结果整理回文档。运行输出紧跟在产生它的那条命令后面，绘图命令生成的图片会自动保存并插在对应命令下方，数据集说明、导出回执这类提示信息则默认过滤掉。

- 只用写 `{stata}` 代码块，和写 `{r}` 块一样自然；本机 Stata 自动查找，也能手动指定路径
- 每条命令的输出紧跟该命令，去掉 `. ` 提示符、统一加 `*>` 前缀，代码与结果之间留一个空行
- 默认过滤提示信息、合并多余空行，回归表和汇总表等有效输出完整保留
- 绘图命令自动补 `graph export`，图片按 knitr 的 `fig.path` 保存并插在各命令下方；`///` 续行也能正确识别
- `use_stata_highlight()` 一行搞定 Stata 代码高亮，pandoc 不认识 `stata` 时自动降级

## 名字从哪来

**StataEngine = Stata + Engine。**

它是一个「引擎」而不是一套新的语法：knitr 原本只认识 R 等语言，注册这个引擎后，`{stata}` 块就成了一等公民——knitr 把代码交给引擎，引擎调用 Stata 跑完，再把结果按讲义风格排好送回文档。你写的还是原来的 Stata 代码，只是它终于能和 R 代码块混排在同一篇 Rmd 里。

## 安装

从源码包安装：

```r
install.packages("StataEngine_0.1.0.tar.gz", repos = NULL, type = "source")
```

开发版可以直接用 `devtools::install()` 或 `R CMD INSTALL .` 安装仓库根目录。

运行环境需要：R、knitr、rmarkdown，以及本机可用的 Stata（`stata-mp` / `stata-se` / `stata-ic` 均可）。

## 快速开始

在 Rmd 的 setup 代码块里加载包、注册引擎，之后就能用 `{stata}` 块：

````markdown
```{r setup, include=FALSE}
library(StataEngine)
use_stata_engine()
use_stata_highlight()
```
````

````markdown
```{stata basic}
*- 描述统计
sysuse auto, clear
summarize price mpg
tabulate foreign
regress price mpg weight
```
````

渲染后，每条命令后面紧跟它自己的结果：

```text
*- 描述统计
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

`eval=FALSE` 时只显示代码，不运行 Stata。

## 结果怎么摆

默认把输出按命令提示符切段，再和原代码块逐块对齐：连续无输出的命令仍合并在一个代码块里，遇到有输出的命令就把结果插在它后面，代码和结果之间、相邻两段结果之间各留一个空行。`*-` 注释行和引擎自动补的 `graph export` 不参与对齐，不会造成错位。

提示信息默认过滤：

- 数据集说明 `(1978 automobile data)`
- 图片导出回执 `file ... written in PNG format`
- 保存回执 `file ... saved`
- 直方图分组说明 `(bin=8, start=..., width=...)`

回归结果、汇总表、频数表等有效内容不受影响。用 `stata.output.drop` 可以追加自己的过滤正则；设 `stata.output.filter=FALSE` 则关闭过滤。

日志有三种模式：`stata.log="result"`（默认，只保留结果）、`"full"`（连命令和完整日志一起保留）、`"none"`（不显示输出）。

## 语法高亮

在 setup 块里加一行：

```r
use_stata_highlight()
```

它检测当前 pandoc 支持的语法高亮语言：支持 `stata` 就直接用，否则降级到 `r` 或 `text`；设置只作用于 `{stata}` 块，不影响 R 等其他引擎。也可以显式指定，例如 `use_stata_highlight("sas")`，或者用代码块选项 `stata.lang="r"` 单独覆盖某一个块。

```r
stata_highlight_languages()   # 查看 pandoc 支持的全部高亮语言
```

## 图片自动保存并插入

绘图命令后会自动补一条 `graph export`，图片按 knitr 的 `fig.path`（默认 `figure/`）和代码块标签命名，图注走标准的 `fig.cap`。一个代码块里有多条绘图命令时，每张图插在各自命令下方：

````markdown
```{stata auto-figs, fig.cap=c("价格与油耗散点图", "价格分布直方图")}
sysuse auto, clear
twoway scatter price mpg
histogram price
```
````

跨 `///` 续行的绘图命令也能识别：

````markdown
```{stata multi-line, fig.cap="多行绘图命令", stata.fig.width=2000}
sysuse auto, clear
twoway scatter price mpg, ///
    ti("汽车价格与油耗") ///
    subti("绘制：微信公众号 RStata") ///
    note("") leg(off)
```
````

`twoway`、`histogram`、`graph bar`、`kdensity` 等常见绘图命令都能自动导出。图片格式、宽高和附加选项分别用 `stata.fig.format`、`stata.fig.width`、`stata.fig.height`、`stata.fig.opts` 控制；设 `stata.fig.auto=FALSE` 则不自动补导出。

自己写的 `graph export` 也会被收集并插入，`graph save` 产生的 `.gph` 会在代码执行后转成图片。同一张图不会因为「自动导出 + 显式保存」被插入两次。

## 代码块选项

| 选项 | 默认值 | 说明 |
| --- | --- | --- |
| `stata.log` | `result` | `result` / `full` / `none` |
| `stata.path` | 自动查找 | Stata 可执行文件位置 |
| `stata.args` | `NULL` | 传给 Stata 的额外命令行参数 |
| `stata.output.filter` | `TRUE` | 过滤提示信息并合并连续空行 |
| `stata.output.drop` | `NULL` | 额外过滤的正则表达式 |
| `stata.lang` | `NULL` | 该代码块的高亮语言 |
| `stata.fig.format` | `png` | 导出格式 |
| `stata.fig.width` | `1600` | 导出宽度（像素） |
| `stata.fig.height` | `NULL` | 导出高度（像素） |
| `stata.fig.opts` | `NULL` | 追加给 `graph export` 的选项 |
| `stata.fig.auto` | `TRUE` | 是否自动补 `graph export` |
| `stata.fig.gph` | `TRUE` | `.gph` 是否转成图片 |
| `fig.path` | `figure/` | 图片保存目录 |
| `fig.cap` | `NULL` | 图片标题 |
| `out.width` | `NULL` | 文档中的显示宽度 |
| `stata.keep` | `FALSE` | 是否把 `.do` 和日志副本保存到 `stata-debug/` |

`stata.path` 也可以由环境变量 `STATA_PATH` 指定。设 `stata.keep=TRUE` 会保留 `.do` 和日志，方便排查问题。

## 实现要点

<details>
<summary>点开看代码结构</summary>

- `R/engine.R` — 全部逻辑：`find_stata_path()` 探测本机 Stata；`split_stata_blocks()` 按 `///` 续行拆分命令；`is_graph_block()` / `inject_graph_exports()` 识别绘图命令并补导出；`stata_log_segments()` 按命令提示符把日志切成「命令 → 输出」分段；`stata_engine()` 是注册给 knitr 的引擎主体
- Stata 以批处理模式运行（`-b do`），在 `.do` 前后埋 `@@RMD_STATA_BEGIN@@` / `@@RMD_STATA_END@@` 标记来截取本次输出。批处理遇错会静默停止且退出码仍为 0，所以靠结束标记是否存在来判断是否中断
- 输出清洗统一在 `stata_clean_output()`：去提示符、加 `*>`、过滤提示信息、合并空行
- 图片对回原命令靠两条线索：自动导出用命令序号，显式 `graph export` / `graph save` 用代码块里引号包围的路径。仅靠执行前后的文件快照差会在重复 knit 时漏掉旧图片，因此必须直接从代码解析导出路径
- 逐块拼装 Markdown：连续无图的命令合并成一个代码块，遇到有图的命令就断开，把图片插在该命令正下方
- 语法高亮用 `knitr::opts_hooks$set(engine = ...)` 只给 `{stata}` 块设置 `lang`，不影响其他引擎；引擎内部也支持 `stata.lang` 单块覆盖

</details>

## 已知限制

- 依赖本机安装 Stata；引擎只调用 `stata-mp` / `stata-se` / `stata-ic` 的命令行批处理模式，不支持交互式窗口
- Stata 批处理遇错时不会返回非零退出码，只能靠日志结束标记提示「代码执行中断」
- 语法高亮的实际效果取决于 pandoc 是否认识 `stata`；老版本 pandoc 会降级到 `r` 或 `text`
- 图片按代码块标签命名，同一文档里重复使用同一标签时请留意文件名冲突

## 致谢

- 实现思路参考了 knitr 自定义语言引擎与 RStata 讲义的输出风格
- 开发：微信公众号 **RStata** · rstata_inc@163.com

MIT License
