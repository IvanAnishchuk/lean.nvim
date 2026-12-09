---@mod lean.loogle Loogle

---@brief [[
--- Support for interacting with the Loogle search engine.
---
--- `:LeanLoogle [query]` (`<LocalLeader>l` with the suggested mappings)
--- searches it, asking for a query if none is given, and inserts the name
--- of the result chosen. Results are listed in fzf-lua if it is present
--- and via |vim.ui.select()| otherwise.
---
--- If telescope.nvim is present there is also `:Telescope loogle`.
---@brief ]]

local loogle = {}

---@class LoogleResult
---@field name string
---@field type string
---@field module string
---@field doc string

---Search Loogle for the given type.
---@param type string The type pattern to look for.
---@return LoogleResult[]|nil results Loogle hits in the JSON API format
---@return string|nil err An error message from Loogle, in which case no results are returned
---@return string[]|nil suggestions Other queries Loogle suggests trying, if it gave an error
function loogle.search(type)
  local url = 'https://loogle.lean-lang.org/json?q=' .. vim.uri_encode(type)
  local result = vim
    .system({
      'curl',
      '-s',
      '-w',
      '%{stderr}%{http_code}',
      '-H',
      'User-Agent: lean+nvim',
      '-H',
      'Accept: application/json',
      url,
    })
    :wait()

  local status = tonumber(result.stderr)
  if status ~= 200 then
    error('Loogle returned status code: ' .. (status or 'unknown'))
  end

  local body = vim.json.decode(result.stdout or '')
  if body.error then
    return nil, body.error, body.suggestions
  end

  return body.hits
end

---Create a minimal Lean file out of the given result.
---@param result LoogleResult the result to template out
---@return string[] lines a list-like table containing a Lean file template
function loogle.template(result)
  local lines = {
    'import ' .. result.module,
    '',
  }
  -- Loogle's types nowadays begin with any binders (" (n m : ℕ) : n + m = …"),
  -- and with a space, so the name goes directly in front of them.
  local separator = result.type:match '^%s' and '' or ' : '
  local with_name = result.name .. separator .. result.type
  vim.list_extend(lines, vim.split(with_name:gsub('\n%s*', '\n  '), '\n'))
  return lines
end

---A one-line signature for a result.
---@param result LoogleResult
---@return string signature
local function signature(result)
  return vim.trim((result.name .. result.type):gsub('%s+', ' '))
end

---What to show as a preview of a result: where it is, its type and its docs.
---@param result LoogleResult
---@return string[] lines
local function preview(result)
  local lines = loogle.template(result)
  if type(result.doc) == 'string' and result.doc ~= '' then
    table.insert(lines, '')
    table.insert(lines, '/--')
    vim.list_extend(lines, vim.split(vim.trim(result.doc), '\n'))
    table.insert(lines, '-/')
  end
  return lines
end

---Let the user choose amongst some results.
---
---Uses fzf-lua if it is present and |vim.ui.select()| otherwise.
---@param query string the query which produced them
---@param results LoogleResult[]
---@param on_choice fun(result: LoogleResult?)
local function choose(query, results, on_choice)
  local has_fzf, fzf = pcall(require, 'fzf-lua')
  if not has_fzf then
    vim.ui.select(results, {
      prompt = ('Loogle: %s'):format(query),
      format_item = signature,
    }, on_choice)
    return
  end

  local SEPARATOR = '\t'
  local entries = vim
    .iter(ipairs(results))
    :map(function(i, result)
      return i .. SEPARATOR .. signature(result)
    end)
    :totable()

  ---@param entry string?
  ---@return LoogleResult?
  local function from_entry(entry)
    local index = entry and tonumber(entry:match '^%d+')
    return index and results[index]
  end

  fzf.fzf_exec(entries, {
    prompt = ('Loogle: %s> '):format(query),
    fzf_opts = { ['--delimiter'] = SEPARATOR, ['--with-nth'] = '2..' },
    preview = function(selected)
      local result = from_entry(selected[1])
      return result and table.concat(preview(result), '\n') or ''
    end,
    actions = {
      default = function(selected)
        on_choice(from_entry(selected and selected[1]))
      end,
    },
  })
end

---Search Loogle, inserting the name of the chosen result at the cursor.
---
---If Loogle does not understand the query but suggests others, they are
---offered instead.
---@param query? string what to search for, which is asked for if omitted
function loogle.pick(query)
  if not query or vim.trim(query) == '' then
    vim.ui.input({ prompt = 'Loogle: ' }, function(input)
      if input and vim.trim(input) ~= '' then
        loogle.pick(input)
      end
    end)
    return
  end

  local ok, results, err, suggestions = pcall(loogle.search, query)
  if not ok then
    vim.notify(tostring(results), vim.log.levels.ERROR, { title = 'Loogle Error' })
    return
  end

  if err then
    if not suggestions or vim.tbl_isempty(suggestions) then
      vim.notify(err, vim.log.levels.ERROR, { title = 'Loogle Error' })
      return
    end
    vim.ui.select(suggestions, { prompt = err .. ' Try instead:' }, function(suggestion)
      if suggestion then
        loogle.pick(suggestion)
      end
    end)
    return
  end

  if not results or vim.tbl_isempty(results) then
    vim.notify('No Loogle results.', vim.log.levels.INFO)
    return
  end

  choose(query, results, function(result)
    if result then
      vim.api.nvim_put({ result.name }, 'c', true, true)
    end
  end)
end

return loogle
