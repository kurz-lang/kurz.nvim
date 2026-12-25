-- What the plugin knows about a program without running it: the names in it, and what fits at a place. It does the same
-- as suggest.js in the VS Code extension. The words of the language are in words.json, which is made there as well.
local M = {}

local here = debug.getinfo(1, "S").source:sub(2)
local file = assert(io.open(vim.fs.joinpath(vim.fs.dirname(here), "words.json"), "rb"))
M.words = vim.json.decode(file:read("*a"))
file:close()

local W = "[%w_\128-\255]"
local NAME = "[%a_\128-\255]" .. W .. "*"
local is_keyword = {}
for _, word in ipairs(M.words) do
  if word.kind == "keyword" then is_keyword[word.name] = true end
end

-- A line with text and comments blanked out, but not the code inside "{...}". long: whether it starts inside """text""".
-- Gives back the code, whether its end is inside "text" or a "comment", and whether the next line is inside """text""".
function M.code_of(line, long)
  local stack = long and { '"""' } or {}
  local code, i = {}, 1
  while i <= #line do
    local top, letter = stack[#stack], line:sub(i, i)
    if top == '"' or top == '"""' then
      if letter == "\\" then
        code[#code + 1] = i < #line and "  " or " "
        i = i + 1
      elseif line:sub(i, i + #top - 1) == top then
        stack[#stack] = nil
        code[#code + 1] = '"' .. (" "):rep(#top - 1)
        i = i + #top - 1
      else
        if letter == "{" then stack[#stack + 1] = "{" end
        code[#code + 1] = " "
      end
    elseif letter == '"' then
      local mark = line:sub(i, i + 2) == '"""' and '"""' or '"'
      stack[#stack + 1] = mark
      code[#code + 1] = '"' .. (" "):rep(#mark - 1)
      i = i + #mark - 1
    elseif letter == "#" then
      return table.concat(code), "comment", stack[1] == '"""'
    else
      if letter == "{" then stack[#stack + 1] = "(" end
      if letter == "}" then stack[#stack] = nil end
      code[#code + 1] = letter == "}" and top == "{" and " " or letter
    end
    i = i + 1
  end
  local top = stack[#stack]
  return table.concat(code), (top == '"' or top == '"""') and "text" or "", stack[1] == '"""'
end

local function input_names(inputs)
  local names = {}
  for _, part in ipairs(vim.split(inputs, ",", { plain = true })) do names[#names + 1] = part:match("^%s*(" .. NAME .. ")") end
  return names
end

-- The models, functions and variables of a program. Lines and columns count from 0.
function M.scan(lines)
  local found, seen = {}, {}
  local long, model, inner = false, "", 0
  for number, whole in ipairs(lines) do
    local code, _
    code, _, long = M.code_of(whole, long)
    local form = vim.trim(whole)
    local function add(name, kind, column, owner)
      local key = kind .. " " .. (owner or "") .. " " .. (name or "")
      if not name or name == "_" or seen[key] then return end
      seen[key] = true
      found[#found + 1] = { name = name, kind = kind, line = number - 1, column = math.max((column or 1) - 1, 0), form = form, model = owner or "" }
    end
    local function at(name, from) return (code:find(name, from or 1, true)) end
    local function add_all(part, kind, from, owner)
      for name in part:gmatch(NAME) do add(name, kind, at(name, from), owner) end
    end
    local function scan_line()
      local indent = #code:match("^%s*")
      if indent == 0 then model = "" end
      local name, rest = code:match("^model (" .. NAME .. ")%s*(.*)$")
      if name then
        model, inner = name, 0
        add(name, "model", 7)
        local fields = rest:match("^%b()")
        if fields then
          for _, field in ipairs(input_names(fields:sub(2, -2))) do add(field, "field", at(field, 7 + #name), name) end
        else
          for case in rest:gmatch(NAME) do
            if case:match("^%u") then add(case, "case", at(case, 7 + #name), name) end
          end
        end
        return
      end
      if inner == 0 then inner = indent end
      local direct = model ~= "" and indent == inner
      local inputs
      name, inputs, rest = code:match("^%s*(" .. NAME .. ")(%b())%s*(.*)$")
      if name and (rest:match("^=$") or rest:match("^=[^=>]") or rest:match("^:%s*[^=]+=$") or rest:match("^:%s*[^=]+=[^=>]")) then
        add(name, direct and "method" or "function", indent + 1, direct and model or "")
        for _, input in ipairs(input_names(inputs:sub(2, -2))) do add(input, "variable", at(input, indent + 1 + #name)) end
        return
      end
      if direct then
        name, rest = code:match("^%s*(" .. NAME .. ")(.*)$")
        if name then
          rest = vim.trim((rest:gsub("^%b()", "")))
          if rest == "" or rest:match("^:") or rest:match("^=[^=]") then
            add(name, name:match("^%u") and "case" or "field", indent + 1, model)
            return
          end
        end
      end
      -- names := ..., NAME :: ..., name: type = ...
      local left, mark = code:gsub("^(%s*)keep ", "%1     "):match("^%s*([%w_\128-\255%s,]-)%s*(::?=?)")
      if left and left:match("^" .. NAME) then
        local first = left:match("^" .. NAME)
        if mark == ":=" then add_all(left, "variable")
        elseif mark == "::" then add_all(left, "constant")
        elseif mark == ":" and left == first and not is_keyword[first] and (code:match("^%s*" .. NAME .. "%s*:[^=:]+=") or code:match("^%s*" .. NAME .. "%s*:[^=:]+:[ =]")) then add(first, "variable", indent + 1) end
      end
      name = code:match("^%s*type (" .. NAME .. ")%s*=")
      if name then add(name, "model", at(name, 6)) end
      for from, loop in (" " .. code):gmatch("%f[%w_]for%s+()([%w_\128-\255%s,()%[%]]-)%s+in%f[^%w_]") do add_all(loop, "variable", from - 1) end
      local start
      start, name = code:match("%f[%w_]catch ()(" .. NAME .. ")%s*:")
      if name then add(name, "variable", start) end
    end
    if vim.trim(code) ~= "" then scan_line() end
  end
  return found
end

local CALLS = {
  now = "time", today = "time", parse_time = "time", Time = "time", screen = "area", read = "text", ask = "text", text = "text",
  table = "table", Controls = "controls", fetch = "response", send = "response", Response = "response", TextField = "field",
  TextBox = "field", ScrollView = "field", TreeView = "tree", read_csv = "list", arguments = "list",
}
local METHODS = {
  trim = "text", lower = "text", upper = "text", title = "text", replace = "text", replace_all = "text", join = "text",
  split = "list", lines = "list", words = "list", characters = "list", keys = "list", values = "list", map = "list",
  where = "list", sort = "list", unique = "list", find_all = "list", add_days = "time", add_hours = "time", add_minutes = "time",
  add_seconds = "time", add_months = "time", add_years = "time", convert = "time", drawing = "drawing",
}
local TYPES = { Time = "time", Area = "area", Request = "request", text = "text" }

local function is_model(names, name)
  for _, word in ipairs(names) do
    if word.kind == "model" and word.name == name then return true end
  end
  return false
end

-- What the thing before a dot probably is: text, list, map, time, a model of the program, or "" if that is not clear
local function kind_of(before, lines, last, names, depth)
  local code = vim.trim(before)
  if code:match('"$') then return "text" end
  if code:match("^%b[]$") or code:match("[^%w_%])\"]%b[]$") then return "list" end
  local call = (" " .. code):match("[^%.%w_](" .. NAME .. ")%b()$")
  if call then return is_model(names, call) and call or CALLS[call] or "" end
  local method = code:match("%.(" .. NAME .. ")%b()$") or code:match("%.(" .. NAME .. ")$")
  if method then return METHODS[method] or "" end
  local name = (" " .. code):match("[^%.%w_\128-\255](" .. NAME .. ")$")
  if not name or depth > 3 then return "" end
  if name == "request" then return "request" end
  for i = last, 1, -1 do
    local line = " " .. lines[i]
    local kind = line:match("[(,]%s*" .. name .. ":%s*([%w_%[{][^,)=]*)")
    local value
    if not kind then
      kind = line:match("[^%.%w_\128-\255]" .. name .. "%s*:%s*([^=:%s][^=:]-)%s*:?=")
      value = line:match("[^%.%w_\128-\255]" .. name .. "%s*:?=%s*([^=%s>].*)$")
    end
    if kind then
      kind = vim.trim((kind:gsub(" or nothing%s*$", "")))
      if kind:match("^%[") then return "list" end
      if kind:match("^{") then return "map" end
      return TYPES[kind] or is_model(names, kind) and kind or ""
    end
    if value then
      value = vim.trim(value)
      if value:match("^%[") and not value:match("^%b[]%s*[%.%[]") then return "list" end
      if value:match("^{") and not value:match("^%b{}%s*[%.%[]") then return "map" end
      return kind_of(value, lines, i - 1, names, depth + 1)
    end
  end
  return ""
end

local function plain_words(names)
  local all, own = {}, {}
  for _, word in ipairs(names) do
    if word.model == "" or word.kind == "case" then
      all[#all + 1] = word
      own[word.name] = true
    end
  end
  for _, word in ipairs(M.words) do
    if word.of == "" and not own[word.name] then all[#all + 1] = word end
  end
  return all
end

local function where(list, fits) return vim.tbl_filter(fits, list) end

-- The suggestions at a place: a list of { name, kind, form, about }. line and column count from 0, in bytes.
function M.suggestions(lines, line, column, names)
  names = names or M.scan(lines)
  local long, codes = false, {}
  for i = 1, line do
    local code, _
    code, _, long = M.code_of(lines[i], long)
    codes[i] = lines[i]:sub(1, #code:gsub("%s+$", ""))
  end
  local code, inside = M.code_of((lines[line + 1] or ""):sub(1, column), long)
  if inside ~= "" then return {} end
  local before = code:gsub(W .. "*$", "")
  if before:match("%d%.$") and not before:match("[%a_]%w*%.$") then return {} end
  if before:match("%.%.<?%s*$") then return plain_words(names) end
  if before:match("%.$") then
    local kind = kind_of(before:sub(1, -2), codes, line, names, 0)
    if kind ~= "" then
      local known = where(M.words, function(x) return x.of == kind end)
      if #known > 0 then return known end
      local own = where(names, function(x) return x.model == kind and (x.kind == "field" or x.kind == "method") end)
      if #own > 0 then
        return vim.list_extend(own, where(M.words, function(x) return x.name == "copy" and x.of == "list" end))
      end
    end
    local all, seen = {}, {}
    local function add(word)
      if not seen[word.name] then
        seen[word.name] = true
        all[#all + 1] = word
      end
    end
    for _, word in ipairs(names) do
      if word.model ~= "" and word.kind ~= "case" then add(word) end
    end
    for _, word in ipairs(M.words) do
      if word.of ~= "" then add(word) end
    end
    return all
  end
  if before:match("[(,]%s*[%w_]+%s*:%s*%[?$") or before:match("^%s+[%w_]+%s*:%s*%[?$") and not is_keyword[vim.trim(before):match("^[%w_]+")] then
    local types = where(M.words, function(x) return x.kind == "type" or x.name == "Time" end)
    return vim.list_extend(types, where(names, function(x) return x.kind == "model" end))
  end
  -- a name that is just being made up needs no suggestions
  local word = before:match("^%s*(%l+)%s+$")
  if word == "model" or word == "type" or word == "for" or word == "catch" then return {} end
  return plain_words(names)
end

-- What the word at a place means: its name, where it starts, and the entries that fit
function M.meanings(lines, line, column)
  local text = lines[line + 1] or ""
  local start = column - #text:sub(1, column):match(W .. "*$")
  local name = text:sub(start + 1):match("^" .. W .. "*")
  if name == "" then return name, start, {} end
  return name, start, where(M.suggestions(lines, line, start), function(x) return x.name == name end)
end

-- The mistakes that the compiler wrote
function M.mistakes(output)
  local found = {}
  for line in output:gmatch("[^\r\n]+") do
    local name, number, message = line:match("^(.-%.kurz), line (%d+): (.*)$")
    if name then found[#found + 1] = { file = name, line = tonumber(number) - 1, message = vim.trim(message) } end
  end
  return found
end

return M
