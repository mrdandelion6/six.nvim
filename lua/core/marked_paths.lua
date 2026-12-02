-- MARKED PATHS:
-- the folders <leader>ff and <leader>fg search. starts as just the cwd
-- (vim.g.start_dir , where nvim was launched or the last <leader>fe "cd") ,
-- which is a special entry: it follows start_dir when that changes. other
-- folders are added with :Mark or from <leader>fe , and the cwd can be
-- unmarked too. saved with the session (see autosession.lua)
local M = {}

local state = { cwd = true, paths = {} }

-- absolute path , forward slashes , no trailing slash (except for '/')
local function norm(p)
  p = vim.fs.normalize(vim.fn.fnamemodify(p, ':p'))
  if #p > 1 then
    p = p:gsub('/$', '')
  end
  return p
end
M.normalize = norm

function M.cwd()
  return norm(vim.g.start_dir or vim.fn.getcwd())
end

function M.is_marked(p)
  p = norm(p)
  if p == M.cwd() then
    return state.cwd
  end
  return vim.tbl_contains(state.paths, p)
end

-- mark `p` if it isn't , unmark it if it is. returns true if it is now marked
function M.toggle(p)
  p = norm(p)
  if p == M.cwd() then
    state.cwd = not state.cwd
    -- the cwd entry stands for this folder now , drop a plain copy of it
    state.paths = vim.tbl_filter(function(x)
      return x ~= p
    end, state.paths)
    return state.cwd
  end
  for i, x in ipairs(state.paths) do
    if x == p then
      table.remove(state.paths, i)
      return false
    end
  end
  table.insert(state.paths, p)
  return true
end

-- every entry for the :Marks list: the cwd first (marked or not) , then the
-- other marked folders. { path , is_cwd , marked }
function M.list()
  local cwd = M.cwd()
  local items = { { path = cwd, is_cwd = true, marked = state.cwd } }
  for _, p in ipairs(state.paths) do
    if p ~= cwd then
      table.insert(items, { path = p, is_cwd = false, marked = true })
    end
  end
  return items
end

-- true if `p` is inside folder `dir`
local function is_inside(p, dir)
  local prefix = dir == '/' and '/' or dir .. '/'
  return p ~= dir and p:sub(1, #prefix) == prefix
end

-- the folders to search , cwd first. folders that no longer exist are
-- skipped , and so are ones inside another marked folder (already searched)
function M.roots()
  local marked = {}
  for _, item in ipairs(M.list()) do
    if item.marked and vim.fn.isdirectory(item.path) == 1 then
      table.insert(marked, item.path)
    end
  end
  local roots = {}
  for _, p in ipairs(marked) do
    local nested = false
    for _, other in ipairs(marked) do
      nested = nested or is_inside(p, other)
    end
    if not nested and not vim.tbl_contains(roots, p) then
      table.insert(roots, p)
    end
  end
  return roots
end

-- true when only the cwd is marked (the default) , so ff / fg search as usual
function M.is_default()
  local roots = M.roots()
  return #roots == 1 and roots[1] == M.cwd()
end

function M.reset()
  state = { cwd = true, paths = {} }
end

-- for the session file. nil when nothing differs from the default
function M.serialize()
  if state.cwd and #state.paths == 0 then
    return nil
  end
  return vim.json.encode { cwd = state.cwd, paths = state.paths }
end

function M.load(data)
  M.reset()
  local ok, decoded = pcall(vim.json.decode, data or '')
  if not ok or type(decoded) ~= 'table' then
    return
  end
  state.cwd = decoded.cwd ~= false
  for _, p in ipairs(type(decoded.paths) == 'table' and decoded.paths or {}) do
    if type(p) == 'string' then
      table.insert(state.paths, norm(p))
    end
  end
end

return M
