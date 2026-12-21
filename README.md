# resille

[![Version](https://img.shields.io/github/v/tag/Omikhleia/resille?label=ghcr&logo=docker)](https://github.com/Omikhleia/resille/pkgs/container/resille)
[![Build](https://github.com/Omikhleia/resille/actions/workflows/docker-tag-publish.yml/badge.svg)](https://github.com/Omikhleia/resille/actions/workflows/docker-tag-publish.yml)
[![License](https://img.shields.io/github/license/Omikhleia/resille)](LICENSE)

This is _résille_ (pronounced /ʁe.zij/), a Docker-based digital typesetting system.

It bundles the [SILE typesetting system](https://sile-typesetter.org/), the [_re·sil·ient_](https://github.com/Omikhleia/resilient.sile) collection of modules for advanced document and book production, the tools they rely on, additional components, and a curated set of fonts.

It is for anyone who wants to typeset documents or books with a ready-to-use environment for high-quality typesetting, [without needing to install anything on the host system](RATIONALE.md).

Packaging all of this for every host system and Linux distribution is difficult, so a container is used instead. The only prerequisite is Docker or a compatible container runtime.

## What résille is, and is not

_Résille_ is not SILE. It builds on SILE 0.15.13 and extends it with additional components and tools.

### A self-contained distribution

In the (La)TeX ecosystem, TeX Live is a widely used, cross-platform distribution of TeX programs, macro packages, and fonts.

_Résille_ aims to play a similar role: it provides a complete, ready-to-use environment for high-quality typesetting, delivered as a container rather than installed on the host system, and based on SILE rather than TeX.

This keeps its tools, fonts, and configurations separate from those on your host, avoiding version conflicts.

### Compatibility with vanilla SILE

_Résille_ and _re·sil·ient_ are designed to work together as a coherent typesetting environment, rather than as a thin extension layer on top of standard SILE.

Together, they replace core SILE classes and packages, and include additional patches, extensions and features not yet available upstream. Consequently, compatibility with vanilla SILE is not always guaranteed.

Hence, _résille_ should be considered its own target environment, with compatibility and testing scoped to it rather than to vanilla SILE.

When encountering an issue, it is worth checking whether it also occurs with an unmodified upstream SILE installation. If so, consider reporting it to the upstream SILE project, so that fixes and improvements can benefit the wider community. Issues specific to _résille_ or _re·sil·ient_ should be reported in their respective repositories.

## Running a released version (recommended)

Tagged versions are published on the GitHub Container Registry. Pull the image:

```sh
docker pull ghcr.io/omikhleia/resille:latest
```

Replace `latest` with a specific version to pin it, for reproducible document builds.

Then define an alias...

```sh
alias resille='docker run -it --rm --volume "$(pwd):/data" --user "$(id -u):$(id -g)" ghcr.io/omikhleia/resille:latest -e "require('"'"'resilient.bootstrap'"'"')"'
```

And use it, from the directory containing your document, as follows:

```sh
resille book/book.silm
```

## Building your own local image(s)

If you want to build your own local image instead of using the released version, follow these steps.

Clone the repository:

```sh
git clone https://github.com/Omikhleia/resille.git
cd resille
```

Initialize the SILE submodule from the repository root:

```sh
git submodule update --init missile/sile
```

Then, build the Docker image from the repository root:

```sh
# Default image (redistributable fonts only).
docker build -f build/Dockerfile -t resille .
```

Or:

```sh
# Including the non-redistributable fonts; do not publish.
docker build -f build/Dockerfile --build-arg NONFREE_FONTS=true -t resille:nonfree .
```

If downloads fail during the build (DNS, VPN or proxy issues), add `--network=host` to either command.

That is:

```sh
# Default image (redistributable fonts only), with host network.
docker build --network=host -f build/Dockerfile -t resille .
```

Or:

```sh
# Including the non-redistributable fonts, with host network; do not publish.
docker build --network=host -f build/Dockerfile --build-arg NONFREE_FONTS=true -t resille:nonfree .
```

Docker reuses cached layers on rebuilds. To force a complete rebuild, add `--no-cache`. This downloads everything again, including all fonts.

## Example

A small sample document, generated with the image itself, is attached as a PDF to each [release](https://github.com/Omikhleia/resille/releases/latest).

## About the name

_Résille_ is French for a fine net, as in a hairnet, fishnet stockings or the lead lattice of a stained-glass window.

It’s also a pun on SILE, which it wraps up and holds together with everything else you need to typeset a book.

## Licensing

The build files of this repository (Dockerfile, Makefiles, scripts) are licensed under the [GNU General Public License v3.0](LICENSE).

Some source code files (C/C++) are licensed under the [GNU General Public License v3.0](LICENSE), as noted in their respective headers.

The image bundles third-party software and fonts, each under its own license. A more complete inventory is in [THIRD-PARTY.md](build/THIRD-PARTY.md).

The default image contains only redistributable fonts. An image built with `NONFREE_FONTS=true` includes fonts that are not redistributable, so it is for personal use only and must not be published.

_Note_: Generating PDFs using _résille_ puts zero license restrictions on the output documents themselves — your PDFs belong entirely to you (subject only to the individual licenses of any fonts embedded in the PDF).

![résille logo](docs/images/resille-banner.png)