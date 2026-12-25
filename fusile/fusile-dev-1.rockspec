rockspec_format = "3.0"
package = "fusile"
version = "dev-1"

source = {
  url = "git+https://github.com/Omikhleia/resille.git",
}

description = {
  summary = "Additional SILE packages for Resille",
  homepage = "https://github.com/Omikhleia/resille",
  license = "GPL-3.0",
}

build = {
  type = "builtin",
  modules = {
    ["sile.packages.svgx.init"] = "fusile/packages/svgx/init.lua",
    ["sile.core.utilities.bcp47"] = "fusile/core/utilities/bcp47.lua",
  },
}
