if vim.b.did_indent then return end
vim.b.did_indent = true
vim.bo.indentexpr = "v:lua.require'kurz.indent'.of(v:lnum)"
vim.bo.indentkeys = "!^F,o,O,0),0],0},=else,=elif,=catch"
vim.b.undo_indent = "setlocal indentexpr< indentkeys<"
