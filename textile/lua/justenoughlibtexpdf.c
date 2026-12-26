// SPDX-License-Identifier: GPL-3.0-only
//
// Original version: MIT License, (c) Simon Cozens / The SILE Typesetter.
// This modified version: GPL-3.0-only, (c) Didier Willis / Omikhleia.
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

#include <stdlib.h>
#include <stdio.h>
#include <assert.h>
#include <stdint.h>
#include <limits.h>

#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>

#include <libtexpdf.h>

/* #define COMPAT53_PREFIX compat53 */
#include "compat-5.3.h"

#define IS_PDFOBJ_ARRAYTYPE(o) ((o) && texpdf_obj_typeof((o)) == PDF_ARRAY)
#define IS_PDFOBJ_INDIRECTTYPE(o) ((o) && texpdf_obj_typeof((o)) == PDF_INDIRECT)

static int document_opened = 0;
double height = 0.0;
double precision = 65536.0;

#define ASSERT_PDF_OPENED(p) \
  if (!document_opened) { \
    luaL_error(L, "PDF object not initialized!"); \
    return 0; \
  }

static int je_pdf_init (lua_State *L) {
  pdf_rect mediabox;
  struct pdf_setting settings = { 0 };
  static const unsigned char id1[16] = { 0 };
  static const unsigned char id2[16] = { 0 };
  const char* fn = luaL_checkstring(L, 1);
  double w = luaL_checknumber(L, 2);
  height = luaL_checknumber(L, 3);
  const char* producer = luaL_checkstring(L, 4);

  settings.ver_major = 1;
  settings.ver_minor = 7;
  settings.media_width = w;
  settings.media_height = height;
  /* Note on disabling check_gotos:
   * Resilient 4.x adds /GoTo annotations directly to /Annots, bypassing
   * pdf_doc_add_goto(). Disable destination optimization so those links keep
   * their original named targets.
   */
  settings.check_gotos = 0;
  settings.device.dvi2pts = 1.0 / precision;
  settings.device.precision = 2;
  settings.object.enable_objstm = 1;
  settings.object.enable_predictor = 1;
  settings.object.compression_level = 9;

  mediabox.llx = 0.0;
  mediabox.lly = 0.0;
  mediabox.urx = w;
  mediabox.ury = height;
  texpdf_init_fontmaps();
  texpdf_tt_aux_set_always_embed();
  texpdf_open_document(fn, NULL, id1, id2, settings);
  document_opened = 1;
  texpdf_doc_set_mediabox(0, &mediabox);
  texpdf_add_dict(texpdf_doc_get_dictionary("Info"),
               texpdf_new_name("Producer"),
               texpdf_new_string(producer, strlen(producer)));
  return 0;
}

static int je_pdf_endpage(lua_State *L) {
  ASSERT_PDF_OPENED(p);
  texpdf_doc_end_page();
  return 0;
};

static int je_pdf_beginpage(lua_State *L) {
  ASSERT_PDF_OPENED(p);
  texpdf_doc_begin_page(1,0,height);
  return 0;
}

static int je_pdf_changepagesize(lua_State *L) {
  pdf_rect mediabox;

  double pageno = luaL_checknumber(L, 1);
  mediabox.llx = luaL_checknumber(L, 2);
  mediabox.lly = luaL_checknumber(L, 3);
  mediabox.urx = luaL_checknumber(L, 4);
  mediabox.ury = luaL_checknumber(L, 5);

  ASSERT_PDF_OPENED(p);

  texpdf_doc_set_mediabox((unsigned) pageno, &mediabox);
  return 0;
}

static int je_pdf_finish(lua_State *L) {
  ASSERT_PDF_OPENED(p);
  texpdf_close_document();
  texpdf_close_fontmaps();
  document_opened = 0;
  return 0;
}

static int je_pdf_loadfont(lua_State *L) {
  const char * filename;
  int index = 0;
  double ptsize;
  int layout_dir = 0;
  int extend = 65536;
  int slant = 0;
  int embolden = 0;
  int font_id;

  if (!lua_istable(L, 1)) return 0;

  lua_pushstring(L, "tempfilename");
  lua_gettable(L, -2);
  if (lua_isstring(L, -1)) { filename = lua_tostring(L, -1); }
  else { luaL_error(L, "No font filename supplied to loadfont"); }
  lua_pop(L,1);

  lua_pushstring(L, "index");
  lua_gettable(L, -2);
  if (lua_isnumber(L, -1)) { index = lua_tointeger(L, -1); }
  lua_pop(L,1);

  /* FontConfig uses the upper bits of the face index for named instance index,
   * but libtexpdf knows nothing about this. */
  index &= 0xFFFFu;

  lua_pushstring(L, "pointsize");
  lua_gettable(L, -2);
  if (lua_isnumber(L, -1)) { ptsize = lua_tonumber(L, -1); }
  else { luaL_error(L, "No pointsize supplied to loadfont"); }
  lua_pop(L,1);

  /* The following parameters are not currently passed by SILE,
     and it will work without them, but if SILE extensions put them
     into the font cache then they should magically work. */

  lua_pushstring(L, "extend");
  lua_gettable(L, -2);
  if (lua_isnumber(L, -1)) { extend = lua_tointeger(L, -1); }
  lua_pop(L,1);

  lua_pushstring(L, "embolden");
  lua_gettable(L, -2);
  if (lua_isnumber(L, -1)) { embolden = lua_tointeger(L, -1); }
  lua_pop(L,1);

  lua_pushstring(L, "slant");
  lua_gettable(L, -2);
  if (lua_isnumber(L, -1)) { slant = lua_tointeger(L, -1); }
  lua_pop(L,1);

  lua_pushstring(L, "layout_dir");
  lua_gettable(L, -2);
  if (lua_isnumber(L, -1)) { layout_dir = lua_tointeger(L, -1); }
  lua_pop(L,1);

  font_id = texpdf_dev_load_native_font(filename, index, precision * ptsize, layout_dir, extend, slant, embolden);
  lua_pushinteger(L, font_id);
  return 1;
}

static int je_pdf_setdirmode(lua_State *L) {
  int layout_dir = luaL_checkinteger(L,1);
  texpdf_dev_set_dirmode(layout_dir);
  return 0;
}

static int je_pdf_setstring(lua_State *L) {
  double x = luaL_checknumber(L, 1);
  double y = luaL_checknumber(L, 2);
  const unsigned char* s = (const unsigned char *) luaL_checkstring(L, 3);
  int    chrlen  = luaL_checkinteger(L, 4);
  int    font_id = luaL_checkinteger(L, 5);
  double w = luaL_checknumber(L,6);
  uint16_t *glyphs;
  int glyph_count;
  int i;

  ASSERT_PDF_OPENED(p);
  if (chrlen < 0 || chrlen % 2 != 0)
    return luaL_error(L, "Glyph data must contain 16-bit values");
  glyph_count = chrlen / 2;
  glyphs = malloc((size_t) glyph_count * sizeof(*glyphs));
  if (!glyphs && glyph_count > 0)
    return luaL_error(L, "Unable to allocate glyph buffer");
  for (i = 0; i < glyph_count; i++)
    glyphs[i] = (uint16_t) ((s[2 * i] << 8) | s[2 * i + 1]);
  texpdf_dev_set_glyphs(precision * x, precision * (-height + y), glyphs, glyph_count, w * precision, font_id);
  free(glyphs);
  return 0;
}

static int je_pdf_setrule(lua_State *L) {
  double x = luaL_checknumber(L, 1);
  double y = luaL_checknumber(L, 2);
  double w = luaL_checknumber(L, 3);
  double h = luaL_checknumber(L, 4);
  ASSERT_PDF_OPENED(p);
  texpdf_dev_set_rule(precision * x, precision * (-height+y), precision * w, precision * h);
  return 0;
}

/* Colors */

static int je_pdf_colorpush_rgb(lua_State *L) {
  double r = luaL_checknumber(L, 1);
  double g = luaL_checknumber(L, 2);
  double b = luaL_checknumber(L, 3);
  pdf_color color;

  ASSERT_PDF_OPENED(p);
  texpdf_color_rgbcolor(&color, r, g, b);
  texpdf_color_push(&color, &color);
  return 0;
    }

static int je_pdf_colorpush_cmyk(lua_State *L) {
  double c = luaL_checknumber(L, 1);
  double m = luaL_checknumber(L, 2);
  double y = luaL_checknumber(L, 3);
  double k = luaL_checknumber(L, 4);

  ASSERT_PDF_OPENED(p);

  pdf_color color;
  texpdf_color_cmykcolor(&color, c, m, y, k);
  texpdf_color_push(&color, &color);
  return 0;
    }

static int je_pdf_colorpush_gray(lua_State *L) {
  double l = luaL_checknumber(L, 1);
  pdf_color color;

  ASSERT_PDF_OPENED(p);

  texpdf_color_graycolor(&color, l);
  texpdf_color_push(&color, &color);
  return 0;
    }

static int je_pdf_setcolor_rgb(lua_State *L) {
  double r = luaL_checknumber(L, 1);
  double g = luaL_checknumber(L, 2);
  double b = luaL_checknumber(L, 3);
  pdf_color color;

  ASSERT_PDF_OPENED(p);

  texpdf_color_rgbcolor(&color, r, g, b);
  texpdf_color_set(&color, &color);
  return 0;
}

static int je_pdf_setcolor_cmyk(lua_State *L) {
  double c = luaL_checknumber(L, 1);
  double m = luaL_checknumber(L, 2);
  double y = luaL_checknumber(L, 3);
  double k = luaL_checknumber(L, 4);
  pdf_color color;

  ASSERT_PDF_OPENED(p);

  texpdf_color_cmykcolor(&color, c, m, y, k);
  texpdf_color_set(&color, &color);
  return 0;
}

static int je_pdf_setcolor_gray(lua_State *L) {
  double l = luaL_checknumber(L, 1);
  pdf_color color;

  ASSERT_PDF_OPENED(p);

  texpdf_color_graycolor(&color, l);
  texpdf_color_set(&color, &color);
  return 0;
}

static int je_pdf_colorpop(lua_State *L) {
  ASSERT_PDF_OPENED(p);
  texpdf_color_pop();
  return 0;
}

/* PDF "specials" */

static int je_pdf_destination(lua_State *L) {
  pdf_obj* array = texpdf_new_array();
  const char* name = luaL_checkstring(L, 1);
  double x = luaL_checknumber(L, 2);
  double y = luaL_checknumber(L, 3);

  ASSERT_PDF_OPENED(p);

  texpdf_add_array(array, texpdf_doc_get_reference("@THISPAGE"));
  texpdf_add_array(array, texpdf_new_name("XYZ"));
  texpdf_add_array(array, texpdf_new_number(x));
  texpdf_add_array(array, texpdf_new_number(y));
  texpdf_add_array(array, texpdf_new_null());
  texpdf_doc_add_names("Dests",
                    name,
                    strlen(name),
                    array);
  return 0;
}

static int je_pdf_bookmark(lua_State *L) {
  const char* dictionary = luaL_checkstring(L, 1);
  int level = luaL_checknumber(L, 2);
  pdf_obj* dict = texpdf_parse_pdf_dict(&dictionary, dictionary + strlen(dictionary), NULL);
  int current_depth;
  if (!dict) {
    luaL_error(L, "Unparsable bookmark dictionary");
    return 0;
  }
  ASSERT_PDF_OPENED(p);
  current_depth = texpdf_doc_bookmarks_depth();
  if (current_depth > level) {
    while (current_depth-- > level)
      texpdf_doc_bookmarks_up();
  } else if (current_depth < level) {
    while (current_depth++ < level)
      texpdf_doc_bookmarks_down();
  }
  texpdf_doc_bookmarks_add(dict, 0);
  return 0;
}

static int je_pdf_begin_annotation(lua_State *L) {
  // In theory we should track boxes and breaking state and etc.
  return 0;
}

static int je_pdf_end_annotation(lua_State *L) {
  const char* dictionary = luaL_checkstring(L, 1);
  pdf_rect rect;
  pdf_obj* dict;

  rect.llx = luaL_checknumber(L, 2);
  rect.lly = luaL_checknumber(L, 3);
  rect.urx = luaL_checknumber(L, 4);
  rect.ury = luaL_checknumber(L, 5);

  dict = texpdf_parse_pdf_dict(&dictionary, dictionary + strlen(dictionary), NULL);
  if (!dict) {
    luaL_error(L, "Unparsable annotation dictionary");
    return 0;
  }
  ASSERT_PDF_OPENED(p);
  texpdf_doc_add_annot((unsigned) texpdf_doc_current_page_number(), &rect, dict, 1);
  texpdf_release_obj(dict);
  return 0;
}

static int je_pdf_metadata(lua_State *L) {
  const char* key = luaL_checkstring(L, 1);
  const char* value = luaL_checkstring(L, 2);
  int len = lua_rawlen(L, 2);
  ASSERT_PDF_OPENED(p);
  ASSERT(key);
  ASSERT(value);
  texpdf_add_dict(texpdf_doc_get_dictionary("Info"),
               texpdf_new_name(key),
               texpdf_new_string(value, len));
  return 0;
}
/* Images */

static void draw_xobject(int xobj_id, double ref_x, double ref_y, double w, double h) {
  transform_info ti;
  texpdf_transform_info_clear(&ti);
  ti.width = w;
  ti.height = h;
  ti.flags |= (INFO_HAS_WIDTH|INFO_HAS_HEIGHT);

  texpdf_dev_put_image(xobj_id, &ti, ref_x, ref_y, NULL);
}

static int je_pdf_drawimage(lua_State *L) {
  const char* filename = luaL_checkstring(L, 1);
  double x = luaL_checknumber(L, 2);
  double y = luaL_checknumber(L, 3);
  double w = luaL_checknumber(L, 4);
  double h = luaL_checknumber(L, 5);
  long page_no = (long)luaL_checkinteger(L, 6);
  load_options options = { 0 };
  int form_id;

  ASSERT_PDF_OPENED(p);
  options.page_no = (int) page_no;
  options.bbox_type = pdf_page_boundary__auto;
  form_id = texpdf_ximage_load_image(filename, filename, options);

  draw_xobject(form_id, x, -h-y, w, h);
  return 0;
}

static int drawfrommemory(lua_State *L, int is_png) {
  size_t length;
  const char *data = luaL_checklstring(L, 1, &length);
  double x = luaL_checknumber(L, 2);
  double y = luaL_checknumber(L, 3);
  double w = luaL_checknumber(L, 4);
  double h = luaL_checknumber(L, 5);
  const char *ident = luaL_checkstring(L, 6);
  load_options options = { 0 };
  int form_id;

  ASSERT_PDF_OPENED(p);
  options.page_no = 1;
  options.bbox_type = pdf_page_boundary__auto;

  if (is_png)
    form_id = texpdf_ximage_load_png_from_memory(ident, data, length, options);
  else
    form_id = texpdf_ximage_load_pdf_from_memory(ident, data, length, options);
  if (form_id < 0)
    return luaL_error(L, "Unable to import in-memory %s", is_png ? "PNG" : "PDF");

  draw_xobject(form_id, x, -h-y, w, h);
  return 0;
}

static int je_pdf_drawpdffrommemory(lua_State *L) {
  return drawfrommemory(L, 0);
}

static int je_pdf_drawpngfrommemory(lua_State *L) {
  return drawfrommemory(L, 1);
}

static int je_pdf_drawrefimage(lua_State *L) {
  const char *ident = luaL_checkstring(L, 1);
  double x = luaL_checknumber(L, 2);
  double y = luaL_checknumber(L, 3);
  double w = luaL_checknumber(L, 4);
  double h = luaL_checknumber(L, 5);

  ASSERT_PDF_OPENED(p);
  int id = texpdf_ximage_findresource(ident);
  if (id < 0 || texpdf_ximage_get_subtype(id) < 0)
    return luaL_error(L, "Invalid image resource identifier");

  draw_xobject(id, x, -h-y, w, h);
  return 0;
}

static int je_pdf_transform(lua_State *L) {
  pdf_tmatrix matrix;
  double a = luaL_checknumber(L, 1);
  double b = luaL_checknumber(L, 2);
  double c = luaL_checknumber(L, 3);
  double d = luaL_checknumber(L, 4);
  double e = luaL_checknumber(L, 5);
  double f = luaL_checknumber(L, 6);
  ASSERT_PDF_OPENED(p);
  texpdf_graphics_mode();
  texpdf_setmatrix(&matrix, a,b,c,d,e,f);
  texpdf_dev_concat(&matrix);
  return 0;
}

static int je_pdf_gsave(lua_State *L)    {
  ASSERT_PDF_OPENED(p);
  texpdf_graphics_mode();
  texpdf_dev_gsave();
  return 0;
}

static int je_pdf_grestore(lua_State *L) {
  ASSERT_PDF_OPENED(p);
  texpdf_graphics_mode();
  texpdf_dev_grestore();
  return 0;
}

static int je_pdf_add_content(lua_State *L) {
  const char* input = luaL_checkstring(L, 1);
  int input_l = lua_rawlen(L, 1);
  ASSERT_PDF_OPENED(p);
  texpdf_graphics_mode(); /* Don't be mid-string! */
  texpdf_doc_add_page_content(" ", 1);
  texpdf_doc_add_page_content(input, input_l);
  texpdf_doc_add_page_content(" ", 1);
  return 0;
}

static int je_pdf_parse(lua_State *L) {
  const char* input = luaL_checkstring(L, 1);
  int input_l = lua_rawlen(L, 1);
  pdf_obj* o = texpdf_parse_pdf_object(&input, input+input_l, NULL);
  if (o) {
    lua_pushlightuserdata(L,o);
    return 1;
  } else {
    return 0;
  }
}

static int je_pdf_add_dict(lua_State *L) {
  pdf_obj* dict  = lua_touserdata(L, 1);
  pdf_obj* key   = lua_touserdata(L, 2);
  pdf_obj* value = lua_touserdata(L, 3);
  texpdf_add_dict(dict, key, value);
  return 0;
}

static int je_pdf_reference(lua_State *L) {
  pdf_obj* o1 = lua_touserdata(L, 1);
  pdf_obj* o2 = texpdf_ref_obj(o1);
  lua_pushlightuserdata(L, o2);
  return 1;
}

static int je_pdf_release(lua_State *L) {
  pdf_obj* o1 = lua_touserdata(L, 1);
  texpdf_release_obj(o1);
  return 0;
}

static int je_pdf_get_dictionary(lua_State *L) {
  const char* dict = luaL_checkstring(L, 1);
  pdf_obj *o = texpdf_doc_get_dictionary(dict);
  if (o) {
    lua_pushlightuserdata(L,o);
    return 1;
  } else {
    return 0;
  }
}

static int je_pdf_lookup_dictionary(lua_State *L) {
  pdf_obj* dict = lua_touserdata(L, 1);
  const char* key = luaL_checkstring(L, 2);
  pdf_obj *o = texpdf_lookup_dict(dict, key);
  if (o) {
    lua_pushlightuserdata(L,o);
    return 1;
  } else {
    return 0;
  }
}

static int je_pdf_push_array(lua_State *L) {
  pdf_obj* array = lua_touserdata(L, 1);
  if (!IS_PDFOBJ_ARRAYTYPE(array)) {
    return luaL_error(L, "push_array called on non-array");
  }
  pdf_obj* val = lua_touserdata(L, 2);
  texpdf_add_array(array, val);
  return 0;
}

static int je_pdf_get_array(lua_State *L) {
  pdf_obj* array = lua_touserdata(L, 1);
  if (!IS_PDFOBJ_ARRAYTYPE(array)) {
    return luaL_error(L, "push_array called on non-array");
  }
  long idx = lua_tonumber(L, 2);
  pdf_obj *o = texpdf_get_array(array,idx);
  if (o) {
    lua_pushlightuserdata(L,o);
    return 1;
  } else {
    return 0;
  }
}

static int je_pdf_array_length(lua_State *L) {
  pdf_obj* array = lua_touserdata(L, 1);
  if (!IS_PDFOBJ_ARRAYTYPE(array)) {
    return luaL_error(L, "push_array called on non-array");
  }
  lua_pushinteger(L, texpdf_array_length(array));
  return 1;
}

static int je_pdf_new_string(lua_State *L) {
  const char* s = luaL_checkstring(L, 1);
  int l = lua_rawlen(L, 1);
  lua_pushlightuserdata(L, texpdf_new_string(s, l));
  return 1;
}

static int je_pdf_version(lua_State *L) {
  lua_pushstring(L, texpdf_library_version());
  return 1;
}

/**
 * Add a resource to the current page's resource dictionary.
 *
 * Note that it creates the resource dictionary if it doesn't exist.
 */
static int je_pdf_add_page_resource(lua_State *L) {
  const char* category = luaL_checkstring(L, 1);
  const char* resource_name = luaL_checkstring(L, 2);
  pdf_obj* resource_ref = lua_touserdata(L, 3);

  if (!IS_PDFOBJ_INDIRECTTYPE(resource_ref)) {
     return luaL_error(L, "Resource reference must be an indirect object");
  }

  ASSERT_PDF_OPENED(p);
  texpdf_doc_add_page_resource(category, resource_name, resource_ref);
  return 0;
}

static int je_pdf_get_page_resources(lua_State *L) {
  ASSERT_PDF_OPENED(p);
  pdf_obj *resources = texpdf_doc_current_page_resources();
  if (!resources) {
    return luaL_error(L, "No current page");
  }
  lua_pushlightuserdata(L, resources);
  return 1;
}

/**
 * Add a pre-created annotation object to the current page.
 *
 * It takes one argument, a reference to an annotation dictionary (as a lightuserdata).
 * It creates the annotation array if it doesn't exist, and adds the annotation to it.
 */
static int je_pdf_add_page_annotation(lua_State *L) {
  pdf_obj *annot_ref = lua_touserdata(L, 1);
  if (!IS_PDFOBJ_INDIRECTTYPE(annot_ref)) {
    return luaL_error(L, "Annotation reference must be an indirect object");
  }

  ASSERT_PDF_OPENED(p);
  if (texpdf_doc_add_page_annotation(annot_ref) < 0) {
    return luaL_error(L, "No current page");
  }
  return 0;
}

static const struct luaL_Reg lib_table [] = {
  {"init", je_pdf_init},
  {"beginpage", je_pdf_beginpage},
  {"change_page_size", je_pdf_changepagesize},
  {"endpage", je_pdf_endpage},
  {"finish", je_pdf_finish},
  {"loadfont", je_pdf_loadfont},
  {"setdirmode", je_pdf_setdirmode},
  {"setstring", je_pdf_setstring},
  {"setrule", je_pdf_setrule},
  {"setcolor_rgb", je_pdf_setcolor_rgb},
  {"setcolor_cmyk", je_pdf_setcolor_cmyk},
  {"setcolor_gray", je_pdf_setcolor_gray},
  {"drawimage", je_pdf_drawimage},
  {"drawpdffrommemory", je_pdf_drawpdffrommemory},
  {"drawpngfrommemory", je_pdf_drawpngfrommemory},
  {"drawrefimage", je_pdf_drawrefimage},
  {"colorpop", je_pdf_colorpop},
  {"colorpush_rgb", je_pdf_colorpush_rgb},
  {"colorpush_cmyk", je_pdf_colorpush_cmyk},
  {"colorpush_gray", je_pdf_colorpush_gray},
  {"setmatrix", je_pdf_transform},
  {"gsave", je_pdf_gsave},
  {"grestore", je_pdf_grestore},
  {"destination", je_pdf_destination},
  {"bookmark", je_pdf_bookmark},
  {"begin_annotation", je_pdf_begin_annotation},
  {"end_annotation", je_pdf_end_annotation},
  {"metadata", je_pdf_metadata},
  {"version", je_pdf_version},
  {"add_content", je_pdf_add_content},
  {"get_dictionary", je_pdf_get_dictionary},
  {"parse", je_pdf_parse},
  {"add_dict", je_pdf_add_dict},
  {"lookup_dictionary", je_pdf_lookup_dictionary},
  {"reference", je_pdf_reference},
  {"release", je_pdf_release},
  {"push_array", je_pdf_push_array},
  {"get_array", je_pdf_get_array},
  {"array_length", je_pdf_array_length},
  {"string", je_pdf_new_string},
  {"add_page_resource", je_pdf_add_page_resource},
  {"get_page_resources", je_pdf_get_page_resources},
  {"add_page_annotation", je_pdf_add_page_annotation},
  {NULL, NULL}
};

int luaopen_justenoughlibtexpdf (lua_State *L) {
  lua_newtable(L);
  luaL_setfuncs(L, lib_table, 0);
  return 1;
}
