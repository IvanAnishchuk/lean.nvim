local helpers = require 'spec.helpers'

-- blink.cmp itself is not needed to exercise the source, other than for
-- the item kind it stamps on each item.
package.loaded['blink.cmp.types'] = package.loaded['blink.cmp.types']
  or { CompletionItemKind = { Text = 1 } }

local source = require('lean.blink').new()

---Ask the source for completions with the cursor at the end of a line.
---@param line string
---@return table[] items sorted the way the menu would sort them
local function complete(line)
  local response
  source:get_completions({ line = line, cursor = { 1, #line } }, function(result)
    response = result
  end)
  table.sort(response.items, function(a, b)
    return a.sortText < b.sortText
  end)
  return response.items
end

describe('blink.cmp abbreviation source', function()
  it('offers nothing when no abbreviation is being typed', function()
    assert.is.empty(complete 'theorem foo')
  end)

  it('offers nothing once the abbreviation has been left behind', function()
    assert.is.empty(complete [[\al foo]])
  end)

  it('offers the abbreviations matching what has been typed', function()
    local items = complete [[example : \al]]
    assert.is_true(#items > 1)
    for _, item in ipairs(items) do
      assert.is.equal([[\al]], item.label:sub(1, 3))
    end
  end)

  it('puts the shortest match first, alongside its expansion', function()
    local first = complete([[\al]])[1]
    assert.is.equal([[\all]], first.label)
    assert.is.equal('∀', first.labelDetails.description)
    assert.is.equal('∀', first.textEdit.newText)
  end)

  it('replaces from the leader up to the cursor', function()
    local first = complete([[example : \al]])[1]
    assert.are.same({
      start = { line = 0, character = 10 },
      ['end'] = { line = 0, character = 13 },
    }, first.textEdit.range)
  end)

  it('matches abbreviations made of punctuation', function()
    local labels = vim
      .iter(complete [[\-]])
      :map(function(item)
        return item.label
      end)
      :totable()
    assert.is_true(vim.list_contains(labels, [[\->]]))
  end)

  it('uses only the last leader on the line', function()
    assert.is.equal([[\all]], complete([[\to \al]])[1].label)
  end)

  it('places the cursor via a snippet for abbreviations with $CURSOR', function()
    local item = vim.iter(complete [[\<>]]):find(function(each)
      return each.label == [[\<>]]
    end)
    assert.is.equal('⟨$0⟩', item.textEdit.newText)
    assert.is.equal(vim.lsp.protocol.InsertTextFormat.Snippet, item.insertTextFormat)
    assert.is.equal('⟨⟩', item.labelDetails.description)
  end)

  it('includes extra configured abbreviations', function()
    local previous = vim.g.lean_config
    vim.g.lean_config =
      vim.tbl_deep_extend('force', previous, { abbreviations = { extra = { zzz = '☃' } } })
    local items = complete [[\zzz]]
    vim.g.lean_config = previous

    assert.is.equal(1, #items)
    assert.is.equal('☃', items[1].textEdit.newText)
  end)

  it('triggers on the leader and on punctuation used in abbreviations', function()
    local characters = source:get_trigger_characters()
    assert.is_true(vim.list_contains(characters, [[\]]))
    assert.is_true(vim.list_contains(characters, '>'))
    assert.is_false(vim.list_contains(characters, 'a'))
  end)

  it(
    'is enabled in Lean buffers',
    helpers.clean_buffer(function()
      assert.is_true(source:enabled())
    end)
  )

  it('is not enabled elsewhere', function()
    vim.cmd.new()
    assert.is_false(source:enabled())
    vim.cmd.bwipeout { bang = true }
  end)

  it(
    'stops tracking the abbreviation once an item has been inserted',
    helpers.clean_buffer(function()
      local abbreviations = require 'lean.abbreviations'
      local tracking, inserted, done

      -- stand in for blink.cmp accepting an item part way through
      vim.keymap.set('i', '<F5>', function()
        tracking = abbreviations.abbr_mark ~= nil
        source:execute({}, {}, function()
          done = true
        end, function()
          inserted = true
        end)
      end, { buffer = 0 })

      helpers.insert [[\al<F5>]]

      assert.is_true(tracking)
      assert.is_true(inserted)
      assert.is_true(done)
      assert.is_nil(abbreviations.abbr_mark)
      -- so leaving insert mode had nothing left to convert
      assert.contents.are [[\al]]

      vim.keymap.del('i', '<F5>', { buffer = 0 })
    end)
  )

  it(
    'converts on <Tab> when no menu is showing',
    helpers.clean_buffer(function()
      helpers.insert [[\e<Tab>]]
      assert.contents.are [[ε]]
    end)
  )
end)
