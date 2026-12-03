local wezterm = require("wezterm")
local config = wezterm.config_builder()

config.font = wezterm.font("JetBrains Mono NL")

config.default_prog = { "nu" }

return config
