-- A language server that runs inside Neovim, so that suggestions, explanations and mistakes work the way they do for
-- other languages, also with completion plugins.
local suggest = require("kurz.suggest")
local M = {}

local KINDS = { keyword = 14, ["function"] = 3, method = 2, field = 5, model = 7, case = 20, constant = 21, variable = 6, type = 25 }
local SYMBOLS = { ["function"] = 12, method = 6, field = 8, model = 5, case = 22, constant = 14 }

local function lines_of(uri) return vim.api.nvim_buf_get_lines(vim.uri_to_bufnr(uri), 0, -1, false) end

local function range(line, from, to) return { start = { line = line, character = from }, ["end"] = { line = line, character = to } } end

local function place(word) return range(word.line, word.column, word.column + #word.name) end

local function explained(word) return ("```kurz\n%s\n```\n%s"):format(word.form, word.about or "") end

local requests = {}

requests["textDocument/completion"] = function(given)
  local items = {}
  for _, word in ipairs(suggest.suggestions(lines_of(given.textDocument.uri), given.position.line, given.position.character)) do
    items[#items + 1] = {
      label = word.name,
      kind = KINDS[word.kind],
      detail = word.form,
      documentation = word.about and { kind = "plaintext", value = word.about } or nil,
      -- the names of this program first, then the words of the language
      sortText = (word.about == nil and "0" or word.kind == "keyword" and "2" or "1") .. word.name,
    }
  end
  return { isIncomplete = false, items = items }
end

requests["textDocument/hover"] = function(given)
  local name, start, found = suggest.meanings(lines_of(given.textDocument.uri), given.position.line, given.position.character)
  if #found == 0 then return vim.NIL end
  local texts = vim.tbl_map(explained, vim.list_slice(found, 1, 3))
  return { contents = { kind = "markdown", value = table.concat(texts, "\n\n") }, range = range(given.position.line, start, start + #name) }
end

requests["textDocument/definition"] = function(given)
  local lines = lines_of(given.textDocument.uri)
  local name, _, found = suggest.meanings(lines, given.position.line, given.position.character)
  local own = vim.tbl_filter(function(x) return x.line ~= nil end, found)
  if #own == 0 then own = vim.tbl_filter(function(x) return x.name == name end, suggest.scan(lines)) end
  return vim.tbl_map(function(x) return { uri = given.textDocument.uri, range = place(x) } end, own)
end

requests["textDocument/documentSymbol"] = function(given)
  local top, models = {}, {}
  for _, word in ipairs(suggest.scan(lines_of(given.textDocument.uri))) do
    if SYMBOLS[word.kind] then
      local made = { name = word.name, kind = SYMBOLS[word.kind], range = place(word), selectionRange = place(word) }
      if word.kind == "model" then models[word.name] = made end
      local owner = models[word.model]
      if owner then
        owner.children = owner.children or {}
        table.insert(owner.children, made)
        if made.range["end"].line > owner.range["end"].line then owner.range["end"] = made.range["end"] end
      else
        top[#top + 1] = made
      end
    end
  end
  return top
end

local function initialize(letters)
  local triggers = { "." }
  if letters then
    for letter in ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"):gmatch(".") do triggers[#triggers + 1] = letter end
  end
  return {
    serverInfo = { name = "kurz" },
    capabilities = {
      positionEncoding = "utf-8",
      textDocumentSync = { openClose = true, change = 1, save = true },
      completionProvider = { triggerCharacters = triggers },
      hoverProvider = true,
      definitionProvider = true,
      documentSymbolProvider = true,
      documentFormattingProvider = true,
    },
  }
end

-- Compiles a program without running it, and shows its mistake at its line
local running, shown = {}, {}

local function check(uri, dispatchers)
  local function publish(where, problems)
    dispatchers.notification("textDocument/publishDiagnostics", { uri = where, diagnostics = problems })
  end
  local path = vim.uri_to_fname(uri)
  if running[uri] then running[uri]:kill(9) end
  running[uri] = nil
  local compiler = require("kurz.install").for_checks(path)
  if not require("kurz").options.check or not compiler or not vim.uv.fs_stat(path) then return end
  local made
  made = vim.system({ compiler, "llvm", path }, { stdout = false, text = true, cwd = vim.fs.dirname(path) }, vim.schedule_wrap(function(done)
    if running[uri] ~= made then return end -- a newer check took its place
    running[uri] = nil
    for _, where in ipairs(shown[uri] or {}) do publish(where, {}) end
    shown[uri] = {}
    for _, mistake in ipairs(suggest.mistakes(done.stderr or "")) do
      -- the mistake can be in another file that this one uses
      local there = vim.fs.joinpath(vim.fs.dirname(path), mistake.file)
      local where = uri
      if mistake.file ~= vim.fs.basename(path) and vim.uv.fs_stat(there) then where = vim.uri_from_fname(there) end
      local text = where == uri and lines_of(uri)[mistake.line + 1] or nil
      local from, to = 0, 1000
      if text then from, to = #text:match("^%s*"), #text end
      shown[uri][#shown[uri] + 1] = where
      publish(where, { { range = range(mistake.line, from, to), severity = 1, source = "kurz", message = mistake.message } })
    end
  end))
  running[uri] = made
end

-- vim.lsp.buf.format(), with kurz format. It works on a copy, so changes that are not saved are formatted too. A program
-- with a mistake in its layout stays as it is.
local function format(uri, callback)
  local compiler = require("kurz.install").for_checks(vim.uri_to_fname(uri))
  if not compiler then return callback(nil, nil) end
  local folder, old = vim.fn.tempname(), lines_of(uri)
  vim.fn.mkdir(folder, "p")
  local copy = vim.fs.joinpath(folder, "program.kurz")
  vim.fn.writefile(old, copy)
  vim.system({ compiler, "format", copy }, { text = true }, vim.schedule_wrap(function(done)
    local new = done.code == 0 and vim.fn.readfile(copy) or old
    vim.fn.delete(folder, "rf")
    if vim.deep_equal(new, old) then return callback(nil, nil) end
    local all = { start = { line = 0, character = 0 }, ["end"] = { line = #old, character = 0 } }
    callback(nil, { { range = all, newText = table.concat(new, "\n") .. "\n" } })
  end))
end

-- What vim.lsp.start takes as its cmd. letters: whether each letter brings suggestions, and not only a dot
function M.new(letters)
  return function(dispatchers)
    local closing, number = false, 0
    local server = {}
    function server.request(method, given, callback)
      number = number + 1
      if method == "textDocument/formatting" then
        format(given.textDocument.uri, callback)
        return true, number
      end
      local result
      if method == "initialize" then result = initialize(letters)
      elseif method == "shutdown" then result = vim.NIL
      elseif requests[method] then result = requests[method](given) end
      if result == nil then callback({ code = -32601, message = "kurz has no " .. method }, nil)
      else callback(nil, result ~= vim.NIL and result or nil) end
      return true, number
    end
    function server.notify(method, given)
      if method == "textDocument/didOpen" or method == "textDocument/didSave" then check(given.textDocument.uri, dispatchers) end
      if method == "exit" and not closing then
        closing = true
        dispatchers.on_exit(0, 0)
      end
      return true
    end
    function server.is_closing() return closing end
    function server.terminate()
      if closing then return end
      closing = true
      dispatchers.on_exit(0, 0)
    end
    return server
  end
end

return M
