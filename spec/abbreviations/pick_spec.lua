local helpers = require 'spec.helpers'

local abbreviations = require 'lean.abbreviations'

---Run the picker, choosing the entry for the given abbreviation.
---
---fzf-lua is not present when testing, so this goes via `vim.ui.select`.
---@param abbreviation string? the abbreviation to choose, or nil to cancel
---@return string[] entries everything which was offered
local function pick(abbreviation)
  local offered
  local select = vim.ui.select
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.ui.select = function(entries, _, on_choice)
    offered = entries
    on_choice(vim.iter(entries):find(function(entry)
      return abbreviation ~= nil and vim.endswith(entry, '\t' .. abbreviation)
    end))
  end
  local ok, err = pcall(abbreviations.pick)
  vim.ui.select = select
  assert(ok, err)
  return offered
end

describe('abbreviation picker', function()
  it(
    'offers each expansion alongside its abbreviation',
    helpers.clean_buffer(function()
      local offered = pick()
      assert.is_true(vim.list_contains(offered, '→\t\\to'))
      assert.is_true(vim.list_contains(offered, 'α\t\\alpha'))
    end)
  )

  it(
    'does not show $CURSOR placeholders',
    helpers.clean_buffer(function()
      assert.is_true(vim.list_contains(pick(), '⟨⟩\t\\<>'))
    end)
  )

  it(
    'offers extra configured abbreviations',
    helpers.clean_buffer(function()
      local previous = vim.g.lean_config
      vim.g.lean_config =
        vim.tbl_deep_extend('force', previous, { abbreviations = { extra = { zzz = '☃' } } })
      local offered = pick()
      vim.g.lean_config = previous

      assert.is_true(vim.list_contains(offered, '☃\t\\zzz'))
    end)
  )

  it(
    'inserts the chosen expansion after the cursor',
    helpers.clean_buffer('example : p q', function()
      vim.api.nvim_win_set_cursor(0, { 1, 10 })
      pick [[\to]]
      assert.contents.are 'example : p→ q'
      assert.are.same({ 1, 11 }, vim.api.nvim_win_get_cursor(0))
    end)
  )

  it(
    'inserts after a multibyte character under the cursor',
    helpers.clean_buffer('α β', function()
      vim.api.nvim_win_set_cursor(0, { 1, 0 })
      pick [[\to]]
      assert.contents.are 'α→ β'
    end)
  )

  it(
    'inserts into an empty line',
    helpers.clean_buffer(function()
      pick [[\to]]
      assert.contents.are '→'
    end)
  )

  it(
    'changes nothing when cancelled',
    helpers.clean_buffer('example : p q', function()
      pick()
      assert.contents.are 'example : p q'
    end)
  )

  it(
    'is available as a command',
    helpers.clean_buffer(function()
      assert.is.equal(2, vim.fn.exists ':LeanAbbreviationsPick')
    end)
  )
end)
