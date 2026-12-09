---@mod lean.project Project commands

---@brief [[
--- Commands which act on the Lean project a buffer belongs to, via Lake.
---
--- `:LeanBuild [targets]` builds the project, or just the given targets.
--- `:LeanFetchCache` downloads Mathlib's prebuilt cache.
---
--- Neither has a default mapping.
---@brief ]]

local project = {}

---Files which mark the root of a Lean project.
local MARKERS = { 'lakefile.toml', 'lakefile.lean', 'lean-toolchain' }

---Find the root of the Lean project a buffer belongs to.
---@param bufnr? integer the buffer, defaulting to the current one
---@return string|nil root the project root, if the buffer is in a project
function project.root(bufnr)
  return vim.fs.root(bufnr or 0, MARKERS)
end

---Run a command at the root of a buffer's project, showing its output.
---
---The output appears in a terminal split along the bottom, which follows
---along as the command runs. Focus stays where it was.
---@param command string[] the command to run
---@param bufnr? integer the buffer whose project to run in, defaulting to the current one
---@return integer|nil terminal the terminal buffer, if the command was started
function project.run(command, bufnr)
  local root = project.root(bufnr)
  if not root then
    vim.notify('Not in a Lean project.', vim.log.levels.WARN)
    return
  end

  local previous = vim.api.nvim_get_current_win()
  vim.cmd 'botright 12new'
  local terminal = vim.api.nvim_get_current_buf()
  vim.bo[terminal].bufhidden = 'wipe'
  vim.fn.jobstart(command, { term = true, cwd = root })
  vim.cmd.normal { 'G', bang = true } -- follow the output
  vim.api.nvim_set_current_win(previous)
  return terminal
end

---Build the project (`lake build`).
---@param targets? string[] the targets to build, defaulting to the project's default ones
---@param bufnr? integer the buffer whose project to build, defaulting to the current one
---@return integer|nil terminal the terminal buffer showing the build
function project.build(targets, bufnr)
  return project.run(vim.list_extend({ 'lake', 'build' }, targets or {}), bufnr)
end

---Download Mathlib's prebuilt cache for the project (`lake exe cache get`).
---
---Only of use in projects which are, or depend on, Mathlib.
---@param bufnr? integer the buffer whose project to fetch for, defaulting to the current one
---@return integer|nil terminal the terminal buffer showing the download
function project.fetch_cache(bufnr)
  return project.run({ 'lake', 'exe', 'cache', 'get' }, bufnr)
end

return project
