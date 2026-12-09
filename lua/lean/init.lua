---@toc lean

---@mod lean.init Introduction

---@brief [[
--- lean.nvim provides first-class Neovim support for the Lean interactive
--- theorem prover, developed by Leonardo de Moura and the Lean FRO.
---
--- To find out more, see https://github.com/Julian/lean.nvim.
---@brief ]]

---@tag lean.nvim

local Buffer = require 'std.nvim.buffer'
local check_output = require('std.subprocess').check_output

--- The minimum Neovim version supported by lean.nvim.
local MIN_SUPPORTED_NVIM = '0.11.5'

---@diagnostic disable-next-line: call-non-callable -- `vim.version` is a callable table
local nvim_version = vim.version()
if vim.version.lt(nvim_version, MIN_SUPPORTED_NVIM) then
  vim.notify(
    ('lean.nvim requires Neovim %s or later (you have %s).'):format(
      MIN_SUPPORTED_NVIM,
      nvim_version
    ),
    vim.log.levels.WARN
  )
end

local lean = {
  MIN_SUPPORTED_NVIM = MIN_SUPPORTED_NVIM,
  ---@type { [1]: string, [2]: string, [3]: table, mode?: string|string[] }[]
  mappings = {
    {
      '<LocalLeader>i',
      'LeanInfoviewToggle',
      { desc = 'Toggle showing the infoview.' },
    },
    {
      '<LocalLeader>p',
      'LeanInfoviewPinTogglePause',
      { desc = 'Toggle pausing infoview pins.' },
    },
    {
      '<LocalLeader>x',
      'LeanInfoviewAddPin',
      { desc = 'Add an infoview pin.' },
    },
    {
      '<LocalLeader>c',
      'LeanInfoviewClearPins',
      { desc = 'Clear all infoview pins.' },
    },
    {
      '<LocalLeader>dx',
      'LeanInfoviewSetDiffPin',
      { desc = 'Set an infoview diff pin.' },
    },
    {
      '<LocalLeader>dc',
      'LeanInfoviewClearDiffPin',
      { desc = 'Clear all infoview diff pins.' },
    },
    {
      '<LocalLeader>dd',
      'LeanInfoviewToggleAutoDiffPin',
      { desc = 'Toggle "auto-diff" mode in the infoview.' },
    },
    {
      '<LocalLeader>dt',
      'LeanInfoviewToggleNoClearAutoDiffPin',
      { desc = 'Toggle "auto-diff" mode and clear any existing pins.' },
    },
    {
      '<LocalLeader>w',
      'LeanInfoviewEnableWidgets',
      { desc = 'Enable infoview widgets.' },
    },
    {
      '<LocalLeader>W',
      'LeanInfoviewDisableWidgets',
      { desc = 'Disable infoview widgets.' },
    },
    {
      '<LocalLeader>v',
      'LeanInfoviewViewOptions',
      { desc = 'Change the infoview view options.' },
    },
    {
      '<LocalLeader><Tab>',
      'LeanGotoInfoview',
      { desc = 'Jump to the current infoview.' },
    },
    {
      '<LocalLeader>s',
      'LeanInfoviewAcceptSuggestion',
      { desc = 'Accept the first infoview suggestion.' },
    },
    {
      '<LocalLeader>\\',
      'LeanAbbreviationsReverseLookup',
      { desc = 'Show how to type the unicode character under the cursor.' },
    },
    {
      '<LocalLeader>a',
      'LeanAbbreviationsPick',
      { desc = 'Search the abbreviations, inserting the chosen one.' },
    },
    {
      '<LocalLeader>l',
      'LeanLoogle',
      { desc = 'Search Loogle, inserting the name of the chosen result.' },
    },
    {
      '<LocalLeader>r',
      'LeanRestartFile',
      { desc = 'Restart the Lean server for the current file.' },
    },
    {
      'K',
      'LeanHover',
      { desc = 'Show interactive hover information.' },
    },
  },
}

local commands = {
  LeanRestartFile = function()
    require('lean.lsp').restart_file()
  end,
  LeanRefreshFileDependencies = function()
    require('lean.lsp').restart_file()
  end,

  LeanGoal = function()
    require('lean.commands').show_goal()
  end,
  LeanTermGoal = function()
    require('lean.commands').show_term_goal()
  end,
  LeanLineDiagnostics = function()
    require('lean.commands').show_line_diagnostics()
  end,

  LeanHover = function()
    local enhanced = require 'lean.config'().lsp.enhanced_handlers
    if enhanced and enhanced.hover then
      require 'lean.hover'()
    else
      vim.lsp.buf.hover()
    end
  end,

  LeanGotoInfoview = function()
    require('lean.infoview').go_to()
  end,
  LeanInfoviewToggle = function()
    require('lean.infoview').toggle()
  end,

  LeanInfoviewViewOptions = function()
    require('lean.infoview').select_view_options()
  end,

  LeanInfoviewPinTogglePause = function()
    require('lean.infoview').pin_toggle_pause()
  end,
  LeanInfoviewAddPin = function()
    require('lean.infoview').add_pin()
  end,
  LeanInfoviewClearPins = function()
    require('lean.infoview').clear_pins()
  end,

  LeanInfoviewSetDiffPin = function()
    require('lean.infoview').set_diff_pin()
  end,
  LeanInfoviewClearDiffPin = function()
    require('lean.infoview').clear_diff_pin()
  end,
  LeanInfoviewToggleAutoDiffPin = function()
    require('lean.infoview').toggle_auto_diff_pin(true)
  end,
  LeanInfoviewToggleNoClearAutoDiffPin = function()
    require('lean.infoview').toggle_auto_diff_pin(false)
  end,

  LeanInfoviewEnableWidgets = function()
    require('lean.infoview').enable_widgets()
  end,
  LeanInfoviewDisableWidgets = function()
    require('lean.infoview').disable_widgets()
  end,
  LeanInfoviewOpenDebug = function()
    require('lean.infoview').open_debug()
  end,

  LeanInfoviewAcceptSuggestion = function()
    require('lean.infoview').accept_suggestion()
  end,

  LeanAbbreviationsReverseLookup = function()
    require('lean.abbreviations').show_reverse_lookup()
  end,
  LeanAbbreviationsPick = function()
    require('lean.abbreviations').pick()
  end,

  LeanSorryFill = function()
    require('lean.sorry').fill()
  end,

  LeanModuleImports = function()
    require('lean.module_hierarchy').show_imports()
  end,
  LeanModuleImportedBy = function()
    require('lean.module_hierarchy').show_imported_by()
  end,

  LeanFetchCache = function()
    require('lean.project').fetch_cache()
  end,
}

---Whether `lean.init` has run, i.e. whether our plugin files have been
---sourced (as they're what is responsible for calling it).
lean.initialized = false

local telescope_initialized = false

---Initialize lean.nvim's session-global state.
---
---Runs automatically via our `plugin/` files, so there's no need to call
---this function manually.
---
---Idempotent, other than retrying integration with optional plugins
---(e.g. telescope.nvim) which may load after we first run.
---@private
function lean.init()
  -- Telescope may not have been loadable the first time we ran, so retry it
  -- on each call until it appears.
  if not telescope_initialized then
    local ok, telescope = pcall(require, 'telescope')
    if ok then
      telescope_initialized = true
      telescope.load_extension 'lean_abbreviations'
      telescope.load_extension 'loogle'
    end
  end

  if lean.initialized then
    return
  end
  lean.initialized = true

  if require 'lean.config'().lsp.enable ~= false then
    vim.lsp.enable 'leanls'
  end

  for name, fn in pairs(commands) do
    vim.api.nvim_create_user_command(name, fn, {})
  end
  vim.api.nvim_create_user_command('LeanLoogle', function(opts)
    require('lean.loogle').pick(opts.args)
  end, { nargs = '*', desc = 'Search Loogle, inserting the name of the chosen result.' })
  vim.api.nvim_create_user_command('LeanBuild', function(opts)
    require('lean.project').build(opts.fargs)
  end, { nargs = '*', desc = 'Build the Lean project (or just the given targets) with Lake.' })
end

---Try to find what version of `lean.nvim` this is.
---
---Assumes your `lean.nvim` comes from a `git` repository.
---@return string|nil version
function lean.plugin_version()
  local this_file = assert(debug.getinfo(1, 'S')).source:sub(2)
  local lean_nvim_root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(this_file)))
  local git = vim.fs.joinpath(lean_nvim_root, '.git')
  local result = vim.system({ 'git', '--git-dir', git, 'describe', '--tags', '--always' }):wait()
  if result.code == 0 then
    return vim.trim(result.stdout or '')
  end
end

---Enable mappings for a given buffer.
---
---Each suggested mapping's RHS is a `<Plug>` name (e.g. `<Plug>(LeanInfoviewToggle)`).
---To prefer different keys, map your own LHS to the same `<Plug>` name.
---@param bufnr? integer the bufnr to enable mappings in, defaulting to 0
function lean.use_suggested_mappings(bufnr)
  local buf = Buffer:from_bufnr(bufnr or 0)
  for _, each in ipairs(lean.mappings) do
    local lhs, cmd, more_opts = unpack(each)
    local mode = each.mode or 'n'
    local plug = ('<Plug>(%s)'):format(cmd)
    buf.keymaps:set(mode, plug, vim.cmd[cmd], { desc = more_opts.desc })
    buf.keymaps:set(mode, lhs, plug, vim.tbl_extend('error', more_opts, { remap = true }))
  end
end

---Return the current Lean search path.
---
---Includes both the Lean core libraries as well as project-specific
---directories.
---@return string[] paths the current Lean search path
function lean.current_search_paths()
  local root = vim.lsp.buf.list_workspace_folders()[1] or vim.fn.getcwd() --[[@as string]]

  local prefix = vim.trim(check_output({ 'lean', '--print-prefix' }, { cwd = root }))

  local paths = { vim.fs.joinpath(prefix, 'src/lean') }
  local result = vim.system({ 'lake', 'env' }, { cwd = root }):wait()
  if result.code == 0 then
    local src_path = (result.stdout or ''):match 'LEAN_SRC_PATH=(.-)\n'
    if src_path then
      vim.list_extend(paths, vim.split(src_path, ':'))
    end
  end

  return vim
    .iter(paths)
    :map(function(path) ---@cast path string
      -- Sigh. `vim.fs.joinpath` does not do the right thing with absolute paths.
      -- "Interestingly", while Python and Rust get this right, JS seems not to.
      -- So languages seem to "argue" here. *Obviously* the JS way is wrong.
      path = path:sub(1, 1) == '/' and path or vim.fs.joinpath(root, path)
      return vim.fs.normalize(path)
    end)
    :totable()
end

return lean
