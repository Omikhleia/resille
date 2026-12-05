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
//  - to_png(svg, width, height, dpi, density, base_dir, options): PNG data as a binary Lua string.
//    Width and height are in points. Either may be nil to preserve aspect ratio;
//    if both are nil, the intrinsic size is used. DPI is required.
//    When present, the options table may contain:
//     - antialiasing: boolean (default: true): controls shape and text antialiasing.
//       SVG rendering hints can override it.
//     - flatten: boolean (default: false): render onto a white background.
//     - grayscale: boolean (default: false): convert the rendered PNG to grayscale.
//
// SVG density is optional and defaults to 96: CSS defines 1 px as 1/96 inch, which
// is 0.75 pt. Physical units such as mm should retain their physical size.
// The optional base directory resolves relative image references (internal links) within the SVG;
// otherwise the working directory is used.
// PNG output is limited to 35 million pixels.
// System fonts are loaded on first use.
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
use resvg::tiny_skia::{Color, IntSize, Pixmap, Transform};
use usvg::fontdb;

const POINTS_PER_INCH: f64 = 72.0;
const DEFAULT_DENSITY: f64 = 96.0; // 96 DPI is the default density for SVGs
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

fn boolean_option(options: Option<&LuaTable>, name: &str, default: bool) -> LuaResult<bool> {
    match options {
        Some(options) => match options.get::<LuaValue>(name)? {
            LuaValue::Nil => Ok(default),
            LuaValue::Boolean(value) => Ok(value),
            _ => Err(LuaError::RuntimeError(format!("{name} must be a boolean"))),
        },
        None => Ok(default),
    }
}

fn parse_svg(
    svg_data: &mlua::String,
    density: Option<f64>,
    base_dir: Option<String>,
    antialiasing: bool,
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
        shape_rendering: if antialiasing {
            usvg::ShapeRendering::default()
        } else {
            usvg::ShapeRendering::CrispEdges
        },
        text_rendering: if antialiasing {
            usvg::TextRendering::default()
        } else {
            usvg::TextRendering::OptimizeSpeed
        },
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
    let (tree, density) = parse_svg(&svg_data, density, base_dir, true)?;
    Ok(size_in_points(&tree, density))
}

fn svg_to_pdf(
    lua: &Lua,
    (svg_data, density, base_dir): (mlua::String, Option<f64>, Option<String>),
) -> LuaResult<mlua::String> {
    let (tree, density) = parse_svg(&svg_data, density, base_dir, true)?;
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
    (svg_data, width, height, dpi, density, base_dir, options): (
        mlua::String,
        Option<f64>,
        Option<f64>,
        f64,
        Option<f64>,
        Option<String>,
        Option<LuaTable>,
    ),
) -> LuaResult<mlua::String> {
    let dpi = positive_number(dpi, "Raster DPI")?;
    let width = width
        .map(|value| positive_number(value, "Width"))
        .transpose()?;
    let height = height
        .map(|value| positive_number(value, "Height"))
        .transpose()?;

    let antialiasing = boolean_option(options.as_ref(), "antialiasing", true)?;
    let flatten = boolean_option(options.as_ref(), "flatten", false)?;
    let grayscale = boolean_option(options.as_ref(), "grayscale", false)?;
    let (tree, density) = parse_svg(&svg_data, density, base_dir, antialiasing)?;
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
    if flatten {
        pixmap.fill(Color::WHITE);
    }
    let transform = Transform::from_scale(scale_x, scale_y);
    resvg::render(&tree, transform, &mut pixmap.as_mut());
    if grayscale {
        for pixel in pixmap.data_mut().chunks_exact_mut(4) {
            // ITU-R BT.601 luma weights; premultiplied alpha is preserved.
            let gray = (299 * u32::from(pixel[0])
                + 587 * u32::from(pixel[1])
                + 114 * u32::from(pixel[2])
                + 500)
                / 1000;
            pixel[0] = gray as u8;
            pixel[1] = gray as u8;
            pixel[2] = gray as u8;
        }
    }
    let png = pixmap
        .encode_png()
        .map_err(|error| LuaError::RuntimeError(format!("PNG encoding error: {error}")))?;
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
