# fusile

Fusile /ˈfjuːzaɪl/ (“forged or formed by melting or casting”) is a set of additional Lua-C modules extending SILE capabilities.

The name is obviously a play on SILE.

## Features

 - SVG enhanced support
   - SVG parsing and conversion to PDF or PNG.
   - Core functionality provided by the **svgconverter** Lua-Rust module and exposed through the **svgx** package (both licensed under GPL-3.0-only).
   - Advantages over SILE’s legacy SVG support based on NanoSVG:
     - Support for a wider range of SVG features (text and fonts, gradients, some filters and CSS properties...)
     - Caching of SVG conversion as XObjects in PDF (reused for shared references).
     - Extra features (grayscaling, antialiasing, flattening) for rasterized output.

 - Image helpers
   - Core functionality provided by the **imagehelper** Lua-C module (licensed under GPL-3.0-only).
   - Bounding box and resolution retrieval for various image formats.

 - BCP 47 language tag parsing
   - Core functionality provided by the **bcp47icu** Lua-C module (licensed under GPL-3.0-only).
   - Exposed through the **sile.core.utilities.bcp47** module.
   - Parsing of BCP 47 language tags and extraction of language, script, region, and variant subtags.
