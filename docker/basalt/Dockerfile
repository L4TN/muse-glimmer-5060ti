# Basalt 0.12.0 (https://github.com/jesdga95/basalt, MIT) with rtx5060ti.patch, compiled with only the Muse Glimmer model family.
# RTX 50 only (sm_120). No model weights inside.
#   docker build -t basalt-muse:7479c5c docker/basalt/
#
# rtx5060ti.patch holds the RTX 5060 Ti kernels of https://github.com/Tonours/basalt-rtx5060ti (MIT, license in LICENSE.basalt):
# branch glimmer-opt-v18, commit 7479c5c56903c5a3e9714f61b5c545540edcbb6d. PATCHED_TREE is that commit's tree, so the build stops
# unless the patched source is identical to it.
ARG CUDA_VERSION=13.3.1

FROM nvidia/cuda:${CUDA_VERSION}-devel-ubuntu24.04 AS source
ARG BASALT_REPO=https://github.com/jesdga95/basalt.git
# 0.12.0 and the 6 commits after it (community results, docs and one web page fix)
ARG BASALT_REF=f3f0a0d9d9c66c4a6e4624ee295224ef11b15c42
ARG PATCHED_TREE=379f3ad4f646e92df568780b2bfee715c8e7bb0b
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential ca-certificates cmake curl git ninja-build python3 python3-venv \
    && rm -rf /var/lib/apt/lists/*
COPY rtx5060ti.patch /tmp/
RUN set -eux; git init -q /opt/basalt; cd /opt/basalt; git remote add origin "$BASALT_REPO"; \
    git fetch -q --depth 1 origin "$BASALT_REF"; git checkout -q FETCH_HEAD; \
    git apply --index --whitespace=nowarn /tmp/rtx5060ti.patch; test "$(git write-tree)" = "$PATCHED_TREE"
WORKDIR /opt/basalt

FROM source AS build
# Each job can take about 2 GB of RAM.
ARG BUILD_JOBS=3
# The image is for the CPU that builds it. To run it on another one, name that one here (znver3, alderlake...).
ARG HOST_MARCH=native
# Same path in both stages: the scripts of .venv name it absolutely.
RUN set -eux; export UV_PYTHON=/usr/bin/python3 UV_PYTHON_PREFERENCE=only-system UV_PYTHON_DOWNLOADS=never UV_LINK_MODE=copy; \
    cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DBASALT_MODELS=museglimmer \
      -DCMAKE_CUDA_ARCHITECTURES=120a -DCMAKE_CXX_FLAGS="-march=$HOST_MARCH -mtune=$HOST_MARCH"; \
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

# The patched engine reads prompts with 4-bit activations by default. mxfp8 keeps them at 8 bits: slower reading, less rounding.
ENV BASALT_STQ_PROMPT_MODE=mxfp8
# HOME=/data: the server keeps its logs there (mounted by scripts/basalt-run.sh).
ENV HOME=/data PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PATH=/opt/basalt/bin:$PATH
WORKDIR /opt/basalt
EXPOSE 18080
ENTRYPOINT ["basalt"]
CMD ["doctor"]
