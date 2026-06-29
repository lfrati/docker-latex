#!/bin/bash
# Runs INSIDE the container.
#
# /work  = bind-mounted project dir (sources in, final PDF out)
# /build = persistent per-project cache dir (all intermediates + the .log)
#
# Sources are refreshed into /build with `cp -a`, which overwrites changed
# files but never deletes existing ones, so latexmk's intermediate state
# (.aux/.fls/.fdb_latexmk/...) survives between runs -> incremental builds.
# Only the final PDF is copied back to /work; everything else stays in /build.
set -uo pipefail

MAIN_TEX="${1:-main.tex}"
BASENAME="${MAIN_TEX%.tex}"
BUILD="/build"

cp -a /work/. "$BUILD"/
cd "$BUILD" || { echo "compile: cannot enter $BUILD" >&2; exit 1; }

if latexmk -pdf -interaction=nonstopmode -file-line-error "$MAIN_TEX"; then
    cp "$BUILD/$BASENAME.pdf" /work/
    echo "compile: OK -> $BASENAME.pdf"
else
    rc=$?
    echo "" >&2
    echo "===== compile FAILED (exit $rc) — errors from $BASENAME.log =====" >&2
    # Catch: file:line: errors (-file-line-error), TeX '!' errors incl.
    # '!pdfTeX error:', the 'l.NN' context lines, and fatal/driver errors.
    grep -E '^(.+:[0-9]+:|!|l\.[0-9]+)|Fatal error|LaTeX Error|pdfTeX error' \
        "$BUILD/$BASENAME.log" | head -n 40 >&2 || true
    echo "===== (full log preserved in the project cache) =====" >&2
    exit "$rc"
fi
