--- SILE language class.
-- @interfaces languages

local bcp47 = require("core.bcp47")
local setenv = require("rusile").setenv

SILE.scratch.loaded_languages = {}

--- Utility function to match a parsed BCP47 tag against a callback function.
-- Find the "closest" matching language by looking through alternatives derived
-- from the parsed BCP47 table, until a match is found.
-- Alternatives in order of preference:
--   - canonical form of the BCP47 tag
--   - language-script,
--   - language-region,
--   - language
-- @tparam table parsed Parsed BCP47 language table
-- @tparam table|function tableOrCallback Table of languages, or callback
-- @treturn any|nil Resource found, if any
-- @treturn string|nil Matched language
local function forLanguage(parsed, tableOrCallback)
   local matcher
   if type(tableOrCallback) == "table" then
      matcher = function (lang) return tableOrCallback[lang] end
   elseif type(tableOrCallback) == "function" then
      matcher = tableOrCallback
   else
      SU.error("forLanguage: second argument must be a table or a function")
   end

   local alternatives = {
      parsed.canonical,
   }
   if parsed.script then
      table.insert(alternatives, parsed.language .. "-" .. parsed.script)
   end
   if parsed.region then
      table.insert(alternatives, parsed.language .. "-" .. parsed.region)
   end
   table.insert(alternatives, parsed.language)

   for _, alt in ipairs(alternatives) do
      SU.debug("bcp47", "Trying alternative language tag", alt)
      local res = matcher(alt)
      if res then
         return res, alt
      end
   end
   return nil, nil
end

SILE.languageSupport = {
   hasBCP47Support = true,
   loadLanguage = function (language)
      language = language or SILE.settings:get("document.language")

      -- The user may have set the language to anything, let's ensure a canonical BCP47 language.
      -- The function takes care returning "und" if the BCP47 code is not valid.
      local bcp = bcp47.parse(language)
      local canonical = bcp.canonical

      if SILE.scratch.loaded_languages[canonical] then
         return
      end
      SILE.scratch.loaded_languages[canonical] = true

      -- We need to find language resources for this BCP47 identifier, from the less specific
      -- to the more general.
      local langresource, resolved_lang = forLanguage(bcp, function (lang)
         local resource = string.format("languages.%s", lang)
         local gotres, res = pcall(require, resource)
         return gotres and res
      end)
      if not langresource then
         SU.warn(("Unable to load language feature support (e.g. hyphenation rules) for %s")
            :format(canonical))
      else
         SU.debug("language", "Loaded language feature support for", canonical, "from", resolved_lang)
         if canonical ~= resolved_lang then
            -- Now that's so UGLY. Say the input language was "fr-CA" (canonical).
            -- It matched "fr" eventually (if we don't have an "languages.fr-CA" resources)
            -- PROBLEM: Our languages.xxx files (almost) all work by side effects, putting various things,
            -- in the case of our example, in SILE.nodeMakers.fr, SILE.hyphenator.languages.fr
            -- and SU.formatNumber.fr... While we now expect the language to be "fr-CA"...
            -- It's a HACK, but copy the stuff into our canonical language.
            SILE.nodeMakers[canonical] = SILE.nodeMakers[resolved_lang]
            SU.formatNumber[canonical] = SU.formatNumber[resolved_lang]
            SILE.hyphenator.languages[canonical] = SILE.hyphenator.languages[resolved_lang]
         end
      end

      -- We need to find fluent reources for this BCP47 identifier, from the less specific
      -- to the more general.
      local ftlresource, resolved_resource = forLanguage(bcp, function (lang)
         local original_language = fluent:get_locale()
         local resource = string.format("languages.%s.messages", lang)
         fluent:set_locale(lang)
         local gotftl, ftl = pcall(require, resource)
         fluent:set_locale(original_language)
         return gotftl and ftl
      end)
      if not ftlresource then
         SU.warn(("Unable to load localized strings (e.g. table of contents header text) for %s")
            :format(canonical))
      else
         SU.debug("language", "Loaded localized strings for", canonical, "from", resolved_resource)
      end

      -- Most language resource files act by side effects, directly tweaking
      -- SILE.nodeMarkers.xx, SILE.hyphenator.languages.xx, SU.formatNumber.xx, etc.
      -- BUT some don't do that exactly AND return a table with an init method...
      -- Unclear API discrepancy, heh.
      if type(langresource) == "table" and langresource.init then
         langresource.init()
      end
   end,
}

local system_locale = pl.utils.memoize(function (lang)
   -- System locales are not canonical BCP47 tags.
   -- This differs, moreover, between different operating systems.
   -- Here we attempt to map the BCP47 language tag to a suitable system locale, following
   -- the Open Group Base Specifications (Issue 8 - IEEE Std 1003.1-2024):
   -- See chap. 7 "Locale" and chapt. 8 "Environment Variables".
   -- The general form of a POSIX locale is: [language[_territory][.codeset][@modifier]]
   local parsed = bcp47.parse(lang)
   if not parsed.language then
      return "C" -- Do not attempt to determine a locale for "und" etc.
   end
   local locales = {}
   local scriptToModifier = {
      Latn = "@latin",
      Cyrl = "@cyrillic",
      Arab = "@arabic"
   }
   if parsed.region then
      if parsed.script then
         local modifier = scriptToModifier[parsed.script]
         if modifier then
            table.insert(locales, parsed.language .. "_" .. parsed.region .. ".UTF-8" .. modifier)
            table.insert(locales, parsed.language .. "_" .. parsed.region .. modifier)
         end
      end
      table.insert(locales, parsed.language .. "_" .. parsed.region .. ".UTF-8")
      table.insert(locales, parsed.language .. "_" .. parsed.region)
   end
   if parsed.script then
      local modifier = scriptToModifier[parsed.script]
      if modifier then
         table.insert(locales, parsed.language .. ".UTF-8" .. modifier)
         table.insert(locales, parsed.language .. modifier)
      end
   end
   table.insert(locales, parsed.language .. ".UTF-8")
   table.insert(locales, parsed.language)

   local applicable = "C"
   for _, locale in ipairs(locales) do
      SU.debug("bcp47", "Trying system locale", locale)
      if os.setlocale(locale) then
         applicable = locale
         break
      end
   end
   if applicable == "C" then
      SU.debug("bcp47", "No applicable system locale found for", lang)
   else
      SU.debug("bcp47", "Determined applicable system locale for", lang, "as", applicable)
   end
   return applicable
end)

SILE.settings:declare({
   parameter = "document.language",
   type = "string",
   default = "en",
   hook = function (language)
      local parsed = bcp47.parse(language)
      local canonical = parsed.canonical
      if canonical ~= language then
         SU.debug("bcp47", "Canonical BCP47 language differs from selected language", language, "->", canonical)
      end
      SILE.languageSupport.loadLanguage(canonical)
      fluent:set_locale(canonical)
      local sysloc = system_locale(canonical)
      os.setlocale(sysloc)
      setenv("LANG", sysloc)
   end,
   help = "Locale for localized language support",
})

SILE.registerCommand("language", function (options, content)
   local main = SU.required(options, "main", "language setting")
   local parsed = bcp47.parse(main)
   local canonical = parsed.canonical
   if canonical ~= main then
      SU.debug("bcp47", "Canonical BCP47 language differs from main language",  main, "->", canonical)
   end
   SILE.languageSupport.loadLanguage(canonical)
   if content[1] then
      SILE.settings:temporarily(function ()
         SILE.settings:set("document.language", canonical)
         SILE.process(content)
      end)
   else
      SILE.settings:set("document.language", canonical)
   end
end, nil, nil, true)

SILE.registerCommand("fluent", function (options, content)
   local key = content[1]
   local locale = options.locale or SILE.settings:get("document.language")
   local canonical = bcp47.parse(locale).canonical
   if canonical ~= locale then
      SU.debug("fluent", "Canonical BCP47 language differs from locale", locale, "->", canonical)
   end
   local targetOptions = pl.tablex.copy(options) --Shallow
   targetOptions.locale = canonical

   local original_locale = fluent:get_locale()
   fluent:set_locale(canonical)
   SU.debug("fluent", "Looking for", key, "in", locale)
   local entry
   if key then
      entry = fluent:get_message(key)
   else
      SU.warn("Fluent localization function called without passing a valid message id")
   end
   local message
   if entry then
      message = entry:format(targetOptions)
   else
      SU.warn(string.format("No localized message for %s found in locale %s", key, canonical))
      fluent:set_locale("und")
      entry = fluent:get_message(key)
      if entry then
         message = entry:format(targetOptions)
      end
   end
   fluent:set_locale(original_locale)
   SILE.processString(("<sile>%s</sile>"):format(message), "xml")
end, nil, nil, true)

SILE.registerCommand("ftl", function (options, content)
   local original_locale = fluent:get_locale()
   local locale = options.locale or SILE.settings:get("document.language")
   local canonical = bcp47.parse(locale).canonical or "und"
   SU.debug("fluent", "Loading message(s) into locale", canonical)
   fluent:set_locale(canonical)
   if options.src then
      fluent:load_file(options.src, canonical)
   elseif SU.ast.hasContent(content) then
      local input = content[1]
      fluent:add_messages(input, canonical)
   end
   fluent:set_locale(original_locale)
end, nil, nil, true)

require("languages.unicode")
