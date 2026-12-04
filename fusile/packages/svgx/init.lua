local base = require("packages.base")
local converter = require("svgconverter")
local otparser = require("core.opentype-parser")

local package = pl.class(base)
package._name = "svgx"

--- Convert an SVG image to an hbox.

-- @tparam string svgdata SVG data
-- @tparam table options Image options (width, height, density and resolution)
-- @tparam[opt] string baseDir Base directory for relative SVG resources
-- @tparam[opt] table adjustment Glyph layout adjustments (advance, heightScale and offsets)
local function makeSVGBox (svgdata, options, baseDir, adjustment)
   local density = SU.cast("number", options.density or 72)
   local resolution = options.resolution and SU.cast("number", options.resolution)
   local naturalWidth, naturalHeight = converter.size(svgdata, density, baseDir)
   local imageWidth = options.width and SU.cast("measurement", options.width):tonumber()
   local imageHeight = options.height and SU.cast("measurement", options.height):tonumber()
   if imageWidth and imageWidth <= 0 or imageHeight and imageHeight <= 0 then
      SU.error("SVG dimensions must be positive")
   end
   if adjustment and imageHeight then
      -- The expanded glyph viewport needs a correspondingly taller image.
      imageHeight = imageHeight * adjustment.heightScale
   end
   -- Preserve the natural aspect ratio when only one dimension is specified.
   if imageWidth and not imageHeight then
      imageHeight = imageWidth * naturalHeight / naturalWidth
   elseif imageHeight and not imageWidth then
      imageWidth = imageHeight * naturalWidth / naturalHeight
   else
      imageWidth = imageWidth or naturalWidth
      imageHeight = imageHeight or naturalHeight
   end
   -- Rasterize only when a resolution is requested; otherwise retain vectors.
   local data
   if resolution then
      data = converter.to_png(svgdata, imageWidth, imageHeight, resolution, density, baseDir)
   else
      data = converter.to_pdf(svgdata, density, baseDir)
   end
   local method = resolution and "drawPNGFromMemory" or "drawPDFFromMemory"
   local layoutWidth = adjustment and adjustment.advance or imageWidth
   local layoutHeight = imageHeight
   if adjustment then
      layoutHeight = imageHeight / adjustment.heightScale
   end
   local xOffset = adjustment and adjustment.xOffset or 0
   local yOffset = adjustment and adjustment.yOffset or 0
   return SILE.types.node.hbox({
      value = data,
      width = layoutWidth,
      height = layoutHeight,
      depth = 0,
      outputYourself = function (node, typesetter)
         SILE.outputter[method](
            SILE.outputter,
            node.value,
            typesetter.frame.state.cursorX + xOffset,
            typesetter.frame.state.cursorY - node.height - yOffset,
            imageWidth,
            imageHeight
         )
         typesetter.frame:advanceWritingDirection(node.width)
      end,
   })
end

--- Adapt an OpenType SVG glyph for conversion to PDF.
--
-- OpenType SVG allows artwork outside the viewport and requires it to remain
-- visible:
-- https://learn.microsoft.com/en-us/typography/opentype/spec/svg#coordinate-systems-and-glyph-metrics
-- Our PDF path clips to the viewport in krilla-svg and to the page bounds
-- when libtexpdf imports the result.
--
-- HACK: Extend the viewBox above and below the baseline by setting its Y
-- origin to minus its original height and scaling its height.
--
-- Limitations: a viewBox is required, explicit width and height are rejected,
-- and a nonzero viewBox Y origin is ignored. Artwork outside the enlarged
-- viewport is still clipped.
--
-- Additionally, OpenType allows one SVG document to define several glyphs:
-- https://learn.microsoft.com/en-us/typography/opentype/spec/svg#glyph-identifiers
-- getSVG returns the whole document, which we render without selecting the
-- requested glyph. This can draw multiple glyphs on top of each other.
--
-- Tested with Gilbert Color Bold, which uses a separate SVG document for each
-- SVG glyph and thus works correctly; other fonts may not.
--
-- @tparam string svgdata SVG document from a font
-- @tparam number heightScale Factor applied to the viewBox height
-- @treturn string SVG document with an adjusted viewport
local function glyphViewport (svgdata, heightScale)
   local result, count = svgdata:gsub("<svg%s[^>]*>", function (tag)
      -- Explicit viewport dimensions would override the viewBox-based sizing.
      if tag:match("%swidth%s*=") or tag:match("%sheight%s*=") then
         SU.error("SVG glyphs with explicit viewport dimensions are not supported")
      end
      local adjusted, replaced = tag:gsub("(%sviewBox%s*=%s*)([\"'])(.-)%2", function (attribute, quote, viewBox)
         local values = {}
         -- Parse the four viewBox components before changing the vertical extent.
         for value in viewBox:gmatch("[^,%s]+") do
            local number = tonumber(value)
            -- Reject malformed components rather than generating an invalid viewport.
            if not number then
               SU.error("Invalid SVG glyph viewBox")
            end
            values[#values + 1] = number
         end
         -- The viewport needs an origin and positive width and height.
         if #values ~= 4 or values[3] <= 0 or values[4] <= 0 then
            SU.error("Invalid SVG glyph viewBox")
         end
         return attribute
            .. quote
            .. table.concat({ values[1], -values[4], values[3], heightScale * values[4] }, " ")
            .. quote
      end, 1)
      -- The approximation cannot determine an extent without a viewBox.
      if replaced == 0 then
         SU.error("SVG glyph has no viewBox")
      end
      return adjusted
   end, 1)
   -- A missing root element leaves nothing to adjust.
   if count == 0 then
      SU.error("SVG glyph has no SVG root element")
   end
   return result
end

function package:registerRawHandlers ()
   self:registerRawHandler("svgx", function (options, content)
      local svgbox = makeSVGBox(content[1], options)
      SILE.typesetter:pushHorizontal(svgbox)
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
      local svgbox = makeSVGBox(data, options, pl.path.dirname(src))
      SILE.typesetter:pushHorizontal(svgbox)
   end, "Insert an SVG image from the specified src file")

   self:registerCommand("svgx-glyph", function (_, content)
      local typesetter = SILE.typesetter
      local hasPreviousNodes = #typesetter.state.nodes > 0
      typesetter:pushState()
      typesetter.state.hmodeOnly = true
      -- Preserve leading spaces when the command follows existing content.
      if hasPreviousNodes then
         typesetter:pushHorizontal(SILE.types.node.zerohbox())
      end
      SILE.process(content)
      local nodes = typesetter:shapeAllNodes(typesetter.state.nodes, false)
      typesetter:popState()

      local heightScale = 2
      -- Keep SILE's spacing and other nodes while inspecting shaped text.
      for _, node in ipairs(nodes) do
         -- Only text nodes contain glyphs to replace.
         if node.is_nnode then
            local fontoptions = node.options
            local face = SILE.font.cache(fontoptions, SILE.shaper.getFace)
            local font = otparser.parseFont(face)
            if font.svg then
               local boxes, hasSVG = {}, false
               -- Inspect each shaped box in the text node in order.
               for _, box in ipairs(node.nodes) do
                  local items = box.value and box.value.items
                  -- Leave boxes without shaped glyphs unchanged.
                  if items then
                     local fallbackGlyphs, fallbackText = {}, ""
                     -- Keep consecutive non-SVG glyphs together as shaped text boxes,
                     -- inserting an SVG box wherever a glyph has SVG artwork.
                     for _, item in ipairs(items) do
                        local svgdata = otparser.getSVG(face, item.gid)
                        -- Replace glyphs with artwork and retain other shaped glyphs.
                        if svgdata then
                           -- Finish the preceding fallback text before inserting the SVG.
                           if #fallbackGlyphs > 0 then
                              local nnode = SILE.shaper:formNnode(fallbackGlyphs, fallbackText, fontoptions)
                              boxes[#boxes + 1] = nnode.nodes[1]
                              fallbackGlyphs, fallbackText = {}, ""
                           end
                           boxes[#boxes + 1] = makeSVGBox(
                              glyphViewport(svgdata, heightScale),
                              { height = fontoptions.size },
                              nil,
                              {
                                 advance = item.width,
                                 heightScale = heightScale,
                                 xOffset = item.x_offset,
                                 yOffset = item.y_offset,
                              }
                           )
                           hasSVG = true
                        else
                           print("Fallback for glyph", item.gid, "with text", item.text)
                           fallbackGlyphs[#fallbackGlyphs + 1] = item
                           fallbackText = fallbackText .. item.text
                        end
                     end
                     -- Keep any fallback text following the final SVG glyph.
                     if #fallbackGlyphs > 0 then
                        local nnode = SILE.shaper:formNnode(fallbackGlyphs, fallbackText, fontoptions)
                        boxes[#boxes + 1] = nnode.nodes[1]
                     end
                  else
                     boxes[#boxes + 1] = box
                  end
               end
               if hasSVG then
                  for _, box in ipairs(boxes) do
                     typesetter:pushHorizontal(box)
                  end
               else
                  typesetter:pushHorizontal(node)
               end
            else
               typesetter:pushHorizontal(node)
            end
         else
            typesetter:pushHorizontal(node)
         end
      end
   end, "Render SVG glyphs from the current font")
end

package.documentation = [[
\begin{document}
The \autodoc:package{svgx} package provides \autodoc:command{\svgx[src=<file>]} and a raw environment for inline SVG.

The optional \autodoc:parameter{width} and \autodoc:parameter{height} set the display size; one preserves the aspect ratio, while both may stretch the image.

The optional \autodoc:parameter{density} controls SVG interpretation and defaults to 72 pixels per inch. Images are converted to vector PDF in memory by default;
\autodoc:parameter{resolution} instead rasterizes them to PNG at the given DPI.

Relative images referenced by an SVG file are resolved relative to that file; raw SVG uses the working directory.

The experimental \autodoc:command{\svgx-glyph} renders SVG glyphs from the current font.
Words containing SVG glyphs are not automatically hyphenated.
OpenType SVG is a niche color-font technology, superseded by more modern solutions.
\end{document}
]]

return package
