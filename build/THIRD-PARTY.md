# Third-party software and fonts

The Docker image built from [`Dockerfile`](Dockerfile) bundles third-party software and fonts.

Each component keeps its own license. The license of this repository covers only the build files (Dockerfile, Makefiles, scripts, etc.), not the contents of the image.

The inventory below lists the third-party software and fonts included in the image. It is informational, not legal advice.

## Main software

| Component | Version in image | License | Notes |
|---|---|---|---|
| SILE | 0.15.13 (via PPA) | MIT (core). Some bundled components use other licenses: OFL-1.1, GPL-2+ and others. | See "Components bundled in SILE" below. |
| Inkscape | 1.2.2 | GNU GPL (some portions public domain) | - |
| LilyPond | 2.24.3 | GPL-2+, GPL-3, GPL-3+; also GFDL-1.3+, LPPL-1.3c+, OFL-1.1, BSL-1.0, Expat | - |
| Ghostscript | 10.02.1 | AGPL-3, AGPL-3+; also FTL, Apache-2.0, BSD-3-Clause, Expat, GPL-2+/3+ | Network-use clause of the AGPL applies to the Ghostscript code. |
| GraphicsMagick | 1.3.42 | Various (MIT and other OSI-approved licenses) | - |
| Graphviz | 13.1.2 | Eclipse Public License | Only `graphviz` and `libgraphviz4` are installed. |
| Git | 2.43.0 | GPL-2, GPL-2+, LGPL-2+/2.1+, plus several permissive licenses | - |
| LuaJIT | 2.1 | MIT/X | - |
| LuaRocks | 3.8.0 | MIT (Expat) | - |

### Ubuntu base and other packages

Ubuntu base and other packages are installed from the official Ubuntu repositories. Their licenses are as stated in the respective packages.

### Components bundled in SILE

This might not be a complete list of all components bundled in SILE; it covers the main ones relevant for licensing purposes.

SILE comes from a PPA, so its source is in the PPA's source package on Launchpad.

| Component | Shipped as | License |
|---|---|---|
| libtexpdf (*) | present but not used (overridden) | GPL-2+ (derived from dvipdfm-x 2014) |
| justenoughlibtexpdf (*) | present but not used (overridden) | MIT |
| imagesize (**) | `lua-libraries/imagesize.lua` | Artistic-2.0 or LGPL, at your choice |
| char-def | `lua-libraries/char-def.lua` | ConTeXt, with data from the Unicode Consortium's UNIDATA |

(*) Not used by this build, replaced by our own versions, see below.

(**) Not used with the libtexpdf backend in SILE.

### Additional components

| Component | Shipped as | License |
|---|---|---|
| libtexpdf | `libtexpdf.so.0` (replaces SILE's version) | GPL-3.0-only (derived from dvipdfm-x 2026.1) |
| justenoughlibtexpdf | `justenoughlibtexpdf.so` (replaces SILE's version) | GPL-3.0-only |
| imagehelper | `imagehelper.so` | GPL-3.0-only |
| svgconverter | `svgconverter.so` | GPL-3.0-only |
| poppler (poppler-cpp) | `libpoppler-cpp0t64`, dynamically linked by `imagehelper.so` | GPL-2, GPL-3 (some files GPL-2+) |
| libpng | dynamically linked by `imagehelper.so` and `libtexpdf.so.0` | PNG Reference Library License v2 |
| libjpeg-turbo | dynamically linked by `imagehelper.so` | BSD-3-Clause, IJG, zlib |
| OpenJPEG | dynamically linked by `imagehelper.so` | BSD-2-Clause |

### Additional statically-linked components

Main Rust dependencies linked into `svgconverter.so`:

| Component | License |
|---|---|
| krilla, krilla-svg, usvg, resvg | Dual MIT / Apache-2.0 |
| tiny-skia | BSD-3-Clause |
| mlua | MIT |

## Rocks

Installed with LuaRocks, license as declared in each rock's metadata.

| Rock | License |
|---|---|
| barcodes.sile | MIT |
| bit32 | MIT |
| cassowary | Apache 2 |
| cldr | MIT/ICU |
| compat53 | MIT |
| couyards.sile | MIT |
| embedders.sile | MIT |
| fluent | MIT |
| grail | MIT |
| highlighter.sile | MIT |
| labelrefs.sile | MIT |
| linenoise | MIT/X11 |
| loadkit | MIT |
| lpeg | MIT/X11 |
| lua-zlib | MIT |
| lua_cliargs | MIT |
| luaepnf | MIT |
| luaexpat | MIT/X11 |
| luafilesystem | MIT/X11 |
| luarepl | MIT/X11 |
| luasec | MIT |
| luasocket | MIT |
| luautf8 | MIT |
| lunajson | MIT/X11 |
| mimetypes | MIT/X11 |
| missile | MIT |
| penlight | MIT/X11 |
| piecharts.sile | MIT |
| ptable.sile | MIT |
| qrcode.sile | BSD 3-clause |
| resile | GPL-3.0-only |
| resilient.sile | MIT |
| rough | MIT |
| sha1 | MIT |
| smartquotes.sile | MIT |
| textsubsuper.sile | MIT |
| vstruct | MIT-compatible |

## Fonts

### Redistributable

| Font | Copyright holder | License | Type |
|---|---|---|---|
| EB Garamond (***) | Georg A. Duffner | SIL OFL 1.1 | Serif |
| Garamontio | Michele Casanova (derived from EB Garamond by Octavio Pardo and Georg Duffner; includes characters from Garamond-Math by Yuansheng Zhao) | SIL OFL 1.1 | Serif |
| Libertinus | The Libertinus Project Authors | SIL OFL 1.1 | Serif, Sans-serif |
| Cormorant Infant | The Cormorant Project Authors | SIL OFL 1.1 | Ornamental serif |
| Lato | tyPoland Lukasz Dziedzic | SIL OFL 1.1 | Sans-serif |
| Luciole | Luciole, Laurent Bourcellier, Jonathan Perez | CC BY 4.0 | Sans-serif |
| Hack | Source Foundry Authors; Bitstream, Inc. (DejaVu/Vera base) | MIT, with the Bitstream Vera license for the inherited work | Monospace |
| Mynerve | The Mynerve Project Authors | SIL OFL 1.1 | Hand-written |
| Caslon Antique | Dieter Steffmann | Free (*) | Vintage |
| Garamond-Math | Yuansheng Zhao | SIL OFL 1.1 | Math |
| Libertinus Math | The Libertinus Project Authors | SIL OFL 1.1 | Math |
| Luciole Math | Laurent Bourcellier, Jonathan Fabreguettes, Daniel Flipo | SIL OFL 1.1 | Math |
| Gingerbread Initials | Dieter Steffmann | Free (*) | Initials |
| Zallman Caps | Dieter Steffmann (**) | Free (*) | Initials |
| Amiri | The Amiri Project Authors | SIL OFL 1.1 | Arabic |
| Chomsky | Fredrick R. Brennan | SIL OFL 1.1 | Gothic |
| KJV1611 | Fredrick R. Brennan | SIL OFL 1.1 | Blackletter |
| DS Zierschrift | Dieter Steffmann | Free (*) | Ornamental blackletter |
| Twemoji (jdecked) | Twitter, Inc. and other contributors; Justine De Caires (jdecked  fork)| CC-BY 4.0 | Emoji (COLRv0 color font) |
| OpenMoji Color | HfG Schwäbisch Gmünd (OpenMoji project) | CC-BY-SA 4.0 | Emoji (COLRv0 color font) |


(*) "Free" refers to the author's statement on 1001Fonts, dated 2015-01-21:

> "I am giving out my fonts to everyone for free for commercial purposes without any restrictions."

These fonts are included in good faith, in line with the author's stated intent. Older terms that may appear in the font files or on third-party sites predate this statement.

(**) Zallman Caps is derived from a design by D. Rakowski (1991). Only the license on Dieter Steffmann's work is considered here.

(***) EB Garamond may be removed in a future version, possibly in favor of Garamontio.

### Not redistributable

These fonts are not redistributable according to their respective licenses, and are not part of the base installation.

| Font | Copyright holder | License | Type |
|---|---|---|---|
| Symbola | Unicode Fonts for Ancient Scripts (UFAS) | "Free use of UFAS is strictly limited to personal use." | Symbol |
| Ulfilas II | Robert Pfeffer | "Free for non-commercial use." | Gothic historical script |
