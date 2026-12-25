-- :checkhealth kurz
local M = {}

function M.check()
  local health = vim.health
  health.start("Kurz")
  if vim.fn.has("nvim-0.11") == 1 then health.ok("Neovim shows suggestions while you type")
  elseif vim.fn.has("nvim-0.10") == 1 then health.warn("Neovim is older than 0.11: suggestions come with CTRL-X CTRL-O, or from a completion plugin")
  else health.error("The plugin needs Neovim 0.10 or newer") end
  local install = require("kurz.install")
  local compiler, problem = install.find(vim.fs.joinpath(vim.fn.getcwd(), "x.kurz"))
  if compiler then health.ok("The compiler is " .. compiler)
  elseif problem then health.error(problem)
  else health.info("Kurz is not set up yet: the first :KurzRun does that, or :KurzUpdate") end
  local needed = { "git", "curl" }
  if vim.fn.has("win32") == 0 then needed[3] = "unzip" end
  for _, name in ipairs(needed) do
    if vim.fn.executable(name) == 1 then health.ok(name .. " is there")
    elseif name == "unzip" and vim.fn.executable("python3") == 1 then health.ok("python3 is there, instead of unzip")
    else health.warn(name .. " is missing; it is needed to get Kurz") end
  end
end

return M
