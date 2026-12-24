# ---------- BASE STAGE (SHARED BY OTHER STAGES) ----------
# Noble Numbat (LTS, supported until 2029)
FROM ubuntu:24.04 AS ubuntu-base

ENV DEBIAN_FRONTEND=noninteractive
WORKDIR /workspace

# ---------- BUILD STAGE ----------
FROM ubuntu-base AS build

RUN apt-get update && apt-get install -y --no-install-recommends \
        # SYSTEM TOOLS
        # - ca-certificates: to ensure secure connections
        # - software-properties-common: to manage PPAs (and have add-apt-repository)
        ca-certificates \
        software-properties-common \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

RUN apt-get update && apt-get install -y --no-install-recommends \
        # LUAJIT
        # - luajit: the pinned version of SILE uses it, so we want it too for consistency
        luajit \
        # DEPENDENCIES NEEDED BY RESILIENT.SILE (see documentation)
        # except graphiz see below (Problem 1)
        graphicsmagick \
        ghostscript \
        inkscape \
        lilypond \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

# Problem 1:
# The version of graphviz in the Ubuntu 24.x repositories is VERY old...
# So we go for a custom installation of a pinned version of Graphviz 13.1.2.
# We need the universe repository for some dependencies of graphviz.
# The archive also has docs, development packages, language bindings, and debug symbols:
# we only need the core binaries for our purposes.
# curl and xz-utils are temporary here: we remove them in this same layer after unpacking.
RUN . /etc/os-release \
 && add-apt-repository universe \
 && apt-get update \
 && apt-get install -y --no-install-recommends curl xz-utils \
 && curl -fSL "https://gitlab.com/api/v4/projects/4207231/packages/generic/graphviz-releases/13.1.2/ubuntu_${VERSION_ID}_graphviz-13.1.2-debs.tar.xz" \
      -o graphviz.tar.xz \
 && tar -xJf graphviz.tar.xz \
 && apt-get install -y --no-install-recommends \
         ./graphviz_13.1.2-1_amd64.deb \
         ./libgraphviz4_13.1.2-1_amd64.deb \
 && apt-get purge -y curl xz-utils \
 && apt-get clean && rm -rf /var/lib/apt/lists/* graphviz.tar.xz ./*.deb ./*.ddeb \
 # Verify installation
 && dot -V

# ---------- FONTS STAGE ----------
FROM ubuntu-base AS fonts

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        # - curl: for fetching font files in the Makefile-fonts,
        curl \
        # - libarchive-tools: for 'bsdtar' compatibility (used in the Makefile-fonts)
        libarchive-tools \
        # - make: for the font Makefiles
        make \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

# Add curated set of decent fonts for examples
# The makefile will download and install them in .fonts/
COPY ./build/Makefile-fonts ./
RUN make -f Makefile-fonts allfonts

# Non-free fonts are excluded by default; use --build-arg NONFREE_FONTS=true to include them.
ARG NONFREE_FONTS=false
COPY ./build/Makefile-fonts-nonfree ./
RUN if [ "$NONFREE_FONTS" = "true" ]; then make -f Makefile-fonts-nonfree allfonts; fi

# ---------- STAGE SILE ----------
FROM build AS sile

# Add the SILE PPA repository and install SILE
# software-properties-common is needed to manage PPAs (and have add-apt-repository)
# SILE is then pinned to version 0.15.13
RUN . /etc/os-release \
 && add-apt-repository ppa:sile-typesetter/sile \
 && apt-get update && apt-get install -y sile=0.15.13-1ppa1~ubuntu${VERSION_ID} \
 && apt-get clean && rm -rf /var/lib/apt/lists/* \
 # Verify installation
 # For reference I got: SILE v0.15.13 (LuaJIT 2.1.1703358377) [Rust]
 && sile --version

# ---------- BUILD C/C++ LUA MODULES ----------
FROM ubuntu-base AS cpp

# SILE runs on LuaJIT, so we build against the LuaJIT headers (Lua 5.1 API)
# and deliberately do not link any Lua library: symbols come from the host process.

# Compiler and development headers stay in this stage only.
RUN apt-get update && apt-get install -y --no-install-recommends \
        autoconf \
        automake \
        build-essential \
        libtool \
        pkg-config \
        libluajit-5.1-dev \
        libpoppler-cpp-dev \
        libpng-dev \
        libjpeg-dev \
        libopenjp2-7-dev \
        zlib1g-dev \
        libicu-dev \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY ./fusile/imagehelper/imagehelper.cpp ./

RUN g++ -O2 -fPIC -shared \
        -std=c++17 \
        -Wall -Wextra -Wpedantic -Werror \
        -Werror=return-type \
        -Wshadow \
        -Wconversion \
        -Wno-unused-parameter \
        imagehelper.cpp \
        -o imagehelper.so \
        $(pkg-config --cflags luajit) \
        $(pkg-config --cflags --libs poppler-cpp libpng libjpeg libopenjp2)

WORKDIR /src/libtexpdf
COPY ./textile/*.c ./textile/*.h ./textile/Makefile.am ./textile/configure.ac ./
COPY ./textile/dvipdfm-x/ dvipdfm-x/
COPY ./textile/build-aux/ build-aux/
COPY ./textile/lua/ lua/

RUN autoreconf -fi \
 && ./configure --prefix=/usr/local --enable-shared --disable-static \
 && make -j"$(nproc)" \
 && make install \
 && test -s /usr/local/lib/libtexpdf.so

RUN cc -std=gnu11 -fPIC -shared $(pkg-config --cflags luajit) \
        -I/usr/local/include/libtexpdf \
        lua/justenoughlibtexpdf.c \
        -L/usr/local/lib -Wl,-rpath,/usr/local/lib -ltexpdf \
        -o justenoughlibtexpdf.so

WORKDIR /src/icu
COPY ./fusile/icu/bcp47icu.c ./
RUN cc -std=gnu11 -fPIC -shared $(pkg-config --cflags luajit icu-uc icu-i18n) \
        -I/usr/local/include -I. \
        bcp47icu.c \
        -L/usr/local/lib -Wl,-rpath,/usr/local/lib \
        $(pkg-config --libs icu-uc icu-i18n) \
        -o bcp47icu.so

# ---------- BUILD RUST LUA MODULES ----------
FROM ubuntu-base AS rust

# Build LuaJIT modules: Lua symbols come from the host process,
# while its Rust dependencies are linked into the shared library.
# The Rust toolchain and development headers stay in this stage only.
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        curl \
        libluajit-5.1-dev \
        pkg-config \
 && apt-get clean && rm -rf /var/lib/apt/lists/* \
 && curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs -o /tmp/rustup-init.sh \
 && sh /tmp/rustup-init.sh -y --profile minimal \
 && rm /tmp/rustup-init.sh

ENV PATH="/root/.cargo/bin:${PATH}"
WORKDIR /src/svgconverter
COPY ./fusile/svgconverter/ ./
# Use the lockfile for reproducible dependencies, then strip the module.
RUN cargo build --release --locked \
 && strip --strip-unneeded target/release/libsvgconverter.so

# ---------- BUILD LUAROCKS PACKAGES ----------
FROM sile AS rocks

RUN apt-get update && apt-get install -y --no-install-recommends \
        # - luarocks: needed to install resilient.sile and its dependencies
        luarocks \
        # - git: needed by luarocks to fetch some packages
        git \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

# Check the Lua version used by SILE and set it as the default for LuaRocks
RUN sile -q -e 'print(SILE.lua_version); os.exit()' > /tmp/LVER \
 && luarocks config lua_version $(cat /tmp/LVER) \
 # Verify
 && luarocks list

# Problem 2:
# We would expect here to see all Lua dependencies used by SILE,
# but they don't show up.
# With an Arch Linux base image, it worked...
# Worse, some dependencies seem old (e.g. lpeg 1.0.2)...
# So enforce installation of the dependencies in versions needed by SILE.
# Some will need compilation, and development headers...
# The compiler (needed by some low-level rocks) and development headers
# stay in this stage only.
# Minor problem: --dev also enables development versions of dependencies.
# Use SILE's dev rockspec directly to prefer stable dependency versions.
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        zlib1g-dev \
        libexpat1-dev \
        libssl-dev \
 && apt-get clean && rm -rf /var/lib/apt/lists/* \
 && luarocks install --only-deps https://luarocks.org/sile-dev-1.rockspec \
 && luarocks list

# Resilient packages and classes for SILE
RUN luarocks install resilient.sile 4.3.0 && luarocks list

# Updated SILE components from the missile submodule.
COPY ./missile ./missile
RUN luarocks make missile/missile-dev-1.rockspec && luarocks list

# Identify the distribution while preserving SILE's version.
RUN sed -i 's/SILE %s (%s)/RESILLE (SILE %s+) (%s)/' \
    /usr/local/share/lua/5.1/sile/core/sile.lua

# Resille overrides of SILE components (from this repository tree).
COPY ./resile ./resile
RUN luarocks make resile/resile-dev-1.rockspec && luarocks list

# Additional SILE packages from this repository tree.
COPY ./fusile ./fusile
RUN luarocks make fusile/fusile-dev-1.rockspec && luarocks list

# ---------- RUNTIME IMAGE ----------
FROM sile AS runtime

# Runtime library for the imagehelper C++ module (the universe repository
# is already enabled from the build stage).
RUN apt-get update && apt-get install -y --no-install-recommends \
        libpoppler-cpp0t64 \
        libpng16-16t64 \
        zlib1g \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

# Copy installed LuaRocks packages without the compiler toolchain.
COPY --from=rocks /usr/local /usr/local

# Copy the compiled libraries into the Lua C module path (as for LuaRocks),
COPY --from=cpp /src/imagehelper.so /usr/local/lib/lua/5.1/imagehelper.so

# Copy the installed libraries and SILE's LuaJIT binding from the C/C++ build stage.
COPY --from=cpp /usr/local/lib/libtexpdf.so.0* /usr/local/lib/
COPY --from=cpp /src/libtexpdf/justenoughlibtexpdf.so /usr/lib/x86_64-linux-gnu/sile/justenoughlibtexpdf.so
COPY --from=cpp /src/icu/bcp47icu.so /usr/lib/x86_64-linux-gnu/sile/bcp47icu.so

# Copy the SVG converter from the Rust build stage.
COPY --from=rust /src/svgconverter/target/release/libsvgconverter.so /usr/local/lib/lua/5.1/svgconverter.so

COPY --from=fonts /workspace/.fonts /.fonts

WORKDIR /data
ENTRYPOINT ["sile"]
