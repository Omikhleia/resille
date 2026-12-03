local base = require("packages.base")
local converter = require("svgconverter")

local package = pl.class(base)
package._name = "svgx"

local function drawSVG (svgdata, options, baseDir)
   local density = SU.cast("number", options.density or 72)
   local resolution = options.resolution and SU.cast("number", options.resolution)
   local grayscale = SU.boolean(options.grayscale, false)
   local flatten = SU.boolean(options.flatten, false)
   if not resolution and (grayscale or flatten) then
      SU.error("SVG grayscale and flatten options require a resolution")
   end
   local naturalWidth, naturalHeight = converter.size(svgdata, density, baseDir)
   local width = options.width and SU.cast("measurement", options.width):absolute():tonumber()
   local height = options.height and SU.cast("measurement", options.height):absolute():tonumber()
   if width and width <= 0 or height and height <= 0 then
      SU.error("SVG dimensions must be positive")
   end
   if width and not height then
      height = width * naturalHeight / naturalWidth
   elseif height and not width then
      width = height * naturalWidth / naturalHeight
   else
      width = width or naturalWidth
      height = height or naturalHeight
   end
   local data
   if resolution then
      data = converter.to_png(svgdata, width, height, resolution, density, baseDir, grayscale, flatten)
   else
      data = converter.to_pdf(svgdata, density, baseDir)
   end
   local method = resolution and "drawPNGFromMemory" or "drawPDFFromMemory"
   SILE.typesetter:pushHbox({
      value = data,
      width = width,
      height = height,
      depth = 0,
      outputYourself = function (node, typesetter)
         SILE.outputter[method](
            SILE.outputter,
            node.value,
            typesetter.frame.state.cursorX,
            typesetter.frame.state.cursorY - node.height,
            node.width,
            node.height
         )
         typesetter.frame:advanceWritingDirection(node.width)
      end,
   })
end

function package:registerRawHandlers ()
   self:registerRawHandler("svgx", function (options, content)
      drawSVG(content[1], options)
   end)
end

function package:registerCommands ()
   self:registerCommand("svgx", function (options, _)
      local src = SU.required(options, "src", "filename")
      src = SILE.resolveFile(src) or SU.error("Couldn't find file " .. src)
      local file, err = io.open(src, "rb")
      if not file then
         SU.error("Couldn't open SVG file " .. src .. ": " .. err)
      end
      local data, readError = file:read("*a")
      local closed, closeError = file:close()
      if not data then
         SU.error("Couldn't read SVG file " .. src .. ": " .. readError)
      end
      if not closed then
         SU.error("Couldn't close SVG file " .. src .. ": " .. closeError)
      end
      drawSVG(data, options, pl.path.dirname(src))
   end, "Insert an SVG image from the specified src file")
end

package.documentation = [[
\begin{document}
The \autodoc:package{svgx} package provides \autodoc:command{\svgx[src=<file>]}
and a raw environment for inline SVG.

The optional \autodoc:parameter{width} and \autodoc:parameter{height} set the
display size; one preserves the aspect ratio, while both may stretch the image.

The optional \autodoc:parameter{density} controls SVG interpretation and defaults
to 72 pixels per inch. Images are converted to vector PDF in memory by default;
\autodoc:parameter{resolution} instead rasterizes them to PNG at the given DPI.

For raster output, \autodoc:parameter{grayscale} converts colors to gray and
\autodoc:parameter{flatten} removes transparency against a white background.
Both default to false and require \autodoc:parameter{resolution} when enabled.

Relative images referenced by an SVG file are
resolved relative to that file; raw SVG uses the working directory.
\end{document}
]]

return package
