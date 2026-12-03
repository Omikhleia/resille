// SPDX-License-Identifier: GPL-3.0-only
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, version 3 of the License.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.
//
// ---
//
// Lua bindings for an SVG converter using usvg, krilla-svg, and resvg.
//
// Features:
//  - size(svg, density, base_dir): intrinsic width and height in points.
//  - to_pdf(svg, density, base_dir): PDF data as a binary Lua string.
//  - to_png(svg, width, height, dpi, density, base_dir, grayscale, flatten):
//    PNG data as a binary Lua string.
//    Width and height are in points. Either may be nil to preserve aspect ratio;
//    if both are nil, the intrinsic size is used. DPI is required.
//    Grayscale and flatten are optional and default to false.
//
// SVG density is optional and defaults to 72. The optional base directory
// resolves relative image references; otherwise the working directory is used.
// PNG output is limited to 35 million pixels. System fonts are loaded on first use.
//
// License: GPL-3.0-only
// (c) 2026 Didier Willis / Omikhleia

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use krilla::geom::Size;
use krilla::page::PageSettings;
use krilla::Document;
use krilla_svg::{SurfaceExt, SvgSettings};
use mlua::prelude::*;
use resvg::tiny_skia::{
    BlendMode, Color, ColorU8, IntSize, Mask, MaskType, Paint, Pixmap, PixmapMut, Rect, Transform,
};
use usvg::fontdb;

const POINTS_PER_INCH: f64 = 72.0;
const DEFAULT_DENSITY: f64 = 72.0;
const MAX_RASTER_PIXELS: u64 = 35_000_000;
static FONT_DB: OnceLock<Arc<fontdb::Database>> = OnceLock::new();

fn get_font_db() -> Arc<fontdb::Database> {
    FONT_DB
        .get_or_init(|| {
            let mut db = fontdb::Database::new();
            db.load_system_fonts();
            Arc::new(db)
        })
        .clone()
}

fn positive_number(value: f64, name: &str) -> LuaResult<f64> {
    if !value.is_finite() || value <= 0.0 {
        return Err(LuaError::RuntimeError(format!(
            "{name} must be a positive finite number"
        )));
    }
    Ok(value)
}

fn parse_svg(
    svg_data: &mlua::String,
    density: Option<f64>,
    base_dir: Option<String>,
) -> LuaResult<(usvg::Tree, f64)> {
    let density = positive_number(density.unwrap_or(DEFAULT_DENSITY), "SVG density")?;
    let dpi = density as f32;
    if !dpi.is_finite() || dpi <= 0.0 {
        return Err(LuaError::RuntimeError("SVG density is out of range".into()));
    }
    let options = usvg::Options {
        dpi,
        resources_dir: base_dir.map(PathBuf::from),
        fontdb: get_font_db(),
        ..usvg::Options::default()
    };
    let tree = usvg::Tree::from_data(&svg_data.as_bytes(), &options)
        .map_err(|error| LuaError::RuntimeError(format!("SVG parse error: {error}")))?;
    Ok((tree, density))
}

fn size_in_points(tree: &usvg::Tree, density: f64) -> (f64, f64) {
    let size = tree.size();
    (
        f64::from(size.width()) * POINTS_PER_INCH / density,
        f64::from(size.height()) * POINTS_PER_INCH / density,
    )
}

fn svg_size(
    _: &Lua,
    (svg_data, density, base_dir): (mlua::String, Option<f64>, Option<String>),
) -> LuaResult<(f64, f64)> {
    let (tree, density) = parse_svg(&svg_data, density, base_dir)?;
    Ok(size_in_points(&tree, density))
}

fn svg_to_pdf(
    lua: &Lua,
    (svg_data, density, base_dir): (mlua::String, Option<f64>, Option<String>),
) -> LuaResult<mlua::String> {
    let (tree, density) = parse_svg(&svg_data, density, base_dir)?;
    let (width, height) = size_in_points(&tree, density);
    let pdf_size = Size::from_wh(width as f32, height as f32)
        .ok_or_else(|| LuaError::RuntimeError("Invalid SVG dimensions".into()))?;

    let mut document = Document::new();
    let mut page = document.start_page_with(PageSettings::new(pdf_size.width(), pdf_size.height()));
    let mut surface = page.surface();
    surface
        .draw_svg(&tree, pdf_size, SvgSettings::default())
        .ok_or_else(|| LuaError::RuntimeError("SVG rendering failed".into()))?;
    surface.finish();
    page.finish();

    let pdf = document
        .finish()
        .map_err(|error| LuaError::RuntimeError(format!("PDF generation error: {error:?}")))?;
    lua.create_string(&pdf)
}

fn svg_to_png(
    lua: &Lua,
    (svg_data, width, height, dpi, density, base_dir, grayscale, flatten): (
        mlua::String,
        Option<f64>,
        Option<f64>,
        f64,
        Option<f64>,
        Option<String>,
        Option<bool>,
        Option<bool>,
    ),
) -> LuaResult<mlua::String> {
    let dpi = positive_number(dpi, "Raster DPI")?;
    let width = width
        .map(|value| positive_number(value, "Width"))
        .transpose()?;
    let height = height
        .map(|value| positive_number(value, "Height"))
        .transpose()?;

    let (tree, density) = parse_svg(&svg_data, density, base_dir)?;
    let (natural_width, natural_height) = size_in_points(&tree, density);
    let (width, height) = match (width, height) {
        (Some(width), Some(height)) => (width, height),
        (Some(width), None) => (width, width * natural_height / natural_width),
        (None, Some(height)) => (height * natural_width / natural_height, height),
        (None, None) => (natural_width, natural_height),
    };

    let pixel_width = (width * dpi / POINTS_PER_INCH).ceil();
    let pixel_height = (height * dpi / POINTS_PER_INCH).ceil();
    if pixel_width * pixel_height > MAX_RASTER_PIXELS as f64 {
        return Err(LuaError::RuntimeError(
            "Raster image exceeds the limit of 35,000,000 pixels".into(),
        ));
    }
    let size = IntSize::from_wh(pixel_width as u32, pixel_height as u32)
        .ok_or_else(|| LuaError::RuntimeError("Invalid raster dimensions".into()))?;
    let scale_x = size.width() as f32 / tree.size().width();
    let scale_y = size.height() as f32 / tree.size().height();
    if !scale_x.is_finite() || !scale_y.is_finite() || scale_x <= 0.0 || scale_y <= 0.0 {
        return Err(LuaError::RuntimeError(
            "Raster scale is out of range".into(),
        ));
    }

    let data_len = size.width() as usize * size.height() as usize * 4;
    let mut data = Vec::new();
    data.try_reserve_exact(data_len)
        .map_err(|error| LuaError::RuntimeError(format!("Raster allocation failed: {error}")))?;
    data.resize(data_len, 0);
    let mut pixmap = Pixmap::from_vec(data, size)
        .ok_or_else(|| LuaError::RuntimeError("Invalid raster dimensions".into()))?;
    let grayscale = grayscale.unwrap_or(false);
    let flatten = flatten.unwrap_or(false);
    let transform = Transform::from_scale(scale_x, scale_y);
    resvg::render(&tree, transform, &mut pixmap.as_mut());
    if flatten {
        let mut paint = Paint::default();
        paint.set_color(Color::WHITE);
        paint.blend_mode = BlendMode::DestinationOver;
        paint.anti_alias = false;
        // Paint bounded strips to avoid rasterizer limits on very wide images.
        for pixels in pixmap.data_mut().chunks_mut(8191 * 4) {
            let width = (pixels.len() / 4) as u32;
            let mut strip = PixmapMut::from_bytes(pixels, width, 1)
                .ok_or_else(|| LuaError::RuntimeError("Invalid raster dimensions".into()))?;
            let rect = Rect::from_xywh(0.0, 0.0, width as f32, 1.0)
                .ok_or_else(|| LuaError::RuntimeError("Invalid raster dimensions".into()))?;
            strip.fill_rect(rect, &paint, Transform::identity(), None);
        }
    }
    let png = if grayscale && flatten {
        Mask::from_pixmap(pixmap.as_ref(), MaskType::Luminance)
            .encode_png()
            .map_err(|error| LuaError::RuntimeError(format!("PNG encoding error: {error}")))?
    } else if grayscale || flatten {
        let channels = if grayscale { 2 } else { 3 };
        let mut pixels = Vec::new();
        pixels
            .try_reserve_exact(size.width() as usize * size.height() as usize * channels)
            .map_err(|error| LuaError::RuntimeError(format!("Raster allocation failed: {error}")))?;
        if grayscale {
            pixels.resize(size.width() as usize * size.height() as usize * channels, 0);
            for (pixel, output) in pixmap
                .pixels_mut()
                .iter_mut()
                .zip(pixels.chunks_exact_mut(2))
            {
                let color = pixel.demultiply();
                output[1] = color.alpha();
                *pixel =
                    ColorU8::from_rgba(color.red(), color.green(), color.blue(), 255).premultiply();
            }
            let mask = Mask::from_pixmap(pixmap.as_ref(), MaskType::Luminance);
            for (output, gray) in pixels.chunks_exact_mut(2).zip(mask.data()) {
                output[0] = *gray;
            }
        } else {
            for pixel in pixmap.pixels() {
                pixels.extend_from_slice(&[pixel.red(), pixel.green(), pixel.blue()]);
            }
        }
        let mut output = Vec::new();
        {
            let mut encoder = png::Encoder::new(&mut output, size.width(), size.height());
            encoder.set_color(if grayscale {
                png::ColorType::GrayscaleAlpha
            } else {
                png::ColorType::Rgb
            });
            encoder.set_depth(png::BitDepth::Eight);
            let mut writer = encoder
                .write_header()
                .map_err(|error| LuaError::RuntimeError(format!("PNG encoding error: {error}")))?;
            writer
                .write_image_data(&pixels)
                .map_err(|error| LuaError::RuntimeError(format!("PNG encoding error: {error}")))?;
        }
        output
    } else {
        pixmap
            .encode_png()
            .map_err(|error| LuaError::RuntimeError(format!("PNG encoding error: {error}")))?
    };
    lua.create_string(&png)
}

#[mlua::lua_module]
fn svgconverter(lua: &Lua) -> LuaResult<LuaTable> {
    let exports = lua.create_table()?;
    exports.set("size", lua.create_function(svg_size)?)?;
    exports.set("to_pdf", lua.create_function(svg_to_pdf)?)?;
    exports.set("to_png", lua.create_function(svg_to_png)?)?;
    Ok(exports)
}
