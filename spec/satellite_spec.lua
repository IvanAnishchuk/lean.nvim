local Buffer = require 'std.nvim.buffer'

local progress = require 'lean.progress'

local async = require 'satellite.async'
local handlers = require 'satellite.handlers'

assert.is_true(require 'lean.satellite')

local handler = vim.iter(handlers.handlers):find(function(each)
  return each.name == 'lean.nvim'
end)

---Ask the handler for its marks the way satellite.nvim does, within one of
---its async threads.
---@param bufnr integer
---@param winid integer
---@return Satellite.Mark[] marks
local function update(bufnr, winid)
  local done, ok, result = false, nil, nil
  async.run(function()
    ok, result = pcall(handler.update, bufnr, winid)
    done = true
  end)
  vim.wait(5000, function()
    return done
  end)
  assert.message('the handler never finished').is_true(done)
  assert.message(tostring(result)).is_true(ok)
  return result
end

---Run a test in a window showing a buffer with the given number of lines.
---@param line_count integer
---@param callback fun(buffer: Buffer, winid: integer)
local function with_buffer(line_count, callback)
  return function()
    local buffer = Buffer.create { listed = false, options = { swapfile = false } }
    buffer:set_lines(vim
      .iter(vim.fn.range(1, line_count))
      :map(function(i)
        return ('-- line %d'):format(i)
      end)
      :totable())
    vim.cmd.split()
    local winid = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(winid, buffer.bufnr)

    local ok, err = pcall(callback, buffer, winid)

    progress.proc_infos[buffer:uri()] = nil
    vim.api.nvim_win_close(winid, true)
    buffer:force_delete()
    assert(ok, err)
  end
end

---Pretend Lean is still processing some (0-indexed) lines of a buffer.
local function processing(buffer, first, last)
  progress.proc_infos[buffer:uri()] = {
    {
      range = {
        start = { line = first, character = 0 },
        ['end'] = { line = last, character = 0 },
      },
    },
  }
end

describe('satellite.nvim handler', function()
  it('is registered with satellite.nvim', function()
    assert.is.truthy(handler)
    assert.is_true(handler.config.enable)
  end)

  it(
    'has no marks when nothing is being processed',
    with_buffer(200, function(buffer, winid)
      assert.are.same({}, update(buffer.bufnr, winid))
    end)
  )

  it(
    'marks the part of the file which is being processed',
    with_buffer(200, function(buffer, winid)
      processing(buffer, 100, 199)

      local marks = update(buffer.bufnr, winid)

      assert.is_true(#marks > 0)
      local height = vim.api.nvim_win_get_height(winid)
      for _, mark in ipairs(marks) do
        assert.is.equal('│', mark.symbol)
        assert.is.equal('leanProgressBar', mark.highlight)
        -- the second half of the file is the second half of the bar
        assert.is_true(mark.pos >= math.floor(height / 2) - 1)
        assert.is_true(mark.pos <= height)
      end
    end)
  )

  it(
    'marks the whole bar when the whole file is being processed',
    with_buffer(200, function(buffer, winid)
      processing(buffer, 0, 199)

      local positions = vim
        .iter(update(buffer.bufnr, winid))
        :map(function(mark)
          return mark.pos
        end)
        :totable()

      assert.is.equal(0, positions[1])
      assert.is_true(#positions >= vim.api.nvim_win_get_height(winid) - 1)
    end)
  )

  it('asks satellite.nvim to redraw when Lean reports progress', function()
    local updates = 0
    handler.setup({}, function()
      updates = updates + 1
    end)

    vim.api.nvim_exec_autocmds('User', { pattern = progress.AUTOCMD })

    assert.is.equal(1, updates)
  end)
end)
