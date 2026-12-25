-- Kurz for Neovim: runs, builds and tests programs, and starts the suggestions. Works without calling setup.
local M = {}

M.options = {
  path = "", -- the Kurz compiler; empty for a nearby Kurz folder, or else the plugin's own copy
  updates = true, -- get new versions of the plugin's own copy once a day
  check = true, -- show mistakes when a file is opened or saved
  suggest = true, -- show suggestions while typing, if no completion plugin does it
}

function M.setup(options) M.options = vim.tbl_extend("force", M.options, options or {}) end

local window, job

function M.is_running() return job ~= nil end

local function open_terminal(command)
  local before = vim.api.nvim_get_current_win()
  if window and vim.api.nvim_win_is_valid(window) then
    vim.api.nvim_set_current_win(window)
  else
    vim.cmd("botright 12split")
    window = vim.api.nvim_get_current_win()
  end
  local old = vim.api.nvim_win_get_buf(window)
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_win_set_buf(window, buffer)
  vim.bo[buffer].bufhidden = "wipe"
  if vim.api.nvim_buf_is_valid(old) and vim.bo[old].buftype == "terminal" then vim.api.nvim_buf_delete(old, { force = true }) end
  local id
  local options = { on_exit = function(ended) if ended == job then job = nil end end }
  if vim.fn.has("nvim-0.11") == 1 then
    options.term = true
    id = vim.fn.jobstart(command, options)
  else
    id = vim.fn.termopen(command, options)
  end
  job = id
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buffer, desc = "Close" })
  if #vim.api.nvim_list_uis() > 0 then vim.cmd.startinsert() end
  return id, before
end

-- Runs, builds or tests the program in the current window. words: what the program or the build gets as well
function M.start(action, words)
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" or vim.bo.filetype ~= "kurz" then return vim.notify("Kurz: open a .kurz file first", vim.log.levels.ERROR) end
  if vim.bo.modified then vim.cmd.write() end
  if job then
    vim.fn.jobstop(job)
    job = nil
  end
  local install = require("kurz.install")
  local compiler, problem = install.find(path)
  if problem then return vim.notify("Kurz: " .. problem, vim.log.levels.ERROR) end
  if compiler then return (open_terminal(vim.list_extend({ compiler, action, path }, words))) end
  install.install(function(failed)
    if failed then return vim.notify("Kurz could not be set up: " .. failed, vim.log.levels.ERROR) end
    open_terminal(vim.list_extend({ (install.find(path)), action, path }, words))
  end)
end

local function has_completion_plugin() return package.loaded["cmp"] or package.loaded["blink.cmp"] or vim.g.loaded_completion or vim.g.coq_settings end

-- Starts the suggestions, explanations and checks for a buffer
function M.attach(buffer)
  if vim.api.nvim_buf_get_name(buffer) == "" then return end
  local own = M.options.suggest and vim.lsp.completion ~= nil and not has_completion_plugin()
  local id = vim.lsp.start({
    name = "kurz",
    cmd = require("kurz.server").new(own),
    root_dir = vim.fs.dirname(vim.api.nvim_buf_get_name(buffer)),
    -- one server for all Kurz files
    reuse_client = function(client) return client.name == "kurz" end,
  }, { bufnr = buffer })
  if id and own then
    pcall(function() vim.bo[buffer].completeopt = "menuone,noselect,popup" end)
    vim.lsp.completion.enable(true, id, buffer, { autotrigger = true })
  end
  if M.options.updates then require("kurz.install").update(false) end
end

return M
