---@mod lean.blink blink.cmp integration

---@brief [[
--- A blink.cmp completion source for (unicode) abbreviations.
---
--- Once an abbreviation is begun (by typing the abbreviation leader), the
--- completion menu lists the abbreviations which match what has been typed
--- so far, each alongside the text it expands to. Accepting an item inserts
--- its expansion directly.
---
--- Enable it by adding a provider to your blink.cmp configuration:
---
--- >lua
---     sources = {
---       default = { 'lsp', 'path', 'snippets', 'buffer', 'lean_abbreviations' },
---       providers = {
---         lean_abbreviations = { name = 'Lean', module = 'lean.blink' },
---       },
---     }
--- <
---@brief ]]

local abbreviations = require 'lean.abbreviations'

---@class lean.blink.Source: blink.cmp.Source
local source = {}

local EMPTY = { items = {}, is_incomplete_forward = true, is_incomplete_backward = true }

---The abbreviation configuration.
---@return lean.abbreviations.MergedConfig
local function config()
  return require 'lean.config'().abbreviations
end

---All known abbreviations, including any extra user-configured ones.
---@return { [string]: string } abbreviations
local function all_abbreviations()
  return vim.tbl_extend('force', abbreviations.load(), config().extra or {})
end

---Find an abbreviation in progress immediately before the cursor.
---@param before string the current line, up to the cursor
---@param lead string the abbreviation leader
---@return integer? start the (1-indexed, byte) column of its leader
---@return string? typed what has been typed after the leader
local function in_progress(before, lead)
  local start, from = nil, 1
  while true do
    local found = before:find(lead, from, true)
    if not found then
      break
    end
    start, from = found, found + #lead
  end
  if not start then
    return
  end
  local typed = before:sub(start + #lead)
  if typed:find '%s' then
    return
  end
  return start, typed
end

---Escape text for use within an LSP snippet.
---@param text string
---@return string escaped
local function snippet_escape(text)
  return (text:gsub('[\\$}]', '\\%0'))
end

---@private
function source.new(opts)
  return setmetatable({ opts = opts or {} }, { __index = source })
end

---@private
function source.enabled()
  return vim.bo.filetype == 'lean' and config().enable ~= false
end

---The leader, along with any punctuation which appears within abbreviations
---(e.g. for `\->` or `\<=`), so that the menu follows along as they are typed.
---@private
function source:get_trigger_characters()
  if self.trigger_characters then
    return self.trigger_characters
  end
  local seen = { [config().leader] = true }
  for name in pairs(all_abbreviations()) do
    for char in name:gmatch '[%p]' do
      seen[char] = true
    end
  end
  self.trigger_characters = vim.tbl_keys(seen)
  return self.trigger_characters
end

---What `get_completions` returns: the answer is ready at once, so there is nothing to cancel.
local function NOTHING_TO_CANCEL() end

---@private
function source.get_completions(_, ctx, callback)
  local lead = config().leader
  local row = ctx.cursor[1] --[[@as integer]]
  local col = ctx.cursor[2] --[[@as integer]]
  local start, typed = in_progress(ctx.line:sub(1, col), lead)
  if not start or not typed then
    callback(EMPTY)
    return NOTHING_TO_CANCEL
  end

  local kind = require('blink.cmp.types').CompletionItemKind.Text
  local range = {
    start = { line = row - 1, character = start - 1 },
    ['end'] = { line = row - 1, character = col },
  }

  local items = {}
  for name, expansion in pairs(all_abbreviations()) do
    -- We filter by prefix ourselves: blink.cmp's notion of a keyword leaves
    -- out the punctuation that many abbreviations are made of.
    if vim.startswith(name, typed) then
      local shown = expansion:gsub('%$CURSOR', '')
      local item = {
        label = lead .. name,
        labelDetails = { description = shown },
        detail = shown,
        kind = kind,
        data = { lean_abbreviation = true },
        filterText = name,
        -- shorter names first, so that an exact match leads
        sortText = ('%04d%s'):format(#name, name),
        textEdit = { newText = expansion, range = range },
        insertTextFormat = vim.lsp.protocol.InsertTextFormat.PlainText,
      }
      local before_cursor, after_cursor = expansion:match '^(.-)%$CURSOR(.*)$'
      if before_cursor then
        item.textEdit.newText = snippet_escape(before_cursor)
          .. '$0'
          .. snippet_escape(after_cursor or '')
        item.insertTextFormat = vim.lsp.protocol.InsertTextFormat.Snippet
      end
      items[#items + 1] = item
    end
  end

  callback { items = items, is_incomplete_forward = true, is_incomplete_backward = true }
  return NOTHING_TO_CANCEL
end

---Select the next item if the completion menu is showing abbreviations.
---
---Used for `<Tab>`, which while an abbreviation is being typed is otherwise
---taken by |lean.abbreviations| to mean "convert now".
---@return boolean selected whether the menu was showing abbreviations
function source.select_next()
  local has_blink, blink = pcall(require, 'blink.cmp')
  if not has_blink or not blink.is_menu_visible() then
    return false
  end
  local has_list, list = pcall(require, 'blink.cmp.completion.list')
  if not has_list then
    return false
  end
  local showing = vim.iter(list.items or {}):any(function(item)
    return type(item.data) == 'table' and item.data.lean_abbreviation == true
  end)
  if not showing then
    return false
  end
  blink.select_next()
  return true
end

---The expansion has been inserted already, so there is nothing left for the
---abbreviation machinery itself to convert.
---@private
function source.execute(_, _, _, callback, default_implementation)
  default_implementation()
  abbreviations.cancel()
  callback()
end

return source
