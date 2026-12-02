-- TERMINALS:
-- helpers for terminal buffers
local M = {}

-- close buffer `buf` (and end its job) without closing nvim or any window:
-- each window showing it switches to its alternate buffer , or another listed
-- one , or oil in the cwd when there's no other buffer
function M.delete(buf)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_buf(win) == buf then
      vim.api.nvim_win_call(win, function()
        local alt = vim.fn.bufnr '#'
        if alt <= 0 or alt == buf or not vim.bo[alt].buflisted then
          alt = nil
          for _, b in ipairs(vim.api.nvim_list_bufs()) do
            if b ~= buf and vim.bo[b].buflisted and vim.api.nvim_buf_is_loaded(b) then
              alt = b
              break
            end
          end
        end
        if alt then
          vim.api.nvim_win_set_buf(win, alt)
        elseif not pcall(function()
          require('oil').open(vim.fn.getcwd())
        end) then
          vim.api.nvim_win_set_buf(win, vim.api.nvim_create_buf(true, false))
        end
      end)
    end
  end
  vim.api.nvim_buf_delete(buf, { force = true })
end

return M
