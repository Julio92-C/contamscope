FROM rocker/r-ver:4.5.0
LABEL org.opencontainers.image.source="https://github.com/Julio92-C/contamscope" \
      org.opencontainers.image.description="contamscope: taxonomy and contaminant assessment for low-biomass microbiome data" \
      org.opencontainers.image.licenses="MIT"

COPY --from=ghcr.io/astral-sh/uv:0.11 /uv /uvx /usr/local/bin/
# The report tools' virtualenv lives outside the R library (which may be read-only for non-root users).
# UV_PROJECT_ENVIRONMENT stays set at runtime so `uv run --project <report>` finds the same environment.
# UV_NO_DEV=1 makes runtime `uv run` skip the dev group (pytest), matching the `uv sync --no-dev` below.
ENV UV_PYTHON_INSTALL_DIR=/opt/uv/python UV_CACHE_DIR=/opt/uv/cache UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/opt/uv/report-venv UV_NO_DEV=1

# R dependencies (binaries from Posit Package Manager, set by rocker)
RUN Rscript -e "install.packages(c('BiocManager','remotes','yaml','jsonlite','vegan','ggplot2','patchwork','testthat','withr'))" \
 && Rscript -e "BiocManager::install('decontam', update = FALSE, ask = FALSE)" \
 && Rscript -e "remotes::install_github('Shenhav-and-Korem-labs/SCRuB@13366bf68c801ebaa1d40a47459950e297587e8a', upgrade = 'never')"

COPY . /opt/contamscope
RUN R CMD INSTALL /opt/contamscope \
 && rm -rf /opt/contamscope

# Python: pandas for cs_verify, and the report tools' environment, cached for offline use
RUN uv python install 3.12 \
 && uv run --no-project --with pandas python -c "import pandas" \
 && REPORT=$(Rscript -e "cat(system.file('report', package = 'contamscope'))") \
 && UV_PROJECT_ENVIRONMENT=/opt/uv/report-venv uv sync --project "$REPORT" --no-dev \
 && chmod -R a+rX /opt/uv && chmod -R a+rwX /opt/uv/cache

# Runtime: only the cache, so the offline smoke test and offline users never touch the network
ENV UV_OFFLINE=1
# contamscope-draft and contamscope-round (absolute shebangs into the venv), after R and the system tools
ENV PATH="$PATH:/opt/uv/report-venv/bin"

WORKDIR /work
CMD ["R"]
