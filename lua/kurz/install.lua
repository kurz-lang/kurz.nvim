-- Finds the Kurz compiler, or gets it from GitHub and keeps it up to date
local M = {}

M.targets = { "windows-x64", "linux-x64", "linux-arm64", "mac-arm64", "mac-x64" }
local REPOSITORY = "kurz-lang/kurz"
local DAY = 24 * 60 * 60
local WINDOWS = vim.fn.has("win32") == 1
local PROGRAM = WINDOWS and "kurz.exe" or "kurz"
local LIBRARY = WINDOWS and "llvmlite.dll" or vim.fn.has("mac") == 1 and "libllvmlite.dylib" or "libllvmlite.so"

local function exists(...) return vim.uv.fs_stat(vim.fs.joinpath(...)) ~= nil end
local function say(message, level) vim.notify("Kurz: " .. message, level or vim.log.levels.INFO) end

-- Where this plugin keeps its own copy of Kurz
function M.home() return vim.fs.joinpath(vim.fn.stdpath("data"), "kurz") end

local function is_ready(folder) return exists(folder, PROGRAM) and exists(folder, "lib") and exists(folder, "tools", "llvm", LIBRARY) end

-- The nearest Kurz folder that is ready to use: above the file or the current folder, or on the PATH
local function nearby(path)
  local folders = {}
  for _, start in ipairs({ path, vim.fs.joinpath(vim.fn.getcwd(), "x") }) do
    for folder in vim.fs.parents(vim.fs.normalize(start)) do folders[#folders + 1] = folder end
  end
  for folder in (vim.env.PATH or ""):gmatch(WINDOWS and "[^;]+" or "[^:]+") do folders[#folders + 1] = folder end
  for _, folder in ipairs(folders) do
    if is_ready(folder) then return vim.fs.joinpath(folder, PROGRAM) end
  end
end

-- The compiler for a file, or nothing if Kurz still has to be set up. The second value is a problem with the settings.
function M.find(path)
  local chosen = require("kurz").options.path
  if chosen and chosen ~= "" then
    chosen = vim.fs.normalize(chosen)
    if exists(chosen) then return chosen end
    return nil, ("there is no Kurz compiler at %s; check path in the settings"):format(chosen)
  end
  return nearby(path) or is_ready(M.home()) and vim.fs.joinpath(M.home(), PROGRAM) or nil
end

function M.for_checks(path) return (M.find(path)) end

local busy = false

-- Runs commands one after the other, without making Neovim wait. done(problem) comes at the end.
local function run_all(commands, done)
  local function step(i, last)
    if not commands[i] then return done(nil, last) end
    local ok, problem = pcall(vim.system, commands[i], { text = true, cwd = commands[i].cwd }, vim.schedule_wrap(function(result)
      if result.code == 0 then return step(i + 1, vim.trim(result.stdout or "")) end
      local text = vim.trim(result.stderr or "")
      done(text ~= "" and text or vim.trim(result.stdout or ""))
    end))
    if not ok then done(("%s could not be started: %s"):format(commands[i][1], problem)) end
  end
  step(1)
end

local function setup_command() return WINDOWS and { "cmd", "/c", ".\\setup.cmd", cwd = M.home() } or { "sh", "./setup.sh", cwd = M.home() } end

-- The newest version that passed all of Kurz's tests on GitHub: found(commit), or found(nil, problem)
local function newest(found)
  local address = ("https://api.github.com/repos/%s/actions/workflows/test.yml/runs?branch=main&event=push&status=success&per_page=1"):format(REPOSITORY)
  run_all({ { "curl", "-fsSL", "--max-time", "60", address } }, function(problem, text)
    if problem then return found(nil, problem) end
    local ok, answer = pcall(vim.json.decode, text)
    local run = ok and answer.workflow_runs and answer.workflow_runs[1]
    found(run and run.head_sha, not run and "GitHub gave no version" or nil)
  end)
end

-- Gets Kurz the first time. done(problem) comes when it is ready.
function M.install(done)
  if busy then return done("it is still being set up") end
  busy = true
  local function finish(problem)
    busy = false
    done(problem)
  end
  say("setting up, about 70 MB, only once...")
  local home = M.home()
  newest(function(commit)
    local commands = {}
    if not exists(home, ".git") then
      vim.fn.mkdir(home, "p")
      commands = {
        { "git", "init", "-q", cwd = home },
        { "git", "remote", "add", "origin", ("https://github.com/%s.git"):format(REPOSITORY), cwd = home },
      }
    end
    vim.list_extend(commands, {
      { "git", "fetch", "-q", "--depth", "1", "origin", commit or "main", cwd = home },
      { "git", "checkout", "-q", "--force", "--detach", "FETCH_HEAD", cwd = home },
      setup_command(),
    })
    run_all(commands, finish)
  end)
end

-- Gets a newer version, if there is one that passed the tests. forced: the user asked for it, so say what happened
function M.update(forced)
  local home = M.home()
  local function tell(message, level)
    if forced then say(message, level) end
  end
  if not is_ready(home) then
    if not forced then return end
    return M.install(function(problem) say(problem and "could not be set up: " .. problem or "ready", problem and vim.log.levels.ERROR) end)
  end
  if busy or require("kurz").is_running() then return tell("still in use; stop the program first", vim.log.levels.WARN) end
  local mark = vim.fs.joinpath(home, "cache", "checked")
  local last = vim.uv.fs_stat(mark)
  if not forced and last and os.time() - last.mtime.sec < DAY then return end
  vim.fn.mkdir(vim.fs.dirname(mark), "p")
  vim.fn.writefile({ os.date("!%Y-%m-%dT%H:%M:%SZ") }, mark)
  busy = true
  local function finish(message, level)
    busy = false
    tell(message, level)
  end
  newest(function(commit, problem)
    if not commit then return finish("could not check for a new version: " .. problem, vim.log.levels.ERROR) end
    run_all({
      { "git", "fetch", "-q", "--depth", "1", "origin", commit, cwd = home },
      { "git", "show", "-s", "--format=%ct", "HEAD", "FETCH_HEAD", cwd = home },
    }, function(wrong, times)
      if wrong then return finish("could not get the new version: " .. wrong, vim.log.levels.ERROR) end
      local now, new = times:match("(%d+)%s+(%d+)")
      if not new or tonumber(new) <= tonumber(now) then return finish("already the newest version") end
      if require("kurz").is_running() then return finish("still in use; stop the program first", vim.log.levels.WARN) end
      run_all({ { "git", "checkout", "-q", "--force", "--detach", "FETCH_HEAD", cwd = home }, setup_command() }, function(failed)
        finish(failed and "could not put the new version in place: " .. failed or "now the newest version", failed and vim.log.levels.ERROR)
      end)
    end)
  end)
end

return M
