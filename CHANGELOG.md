# Changes

## 0.0.3

- `vim.lsp.buf.format()` gives a program the usual layout, like the new `kurz format`.
- Suggestions and explanations for what is new in Kurz: themes, gauges, big text and `is_held` for terminal programs, `start_fetch` for loading in the background, and `list_files`.
- Colours for numbers such as `0xFF`.

## 0.0.2

The first release. It has the same number as the VS Code extension, which can do the same.

- Suggestions while you type: the names in your program, all built-in functions, and after a dot the methods and fields that fit.
- Colours for the whole language, also for the code inside text.
- Explanations with `K`, go to definition, and an outline.
- Mistakes are shown when a file is opened or saved.
- `:KurzRun`, `:KurzBuild`, `:KurzTest` and `:KurzUpdate`, and `:checkhealth kurz`.
- Gets Kurz the first time and keeps it up to date.
