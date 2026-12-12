-- Auto-close least recently used buffers, treating a mini.visits label as pin.
--
-- Inspired by https://github.com/axkirillov/hbac.nvim

local M = {}

local defaults = {
  -- Max number of unpinned file buffers to keep
  threshold = 10,
  -- mini.visits label to be treated as a pin
  pin_label = 'core',
  -- Should a path that was labeled from any cwd count as pinned, or only the
  -- current cwd?
  all_cwds = false,
}

local config = vim.deepcopy(defaults)
local autocmd_created = false

-- `path` must be non-empty: `list_labels('')` returns labels of all paths
local is_pinned = function(path)
  local cwd = config.all_cwds and '' or nil
  return vim.tbl_contains(MiniVisits.list_labels(path, cwd), config.pin_label)
end

M.close_excess = function()
  local unpinned = {}
  for _, info in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
    local is_file = vim.bo[info.bufnr].buftype == '' and info.name ~= ''
    if is_file and not is_pinned(info.name) then table.insert(unpinned, info) end
  end

  local excess = #unpinned - config.threshold
  if excess <= 0 then return end

  table.sort(unpinned, function(a, b) return a.lastused < b.lastused end)
  for _, info in ipairs(unpinned) do
    if excess <= 0 then break end
    local closable = info.changed == 0 and #info.windows == 0
    if closable and pcall(vim.api.nvim_buf_delete, info.bufnr, {}) then excess = excess - 1 end
  end
end

M.setup = function(opts)
  config = vim.tbl_extend('force', defaults, opts or {})

  -- `Config.new_autocmd` uses a shared group that isn't cleared per call
  if autocmd_created then return end
  autocmd_created = true
  local f = function() vim.schedule(M.close_excess) end
  Config.new_autocmd('BufEnter', nil, f, 'Close least recently used unpinned buffers')
end

return M
