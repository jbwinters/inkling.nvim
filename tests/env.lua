-- nvim --headless -u NONE -i NONE -l tests/env.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local requests = 0
require("inkling.providers").run = function()
  requests = requests + 1
  return { kill = function() end }
end
local inkling = require("inkling")
inkling.setup({ context = { project = { downstream = false } } })
require("inkling.config").options.provider = "openai"
local project = require("inkling.context.project")
local edits = require("inkling.context.edits")
local source = require("inkling.view.source")
local nextedit = require("inkling.nextedit")
local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp .. "/.git", "p")
vim.fn.mkdir(tmp .. "/app", "p")
local function open(name, lines)
  local path = tmp .. "/" .. name
  vim.fn.writefile(lines, path)
  vim.cmd("edit " .. vim.fn.fnameescape(path))
  return vim.api.nvim_get_current_buf()
end

-- Keep a real edit in history so next-edit prediction would otherwise run.
local normal = open("app/app.env", { "visible" })
edits.track(normal)
vim.api.nvim_set_current_line("still visible")
assert(edits.checkpoint(normal))
local recent = edits.render(tmp, 4000)
assert(recent:find("still visible", 1, true))
local function complete()
  local mode = vim.api.nvim_get_mode
  vim.api.nvim_get_mode = function() return { mode = "i", blocking = false } end
  inkling.request()
  vim.api.nvim_get_mode = mode
end
complete()
assert(requests == 1, "app.env should still receive completions")

for _, file in ipairs({ ".env", "app/.env.local", "app/.envrc", "app/.env.example", "app/.env.sh" }) do
  local buf = open(file, { "PRIVATE_ON_DISK" })
  edits.track(buf)
  vim.api.nvim_set_current_line("PRIVATE_UNSAVED")
  assert(not edits.checkpoint(buf) and edits.render(tmp, 4000) == recent)
  assert(not source.eligible(buf) and not source.path(tmp, file))
  vim.cmd("Inkling context")
  assert(vim.api.nvim_get_current_buf() == buf)
  complete()
  nextedit.request(buf)
  assert(requests == 1, "unexpected request for " .. file)
end

local alias = tmp .. "/app/alias.sh"
assert(vim.uv.fs_symlink(tmp .. "/.env", alias))
assert(not source.path(tmp, "app/alias.sh"))
local script = open("app/main.sh", { "source ../.env", "source ./.env.local", "source ./alias.sh" })
vim.fn.writefile({ "PUBLIC_PEER" }, tmp .. "/app/helpers.sh")
local context
project.build(script, function(text) context = text end)
assert(context and context:find("PUBLIC_PEER", 1, true) and not context:find("PRIVATE", 1, true))
local ctx = assert(source.collect(source.focus(script, 1, "components")))
source.extend(ctx, { ".env", "app/.envrc", "app/alias.sh" })
assert(ctx.files["app/helpers.sh"] and not source.prompt(ctx):find("PRIVATE", 1, true))

vim.fn.delete(tmp, "rf")
print("ok   .env* files excluded from requests, edits, project context and diagrams")
