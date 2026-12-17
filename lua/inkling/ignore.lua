-- Apply the same filename rule to buffers, project files and Git revisions.
local M = {}
local uv = vim.uv or vim.loop

M.rg_glob = "!.env*"

-- Git paths belong to a snapshot. Never resolve them against the working tree.
function M.name(path)
  return path and vim.fs.basename(path):sub(1, 4) == ".env"
end

function M.file(path)
  return path ~= "" and (M.name(path) or M.name(uv.fs_realpath(path)))
end

function M.buffer(buf)
  return M.file(vim.api.nvim_buf_get_name(buf))
end

return M
