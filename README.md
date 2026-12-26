# Kurz for Neovim

Everything for writing [Kurz](https://kurz-lang.github.io/kurz/) in Neovim. Kurz is a small, readable language that compiles to fast machine code and is a little shorter than Python.

```
name := ask("What is your name? ")
print("Hello, {name}!")

for n in 1..3:
    print("{n} x {n} = {n * n}")
```

## What you get

- **Suggestions** while you type: the names in your program, every built-in function, and after a dot what fits there, such as the methods of a list or the fields of your model
- **Colours** for Kurz code, including the code inside `"{...}"` in text
- **Explanations** of the word under the cursor with `K`, go to definition, and an outline of the models and functions
- **Mistakes** shown at their line when you open or save a file
- `:KurzRun`, `:KurzBuild` and `:KurzTest`
- The usual layout with `:lua vim.lsp.buf.format()`, which uses `kurz format`
- Indenting after `:` and `=`, and comments with `gc`
- The language itself: the plugin gets Kurz from GitHub the first time and keeps it up to date

There is nothing else to install: no language server, no parser.

## Install

You need Neovim 0.11 or newer, `git` and `curl` (and on Linux and Mac `unzip` or `python3`). With Neovim 0.10, suggestions come with `CTRL-X CTRL-O` or from a completion plugin.

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "kurz-lang/kurz.nvim" }
```

With Neovim 0.12 or newer, without a plugin manager:

```lua
vim.pack.add({ "https://github.com/kurz-lang/kurz.nvim" })
```

With [vim-plug](https://github.com/junegunn/vim-plug):

```vim
Plug 'kurz-lang/kurz.nvim'
```

Then open a `.kurz` file and type `:KurzRun`. The first time, the plugin sets up Kurz (about 70 MB). After that, it works offline. `:checkhealth kurz` shows whether anything is missing.

## Commands

| Command | What it does |
|---|---|
| `:KurzRun [words]` | Saves and runs the program; the words are its arguments |
| `:KurzBuild [system]` | Makes a program file that runs without Kurz, also for another system, such as `linux-x64` |
| `:KurzTest` | Runs the tests in the file |
| `:KurzUpdate` | Gets the newest version of Kurz now |

`q` closes the window with the output. The plugin sets no other keys. If you want some, for example:

```lua
vim.api.nvim_create_autocmd("FileType", {
  pattern = "kurz",
  callback = function(event)
    vim.keymap.set("n", "<leader>r", "<cmd>KurzRun<cr>", { buffer = event.buf, desc = "Run" })
    vim.keymap.set("n", "<leader>t", "<cmd>KurzTest<cr>", { buffer = event.buf, desc = "Test" })
    vim.keymap.set("n", "gd", vim.lsp.buf.definition, { buffer = event.buf, desc = "Go to definition" })
  end,
})
```

`CTRL-N` and `CTRL-P` choose a suggestion, `CTRL-Y` takes it. [nvim-cmp](https://github.com/hrsh7th/nvim-cmp) (with `cmp-nvim-lsp`) and [blink.cmp](https://github.com/saghen/blink.cmp) show the same suggestions; the plugin then leaves showing them to those.

## Settings

It works without any. These are the defaults:

```lua
require("kurz").setup({
  path = "",       -- the Kurz compiler; empty for a nearby Kurz folder, or else the plugin's own copy
  updates = true,  -- get new versions of the plugin's own copy once a day
  check = true,    -- show mistakes when a file is opened or saved; compiles the program, but does not run it
  suggest = true,  -- show suggestions while typing, if no completion plugin does it
})
```

The plugin only takes versions of Kurz that passed all of its tests on GitHub.

## Supported computers

Windows on 64-bit Intel and AMD, Linux on 64-bit Intel, AMD and Arm, and Macs with an Apple chip.

## Learn Kurz

The [guide](https://kurz-lang.github.io/kurz/) explains the whole language with examples you can run. Problems and ideas are welcome as issues: about the [plugin](https://github.com/kurz-lang/kurz.nvim/issues), or about the [language](https://github.com/kurz-lang/kurz/issues).

## Work on the plugin

`nvim --headless --clean -l test/run.lua` runs the tests. `lua/kurz/words.json`, the list of built-in names, is made in [vscode-kurz](https://github.com/kurz-lang/vscode-kurz) by `make_words.js`; both extensions use the same one.
