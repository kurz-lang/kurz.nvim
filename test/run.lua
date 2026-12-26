-- Tests the plugin: nvim --headless --clean -l test/run.lua (from this folder). With a Kurz folder above it that is set
-- up, or with kurz on the PATH, it also runs and checks programs.
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p"))))
vim.opt.runtimepath:prepend(root)
vim.o.swapfile = false
vim.cmd("runtime! ftdetect/kurz.lua plugin/kurz.lua")
vim.cmd("filetype plugin indent on | syntax on")

local suggest = require("kurz.suggest")
require("kurz").setup({ updates = false })
local tests = 0
local function same(found, wanted, what)
  tests = tests + 1
  if not vim.deep_equal(found, wanted) then error(("%s\n  is:        %s\n  should be: %s"):format(what, vim.inspect(found), vim.inspect(wanted)), 2) end
end

local program = vim.split([==[
LIMIT :: 5   # not_this := 1
model Item(name, price, count = 1):
    total() = price * count
model Shape:
    Circle(radius)
    Empty
model User:
    email: text
    age: int = 0
    greet(other: text) = "hi {other}"
items := [Item("tea", 2.5)]
tea := Item("tea", 2)
ages := {Ana = 3}
word := "hello world"
low, high := 1, 2
half(x: float): float = x / 2
long := """
fake := 1
"""
for i, (a, b) in zip(items, items): print(i)
try: fail("no")
catch problem: print(problem)
due := now().add_days(3)
size := items.length]==], "\n")

local function names(kind, model)
  local found = {}
  for _, word in ipairs(suggest.scan(program)) do
    if word.kind == kind and word.model == (model or "") then found[#found + 1] = word.name end
  end
  return table.concat(found, " ")
end
same(names("model"), "Item Shape User", "models")
same(names("field", "Item"), "name price count", "fields in brackets")
same(names("method", "Item"), "total", "functions of a model")
same(names("case", "Shape"), "Circle Empty", "kinds")
same(names("field", "User"), "email age", "fields on lines")
same(names("function"), "half", "functions")
same(names("constant"), "LIMIT", "constants")
local variables = " " .. names("variable") .. " "
for name in ("items tea ages word low high x long i a b problem due size other"):gmatch("%S+") do same(variables:find(" " .. name .. " ", 1, true) ~= nil, true, name) end
for name in ("fake not_this print if"):gmatch("%S+") do same(variables:find(" " .. name .. " ", 1, true), nil, name) end

local function after(line)
  local lines = vim.list_extend(vim.deepcopy(program), { line })
  local found = {}
  for _, word in ipairs(suggest.suggestions(lines, #lines - 1, #line)) do found[word.name] = true end
  return found
end
local function has(line, yes, no)
  local found = after(line)
  for name in yes:gmatch("%S+") do same(found[name], true, line .. " should suggest " .. name) end
  for name in (no or ""):gmatch("%S+") do same(found[name], nil, line .. " should not suggest " .. name) end
end
has("pr", "print items half LIMIT Item Circle while true match PI serve read_csv", "total price starts_with")
has("word.", "starts_with upper length find_all", "add keys total")
has("items.", "add sort heap_push length", "upper keys total")
has("ages.", "keys get remove", "upper add_all")
has("tea.", "name price count total", "upper keys email")
has("due.", "add_days weekday year", "upper keys")
has("mystery.", "upper keys total email add")
has("screen().", "rows box list", "upper")
has('print("{wor', "word print")
has('print("{word.', "upper", "keys")
has('word.split(",").', "add join", "upper")
has("f(x: ", "int text Item User", "print items")
for _, line in ipairs({ 'print("wor', "# wor", "x := 3.", "model Ne" }) do same(after(line), {}, line) end
same(suggest.mistakes("a b.kurz, line 3: this is wrong\n    x = 1\n"), { { file = "a b.kurz", line = 2, message = "this is wrong" } }, "mistakes")

-- In a real file
local folder = vim.fs.normalize(vim.fn.tempname())
vim.fn.mkdir(folder, "p")
local function open(name, text)
  local path = vim.fs.joinpath(folder, name)
  vim.fn.writefile(vim.split(text, "\n"), path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  return path
end
local function wait(what, done) same(vim.wait(20000, done, 50), true, what) end

open("names.kurz", 'model Item(name, price):\n    total() = price * 2\nitems := [Item("tea", 2)]\nitems.\nprint(items)')
same(vim.bo.filetype, "kurz", "the file type")
local client = vim.lsp.get_clients({ bufnr = 0, name = "kurz" })[1]
same(client ~= nil, true, "the server")
local function ask(method, line, column)
  local answer = client:request_sync(method, { textDocument = { uri = vim.uri_from_bufnr(0) }, position = { line = line, character = column } }, 5000, 0)
  return answer.result
end
local labels = {}
for _, item in ipairs(ask("textDocument/completion", 3, 6).items) do labels[item.label] = item end
same(labels.heap_push ~= nil and labels.upper == nil, true, "suggestions after a dot")
same(ask("textDocument/hover", 4, 2).contents.value:find("print", 1, true) ~= nil, true, "explanations")
same(ask("textDocument/definition", 4, 8)[1].range.start.line, 2, "where a name is made")
local outline = ask("textDocument/documentSymbol", 0, 0)
same({ outline[1].name, #outline[1].children }, { "Item", 3 }, "the outline")

-- Colours
open("colours.kurz", table.concat({
  "match shape:", "if x is Circle:", "items.where(it > 2)", 'print("{name:<8} rest {n:02}")',
  'x := """say "hi" {name.length}""" + 5', "x := 5 # note", "add(a, b) = a + b", "LIMIT :: 5", "match := 5", "size := match n:",
  'y := "{ {a = 1}.length } z"', "z := 1..10",
}, "\n"))
local function colour(line, text)
  local column = vim.fn.getline(line):find(text, 1, true)
  return vim.fn.synIDattr(vim.fn.synID(line, column, 1), "name")
end
for _, case in ipairs({
  { 1, "match", "kurzConditional" }, { 2, "is", "kurzWordOperator" }, { 2, "Circle", "kurzModel" }, { 3, "it ", "kurzSelf" }, { 3, "where", "kurzMethod" },
  { 4, "print", "kurzFunctionCall" }, { 4, "rest", "kurzText" }, { 4, ":<8", "kurzWidth" }, { 4, "02", "kurzWidth" }, { 5, "hi", "kurzText" }, { 5, "length", "kurzField" },
  { 5, "5", "kurzNumber" }, { 6, "# note", "kurzComment" }, { 7, "add", "kurzFunction" }, { 8, "LIMIT", "kurzConstant" }, { 9, "match", "" }, { 10, "match", "kurzConditional" },
  { 11, "z", "kurzText" }, { 12, "10", "kurzNumber" },
}) do same(colour(case[1], case[2]), case[3], ("the colour of %s in line %d"):format(case[2], case[1])) end

-- Indenting: a program that is indented again stays as it is
local neat = [==[
model Item(name, price):
    total() = price * 2

area(shape) =
    match shape:
        Circle(r): PI * r
        else: 0.0

for i in 1..3:
    if i > 1:
        print(i)
    elif i == 0:
        print("no")
    else:
        break
try:
    fail("x")
catch problem:
    print(problem)
items := [
    1,
    2
]
serve(8000, {
    "GET /" = home,
    "POST /" = request =>
        print(request)
        1
})]==]
open("indent.kurz", neat)
local lines = vim.split(neat, "\n")
for i, line in ipairs(lines) do
  -- after a block ends, only the writer knows how far back the next line goes
  local indent = #line:match("^ *")
  local before = i > 1 and #lines[vim.fn.prevnonblank(i - 1)]:match("^ *") or 0
  local got = require("kurz.indent").of(i)
  if line ~= "" and (indent >= before or line:match("^%s*el") or line:match("^%s*catch") or line:match("^[%]}]")) then same(got, indent, ("the indent of line %d: %s"):format(i, line)) end
end

-- With the compiler
if not require("kurz.install").find(vim.api.nvim_buf_get_name(0)) then
  print(("%d checks work; there is no Kurz here to run programs with"):format(tests))
  vim.cmd("qa!")
end
local wrong = open("wrong.kurz", "x := 1\n  \nprint(missing)")
wait("a mistake is shown", function() return #vim.diagnostic.get(0) == 1 end)
same(vim.diagnostic.get(0)[1].lnum, 2, "the line of the mistake")
vim.api.nvim_buf_set_lines(0, 2, 3, false, { "print(x)" })
vim.cmd("silent write")
wait("and goes away", function() return #vim.diagnostic.get(0) == 0 end)

open("messy.kurz", "x:=1\nif x==1:\n  print( x,2 )")
wait("the server starts for it", function() return #vim.lsp.get_clients({ bufnr = 0 }) == 1 end)
vim.lsp.buf.format({ timeout_ms = 10000 })
same(vim.api.nvim_buf_get_lines(0, 0, -1, false), { "x := 1", "if x == 1:", "    print(x, 2)" }, "vim.lsp.buf.format")
vim.cmd("silent write")

-- The programs write files: without a window, what a terminal shows is not certain to end up in its buffer
local kurz = require("kurz")
local made = vim.fs.joinpath(folder, "made.txt")
local function text_of(path) return vim.uv.fs_stat(path) and table.concat(vim.fn.readfile(path), "\n") or "" end
local function ends(what) wait(what, function() return not kurz.is_running() end) end
open("try me.kurz", ('write("%s", "hello {6 * 7} {arguments().length}")'):format(made))
vim.cmd("KurzRun a b")
ends("KurzRun ends")
same(text_of(made), "hello 42 2", "KurzRun")
same(vim.bo.buftype, "terminal", "the terminal")
vim.cmd("wincmd p")
vim.cmd("KurzBuild")
ends("KurzBuild ends")
same(#vim.api.nvim_tabpage_list_wins(0), 2, "one window for all programs")
vim.fn.delete(made)
same(vim.system({ vim.fs.joinpath(folder, vim.fn.has("win32") == 1 and "try me.exe" or "try me") }):wait().code, 0, "KurzBuild")
same(text_of(made), "hello 42 0", "the program that was built")
vim.cmd("wincmd p")
open("tested.kurz", ('test "adds":\n    write("%s", "tested")\n    check(1 + 1 == 2)'):format(made))
vim.cmd("KurzTest")
ends("KurzTest ends")
same(text_of(made), "tested", "KurzTest")
vim.cmd("only! | enew!")
vim.fn.delete(folder, "rf")
print(("%d checks work"):format(tests))
vim.cmd("qa!")
