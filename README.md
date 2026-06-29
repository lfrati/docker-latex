# latexbox

Compile LaTeX projects to PDF inside a throwaway Docker container — **no TeX Live on your host, and no build artifacts in your project tree.**

Your project folder only ever receives the final `.pdf`. Every intermediate file (`.aux`, `.log`, `.fls`, `.fdb_latexmk`, `.toc`, `.out`, …) lives in a per-project cache *outside* the tree, which also makes rebuilds incremental.

## Requirements

- Docker
- [`entr`](https://eradman.com/entrproject/) — only for `latexbox watch` (`apt install entr`)

## Install

Symlink `latexbox` onto your `PATH`:

```bash
ln -s /path/to/latexbox/latexbox ~/.local/bin/latexbox
```

The script resolves its own real path through symlinks, so it always finds its sibling `Dockerfile` / `compile.sh` regardless of where the symlink lives. The Docker image is built automatically on first use (one-time, ~2 GB of TeX Live).

## Usage

```bash
latexbox build <dir> [main.tex]   # compile once (prints errors on failure)
latexbox watch <dir> [main.tex]   # recompile on every save (needs entr)
latexbox clean [<dir>]            # drop a project's cache (or all caches)
```

`main.tex` is the default entry point; pass another filename to override it.

```bash
latexbox build ~/papers/collatz                # builds main.tex -> main.pdf
latexbox build ~/papers/collatz article.tex    # builds article.tex -> article.pdf
latexbox watch ~/papers/collatz                # rebuilds on each save
```

On a successful build you get `compile: OK -> main.pdf`. On failure, the exact
errors are printed automatically:

```
===== compile FAILED (exit 12) — errors from main.log =====
./main.tex:41: Undefined control sequence.
l.41 \badcommandXYZ
===== (full log preserved in the project cache) =====
```

## How it works

```
Host                                   Container
──────────────────────────────────────────────────────────────────
project dir ──bind mount──> /work        (sources in, final PDF out)
cache dir   ──bind mount──> /build        (persistent: all intermediates)
compile.sh  ──bind mount──> /usr/local/bin/compile
                              │
                              ├─ cp -a /work/. /build/   (refresh sources;
                              │                           intermediates kept)
                              ├─ cd /build
                              ├─ latexmk -pdf ... main.tex
                              │  (reuses cached .aux/.fdb -> incremental)
                              ├─ cp main.pdf /work/      (only the PDF returns)
                              └─ container exits; /build cache persists on host
```

Three design choices make this work:

1. **Sources are compiled in `/build`, not `/work`.** All the intermediate
   files LaTeX generates land in the cache, never in your project tree.
2. **The cache persists between runs.** `cp -a` refreshes sources without
   deleting `latexmk`'s state, so rebuilds are incremental (fast saves).
3. **`latexmk`** manages the multi-pass cycle (pdflatex → bibtex → pdflatex …)
   so references and citations resolve without manual reruns.
4. **The container runs as you** (`--user $(id -u):$(id -g)`), so the output
   PDF and cache files are owned by your user, not root.

`compile.sh` is **bind-mounted** at runtime rather than baked into the image,
so editing the build logic never requires an image rebuild.

## The cache

Each project gets its own cache directory under
`${XDG_CACHE_HOME:-~/.cache}/docker-latex/`, named `<basename>-<hash>`:

```
~/.cache/docker-latex/collatz-761c7ac4d5a6/
   ├── main.pdf, main.log, main.aux, main.fls, main.fdb_latexmk, ...
```

The suffix is a short sha256 of the project's **canonical absolute path**
(resolved through symlinks via `realpath`). This guarantees two distinct
projects never share a cache — even when path-flattening would collide
(`a/b_c` vs `a_b/c` vs `a/b/c`) — while staying readable and bounded in length.

Remove a project's cache (or all of them) with:

```bash
latexbox clean ~/papers/collatz    # one project
latexbox clean                     # everything under the cache root
```

## Managing the image

```bash
docker build -t latexbox /path/to/latexbox   # rebuild (e.g. after editing Dockerfile)
docker images latexbox                        # check size
docker rmi latexbox                           # remove entirely
```

## Adding TeX Live packages

If a build fails because a package is missing, find which Debian package
provides it, add it to the `apt-get install` line in the `Dockerfile`, and
rebuild the image:

```bash
docker run --rm debian:bookworm-slim bash -c \
  "apt-get update -qq && apt-cache search texlive | grep <name>"
```

## Limitations

- **Fixed TeX Live version** — whatever ships with Debian bookworm. For a newer
  release, change the base image or install TeX Live from upstream.
- **No interactive debugging** — the container runs non-interactively
  (`-interaction=nonstopmode`); errors are printed and logged, not debugged in a
  shell.
