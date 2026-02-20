# docker-latex

A containerized LaTeX toolchain that compiles `.tex` projects into PDFs without installing TeX Live on the host system. The build produces only the final PDF — all intermediate artifacts are discarded when the container exits.

## Requirements

- Docker (tested with Docker Engine 29.x)

## Quick start

```bash
pdflatex ~/path/to/project              # compiles main.tex (default)
pdflatex ~/path/to/project paper.tex    # compiles a different entry point
```

The Docker image is built automatically on first invocation.

## Project structure

```
docker-latex/
├── Dockerfile      # Image definition (Debian bookworm-slim + TeX Live)
├── compile.sh      # Container entrypoint — orchestrates the build
├── pdflatex        # Host-side wrapper script
└── README.md
```

## Installation

Symlink `pdflatex` to a directory on your `PATH`:

```bash
ln -s /path/to/docker-latex/pdflatex ~/.local/bin/pdflatex
```

The script resolves its own real path through symlinks, so it will always find the Dockerfile and `compile.sh` relative to itself regardless of where the symlink lives.

## Architecture

### Design goals

1. **Isolation** — TeX Live (~2 GB of packages) lives entirely inside a Docker image. Removing or upgrading the toolchain is a single `docker rmi`.
2. **Clean output** — LaTeX generates dozens of intermediate files (`.aux`, `.log`, `.bbl`, `.blg`, `.fls`, `.fdb_latexmk`, `.out`, `.toc`, `.synctex.gz`, etc.). None of these should end up on the host filesystem.
3. **Correct builds** — `latexmk` manages the multi-pass compilation cycle (pdflatex, bibtex, pdflatex, pdflatex) automatically, so references and citations resolve correctly without manual re-runs.

### Compilation pipeline

```
Host                          Container
─────────────────────────────────────────────────────────────
project dir ──mount──> /work (bind mount)
                         │
                         ├─ cp -a /work/. /tmp/build/
                         │  (full copy of sources)
                         │
                         ├─ cd /tmp/build
                         ├─ latexmk -pdf main.tex
                         │  (all .aux/.log/.bbl/… land here)
                         │
                         ├─ cp main.pdf /work/
                         │  (only the PDF goes back)
                         │
                         └─ container exits
                            /tmp/build is destroyed
```

The key mechanism is the intermediate copy step. Sources are duplicated from the bind-mounted `/work` into `/tmp/build` inside the container. `latexmk` runs there, so every intermediate file it generates stays in `/tmp/build`. After compilation, only the final PDF is copied back to `/work` (the host directory). When the container exits, `/tmp/build` and all its contents are destroyed.

### Image contents

The Dockerfile installs the following Debian packages on top of `bookworm-slim`:

| Package                       | Purpose                                              |
|-------------------------------|------------------------------------------------------|
| `texlive-latex-base`          | Core LaTeX engine (pdflatex) and essential classes    |
| `texlive-latex-recommended`   | Standard packages (graphicx, hyperref, natbib, etc.) |
| `texlive-latex-extra`         | Extended packages (tcolorbox, adjustbox, etc.)        |
| `texlive-fonts-recommended`   | Standard font families (Times, Computer Modern, etc.) |
| `texlive-science`             | Packages for scientific typesetting (siunitx, etc.)   |
| `texlive-pictures`            | TikZ, PGF, and related drawing packages               |
| `latexmk`                     | Build automation (dependency-aware multi-pass runner)  |

The `apt` cache is purged after installation to minimize image size.

### Container entrypoint (`compile.sh`)

```bash
#!/bin/bash
set -euo pipefail

MAIN_TEX="$1"
BASENAME="${MAIN_TEX%.tex}"

BUILD="/tmp/build"
cp -a /work/. "$BUILD"/
cd "$BUILD"

latexmk -pdf -interaction=nonstopmode "$MAIN_TEX"

cp "$BUILD/$BASENAME.pdf" /work/
```

- `set -euo pipefail` — Exits on any error, undefined variable, or broken pipe.
- `cp -a` — Archive copy preserves directory structure, permissions, and symlinks.
- `-interaction=nonstopmode` — Prevents pdflatex from halting on errors and waiting for interactive input.
- `-pdf` — Tells latexmk to produce PDF output via pdflatex.

### Host wrapper (`pdflatex`)

The wrapper script resolves its own real path (following symlinks via `readlink -f`) to locate the Dockerfile directory. This means it can be symlinked from anywhere on `PATH` and will still find its sibling files.

It then performs the following steps:

1. **Argument validation** — Resolves the project directory to an absolute path; verifies the directory and main `.tex` file exist.
2. **Image auto-build** — If the `latex-toolchain` image is not found locally, it runs `docker build` against its own directory automatically. This happens once.
3. **Container execution** — Runs the container with:
   - `--rm` — Container is removed after exit.
   - `-v "$PROJECT_DIR":/work` — Bind-mounts the project directory.
   - `--user "$(id -u):$(id -g)"` — Runs as the host user so the output PDF has correct ownership.

## Managing the image

```bash
# Rebuild the image (e.g., after editing the Dockerfile)
docker build -t latex-toolchain /path/to/docker-latex

# Check image size
docker images latex-toolchain

# Remove the image entirely
docker rmi latex-toolchain
```

## Adding TeX Live packages

If compilation fails because a package is missing, identify which Debian package provides it:

```bash
# Search for a TeX package name
docker run --rm debian:bookworm-slim bash -c \
  "apt-get update -qq && apt-cache search texlive | grep <package>"
```

Then add the package to the `RUN apt-get install` line in the Dockerfile and rebuild.

## Limitations

- **No incremental builds.** Sources are copied fresh into the container on every run, and intermediate files are discarded after. This is by design (clean output), but means large projects pay the full compilation cost each time.
- **No shell access during compilation.** The container runs non-interactively. Errors are printed to stdout/stderr but cannot be debugged interactively inside the container.
- **Fixed TeX Live version.** The image uses whatever version of TeX Live ships with Debian bookworm. To use a newer release, change the base image or install TeX Live from upstream.
