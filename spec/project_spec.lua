local fixtures = require 'spec.fixtures'
local helpers = require 'spec.helpers'

local project = require 'lean.project'

local ROOT = vim.fs.abspath(fixtures.example._root)

---Wait for a terminal buffer to contain some text, returning all of its text.
---@param terminal integer
---@param text string
---@return string contents
local function wait_for_output(terminal, text)
  local contents = ''
  vim.wait(10000, function()
    contents = table.concat(vim.api.nvim_buf_get_lines(terminal, 0, -1, false), '\n')
    return contents:find(text, 1, true) ~= nil
  end)
  return contents
end

describe('project', function()
  describe('root', function()
    it(
      'finds the root of the project a buffer is in',
      helpers.clean_buffer(function()
        assert.is.equal(ROOT, project.root())
      end)
    )

    it('is nil outside of a project', function()
      vim.cmd.new()
      assert.is_nil(project.root())
      vim.cmd.bwipeout { bang = true }
    end)
  end)

  describe('run', function()
    it(
      'runs a command at the project root, showing its output',
      helpers.clean_buffer(function()
        local window = vim.api.nvim_get_current_win()
        local windows = #vim.api.nvim_tabpage_list_wins(0)

        local terminal = project.run { 'pwd' }

        assert.is.equal('terminal', vim.bo[terminal].buftype)
        assert.is.equal(windows + 1, #vim.api.nvim_tabpage_list_wins(0))
        assert.is.truthy(wait_for_output(terminal, ROOT))
        -- focus stays put
        assert.is.equal(window, vim.api.nvim_get_current_win())

        vim.api.nvim_buf_delete(terminal, { force = true })
      end)
    )

    it('warns rather than runs outside of a project', function()
      vim.cmd.new()
      local windows = #vim.api.nvim_tabpage_list_wins(0)
      local notify, warned = vim.notify, nil
      ---@diagnostic disable-next-line: duplicate-set-field
      vim.notify = function(message, level)
        warned = { message = message, level = level }
      end

      local terminal = project.run { 'pwd' }

      vim.notify = notify
      assert.is_nil(terminal)
      assert.are.same({ message = 'Not in a Lean project.', level = vim.log.levels.WARN }, warned)
      assert.is.equal(windows, #vim.api.nvim_tabpage_list_wins(0))
      vim.cmd.bwipeout { bang = true }
    end)
  end)

  describe('commands', function()
    ---Run something with `project.run` replaced by a recorder.
    local function recording(callback)
      local run, ran = project.run, {}
      project.run = function(command)
        table.insert(ran, command)
      end
      local ok, err = pcall(callback)
      project.run = run
      assert(ok, err)
      return ran
    end

    it(
      'builds the project',
      helpers.clean_buffer(function()
        assert.are.same(
          { { 'lake', 'build' } },
          recording(function()
            vim.cmd.LeanBuild()
          end)
        )
      end)
    )

    it(
      'builds just the targets it is given',
      helpers.clean_buffer(function()
        assert.are.same(
          { { 'lake', 'build', 'Example', 'Example.Foo' } },
          recording(function()
            vim.cmd.LeanBuild { args = { 'Example', 'Example.Foo' } }
          end)
        )
      end)
    )

    it(
      'fetches the Mathlib cache',
      helpers.clean_buffer(function()
        assert.are.same(
          { { 'lake', 'exe', 'cache', 'get' } },
          recording(function()
            vim.cmd.LeanFetchCache()
          end)
        )
      end)
    )
  end)
end)
