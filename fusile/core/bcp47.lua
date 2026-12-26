local bp47icu = require("bcp47icu")
local cldr = require("cldr")

local parse = pl.utils.memoize(function (input)
  local res, err = bp47icu.parse(input)
  if not res or res.canonical == nil then
    SU.warn("Failed to parse BCP 47 tag '" .. tostring(input) .. "', resolving to 'und' (" .. tostring(err) .. ")")
    res = {
      canonical = "und",
      tag = "und"
    }
  elseif res.language == "grc" and res.script == "Cprt" and not input:find("Cprt", 1, true) then
    -- ICU 76+ (CLDR 46+) correctly returns "grc-Grek-GR" for bare "grc" tags.
    -- But older versions, e.g. ICU 74.2 (CLDR 44) on Ubuntu 24.04, returned "grc-Cprt-CY".
    -- See:
    --     https://unicode.org/cldr/charts/44/supplemental/likely_subtags.html#grc
    --     https://unicode.org/cldr/charts/46.1/supplemental/likely_subtags.html#grc
    --     Ref. issues CLDR-8059, CLDR-11570 in the Unicode Jira
    res.script = "Grek"
    res.region = "GR"
    res.canonical = "grc"
    res.tag = "grc-Grek-GR"
  end

  -- SILE and (especially) fluent-lua peform a check to determine the appropriate locale:
  --    cldr.locales[locale] and locale or 'und'"
  -- Problem: the cldr.locales table only contains a subset of exact matches
  -- E.g. sr-Cyrl or sr-Latn are not directly present in CLDR.locales...
  -- Some regional variations may not be present in either, while legitimate.
  -- HACK: We ensure our canonical tag is present.
  if res.canonical and not cldr.locales[res.canonical] then
    cldr.locales[res.canonical] = true
    SU.debug("bcp47", "Added missing canonical locale to CLDR.locales:", res.canonical)
  end

  SU.debug("bcp47", "Parsed BCP 47 tag", tostring(input), "=", tostring(res.canonical))
  res.variants = pl.Set(res.variant and pl.stringx.split(res.variant:lower(), "_") or {})
  return res
end)

return {
  parse = parse
}
