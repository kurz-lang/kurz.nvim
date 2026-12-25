-- How far a line belongs to the right
local suggest = require("kurz.suggest")
local M = {}

-- How many brackets a line opens (or, below zero, closes)
local function opened(code)
  local _, open = code:gsub("[%(%[{]", "")
  local _, close = code:gsub("[%)%]}]", "")
  return open - close
end

function M.of(number)
  local line = vim.fn.getline(number)
  local above = vim.fn.prevnonblank(number - 1)
  if above == 0 then return 0 end
  local size = vim.fn.shiftwidth()
  local code = vim.trim(suggest.code_of(vim.fn.getline(above)))
  local indent = vim.fn.indent(above)
  local typed = vim.trim(line)
  if typed:match("^else[%s:]") or typed:match("^elif%s") or typed:match("^catch[%s:]") then
    -- lines up with the nearest choice or try that is still open
    local wanted = typed:match("^catch") and { "try" } or { "if", "elif" }
    local most = math.huge
    for i = above, 1, -1 do
      local text = vim.fn.getline(i)
      if vim.trim(text) ~= "" and vim.fn.indent(i) < most then
        most = vim.fn.indent(i)
        for _, word in ipairs(wanted) do
          if vim.trim(text):match("^" .. word .. "[%s:]") then return most end
        end
      end
    end
    return vim.fn.indent(number)
  end
  if typed:match("^[%)%]}]") then
    -- lines up with the line that opened the bracket
    local depth = 0
    for i = above, 1, -1 do
      depth = depth + opened(suggest.code_of(vim.fn.getline(i)))
      if depth > 0 then return vim.fn.indent(i) end
    end
  end
  if opened(code) > 0 then return indent + size end
  if opened(code) < 0 then
    -- back to where the bracket was opened
    local depth = opened(code)
    for i = above - 1, 1, -1 do
      depth = depth + opened(suggest.code_of(vim.fn.getline(i)))
      if depth >= 0 then return vim.fn.indent(i) end
    end
  end
  if code:match(":$") or code:match("=>$") or code:match("[%s%w%)]=$") then return indent + size end
  if code:match("^return%f[%W]") or code == "break" or code == "continue" or code:match("^fail%(") then return math.max(indent - size, 0) end
  return indent
end

return M
