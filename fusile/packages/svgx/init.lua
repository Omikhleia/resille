-- SPDX-License-Identifier: GPL-3.0-only
--
-- This program is free software: you can redistribute it and/or modify
-- it under the terms of the GNU General Public License as published by
-- the Free Software Foundation, version 3 of the License.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU General Public License for more details.
--
-- You should have received a copy of the GNU General Public License
-- along with this program.  If not, see <https://www.gnu.org/licenses/>.
--
-- (c) 2026 Didier Willis / Omikhleia

local base = require("packages.base")
local converter = require("svgconverter")

local package = pl.class(base)
package._name = "svgx"

local inlineSVGCount = 0
local svgCache = {}

local function _key (sourceKey, density, width, height, resolution, antialiasing, flatten, grayscale)
   local key = table.concat({
      "svgx",
      resolution and "raster" or "vector",
      sourceKey,
      tostring(density or "-"),
   }, "|")
   if resolution then
      key = table.concat({
         key,
         tostring(resolution or "-"),
         tostring(width or "-"),
         tostring(height or "-"),
         tostring(antialiasing),
         tostring(flatten),
         tostring(grayscale),
      }, "|")
   end
   return key
end

local function _readSVGFile (src)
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
   return data
end

local function drawSVG (svgdata, options, src)
   local density = options.density and SU.cast("number", options.density)
   local resolution = options.resolution and SU.cast("number", options.resolution)
   local antialiasing = SU.boolean(options.antialiasing, SILE.settings:get("svg.antialiasing"))
   local flatten = SU.boolean(options.flatten, false)
   local grayscale = SU.boolean(options.grayscale, false)
   local width = options.width and SU.cast("measurement", options.width):absolute():tonumber()
   local height = options.height and SU.cast("measurement", options.height):absolute():tonumber()
   if width and width <= 0 or height and height <= 0 then
      SU.error("SVG dimensions must be positive")
   end

   local naturalWidth
   local naturalHeight
   local key = _key(src, density, width, height, resolution, antialiasing, flatten, grayscale)
   local entry = svgCache[key]
   if entry then
      if svgdata then
         -- Should not happen, inline SVG only occurs once per sourceKey
         SU.error("SVG file " .. src .. " was already cached")
      end
      naturalWidth = entry.naturalWidth
      naturalHeight = entry.naturalHeight
      SU.debug("svgx", "Using cached SVG", key)
   else
      local baseDir
      if not svgdata then
         baseDir = pl.path.dirname(src)
         svgdata = _readSVGFile(src)
      end
      naturalWidth, naturalHeight = converter.size(svgdata, density, baseDir)
      svgCache[key] = {
         naturalWidth = naturalWidth,
         naturalHeight = naturalHeight,
      }
      SU.debug("svgx", "Caching SVG ", key)
   end

   if width and not height then
      height = width * naturalHeight / naturalWidth
   elseif height and not width then
      width = height * naturalWidth / naturalHeight
   else
      width = width or naturalWidth
      height = height or naturalHeight
   end

   if entry then
      -- IMPLEMENTATION NODE
      -- The assumption here is that hboxes won't be re-ordered, we have already
      -- passed and drawn a non-cached SVG.
      -- This is sound in normal text flow, but I am never sure what the RTL or BTT
      -- logic might reorder...
      -- If that assumption does not hold, we would have to first record the XObject
      -- (before outputting). That would be doable, but it needs a bit more exposure
      -- of internals from the outputter (and justenoughpdf), so let's assume our
      -- assumption holds for now.
      SILE.typesetter:pushHbox({
         width = width,
         height = height,
         depth = 0,
         outputYourself = function (node, typesetter)
            local outputMethod = SILE.outputter.drawReferencedImage
            if outputMethod then
               local x = typesetter.frame.state.cursorX
               local y = typesetter.frame.state.cursorY - node.height
               outputMethod(
                  SILE.outputter,
                  key,
                  x,
                  y,
                  node.width,
                  node.height
               )
            end
            typesetter.frame:advanceWritingDirection(node.width)
         end,
      })
      return -- Done
   end

   local data
   local method
   if resolution then
      method = "drawPNGFromMemory"
      data = SILE.outputter[method]
         and converter.to_png(svgdata, width, height, resolution, density, baseDir, {
            antialiasing = antialiasing,
            flatten = flatten,
            grayscale = grayscale,
      })
   else
      method = "drawPDFFromMemory"
      data = SILE.outputter[method] and converter.to_pdf(svgdata, density, baseDir)
   end
   SILE.typesetter:pushHbox({
      width = width,
      height = height,
      depth = 0,
      outputYourself = function (node, typesetter)
         if data then
            local x = typesetter.frame.state.cursorX
            local y = typesetter.frame.state.cursorY - node.height
            SILE.outputter[method](
               SILE.outputter,
               data,
               x,
               y,
               node.width,
               node.height,
               key
            )
         end
         typesetter.frame:advanceWritingDirection(node.width)
      end,
   })
end

function package:registerRawHandlers ()
   self:registerRawHandler("svgx", function (options, content)
      inlineSVGCount = inlineSVGCount + 1
      drawSVG(content[1], options, "svg_" .. inlineSVGCount)
   end)
end

function package:registerCommands ()
   self:registerCommand("svgx", function (options, _)
      local src = SU.required(options, "src", "filename")
      src = SILE.resolveFile(src) or SU.error("Couldn't find file " .. src)
      drawSVG(nil, options, src)
   end, "Insert an SVG image from the specified src file")
end

function package:declareSettings ()
   SILE.settings:declare({
      parameter = "svg.antialiasing",
      type = "boolean",
      default = true,
      help = "Antialias shapes and text when rasterizing SVGs",
   })
end

package.documentation = [[
\begin{document}
The \autodoc:package{svgx} package provides \autodoc:command{\svgx[src=<file>]} and a raw environment for inline SVG.

The optional \autodoc:parameter{width} and \autodoc:parameter{height} set the display size; one preserves the aspect ratio, while both may stretch the image.

The optional \autodoc:parameter{density=<ppi>} controls SVG interpretation and defaults to 96 (pixels per inch).

Images are converted to vector PDF in memory by default; \autodoc:parameter{resolution=<dpi>} instead rasterizes them to PNG at the given DPI.
For raster output, \autodoc:setting{svg.antialiasing} controls shape and text antialiasing and defaults to true.
The \autodoc:parameter{antialiasing} option overrides the setting.
Note that an SVG’s own \code{shape-rendering} or \code{text-rendering} can override either.
The \autodoc:parameter{flatten=true} option renders the PNG onto a white background (removing transparency).
You probably do not want to flatten images for production, but it might be handy for checking things before going to print, if multiple layers or transparency are involved.
The \autodoc:parameter{grayscale=true} option converts the rendered PNG to grayscale.

Relative images referenced by an SVG file are resolved relative to that file; raw SVG uses the working directory.
\end{document}
]]

return package
