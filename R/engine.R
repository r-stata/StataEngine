# RMarkdown 的 Stata 代码运行引擎
# 在 Rmd 的 setup 代码块中 source 本文件后调用 register_stata_engine()

# 取默认值
.stata_default <- function(x, default) if (is.null(x)) default else x

#' 查找本机 Stata 可执行文件
#'
#' 依次检查环境变量 `STATA_PATH`、常见安装路径和 `PATH`，返回第一个可用路径。
#' @return 可执行文件路径；未找到时返回空字符串。
#' @export
find_stata_path <- function(){
  candidates <- c(
    Sys.getenv("STATA_PATH", unset = ""),
    "/usr/local/bin/stata-mp",
    "/usr/local/bin/stata-se",
    "/usr/local/bin/stata-ic",
    "/Applications/StataNow/StataMP.app/Contents/MacOS/stata-mp",
    "/Applications/StataNow/StataSE.app/Contents/MacOS/stata-se",
    "/Applications/Stata/StataMP.app/Contents/MacOS/stata-mp",
    "/Applications/Stata/StataSE.app/Contents/MacOS/stata-se",
    "C:/Program Files/Stata19/StataMP-64.exe",
    "C:/Program Files/Stata18/StataMP-64.exe",
    "C:/Program Files (x86)/Stata17/StataMP-64.exe"
  )
  for (p in candidates[nzchar(candidates)]){
    if (file.exists(p)) return(normalizePath(p, mustWork = FALSE))
  }
  found <- Sys.which(c("stata-mp", "stata-se", "stata-ic", "stata"))
  found <- found[nzchar(found)]
  if (length(found)) unname(found[1]) else ""
}

# 按 /// 续行把代码拆成完整的 Stata 命令块
split_stata_blocks <- function(code){
  if (!length(code)) return(list())
  blocks <- list()
  cur <- character()
  for (line in code){
    cur <- c(cur, line)
    if (!grepl("///[[:space:]]*$", trimws(line))){
      blocks[[length(blocks) + 1L]] <- cur
      cur <- character()
    }
  }
  if (length(cur)) blocks[[length(blocks) + 1L]] <- cur
  blocks
}

# 识别会产生图形的 Stata 命令块（graph export / graph save 本身不算）
is_graph_block <- function(block){
  first <- sub("^[[:space:]]+", "", block[1])
  if (grepl("^(\\*|//|/\\*)", first)) return(FALSE)
  low <- tolower(first)
  if (grepl("^(gr|graph)[[:space:]]+(export|save|use|set|dir|describe|rename|copy|close|drop|print|play|query)", low)) return(FALSE)
  grepl("^(tw|twoway|gr|graph|sc|scatter|line|hist|histogram|kdensity|function|lowess|lfit|qfit|lpoly|connected|area|bar|hbar|pie|box|hbox|dot)([[:space:]]|$)|^graph[[:space:]]+matrix", low)
}

# 生成 graph export 的选项串
stata_export_options <- function(options){
  width <- as.integer(.stata_default(options$stata.fig.width, 1600))
  parts <- sprintf("width(%d)", width)
  if (!is.null(options$stata.fig.height)){
    parts <- c(parts, sprintf("height(%d)", as.integer(options$stata.fig.height)))
  }
  if (!is.null(options$stata.fig.opts)){
    parts <- c(parts, sub("^,[[:space:]]*", "", options$stata.fig.opts))
  }
  paste(parts, collapse = " ")
}

# 在每个绘图命令块后面插入 graph export
inject_graph_exports <- function(blocks, graph_idx, paths, export_opts){
  if (!length(graph_idx)) return(unlist(blocks, use.names = FALSE))
  res <- character()
  k <- 0L
  for (i in seq_along(blocks)){
    res <- c(res, blocks[[i]])
    if (i %in% graph_idx){
      k <- k + 1L
      res <- c(res, sprintf('graph export "%s", replace %s', paths[k], export_opts))
    }
  }
  res
}

# 快照指定扩展名的文件，用于发现代码新生成的图片
stata_snapshot <- function(wd, ext){
  pat <- sprintf("\\.(%s)$", paste(ext, collapse = "|"))
  fl <- list.files(wd, pattern = pat, full.names = TRUE, recursive = TRUE, ignore.case = TRUE)
  normalizePath(fl, mustWork = FALSE)
}

# 把绝对路径转成相对于 Rmd 工作目录的路径（供 knitr 图片钩子使用）
stata_relative_path <- function(path, wd){
  path <- gsub("\\\\", "/", normalizePath(path, mustWork = FALSE))
  prefix <- paste0(gsub("\\\\", "/", wd), "/")
  if (startsWith(path, prefix)) substring(path, nchar(prefix) + 1L) else path
}

# 取代码块中引号包围的路径，用于把显式导出的图片对回原命令
stata_quoted_paths <- function(block){
  txt <- paste(block, collapse = " ")
  m <- gregexpr('"([^"]+)"', txt, perl = TRUE)[[1]]
  if (m[1] == -1L) return(character())
  gsub('^"|"$', "", regmatches(txt, list(m))[[1]])
}

stata_abs_path <- function(path, wd){
  if (grepl("^/", path) || grepl("^[A-Za-z]:[/\\\\]", path)){
    normalizePath(path, mustWork = FALSE)
  } else {
    normalizePath(file.path(wd, path), mustWork = FALSE)
  }
}

# 组织 Stata 批量模式的命令行参数
stata_build_args <- function(user_args, dofile){
  base <- if (identical(Sys.info()[["sysname"]], "Windows")){
    sprintf('/e do %s', shQuote(dofile))
  } else {
    sprintf('-b do %s', shQuote(dofile))
  }
  paste(c(user_args, base), collapse = " ")
}

# 执行 do 文件
stata_run <- function(exe, args){
  invisible(system2(exe, args, stdout = TRUE, stderr = TRUE))
}

# 从文本日志中截取用户代码执行区间，并识别 Stata 中断
stata_extract_log <- function(logfile){
  txt <- readLines(logfile, warn = FALSE, encoding = "UTF-8")
  begin <- which(trimws(txt) == "@@RMD_STATA_BEGIN@@")
  end <- which(trimws(txt) == "@@RMD_STATA_END@@")
  if (length(begin)){
    stop_at <- if (length(end) && end[1] > begin[1]) end[1] - 1L else length(txt)
    txt <- txt[(begin[1] + 1L):stop_at]
  }
  txt <- txt[!grepl("@@RMD_STATA_(BEGIN|END)@@", txt)]
  if (!length(end)){
    tail_txt <- tail(txt[nzchar(trimws(txt))], 3L)
    warning("Stata execution interrupted: ", paste(trimws(tail_txt), collapse = " | "), call. = FALSE)
  }
  txt
}

# 清洗输出：过滤提示信息、合并空行、加 *> 前缀
stata_clean_output <- function(lines, options, keep_commands = FALSE){
  if (!keep_commands){
    lines <- lines[!grepl("^[[:space:]]*[.>]+[[:space:]]", lines)]
  } else {
    lines <- sub("^[[:space:]]*[.>][[:space:]]+", "", lines)
  }
  if (!isFALSE(options$stata.output.filter)){
    pat <- c(
      "^\\(.*data\\)$",
      "^file .*written in .* format$",
      "^file .*saved$",
      "^\\(bin[[:space:]]*=.*\\)$",
      "^\\(file .*not found\\)$",
      options$stata.output.drop
    )
    drop <- rep(FALSE, length(lines))
    for (p in pat) drop <- drop | grepl(p, lines, ignore.case = TRUE)
    lines <- lines[!drop]
  }
  if (length(lines) > 1L){
    blank <- !nzchar(trimws(lines))
    lines <- lines[!(blank & c(FALSE, blank[-length(blank)]))]
  }
  while (length(lines) && !nzchar(trimws(lines[1]))) lines <- lines[-1]
  while (length(lines) && !nzchar(trimws(lines[length(lines)]))) lines <- lines[-length(lines)]
  ifelse(nzchar(trimws(lines)), paste0("*> ", lines), "")
}

# 按 Stata 日志的命令提示符把输出拆成「命令 -> 输出」分段
stata_log_segments <- function(txt){
  segs <- list()
  cur_cmd <- character()
  cur_out <- character()
  push <- function(){
    if (length(cur_cmd) || length(cur_out)){
      segs[[length(segs) + 1L]] <<- list(cmd = cur_cmd, out = cur_out)
    }
    cur_cmd <<- character()
    cur_out <<- character()
  }
  for (line in txt){
    if (grepl("^[[:space:]]*[.][[:space:]]", line)){
      push()
      cur_cmd <- sub("^[[:space:]]*[.][[:space:]]+", "", line)
    } else if (grepl("^[[:space:]]*>[[:space:]]", line) && length(cur_cmd)){
      cur_cmd <- c(cur_cmd, sub("^[[:space:]]*>[[:space:]]+", "", line))
    } else {
      cur_out <- c(cur_out, line)
    }
  }
  push()
  segs
}

# 把执行过程中新生成的 .gph 图导出为图片
stata_convert_gph <- function(gph_files, options, exe, user_args, tmpdir, start_num){
  fmt <- .stata_default(options$stata.fig.format, "png")
  wd <- .stata_default(knitr::opts_knit$get("root.dir"), getwd())
  rel <- vapply(seq_along(gph_files), function(i){
    knitr::fig_path(sprintf(".%s", fmt), options, number = start_num + i)
  }, character(1))
  abs_paths <- normalizePath(file.path(wd, rel), mustWork = FALSE)
  dir.create(dirname(abs_paths[1]), recursive = TRUE, showWarnings = FALSE)
  dofile <- file.path(tmpdir, paste0(basename(tmpdir), "-gph.do"))
  batchlog <- file.path(wd, paste0(basename(tmpdir), "-gph.log"))
  logfile <- file.path(tmpdir, "gph.log")
  lines <- c(
    "clear all",
    "set more off",
    "capture log close _all",
    sprintf('log using "%s", text replace name(gphconv)', logfile)
  )
  for (i in seq_along(gph_files)){
    lines <- c(lines,
      sprintf('graph use "%s"', gph_files[i]),
      sprintf('graph export "%s", replace %s', abs_paths[i], stata_export_options(options)))
  }
  lines <- c(lines, "log close gphconv", "exit, clear")
  writeLines(lines, dofile, useBytes = TRUE)
  stata_run(exe, stata_build_args(user_args, dofile))
  unlink(batchlog)
  abs_paths[file.exists(abs_paths)]
}

# knitr 自定义引擎
stata_engine <- function(options){
  code <- options$code
  # 代码块级高亮语言覆盖（主要针对 pandoc 不认识 stata 的情况）
  if (!is.null(options$stata.lang)) options$lang <- options$stata.lang
  if (isFALSE(options$eval)) return(knitr::engine_output(options, code, ""))

  exe <- .stata_default(options$stata.path, "")
  if (!nzchar(exe)) exe <- find_stata_path()
  if (!nzchar(exe)) stop("Stata executable not found; set chunk option stata.path or environment variable STATA_PATH.")

  wd <- .stata_default(knitr::opts_knit$get("root.dir"), getwd())
  wd <- normalizePath(wd, mustWork = FALSE)

  tmpdir <- tempfile("stata-rmd-")
  dir.create(tmpdir)
  if (!isTRUE(options$stata.keep)) on.exit(unlink(tmpdir, recursive = TRUE), add = TRUE)

  # 规划自动导出的图片路径：沿用 knitr 的 fig.path 和代码块标签
  fmt <- .stata_default(options$stata.fig.format, "png")
  blocks <- split_stata_blocks(code)
  graph_idx <- integer()
  if (!isFALSE(options$stata.fig.auto)){
    graph_idx <- which(vapply(blocks, is_graph_block, logical(1)))
  }
  if (length(graph_idx)){
    rel <- vapply(seq_along(graph_idx), function(i){
      knitr::fig_path(sprintf(".%s", fmt), options, number = i)
    }, character(1))
    auto_abs <- normalizePath(file.path(wd, rel), mustWork = FALSE)
    dir.create(dirname(auto_abs[1]), recursive = TRUE, showWarnings = FALSE)
  } else {
    auto_abs <- character()
  }
  exec_code <- inject_graph_exports(blocks, graph_idx, auto_abs, stata_export_options(options))

  # 快照已有图片，执行后只收集新出现的图片
  img_ext <- c("png", "pdf", "svg", "eps", "tif", "tiff", "jpg", "jpeg", "wmf")
  before_img <- stata_snapshot(wd, img_ext)
  before_gph <- stata_snapshot(wd, "gph")

  dofile <- file.path(tmpdir, paste0(basename(tmpdir), ".do"))
  batchlog <- file.path(wd, paste0(basename(tmpdir), ".log"))
  resultlog <- file.path(tmpdir, "result.log")
  writeLines(c(
    "clear all",
    "set more off",
    "set linesize 255",
    "capture log close _all",
    sprintf('log using "%s", text replace name(stataengine)', resultlog),
    sprintf('cd "%s"', wd),
    'display "@@RMD_STATA_BEGIN@@"',
    exec_code,
    'display "@@RMD_STATA_END@@"',
    "log close stataengine",
    "exit, clear"
  ), dofile, useBytes = TRUE)

  user_args <- options$stata.args
  stata_run(exe, stata_build_args(user_args, dofile))
  unlink(batchlog)
  mode <- .stata_default(options$stata.log, "result")
  raw <- stata_extract_log(resultlog)
  options$comment <- ""
  out_flat <- character()
  out_by_block <- vector("list", length(blocks))

  if (identical(mode, "full")){
    out_flat <- stata_clean_output(raw, options, keep_commands = TRUE)
  } else if (!identical(mode, "none")){
    # 按命令切分日志，把每条命令的输出对回原代码块
    segs <- Filter(function(s) length(s$cmd) > 0L, stata_log_segments(raw))
    # Stata 会把注释行和自动补的 graph export 也回显成命令，需排除后才能对齐
    segs <- Filter(function(s){
      cmd <- trimws(s$cmd[1])
      !grepl("^(\\*|//|/\\*)", cmd) &&
        !grepl("^(gr|graph)[[:space:]]+export", tolower(cmd))
    }, segs)
    segs <- lapply(segs, function(s){
      s$out <- stata_clean_output(s$out, options)
      s
    })
    k <- 1L
    for (i in seq_along(blocks)){
      # 纯注释行没有对应输出
      if (all(grepl("^[[:space:]]*(\\*|//|/\\*)", blocks[[i]]))) next
      if (k <= length(segs)){
        out_by_block[[i]] <- segs[[k]]$out
        k <- k + 1L
      }
    }
    while (k <= length(segs)){
      i <- max(1L, length(blocks))
      out_by_block[[i]] <- c(out_by_block[[i]], segs[[k]]$out)
      k <- k + 1L
    }
  }

  after_img <- stata_snapshot(wd, img_ext)
  auto_ok <- file.exists(auto_abs)
  auto_figs <- auto_abs[auto_ok]
  auto_idx <- graph_idx[auto_ok]
  # 从代码里解析显式导出的图片和 gph：重新 knit 时旧文件仍在，不能只靠快照差异
  exp_paths <- character()
  gph_paths <- character()
  for (b in blocks){
    first <- tolower(trimws(paste(b, collapse = " ")))
    q <- stata_quoted_paths(b)
    if (!length(q)) next
    abs_q <- vapply(q, stata_abs_path, character(1), wd = wd)
    if (grepl("^(gr|graph)[[:space:]]+export", first)) exp_paths <- c(exp_paths, abs_q)
    if (grepl("^(gr|graph)[[:space:]]+save", first)) gph_paths <- c(gph_paths, abs_q)
  }
  exp_paths <- unique(exp_paths[file.exists(exp_paths)])
  gph_paths <- unique(gph_paths[file.exists(gph_paths)])
  explicit_figs <- unique(c(setdiff(exp_paths, auto_figs),
    setdiff(after_img, c(before_img, auto_figs))))
  explicit_figs <- explicit_figs[file.exists(explicit_figs)]
  new_gph <- unique(c(gph_paths, setdiff(stata_snapshot(wd, "gph"), before_gph)))
  conv_figs <- character()
  conv_src <- character()
  if (!isFALSE(options$stata.fig.gph) && length(new_gph)){
    # 同一代码块已经自动导出过同名图时，不再重复插入 gph 转出的图片
    img_stems <- tools::file_path_sans_ext(basename(c(auto_figs, explicit_figs)))
    gph_stems <- tools::file_path_sans_ext(basename(new_gph))
    covered <- vapply(gph_stems, function(s){
      any(img_stems == s | startsWith(img_stems, paste0(s, "-")))
    }, logical(1))
    keep_gph <- new_gph[!covered]
    if (length(keep_gph)){
      conv_src <- keep_gph
      conv_figs <- stata_convert_gph(keep_gph, options, exe, user_args, tmpdir, length(auto_figs))
    }
  }

  # 把每张图对回生成它的代码块，以便插到该代码块下方
  quoted <- lapply(blocks, stata_quoted_paths)
  qabs <- lapply(quoted, function(v) vapply(v, stata_abs_path, character(1), wd = wd))
  match_block <- function(path){
    target <- normalizePath(path, mustWork = FALSE)
    for (i in seq_along(blocks)){
      if (length(qabs[[i]]) && any(qabs[[i]] == target)) return(i)
    }
    max(1L, length(blocks))
  }
  rec <- list()
  add_fig <- function(path, block){
    if (length(path) && file.exists(path)){
      rec[[length(rec) + 1L]] <<- list(path = path, block = block)
    }
  }
  for (j in seq_along(auto_figs)) add_fig(auto_figs[j], auto_idx[j])
  for (p in explicit_figs) add_fig(p, match_block(p))
  for (j in seq_along(conv_figs)) add_fig(conv_figs[j], match_block(conv_src[j]))
  if (length(rec)){
    ord <- order(vapply(rec, function(r) r$block, integer(1)), method = "radix")
    rec <- rec[ord]
  }
  figs_abs <- vapply(rec, function(r) r$path, character(1))
  figs_rel <- vapply(figs_abs, stata_relative_path, character(1), wd = wd)

  if (isTRUE(options$stata.keep)){
    debug_dir <- file.path(wd, "stata-debug")
    dir.create(debug_dir, recursive = TRUE, showWarnings = FALSE)
    file.copy(c(dofile, resultlog), debug_dir, overwrite = TRUE)
  }

  # 交给 knitr 的图片钩子生成 Markdown/LaTeX 图片语法，并按代码块分组
  extra_by_block <- vector("list", length(blocks))
  all_extra <- character()
  if (length(figs_rel)){
    options$fig.num <- length(figs_rel)
    # R 代码块由 knitr 逐图求值并裁剪这些选项，自定义引擎需要自己处理
    fig_vectors <- list()
    for (fld in c("fig.cap", "fig.scap", "fig.alt", "out.width", "out.height")){
      v <- options[[fld]]
      if (is.null(v)) next
      if (is.language(v)) v <- eval(v, envir = knitr::knit_global())
      options[[fld]] <- v
      if (length(v) > 1L) fig_vectors[[fld]] <- v
    }
    for (i in seq_along(figs_rel)){
      for (fld in names(fig_vectors)){
        v <- fig_vectors[[fld]]
        options[[fld]] <- v[min(i, length(v))]
      }
      options$fig.cur <- i
      mark <- getFromNamespace("run_hook_plot", "knitr")(figs_rel[i], options)
      all_extra <- c(all_extra, mark)
      b <- rec[[i]]$block
      extra_by_block[[b]] <- c(extra_by_block[[b]], mark)
    }
  }

  if (identical(mode, "none")){
    return(knitr::engine_output(options, code, character(), extra = all_extra))
  }
  if (identical(mode, "full")){
    return(knitr::engine_output(options, code, out_flat, extra = all_extra))
  }

  # 按代码块拼接：代码 + 结果留在同一代码块，图片插在该代码块下方
  source_hook <- knitr::knit_hooks$get("source")
  pieces <- character()
  trim_blank <- function(x){
    while (length(x) && !nzchar(trimws(x[length(x)]))) x <- x[-length(x)]
    x
  }
  if (!isFALSE(options$echo)){
    # 连续无图的命令仍放在同一个代码块里，遇到有图的命令才断开
    pending <- character()
    for (i in seq_along(blocks)){
      out <- out_by_block[[i]]
      if (length(out)) out <- c("", out, "")
      pending <- c(pending, blocks[[i]], out)
      ex <- extra_by_block[[i]]
      if (length(ex)){
        pieces <- c(pieces, source_hook(paste(trim_blank(pending), collapse = "\n"), options), ex)
        pending <- character()
      }
    }
    pending <- trim_blank(pending)
    if (length(pending)) pieces <- c(pieces, source_hook(paste(pending, collapse = "\n"), options))
  } else {
    for (i in seq_along(blocks)){
      out <- trim_blank(out_by_block[[i]])
      ex <- extra_by_block[[i]]
      if (!length(out) && !length(ex)) next
      op <- options
      op$results <- "markup"
      pieces <- c(pieces, knitr::engine_output(op, character(), out, extra = ex))
    }
  }
  paste(pieces, collapse = "\n")
}

#' 注册 Stata 引擎并设定默认代码块选项
#'
#' 在 R Markdown 文档的 setup 代码块中调用，之后即可用 \code{stata} 代码块执行 Stata。
#' @return 不可见地返回 `NULL`
#' @importFrom utils getFromNamespace tail
#' @export
register_stata_engine <- function(){
  knitr::knit_engines$set(stata = stata_engine)
  knitr::opts_chunk$set(
    stata.path = NULL,
    stata.args = NULL,
    stata.log = "result",
    stata.output.filter = TRUE,
    stata.output.drop = NULL,
    stata.lang = NULL,
    stata.keep = FALSE,
    stata.fig.format = "png",
    stata.fig.width = 1600,
    stata.fig.height = NULL,
    stata.fig.opts = NULL,
    stata.fig.auto = TRUE,
    stata.fig.gph = TRUE
  )
  invisible(NULL)
}

#' @rdname register_stata_engine
#' @export
use_stata_engine <- register_stata_engine

#' 查看 pandoc 支持的语法高亮语言
#'
#' 调用 pandoc 的 `--list-highlight-languages` 获取可用语言（小写）。
#' @return 字符向量；pandoc 不可用时返回空向量。
#' @export
stata_highlight_languages <- function(){
  pandoc <- tryCatch(rmarkdown::pandoc_exec(), error = function(e) "")
  if (!nzchar(pandoc) || !file.exists(pandoc)) return(character())
  out <- suppressWarnings(system2(pandoc, "--list-highlight-languages",
    stdout = TRUE, stderr = TRUE))
  tolower(trimws(out[nzchar(trimws(out))]))
}

#' 让 Stata 代码块获得语法高亮
#'
#' 在 R Markdown 文档的 setup 代码块中调用。默认自动检测：pandoc 支持 `stata`
#' 时直接用 \code{stata}，否则降级到 \code{r} 或 \code{text}。设置只作用于 \code{stata} 代码块，
#' 不影响 R 等其他引擎。
#' @param lang 高亮语言，字符标量。`NULL` 表示自动检测；可显式指定如 `"sas"`。
#' @return 不可见地返回实际使用的高亮语言。
#' @export
use_stata_highlight <- function(lang = NULL){
  supported <- stata_highlight_languages()
  if (is.null(lang)){
    lang <- if ("stata" %in% supported) "stata" else if ("r" %in% supported) "r" else "text"
  }
  lang <- tolower(as.character(lang)[1])
  knitr::opts_hooks$set(engine = function(options){
    eng <- if (is.null(options$engine)) "r" else options$engine
    if (identical(tolower(eng), "stata")) options$lang <- lang
    options
  })
  invisible(lang)
}
