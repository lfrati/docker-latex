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

COPY compile.sh /usr/local/bin/compile
RUN chmod +x /usr/local/bin/compile

WORKDIR /work
ENTRYPOINT ["compile"]
CMD ["main.tex"]
