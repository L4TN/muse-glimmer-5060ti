# Basalt (https://github.com/jesdga95/basalt, MIT) compiled from a pinned commit, with only the Muse Glimmer model family.
# RTX 50 only (sm_120). No model weights inside.
#   docker build -t basalt-muse:9890995 docker/basalt/
#
# Why not the 0.11.0 release: 256K with an int8 KV fits a 16 GB card only since this later commit, which moves the token
# table to system RAM and places the KV with `kv-resident: auto`.
ARG CUDA_VERSION=13.3.1

FROM nvidia/cuda:${CUDA_VERSION}-devel-ubuntu24.04 AS build
ARG BASALT_REPO=https://github.com/jesdga95/basalt.git
ARG BASALT_REF=9890995ec3fdc54110e6f449874c8df4a703b88b
# Each job can take about 2 GB of RAM.
ARG BUILD_JOBS=2
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential ca-certificates cmake curl git ninja-build python3 python3-venv \
    && rm -rf /var/lib/apt/lists/*
RUN set -eux; git init -q /opt/basalt; cd /opt/basalt; git remote add origin "$BASALT_REPO"; \
    git fetch -q --depth 1 origin "$BASALT_REF"; git checkout -q FETCH_HEAD
WORKDIR /opt/basalt
# Same path in both stages: the scripts of .venv name it absolutely.
RUN set -eux; export UV_PYTHON=/usr/bin/python3 UV_PYTHON_PREFERENCE=only-system UV_PYTHON_DOWNLOADS=never UV_LINK_MODE=copy; \
    cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DBASALT_MODELS=museglimmer; \
    cmake --build build -j"$BUILD_JOBS"; \
    git rev-parse HEAD > BASALT_COMMIT; rm -rf build .git docs/img docs/community docs/assets; chmod -R a+rX .

FROM nvidia/cuda:${CUDA_VERSION}-runtime-ubuntu24.04
LABEL org.opencontainers.image.source="https://github.com/L4TN/muse-glimmer-5060ti" \
      org.opencontainers.image.description="Basalt (pinned commit, Muse Glimmer only) for NVIDIA sm_120 (RTX 50). No model weights." \
      org.opencontainers.image.licenses="MIT"
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl python3 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /opt/basalt /opt/basalt

# HOME=/data: the server keeps its logs there (mounted by scripts/basalt-run.sh).
ENV HOME=/data PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PATH=/opt/basalt/bin:$PATH
WORKDIR /opt/basalt
EXPOSE 18080
ENTRYPOINT ["basalt"]
CMD ["doctor"]
