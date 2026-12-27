# syntax=docker/dockerfile:1
#
# Build environment for the microLind project:
#   - 6309 software (lwtools, CMOC, vasm/vlink/vbcc)
#   - disk images   (ToolShed)
#   - GAL logic     (Microchip/Atmel WinCUPL's cupl.exe, run through Wine)
#   - AVR firmware  (avr-gcc)
#   - programming   (minipro, for the TL866/T48/T56 programmers)
#
# The image targets x86-64 hosts only.

# ---------------------------------------------------------------------------
# Stage 1: build and unpack everything that Ubuntu does not package.
# The results end up in /usr/local and /opt/wincupl. The downloads in this
# stage are pinned to a version and a checksum.
# ---------------------------------------------------------------------------
FROM ubuntu:24.04 AS tools

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    7zip \
    bison \
    build-essential \
    ca-certificates \
    flex \
    libusb-1.0-0-dev \
    markdown \
    msitools \
    pkg-config \
    unzip \
    zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp/build

# lwtools: lwasm, lwlink, lwar, lwobjdump
ARG LWTOOLS_VERSION=4.26
ARG LWTOOLS_SHA256=1eed7a8ab9e82403badf351c1ac7de9d26aaae126f7acac9ecde906fd6636bff
ADD --checksum=sha256:${LWTOOLS_SHA256} https://www.lwtools.ca/releases/lwtools/lwtools-${LWTOOLS_VERSION}.tar.gz lwtools.tar.gz
RUN mkdir lwtools && \
    tar xf lwtools.tar.gz -C lwtools --strip-components=1 && \
    make -C lwtools && \
    make -C lwtools install

# minipro: programs the GALs, the ROMs and the AVR
ARG MINIPRO_VERSION=0.7.4
ARG MINIPRO_SHA256=e41fb5a97c74a7e9c7d012e864a622096e819180bec504069e34664f6a360531
ADD --checksum=sha256:${MINIPRO_SHA256} https://gitlab.com/DavidGriffith/minipro/-/archive/${MINIPRO_VERSION}/minipro-${MINIPRO_VERSION}.tar.gz minipro.tar.gz
RUN mkdir minipro && \
    tar xf minipro.tar.gz -C minipro --strip-components=1 && \
    make -C minipro && \
    make -C minipro install

# ToolShed: os9, decb and other tools for OS-9, NitrOS-9 and Disk BASIC images.
# The build runs its unit tests. cocofuse is left out, because mounting a disk
# image needs FUSE privileges that the container does not have.
ARG TOOLSHED_VERSION=2.7.0
ARG TOOLSHED_SHA256=5452aac6a9d00c060c5033c9f80e4589719ab84a7eba11fb9c77630c31b1279f
ADD --checksum=sha256:${TOOLSHED_SHA256} https://github.com/nitros9project/toolshed/archive/refs/tags/v${TOOLSHED_VERSION}.tar.gz toolshed.tar.gz
RUN mkdir toolshed && \
    tar xf toolshed.tar.gz -C toolshed --strip-components=1 && \
    make -C toolshed/build/unix NO_COCOFUSE=1 install

# WinCUPL 5.30.4 (CUPL compiler 5.0a). The installer is a GUI program, so the
# MSI inside it is unpacked instead. Only the command line tools are kept.
ARG WINCUPL_URL=https://ww1.microchip.com/downloads/aemDocuments/documents/OTH/ProductDocuments/SoftwareLibraries/Firmware/awincupl.exe.zip
ARG WINCUPL_SHA256=45b4f911f7c73668dbef8650b6fa2ab0d106ff2b644640e92f12a7703fa52f51
ADD --checksum=sha256:${WINCUPL_SHA256} ${WINCUPL_URL} wincupl.zip
RUN mkdir wincupl && \
    cd wincupl && \
    unzip -q ../wincupl.zip awincupl.exe && \
    7z x -y '-t#' awincupl.exe >/dev/null && \
    msiextract -C msi 9.msi >/dev/null && \
    mkdir -p /opt/wincupl && \
    cp -r msi/Wincupl/Shared msi/Wincupl/WinCupl/Fitters /opt/wincupl/ && \
    test -f /opt/wincupl/Shared/cupl.exe && \
    test -f /opt/wincupl/Shared/cupl.dl

# ---------------------------------------------------------------------------
# Stage 2: tools whose sites only work over plain http.
# These downloads are not checked against a checksum.
# ---------------------------------------------------------------------------
FROM tools AS http-tools

# CMOC, the 6809 C compiler. It needs lwasm and lwlink from stage 1.
# The site only keeps the latest version. If this download gives a 404, look up
# the current version on the CMOC home page and change CMOC_VERSION.
ARG CMOC_VERSION=0.1.102
ARG CMOC_URL=http://gvlsywt.cluster051.hosting.ovh.net/dev/cmoc-${CMOC_VERSION}.tar.gz
ADD ${CMOC_URL} cmoc.tar.gz
RUN mkdir cmoc && \
    tar xf cmoc.tar.gz -C cmoc --strip-components=1 && \
    cd cmoc && \
    ./configure --prefix=/usr/local && \
    make && \
    make install

# vasm and vlink. Upstream only offers "latest" archives over http.
ARG VASM_URL=http://www.compilers.de/vasm.tar.gz
ADD ${VASM_URL} vasm.tar.gz
RUN mkdir vasm && \
    tar xf vasm.tar.gz -C vasm --strip-components=1 && \
    mkdir -p vasm/obj && \
    make -C vasm CPU=6809 SYNTAX=std && \
    install vasm/vasm6809_std /usr/local/bin/

ARG VLINK_URL=http://www.compilers.de/vlink.tar.gz
ADD ${VLINK_URL} vlink.tar.gz
RUN mkdir vlink && \
    tar xf vlink.tar.gz -C vlink --strip-components=1 && \
    make -C vlink && \
    install vlink/vlink /usr/local/bin/

# vbcc, an optimizing C compiler. Its 6809/6309 code generator is part of the
# "hc12" target. The build asks which host types to use; an empty answer takes
# the default, which is right for x86-64 Linux.
ARG VBCC_URL=http://www.ibaug.de/vbcc/vbcc.tar.gz
ADD ${VBCC_URL} vbcc.tar.gz
RUN mkdir vbcc && \
    tar xf vbcc.tar.gz -C vbcc --strip-components=1 && \
    mkdir -p vbcc/bin && \
    yes '' | make -C vbcc TARGET=hc12 && \
    install vbcc/bin/vc vbcc/bin/vbcchc12 vbcc/bin/vprof /usr/local/bin/

# ---------------------------------------------------------------------------
# Stage 3: the build environment itself.
# ---------------------------------------------------------------------------
FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive
ARG HOST_UID=1000
ARG HOST_GID=1000
ARG USER_NAME=ubuntu

# Basic build packages, for building and analysing
RUN apt-get update && \
    apt-get install -y \
    apt-utils \
    tzdata \
    build-essential \
    cmake \
    gdb \
    git \
    pkg-config \
    gcovr \
    lcov \
    nano \
    unzip \
    zip \
    wget \
    curl \
    patch \
    bison \
    flex \
    libsasl2-2 \
    bash-completion \
    && rm -rf /var/lib/apt/lists/*

RUN echo ". /etc/bash_completion" >> /etc/bash.bashrc

# Component dependencies from APT, generators, testing, and runtime
RUN apt-get update && \
    apt-get install -y \
    python3-venv \
    python3-pip \
    texlive-latex-base \
    clang-format \
    clang-tidy \
    cppcheck \
    check \
    libgtest-dev \
    libgmock-dev \
    libreadline-dev \
    libpthread-stubs0-dev \
    libnewlib-arm-none-eabi \
    libwxgtk3.2-dev \
    libusb-1.0-0-dev \
    gcc-avr \
    binutils-avr \
    avr-libc \
    gdb-avr \
    srecord \
    && rm -rf /var/lib/apt/lists/*

# 32-bit Wine, which runs the CUPL compiler. No display is needed.
RUN dpkg --add-architecture i386 && \
    apt-get update && \
    apt-get install -y --no-install-recommends wine wine32:i386 \
    && rm -rf /var/lib/apt/lists/*

COPY --from=http-tools /usr/local /usr/local
COPY --from=tools /opt/wincupl /opt/wincupl
COPY --chmod=755 scripts/cupl /usr/local/bin/cupl

# vc, the vbcc driver, reads $VBCC/config/vc.config
ENV VBCC=/opt/vbcc
COPY config/vc.config /opt/vbcc/config/vc.config

RUN set -eux; \
    if ! getent group "${HOST_GID}" >/dev/null; then \
        groupadd -g "${HOST_GID}" "${USER_NAME}"; \
    fi; \
    if id -u "${USER_NAME}" >/dev/null 2>&1; then \
        usermod -u "${HOST_UID}" -g "${HOST_GID}" "${USER_NAME}"; \
    else \
        useradd -o -m -s /bin/bash -u "${HOST_UID}" -g "${HOST_GID}" "${USER_NAME}"; \
    fi; \
    usermod -a -G plugdev "${USER_NAME}"; \
    chown -R "${HOST_UID}:${HOST_GID}" "/home/${USER_NAME}"

USER ${USER_NAME}
WORKDIR /home/${USER_NAME}

# Fail the image build, not the first project build, if a tool is broken.
# This also creates the user's Wine prefix, so the first cupl run is fast.
RUN --mount=type=bind,source=tests,target=/tmp/tests bash /tmp/tests/smoke-test.sh

CMD ["bash"]
