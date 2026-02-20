#!/bin/bash
set -euo pipefail

MAIN_TEX="$1"
BASENAME="${MAIN_TEX%.tex}"

# Copy source into a temp build dir so intermediate junk stays there
BUILD="/tmp/build"
cp -a /work/. "$BUILD"/
cd "$BUILD"

# Run latexmk (handles pdflatex + bibtex reruns automatically)
latexmk -pdf -interaction=nonstopmode "$MAIN_TEX"

# Copy only the PDF back to the mounted volume
cp "$BUILD/$BASENAME.pdf" /work/
