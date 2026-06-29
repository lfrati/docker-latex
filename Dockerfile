FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    texlive-latex-base \
    texlive-latex-extra \
    texlive-latex-recommended \
    texlive-fonts-recommended \
    texlive-science \
    texlive-pictures \
    latexmk \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /work

# Note: compile.sh is bind-mounted at runtime (to /usr/local/bin/compile),
# not COPYed in. Editing the build logic therefore needs no image rebuild.
