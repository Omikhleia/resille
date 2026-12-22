# resile

Resile /ɹɪˈzaɪl/ (“to come back into shape or position after being pressed or stretched”) is a collection of Lua modules overriding core SILE components.

The name is obviously a play on SILE.

## Features

 - Outputter **libtexpdf** replacement / rewrite (licensed under MIT but see below)
    - Relies on the extended **libtexpdf** implementation for PDF output (see "textile" folder).
    - Extends the original implementation with additional features and improvements (page labels, in-memory images, etc.)
    - Note that this code uses the extended **libtexpdf** shared library, which is licensed under GPL-3.0-only. Distributing them together subjects the combined application to GPL-3.0-only terms.
 - Package **svg** replacement / override (licensed under MIT but see below)
    - Uses the **svgx** package for enhanced SVG support, when available and enabled (see "fusile" folder).
    - Note that the **svgx** package and suport library are licensed under GPL-3.0-only. Distributing them together subjects the combined application to GPL-3.0-only terms.
 - Package **folio** replacement / override (licensed under MIT)
    - Support for page labels in the PDF output.
 - Class **base** replacement / override (licensed under MIT)
    - Add option to enabling CropBox in the PDF output.
