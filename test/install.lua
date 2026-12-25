-- Gets Kurz from GitHub into the plugin's own folder: nvim --headless --clean -l test/install.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd())
local install = require("kurz.install")
local ended, problem
install.install(function(failed) ended, problem = true, failed end)
assert(vim.wait(600000, function() return ended end, 100), "it takes too long")
assert(not problem, problem)
local compiler = assert(install.find(vim.fs.joinpath(vim.fn.stdpath("data"), "x.kurz")), "there is no compiler")
print("\n" .. compiler)
