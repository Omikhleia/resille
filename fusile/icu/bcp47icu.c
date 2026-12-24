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
// Lua bindings for BCP 47 language tag parsing
//
// License: GPL-3.0-only
// (c) 2026 Didier Willis / Omikhleia

#include <string.h>
#include <lua.h>
#include <lauxlib.h>
#include <unicode/uloc.h>

static void push_if_not_empty(lua_State *L, const char *key, const char *val) {
  if (val && val[0] != '\0') {
    lua_pushstring(L, val);
    lua_setfield(L, -2, key);
  }
}

/**
 * Parse a BCP 47 language tag and return its components as a Lua table.
 *
 * Parameters:
 *   lang (string): The BCP 47 language tag to parse, e.g. "en-GB", "fr-FR"
 *
 * Returns:
 *   On success: A table with the following fields, when available:
 *     - tag: the "maximized" BCP 47 tag (with likely subtags added), e.g. "en-Latn-GB", "fr-Latn-FR"
 *     - canonical: The canonical BCP 47 tag (with minimized subtags), e.g. "en-GB", "fr"
 *     - language: The language subtag, e.g. "en", "fr"
 *     - script: The script subtag, e.g. "Latn"
 *     - region: The region subtag, e.g. "GB", "FR"
 *     - variant: The variants (capitalized and separated by underscores)
 *   On failure: nil and an error message.
 */
static int icu_parse_language(lua_State *L) {
  size_t len = 0;
  const char* lang = luaL_checklstring(L, 1, &len);

  char locale[ULOC_FULLNAME_CAPACITY];
  char maximized[ULOC_FULLNAME_CAPACITY];
  char minimized[ULOC_FULLNAME_CAPACITY];
  char tag[ULOC_FULLNAME_CAPACITY];
  char canonical[ULOC_FULLNAME_CAPACITY];

  UErrorCode error = U_ZERO_ERROR;
  int32_t parsed_len = 0;

  // 1. Parse and check the BCP 47 tag
  uloc_forLanguageTag(lang, locale, sizeof(locale), &parsed_len, &error);

  if (U_SUCCESS(error)) {
    if  (parsed_len == (int32_t)len) {
      char raw_lang[ULOC_LANG_CAPACITY] = "";
      uloc_getLanguage(locale, raw_lang, sizeof(raw_lang), &error);

      if (raw_lang[0] == '\0') {
        // Language "und": avoid falling back to English, keep as is.
        size_t locale_len = strlen(locale) + 1;
        memcpy(maximized, locale, locale_len);
        memcpy(minimized, locale, locale_len);
      } else {
        // We don't really expect any errors here if the tag is valid
        uloc_addLikelySubtags(locale, maximized, sizeof(maximized), &error);
        uloc_minimizeSubtags(maximized, minimized, sizeof(minimized), &error);
      }
    } else {
      error = U_ILLEGAL_ARGUMENT_ERROR;
    }
  }

  // 2. Generate the complete BCP 47 tag, both maximized and minimized (canonical)
  if (U_SUCCESS(error)) {
    // Here too, we don't expect any error in generating the BCP tags
    uloc_toLanguageTag(maximized, tag, sizeof(tag), /* strict */ 1, &error);
    uloc_toLanguageTag(minimized, canonical, sizeof(canonical), /* strict */ 1, &error);
  }

  if (U_FAILURE(error)) {
    lua_pushnil(L);
    lua_pushstring(L, u_errorName(error));
    return 2;
  }

  // 3. Extract the components
  // Pre-initialize component strings to empty, so we can safely push them to Lua table
  // even if some getters fail
  char language[ULOC_LANG_CAPACITY] = "";
  char script[ULOC_SCRIPT_CAPACITY] = "";
  char region[ULOC_COUNTRY_CAPACITY] = "";
  char variant[ULOC_FULLNAME_CAPACITY] = "";
  uloc_getLanguage(maximized, language, sizeof(language), &error);
  uloc_getScript(maximized, script, sizeof(script), &error);
  uloc_getCountry(maximized, region, sizeof(region), &error);
  uloc_getVariant(maximized, variant, sizeof(variant), &error);

  // 4. Construct the final Lua table
  lua_createtable(L, 0, 5);
  push_if_not_empty(L, "tag", tag);
  push_if_not_empty(L, "canonical", canonical);
  push_if_not_empty(L, "language", language);
  push_if_not_empty(L, "script", script);
  push_if_not_empty(L, "region", region);
  push_if_not_empty(L, "variant", variant);

  return 1;
}

static const struct luaL_Reg lib_table [] = {
  {"parse", icu_parse_language},
  {NULL, NULL}
};

int luaopen_bcp47icu (lua_State *L) {
  lua_newtable(L);
  luaL_setfuncs(L, lib_table, 0);
  return 1;
}
