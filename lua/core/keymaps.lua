-- NOTE: below are colemak remaps
-- [x] = y means x now does what y did originally
local remaps = {
  ['k'] = 'h',
  ['n'] = 'j',
  ['e'] = 'k',
  ['i'] = 'l',

  ['K'] = 'H',
  ['N'] = 'J',
  ['E'] = 'K',
  ['I'] = 'L',

  -- notice, these are not symmetrical to above
  ['h'] = 'n',
  ['j'] = 'e',
  ['l'] = 'i',

  ['H'] = 'N',
  ['J'] = 'E',
  ['L'] = 'I',
}

local function alert_key_layout_change()
  -- send an alert that other plugins can act on to change their binds
  vim.api.nvim_exec_autocmds('User', {
    pattern = 'KeyboardLayoutChanged',
    modeline = false,
  })
end

-- buffer jumping
local function buf_jump_set(set, remove)
  -- set: a 4 letter string like 'knei' or 'hjkl'
  -- remove: same as above but can be nil
  -- this function sets the buffer jumps to be the letters of set (left, down, up, right respectively)
  -- and also removes the keybinds in remove
  if remove ~= nil then
    for i = 1, 4 do
      local c = remove:sub(i, i)
      pcall(vim.keymap.del, 'n', '<C-' .. c .. '>')
    end
  end
  local c = set:sub(1, 1)
  vim.keymap.set('n', '<C-' .. c .. '>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
  c = set:sub(2, 2)
  vim.keymap.set('n', '<C-' .. c .. '>', '<C-w><C-j>', { desc = 'Move focus to the bottom window' })
  c = set:sub(3, 3)
  vim.keymap.set('n', '<C-' .. c .. '>', '<C-w><C-k>', { desc = 'Move focus to the top window' })
  c = set:sub(4, 4)
  vim.keymap.set('n', '<C-' .. c .. '>', '<C-w><C-l>', { desc = 'Move focus to the right window' })
end

local function set_layout_persistence(new_layout)
  local layout_path = vim.g.local_settings.keyboard_layout_path
  local success = pcall(function()
    return vim.fn.writefile({ new_layout }, layout_path)
  end)
  if not success then
    print(
      'ERROR (keymaps.lua): failed to update persistence for keyboard layout at: ' .. layout_path
    )
  end
end

local function enable_colemak()
  -- ALL MODES
  for _, mode in ipairs { 'n', 'v', 'o' } do
    -- NOTE: (x -> y) means: y now does what x did

    -- (hjkl -> knei)
    vim.keymap.set(mode, 'k', remaps['k'], { desc = 'Left' })
    vim.keymap.set(mode, 'n', remaps['n'], { desc = 'Down' })
    vim.keymap.set(mode, 'e', remaps['e'], { desc = 'Up' })
    vim.keymap.set(mode, 'i', remaps['i'], { desc = 'Right' })

    -- TODO: think of replacing (HL -> KI) with something more useful. H and L
    -- have the same affect as <C-u> and <C-d> with scrolloff=999.

    -- (HJKL -> KNEI)
    vim.keymap.set(mode, 'K', remaps['K'], { desc = 'Top of screen' })
    vim.keymap.set(mode, 'I', remaps['I'], { desc = 'Bottom of screen' })

    -- (knei -> ehjl), not symmetrical!
    vim.keymap.set(mode, 'j', remaps['j'], { desc = 'End of word' })

    -- (NEIO -> KJLH), not symmetrical!
    vim.keymap.set(mode, 'J', remaps['J'], { desc = 'End of next word' })
  end

  -- NORMAL AND VISUAL MODE
  for _, mode in ipairs { 'n', 'v' } do
    vim.keymap.set(mode, 'N', remaps['N'], { desc = 'Join line' })

    -- instead of (K -> E) , we set it to lsp hover. this is like how we would
    -- normally have set K to be lsp hover instead of it's vim native bind which
    -- is just a :man command
    vim.keymap.set(mode, 'E', vim.lsp.buf.hover, { desc = 'LSP Hover' })

    vim.keymap.set(mode, 'h', remaps['h'], { desc = 'Next search result' })
    vim.keymap.set(mode, 'H', remaps['H'], { desc = 'Previous search result' })
    vim.keymap.set(mode, 'L', remaps['L'], { desc = 'Insert mode at line start' })
  end

  -- NORMAL MODE ONLY
  vim.keymap.set('n', 'l', remaps['l'], { desc = 'Insert mode' })

  -- OPERATOR AND VISUAL MODE
  vim.keymap.set({ 'o', 'v' }, 'l', remaps['l'], { desc = 'Inner' })

  buf_jump_set('knei', 'hjkl')
  -- return to next position
  vim.keymap.set('n', '<C-l>', '<C-i>')

  -- set persistence in .localsettings.json
  set_layout_persistence 'colemak'
  local settings = vim.g.local_settings
  settings.keyboard_layout = 'colemak'
  vim.g.local_settings = settings
  print 'Colemak-DH layout enabled'
end

local function enable_qwerty(startup)
  -- remove colemak mappings, we are toggling colemak off
  if not startup then
    -- we could just set the keymaps to avoid startup check but i find this cleaner since we don't need to add any descriptions
    vim.keymap.del({ 'n', 'v', 'o' }, 'k')
    vim.keymap.del({ 'n', 'v', 'o' }, 'n')
    vim.keymap.del({ 'n', 'v', 'o' }, 'e')
    vim.keymap.del({ 'n', 'v', 'o' }, 'i')
    vim.keymap.del({ 'n', 'v', 'o' }, 'K')
    vim.keymap.del({ 'n', 'v' }, 'N')
    vim.keymap.del({ 'n', 'v' }, 'E')
    vim.keymap.del({ 'n', 'v', 'o' }, 'I')
    vim.keymap.del({ 'n', 'v' }, 'h')
    vim.keymap.del({ 'n', 'v', 'o' }, 'j')
    vim.keymap.del({ 'n', 'o', 'v' }, 'l')
    vim.keymap.del({ 'n', 'v' }, 'H')
    vim.keymap.del({ 'n', 'v', 'o' }, 'J')
    vim.keymap.del({ 'n', 'v' }, 'L')
  end

  buf_jump_set('hjkl', 'knei')

  -- set K to be lsp hover
  vim.keymap.set('n', 'K', vim.lsp.buf.hover, { desc = 'LSP Hover' })

  set_layout_persistence 'qwerty'
  local settings = vim.g.local_settings
  settings.keyboard_layout = 'qwerty'
  vim.g.local_settings = settings
  print 'QWERTY layout enabled'
end

local function start_layout()
  --[[
  this function checks a file: .localsettings.json in the nvim config directory to determine what keyboard layout to start with.
  the.localsettings.json file is expected to be of the format:
    {
      "layout": "colemak",
      ... other settings
    }
  or alternatively, "qwerty".
  ]]

  -- check if settings is in right format
  local settings = vim.g.local_settings
  if not settings then
    print 'ERROR (keymaps.lua): vim.g.local_settings is nil'
    return
  end
  if not settings.keyboard_layout then
    print 'ERROR (keymaps.lua): parsing vim.g.local_settings: keyboard_layout is nil'
    return
  end

  if settings.keyboard_layout == 'colemak' then
    -- colemak
    enable_colemak()
  elseif settings.keyboard_layout == 'qwerty' then
    -- qwerty
    enable_qwerty(1)
  else
    print('ERROR (keymaps.lua): unexpected settings layout: ' .. settings.keyboard_layout)
    return
  end
  alert_key_layout_change()
end

local function disable_yanks()
  -- disable yank for change operator. just use delete operator for cutting.
  vim.keymap.set('n', 'c', '"_c')
  vim.keymap.set('n', 'C', '"_C')
  vim.keymap.set('v', 'c', '"_c')
  vim.keymap.set('v', 'C', '"_C')

  -- disable yank for del
  vim.keymap.set('n', '<Del>', '"_<Del>')
end

local function set_message_maps()
  -- copy the most recent message
  vim.api.nvim_set_keymap(
    'n', -- normal mode
    '<leader>mm', -- key combination
    "<cmd>lua require('core.utils').copy_recent_message()<CR>",
    {
      noremap = true,
      silent = true,
      desc = 'Copy [M]ost recent [M]essage',
    }
  )

  -- create a new buffer with all the messages from :messages inside
  vim.keymap.set('n', '<leader>mn', function()
    local buf = vim.api.nvim_create_buf(false, true)
    -- get messages and put into buffer
    local messages = vim.api.nvim_exec2('messages', { output = true }).output
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(messages, '\n'))
    -- open buffer in new window
    vim.cmd.split()
    vim.api.nvim_win_set_buf(0, buf)
    -- set buffer options
    vim.bo[buf].modifiable = false
    vim.bo[buf].buftype = 'nofile'
    vim.bo[buf].bufhidden = 'wipe'
  end, { desc = 'Open [M]essages [N]ew buffer' })
end

-- GENERAL
-- clear highlights on search (? or /) when pressing <esc> in normal mode
vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>')

-- diagnostics
vim.keymap.set(
  'n',
  '<leader>dd',
  vim.diagnostic.open_float,
  { desc = '[D]isplay [D]iagnostics Under Cursor' }
)
vim.keymap.set('n', '<leader>dl', vim.diagnostic.setloclist, { desc = 'Open [D]iagnostic [L]ist' })
vim.keymap.set('n', '<leader>dy', function()
  local diagnostics = vim.diagnostic.get(0, { lnum = vim.fn.line '.' - 1 })
  if #diagnostics > 0 then
    local messages = {}
    for _, diagnostic in ipairs(diagnostics) do
      table.insert(messages, diagnostic.message)
    end
    local text = table.concat(messages, '\n')
    vim.fn.setreg('+', text) -- copy to system clipboard
    vim.fn.setreg('"', text) -- copy to unnamed register
    vim.notify 'Diagnostic copied to clipboard'
  else
    vim.notify 'No diagnostics under cursor'
  end
end, { desc = '[D]iagnostic [Y]ank/Copy' })

-- yank as one line: joins wrapped lines from terminals / TUIs / hard-wrapped text.
-- each line is trimmed and joined with a space (word-wrapped TUI output). in a
-- terminal buffer, a row that fills the full width was char-wrapped by the
-- terminal itself (e.g. a long shell command), so it's joined with no space.
-- works as an operator like y: <leader>y{motion}, <leader>yy, 3<leader>yy, visual <leader>y.
-- it does a real yank first (so the yank highlight flashes), then rewrites the register.
local function join_lines(lines)
  local term_width
  if vim.bo.buftype == 'terminal' then
    local info = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
    term_width = info.width - info.textoff
  end

  local out = ''
  local glue = ''
  for _, line in ipairs(lines) do
    local trimmed = vim.trim(line)
    if trimmed ~= '' then
      out = out .. (out == '' and '' or glue) .. trimmed
      glue = (term_width and vim.fn.strdisplaywidth(line) >= term_width) and '' or ' '
    end
  end
  return out
end

function _G.YankJoinedOperator(type)
  local visual = ({ char = 'v', line = 'V', block = '\22' })[type]
  vim.cmd('silent normal! `[' .. visual .. '`]y')
  local out = join_lines(vim.fn.getreg('"', 1, true))
  for _, reg in ipairs { '"', '0', '+' } do
    vim.fn.setreg(reg, out, 'v')
  end
end

local function yank_joined(motion)
  return function()
    vim.o.operatorfunc = 'v:lua.YankJoinedOperator'
    return 'g@' .. motion
  end
end

vim.keymap.set(
  { 'n', 'x' },
  '<leader>y',
  yank_joined '',
  { expr = true, desc = '[Y]ank joined into one line' }
)
vim.keymap.set(
  'n',
  '<leader>yy',
  yank_joined '_',
  { expr = true, desc = '[Y]ank line(s) joined into one' }
)

-- leader <Esc> if you also use vim inside terminal itself (set -o vi)
vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

-- windows only: a single <Esc> (after timeoutlen , like before) is written to
-- the job as a raw \27. left to nvim , it's encoded as the kitty keyboard
-- protocol's \27[27u once the program asks for that (claude code does) , and
-- the windows pty (conpty) drops that sequence , so the program never sees it
if vim.fn.has 'win32' == 1 then
  vim.keymap.set('t', '<Esc>', function()
    local job = vim.b.terminal_job_id
    if job then
      vim.api.nvim_chan_send(job, '\27')
    end
  end, { desc = 'Send <Esc> to the terminal job (conpty drops \\27[27u)' })
end

start_layout()
set_message_maps()
disable_yanks()

-- function to toggle between layouts: <leader>tc
local function toggle_keyboard_layout()
  local settings = vim.g.local_settings
  if settings.keyboard_layout == 'colemak' then
    enable_qwerty()
  elseif settings.keyboard_layout == 'qwerty' then -- add colemak mappings, we are toggling it on
    enable_colemak()
  else
    print('ERROR (keymaps.lua): unexpected settings layout: ' .. settings.keyboard_layout)
  end

  alert_key_layout_change()
end

-- create a command to toggle layouts
vim.api.nvim_create_user_command('ToggleKeyLayout', toggle_keyboard_layout, {})
vim.keymap.set('n', '<leader>tk', ':ToggleKeyLayout<CR>', { desc = '[T]oggle [K]eyboard Layout' })

return remaps
