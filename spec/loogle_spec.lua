local helpers = require 'spec.helpers'

local loogle = require 'lean.loogle'

local ADD_COMM = {
  name = 'Nat.add_comm',
  module = 'Init.Data.Nat.Basic',
  type = ' (n m : ℕ) :\n  n + m = m + n',
  doc = vim.NIL,
}
local MUL_COMM = {
  name = 'Nat.mul_comm',
  module = 'Init.Data.Nat.Basic',
  type = ' (n m : ℕ) : n * m = m * n',
  doc = 'Multiplication commutes.',
}

---Run something with Loogle itself, and the UI, replaced by stand-ins.
---
---fzf-lua is not present when testing, so results go via `vim.ui.select`.
---@param stubs { search: function, select?: function, input?: function }
---@param callback fun(seen: table) called with a record of what was shown
local function with_stubs(stubs, callback)
  local seen = { queries = {}, selects = {}, notifications = {} }
  local originals = {
    search = loogle.search,
    select = vim.ui.select,
    input = vim.ui.input,
    notify = vim.notify,
  }

  loogle.search = function(query)
    table.insert(seen.queries, query)
    return stubs.search(query)
  end
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.ui.select = function(items, opts, on_choice)
    local shown = vim
      .iter(items)
      :map(opts.format_item or function(item)
        return item
      end)
      :totable()
    table.insert(seen.selects, { prompt = opts.prompt, shown = shown })
    on_choice(stubs.select and stubs.select(items, #seen.selects))
  end
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.ui.input = function(_, on_confirm)
    on_confirm(stubs.input and stubs.input())
  end
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.notify = function(message, level)
    table.insert(seen.notifications, { message = message, level = level })
  end

  local ok, err = pcall(callback, seen)

  loogle.search = originals.search
  vim.ui.select = originals.select
  vim.ui.input = originals.input
  vim.notify = originals.notify
  assert(ok, err)
end

describe('loogle', function()
  describe('template', function()
    it('makes a small Lean file out of a result', function()
      assert.are.same({
        'import Init.Data.Nat.Basic',
        '',
        'Nat.add_comm (n m : ℕ) :',
        '  n + m = m + n',
      }, loogle.template(ADD_COMM))
    end)
  end)

  describe('pick', function()
    it(
      'inserts the name of the chosen result',
      helpers.clean_buffer('example := ', function()
        vim.cmd.normal { '$', bang = true }
        with_stubs({
          search = function()
            return { ADD_COMM, MUL_COMM }
          end,
          select = function(items)
            return items[2]
          end,
        }, function(seen)
          loogle.pick 'Nat, _ * _'
          assert.are.same({ 'Nat, _ * _' }, seen.queries)
          assert.are.same({
            'Nat.add_comm (n m : ℕ) : n + m = m + n',
            'Nat.mul_comm (n m : ℕ) : n * m = m * n',
          }, seen.selects[1].shown)
        end)
        assert.contents.are 'example := Nat.mul_comm'
      end)
    )

    it(
      'changes nothing when cancelled',
      helpers.clean_buffer('example := ', function()
        with_stubs({
          search = function()
            return { ADD_COMM }
          end,
        }, function()
          loogle.pick 'Nat'
        end)
        assert.contents.are 'example := '
      end)
    )

    it(
      'asks for a query when given none',
      helpers.clean_buffer(function()
        with_stubs({
          search = function()
            return { ADD_COMM }
          end,
          input = function()
            return 'Nat.add_comm'
          end,
          select = function(items)
            return items[1]
          end,
        }, function(seen)
          loogle.pick()
          assert.are.same({ 'Nat.add_comm' }, seen.queries)
        end)
        assert.contents.are 'Nat.add_comm'
      end)
    )

    it(
      'does not search when no query is entered',
      helpers.clean_buffer(function()
        with_stubs({
          search = function()
            error 'should not have searched'
          end,
        }, function(seen)
          loogle.pick ''
          assert.is.empty(seen.queries)
        end)
      end)
    )

    it(
      'offers the suggestions Loogle makes for a query it rejects',
      helpers.clean_buffer(function()
        with_stubs({
          search = function(query)
            if query == 'Nat.add_com' then
              return nil, "unknown identifier 'Nat.add_com'", { '"Nat.add_com"' }
            end
            return { ADD_COMM }
          end,
          select = function(items)
            return items[1]
          end,
        }, function(seen)
          loogle.pick 'Nat.add_com'
          assert.are.same({ 'Nat.add_com', '"Nat.add_com"' }, seen.queries)
          assert.are.same({ '"Nat.add_com"' }, seen.selects[1].shown)
        end)
        assert.contents.are 'Nat.add_comm'
      end)
    )

    it(
      'reports an error which comes with no suggestions',
      helpers.clean_buffer(function()
        with_stubs({
          search = function()
            return nil, 'Cannot search: No constants or name fragments in search pattern.'
          end,
        }, function(seen)
          loogle.pick '_'
          assert.is.empty(seen.selects)
          assert.is.equal(vim.log.levels.ERROR, seen.notifications[1].level)
        end)
        assert.contents.are ''
      end)
    )

    it(
      'reports a failure to reach Loogle',
      helpers.clean_buffer(function()
        with_stubs({
          search = function()
            error 'Loogle returned status code: 503'
          end,
        }, function(seen)
          loogle.pick 'Nat'
          assert.is.truthy(seen.notifications[1].message:find('503', 1, true))
          assert.is.equal(vim.log.levels.ERROR, seen.notifications[1].level)
        end)
      end)
    )

    it(
      'says so when there are no results',
      helpers.clean_buffer(function()
        with_stubs({
          search = function()
            return {}
          end,
        }, function(seen)
          loogle.pick 'Nat'
          assert.is.empty(seen.selects)
          assert.is.equal('No Loogle results.', seen.notifications[1].message)
        end)
      end)
    )

    it(
      'is available as a command which takes a query',
      helpers.clean_buffer(function()
        with_stubs({
          search = function()
            return { ADD_COMM }
          end,
          select = function(items)
            return items[1]
          end,
        }, function(seen)
          vim.cmd.LeanLoogle 'Nat, _ + _'
          assert.are.same({ 'Nat, _ + _' }, seen.queries)
        end)
        assert.contents.are 'Nat.add_comm'
      end)
    )
  end)
end)
