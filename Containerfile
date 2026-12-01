#
# Containerfile for GateMate RV32I Workbench
# Contains: Yosys (synth_gatemate), nextpnr-himbaechel, gmpack, openFPGALoader,
#           and riscv64-unknown-elf-gcc for supervisor firmware builds.
#
FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    tar \
    gzip \
    make \
    git \
    python3 \
    gcc-riscv64-unknown-elf \
    libusb-1.0-0 \
    libftdi1-2 \
    libhidapi-libusb0 \
    udev \
    && rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    DPKG_ARCH=$(dpkg --print-architecture); \
    case "${DPKG_ARCH}" in \
        amd64) CAD_ARCH="x64" ;; \
        arm64) CAD_ARCH="arm64" ;; \
        *) echo "Unsupported architecture: ${DPKG_ARCH}" >&2; exit 1 ;; \
    esac; \
    DOWNLOAD_URL=$(curl -fsSL "https://api.github.com/repos/YosysHQ/oss-cad-suite-build/releases?per_page=10" | python3 -c "import sys, json; arch='${CAD_ARCH}'; urls=[a['browser_download_url'] for r in json.load(sys.stdin) for a in r.get('assets', []) if f'oss-cad-suite-linux-{arch}-' in a['name'] and a['name'].endswith('.tgz')]; print(urls[0] if urls else '')"); \
    test -n "${DOWNLOAD_URL}"; \
    echo "Downloading ${DOWNLOAD_URL}..."; \
    curl -fsSL -o /tmp/oss-cad-suite.tgz "${DOWNLOAD_URL}"; \
    mkdir -p /opt; \
    tar -xzf /tmp/oss-cad-suite.tgz -C /opt; \
    rm -f /tmp/oss-cad-suite.tgz

ENV PATH="/opt/oss-cad-suite/bin:${PATH}"

WORKDIR /work
CMD ["make", "bitstream"]
