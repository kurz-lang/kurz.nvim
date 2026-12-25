if vim.g.loaded_kurz then return end
vim.g.loaded_kurz = true

local function command(name, action, options) vim.api.nvim_create_user_command(name, action, options or {}) end

command("KurzRun", function(given) require("kurz").start("run", given.fargs) end, { nargs = "*", desc = "Run this Kurz program" })
command("KurzBuild", function(given) require("kurz").start("build", given.fargs) end, {
  nargs = "?",
  desc = "Build this Kurz program, also for another system",
  complete = function(typed)
    return vim.tbl_filter(function(system) return vim.startswith(system, typed) end, require("kurz.install").targets)
  end,
})
command("KurzTest", function() require("kurz").start("test", {}) end, { desc = "Run the tests in this Kurz file" })
command("KurzUpdate", function() require("kurz.install").update(true) end, { desc = "Get the newest version of Kurz" })
