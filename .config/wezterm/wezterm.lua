local wezterm = require("wezterm")

local function file_url(path)
  path = path:gsub('\\', '/')
  if not path:match('^/') then
    path = '/' .. path
  end
  path = path:gsub(' ', '%%20')
  return 'file://' .. path
end

local sep = package.config:sub(1, 1)
local plugins_dir = wezterm.config_dir .. sep .. 'plugins'
local wez_tmux = wezterm.plugin.require(file_url(plugins_dir .. sep .. 'wez-tmux'))
local smart_splits_backend_wezterm = wezterm.plugin.require(file_url(plugins_dir .. sep .. 'smart-splits-backend-wezterm'))

local config = wezterm.config_builder()

-- Base settings
config.font = wezterm.font("JetBrains Mono NL")
config.default_prog = { "nu" }
config.leader = { key = "a", mods = "CTRL" }

-- Plugins
wez_tmux.apply_to_config(config)
smart_splits_backend_wezterm.apply_to_config(config, {
  modifiers = {
    resize = 'CTRL|META',
  },
})

-- Overrides
config.keys = config.keys or {}

-- Check against `wsl tmux list-keys -T prefix | detect columns --no-headers --guess | get column3`
local keys = {
  {
    -- Overrides wez-tmux
    key = '!',
    mods = 'LEADER|SHIFT',
    action = wezterm.action_callback(function(_, pane)
      pane:move_to_new_window()
    end),
  },
  {
    key = 'W',
    mods = 'LEADER|SHIFT',
    action = wezterm.action.SpawnCommandInNewWindow {
      domain = { DomainName = 'WSL:Ubuntu' }
    },
  },
}

for _, key in ipairs(keys) do
  table.insert(config.keys, key)
end

return config
