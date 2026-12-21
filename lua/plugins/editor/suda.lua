-- edit files you can't write (ex. /etc/fstab) by saving through sudo.
-- nvim itself never runs as root: on save suda asks for your sudo password and runs
-- `sudo tee` on the file , so it's the same as `sudo` in a terminal

-- whether a file at `path` can't be written by you (so it needs sudo)
local function needs_sudo(path)
  if vim.fn.filereadable(path) == 1 and vim.fn.filewritable(path) == 1 then
    return false
  end
  if vim.fn.getftype(path) ~= '' then
    return true -- exists , but isn't readable or writable
  end
  -- a new file: it needs sudo if its nearest existing folder isn't writable
  local dir = vim.fs.dirname(path)
  while vim.fn.isdirectory(dir) == 0 and vim.fs.dirname(dir) ~= dir do
    dir = vim.fs.dirname(dir)
  end
  return vim.fn.filewritable(dir) ~= 2
end

return {
  'lambdalisue/vim-suda',
  -- on windows it needs gsudo , which isn't set up
  cond = not require('core.platform').is_windows(),
  lazy = false,
  config = function()
    -- our own version of suda's smart edit (g:suda_smart_edit): a file you can't write
    -- reopens as suda://<path> , so a plain :w goes through sudo. suda's wipes the old
    -- buffer in the middle of BufEnter , and the handlers after it (nvim's dir.lua) then
    -- error on the dead buffer. so the swap waits until BufEnter is done
    vim.api.nvim_create_autocmd('BufEnter', {
      group = vim.api.nvim_create_augroup('suda_smart_edit', { clear = true }),
      desc = 'Reopen files you cannot write through sudo',
      callback = function(ev)
        vim.schedule(function()
          local buf = ev.buf
          if
            not vim.api.nvim_buf_is_valid(buf)
            or vim.b[buf].suda_checked
            or vim.bo[buf].buftype ~= ''
          then
            return
          end
          local path = vim.api.nvim_buf_get_name(buf)
          if path == '' or path:match '^%a+://' or vim.fn.isdirectory(path) == 1 then
            return
          end
          -- the user left the buffer before we ran: try again when they come back
          local win = vim.fn.bufwinid(buf)
          if win == -1 then
            return
          end
          vim.b[buf].suda_checked = true
          if not needs_sudo(path) then
            return
          end
          vim.api.nvim_win_call(win, function()
            vim.cmd('keepalt keepjumps edit ' .. vim.fn.fnameescape('suda://' .. path))
          end)
          -- fails (and keeps the buffer) when it has unsaved changes , like suda's own
          pcall(vim.api.nvim_buf_delete, buf, {})
        end)
      end,
    })
    -- :SudaWrite / :SudaRead still do it by hand
  end,
}
