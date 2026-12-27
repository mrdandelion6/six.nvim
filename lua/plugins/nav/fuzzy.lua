return {
  'ibhagwan/fzf-lua',
  dependencies = { 'nvim-tree/nvim-web-devicons' },
  event = 'VimEnter',
  config = function()
    local fzf = require 'fzf-lua'
    local utils = require 'fzf-lua.utils'
    local actions = require 'fzf-lua.actions'
    local theme = require 'core.theme.switch'

    local function hl_validate(hl)
      return not utils.is_hl_cleared(hl) and hl or nil
    end

    --[[
    **************************************************************************
                              FILE FINDER (fd)
    **************************************************************************
    --]]
    -- fd only lists paths (never reads contents) , so binaries are skipped by
    -- extension rather than by inspecting the file.

    -- directories to never descend into (matched by name at any depth)
    local excluded_dirs = {
      '.git',
      'lib',
      'node_modules',
      'target',
      'dist',
      'build',
      '.tex',
      '.cache',
      '.npm',
      '.cargo',
    }

    -- binary / non-text file extensions to hide from the picker. globs are
    -- case-sensitive, so both lower and upper case variants get excluded
    local excluded_exts = {
      -- compiled objects / libraries / executables
      'o',
      'obj',
      'so',
      'a',
      'lib',
      'dll',
      'dylib',
      'exe',
      'bin',
      'out',
      'class',
      'jar',
      'pyc',
      'pyo',
      'wasm',
      -- images
      'png',
      'jpg',
      'jpeg',
      'gif',
      'bmp',
      'webp',
      'ico',
      'tiff',
      'psd',
      -- documents
      'pdf',
      'doc',
      'docx',
      'xls',
      'xlsx',
      'ppt',
      'pptx',
      -- archives
      'zip',
      'tar',
      'gz',
      'tgz',
      'bz2',
      'xz',
      'zst',
      '7z',
      'rar',
      'iso',
      -- audio / video
      'mp3',
      'wav',
      'flac',
      'ogg',
      'mp4',
      'mkv',
      'mov',
      'avi',
      'webm',
      -- fonts
      'ttf',
      'otf',
      'woff',
      'woff2',
      -- databases
      'sqlite',
      'db',
      -- ml models / tensors
      'gguf',
      'safetensors',
      'pt',
      'pth',
      'ckpt',
      'onnx',
      'h5',
      'npy',
      'npz',
      -- disk / vm images
      'img',
      'qcow2',
      'vmdk',
      'vdi',
      'dmg',
    }

    -- the excludes go in an ignore file instead of one --exclude flag each. ~150 flags
    -- made the command longer than cmd.exe's ~8k limit on windows (fzf-lua runs it
    -- through cmd.exe there , and embeds it twice) , so <leader>ff failed with
    -- "command line is too long". gitignore syntax , same patterns as the flags were.
    -- also used by the <leader>fe folder list
    local function fd_ignore_file()
      local lines = {}
      for _, dir in ipairs(excluded_dirs) do
        -- trailing slash: only exclude directories, not files with this name
        table.insert(lines, dir .. '/')
      end
      for _, ext in ipairs(excluded_exts) do
        table.insert(lines, '*.' .. ext)
        table.insert(lines, '*.' .. ext:upper())
      end
      local ignore_file = vim.fn.stdpath 'cache' .. '/fd-excludes'
      vim.fn.mkdir(vim.fn.stdpath 'cache', 'p')
      vim.fn.writefile(lines, ignore_file)
      return ignore_file
    end

    -- rg skips binary files by itself (it reads them) , so grep doesn't need the
    -- extension list above. it gets the same dirs plus text files that are never
    -- worth searching (generated / minified / lock files). passed with --hidden
    -- so dotfiles get searched , which is why we also ignore folders in
    -- excluded_dirs here
    local grep_excluded_dirs = {
      '.venv',
      'venv',
      '__pycache__',
    }
    local grep_excluded_files = {
      '*.min.js',
      '*.min.css',
      '*.map',
      'package-lock.json',
      'yarn.lock',
      'pnpm-lock.yaml',
    }

    local function rg_ignore_file()
      local lines = {}
      for _, dir in ipairs(excluded_dirs) do
        table.insert(lines, dir .. '/')
      end
      for _, dir in ipairs(grep_excluded_dirs) do
        table.insert(lines, dir .. '/')
      end
      for _, pattern in ipairs(grep_excluded_files) do
        table.insert(lines, pattern)
      end
      local ignore_file = vim.fn.stdpath 'cache' .. '/rg-excludes'
      vim.fn.mkdir(vim.fn.stdpath 'cache', 'p')
      vim.fn.writefile(lines, ignore_file)
      return ignore_file
    end

    -- opts.all_filesystems: cross into other mounts (used by :FuzzyAll)
    -- opts.gitignore: skip what .gitignore excludes (<leader>ff in a git repo , see
    -- GITIGNORED FILES below). without it gitignored files are listed too
    local function files_cmd(opts)
      opts = opts or {}
      local fd = vim.fn.executable 'fd' == 1 and 'fd' or 'fdfind' -- ubuntu names it fdfind
      local args = {
        fd,
        '--type f',
        -- no --follow: following symlinked dirs can escape cwd (e.g. a link to /
        -- leads into /sys , which never finishes). list the links themselves
        -- instead so symlinked dotfiles still show up
        '--type l',
        '--hidden',
        '--color never',
      }
      if not opts.gitignore then
        table.insert(args, '--no-ignore-vcs')
      end
      if not opts.all_filesystems then
        -- don't cross into other mounts (/proc, /sys, /dev, /run, drives in /mnt).
        -- note: on btrfs, subvolumes count as separate filesystems, so searching
        -- from / skips /home (@home); search ~ directly for that, or :FuzzyAll
        table.insert(args, '--one-file-system')
      end
      local ignore_file = fd_ignore_file() -- excludes , see above
      -- double quotes and forward slashes work in both sh and cmd.exe
      table.insert(args, '--ignore-file "' .. ignore_file:gsub('\\', '/') .. '"')
      return table.concat(args, ' ')
    end

    --[[
    **************************************************************************
                          PAUSE / RESUME fd ON HIDE
    **************************************************************************
    --]]
    -- the default profile includes 'hide': <Esc> only hides the picker so
    -- <leader>fa can resume instantly , but that leaves fd crawling in the
    -- background. so on hide we SIGSTOP the fd feeding that picker (0 cpu, the
    -- hidden fzf keeps what it already has) , and SIGCONT it on resume so the
    -- search continues where it left off. if the hidden picker is thrown away
    -- (another picker opened) or nvim exits , the paused fd is SIGKILLed: a
    -- stopped process ignores SIGTERM , so it would otherwise leak forever.
    -- windows has no SIGSTOP , so there we just terminate fd on hide.
    local is_windows = vim.fn.has 'win32' == 1
    local paused_fd = {} -- fzf term bufnr -> list of paused fd pids
    local fzf_buf = nil -- term buffer of the picker currently on screen

    local function is_fd(pid)
      local ok, proc = pcall(vim.api.nvim_get_proc, pid)
      return ok and proc ~= nil and (proc.name == 'fd' or proc.name == 'fdfind')
    end

    -- fd processes anywhere under `pid` (fzf -> fzf-lua helper -> fd). other fd
    -- jobs , e.g. <leader>fe's dir suggestions, aren't under fzf so are left alone
    local function fd_pids_under(pid, acc)
      acc = acc or {}
      for _, child in ipairs(vim.api.nvim_get_proc_children(pid)) do
        if is_fd(child) then
          table.insert(acc, child)
        else
          fd_pids_under(child, acc)
        end
      end
      return acc
    end

    -- send `sig` to the fd processes paused for `buf` and forget them. pids are
    -- re-checked first in case one exited and its pid got reused
    local function signal_paused(buf, sig)
      for _, pid in ipairs(paused_fd[buf] or {}) do
        if is_fd(pid) then
          vim.uv.kill(pid, sig)
        end
      end
      paused_fd[buf] = nil
    end

    -- winopts.on_close: runs on hide as well as on close
    local function pause_fzf_fd()
      local buf = fzf_buf
      if not buf or not vim.api.nvim_buf_is_valid(buf) then
        return -- real close: buffer already deleted and fzf is gone with it
      end
      local ok, job_pid = pcall(vim.fn.jobpid, vim.bo[buf].channel)
      if not ok or job_pid <= 0 then
        return
      end
      local pids = fd_pids_under(job_pid)
      if #pids == 0 then
        return -- fd already finished, nothing to pause
      end
      for _, pid in ipairs(pids) do
        vim.uv.kill(pid, is_windows and 'sigterm' or 'sigstop')
      end
      if is_windows then
        return
      end
      paused_fd[buf] = pids
      -- hidden picker discarded (fzf-lua wipes its buffer) -> kill paused fd
      vim.api.nvim_create_autocmd('BufWipeout', {
        group = vim.api.nvim_create_augroup('FzfPausedFd' .. buf, { clear = true }),
        buffer = buf,
        once = true,
        callback = function()
          signal_paused(buf, 'sigkill')
        end,
      })
    end

    -- picker buffer -> function stopping what else it runs (<leader>fe's fd)
    local on_discard = {}

    -- winopts.on_create: runs on open and again on unhide (resume)
    local function resume_fzf_fd(bufnr)
      fzf_buf = bufnr
      -- fzf-lua deletes a hidden picker it throws away with autocmds off , so
      -- the BufWipeout below never fires for it. clean up after it here
      for buf in pairs(paused_fd) do
        if not vim.api.nvim_buf_is_valid(buf) then
          signal_paused(buf, 'sigkill')
        end
      end
      for buf, fn in pairs(on_discard) do
        if not vim.api.nvim_buf_is_valid(buf) then
          on_discard[buf] = nil
          fn()
        end
      end
      signal_paused(bufnr, 'sigcont') -- no-op unless this is a resumed picker
    end

    vim.api.nvim_create_autocmd('VimLeavePre', {
      group = vim.api.nvim_create_augroup('FzfPausedFdExit', { clear = true }),
      callback = function()
        for buf in pairs(paused_fd) do
          signal_paused(buf, 'sigkill')
        end
      end,
    })

    -- --hidden searches dotfiles. no --follow: symlinks aren't searched (see rg_ignore_file).
    -- rg skips gitignored files by itself , <C-g> in <leader>fg adds --no-ignore-vcs
    local grep_rg_opts = '--hidden --ignore-file "'
      .. rg_ignore_file():gsub('\\', '/')
      .. '" --column --line-number --no-heading --color=always --smart-case --max-columns=4096 --colors "path:fg:white" --colors "line:fg:white"'

    fzf.setup {
      { 'default' },
      fzf_opts = {
        ['--layout'] = 'default',
        ['--marker'] = '+',
        ['--gutter'] = ' ',
        ['--cycle'] = true,
      },
      winopts = {
        width = 0.8,
        height = 0.9,
        title_flags = false,
        on_create = function(e)
          vim.keymap.set('t', '<Esc>', '<Esc>', { buffer = true, nowait = true })
          resume_fzf_fd(e.bufnr)
        end,
        on_close = pause_fzf_fd,
        preview = {
          hidden = false,
          vertical = 'up:45%',
          horizontal = 'right:50%',
          layout = 'flex',
          flip_columns = 120,
          delay = 10,
          winopts = { number = false },
        },
      },
      hls = {
        normal = hl_validate 'TelescopeNormal',
        border = 'FzfLuaBorder',
        title = hl_validate 'TelescopePromptTitle',
        help_normal = hl_validate 'TelescopeNormal',
        help_border = 'FzfLuaBorder',
        preview_normal = hl_validate 'TelescopeNormal',
        preview_border = 'FzfLuaBorder',
        preview_title = hl_validate 'TelescopePreviewTitle',
        cursor = hl_validate 'Cursor',
        cursorline = hl_validate 'TelescopeSelection',
        cursorlinenr = hl_validate 'TelescopeSelection',
        search = hl_validate 'IncSearch',
      },
      fzf_colors = {
        ['fg'] = { 'fg', 'TelescopeNormal' },
        ['bg'] = { 'bg', 'TelescopeNormal' },
        ['hl'] = { 'fg', 'TelescopeMatching' },
        ['fg+'] = { 'fg', 'FzfLuaSelected' },
        ['bg+'] = { 'bg', 'FzfLuaSelected' },
        ['hl+'] = { 'fg', 'TelescopeMatching' },
        ['info'] = { 'fg', 'TelescopeMultiSelection' },
        ['border'] = { 'fg', 'FzfLuaBorder' },
        ['gutter'] = '-1',
        ['query'] = { 'fg', 'TelescopePromptNormal' },
        ['prompt'] = { 'fg', 'TelescopePromptPrefix' },
        ['pointer'] = { 'fg', 'TelescopeSelectionCaret' },
        ['marker'] = { 'fg', 'TelescopeSelectionCaret' },
        ['header'] = { 'fg', 'TelescopeTitle' },
      },
      keymap = {
        builtin = {
          true,
          ['<C-d>'] = 'preview-page-down',
          ['<C-u>'] = 'preview-page-up',
        },
        fzf = {
          true,
          ['ctrl-d'] = 'preview-page-down',
          ['ctrl-u'] = 'preview-page-up',
          ['ctrl-q'] = 'select-all+accept',
        },
      },
      actions = {
        files = {
          ['enter'] = actions.file_edit_or_qf,
        },
      },
      buffers = {
        -- no terminals (agent chats included) , <leader>ft and <leader>fc have those
        no_term_buffers = true,
        -- drop the current buffer from the list. the default pins it as an
        -- unselectable header line (fzf --header-lines=1) , but when the current
        -- buffer is filtered out (a terminal , e.g. claude) that header swallowed
        -- the first real buffer instead , so a lone buffer couldn't be picked
        ignore_current_buffer = true,
        keymap = { builtin = { ['<C-d>'] = false } },
        actions = { ['ctrl-x'] = false, ['ctrl-d'] = { fn = actions.buf_del, reload = true } },
      },
      defaults = {
        git_icons = false,
        no_header_i = true,
      },
      ui_select = function(fzf_opts, items)
        return vim.tbl_deep_extend('force', fzf_opts, {
          prompt = ' ',
          winopts = { height = 0.30, width = 0.50 },
        }, fzf_opts.kind and fzf_opts.kind == 'codeaction' and {
          winopts = { height = 0.35, width = 0.60 },
        } or {})
      end,
      files = {
        cmd = files_cmd(),
        multiprocess = true,
        -- fd is paused on hide / resumed on unhide , see PAUSE / RESUME above
      },
      grep = {
        multiprocess = true,
        rg_opts = grep_rg_opts,
        -- <C-g> is the gitignored toggle in <leader>fg (GITIGNORED FILES below) , so
        -- fzf-lua's switch between live grep and fuzzy filtering the results moves
        -- to <C-f>. live_grep reads these too
        actions = {
          ['ctrl-g'] = false,
          ['ctrl-f'] = { actions.grep_lgrep },
        },
      },
    }

    -- set again after a light / dark switch (core/theme/switch.lua) , which clears them
    theme.on_change(function(colors, mode)
      vim.api.nvim_set_hl(0, 'FzfLuaBorder', { fg = colors.lighter_pink })
      vim.api.nvim_set_hl(0, 'FzfLuaPreviewBorder', { fg = colors.lighter_pink })
      vim.api.nvim_set_hl(0, 'FzfLuaTitle', { fg = colors.lighter_pink })
      vim.api.nvim_set_hl(0, 'FpZoxideArrow', { fg = '#ff5555', bold = true })
      -- the line the picker is on (fzf's fg+ / bg+). LIGHT MODE: black on light gray ,
      -- fzf's own dark gray is too dark on white. dark mode leaves it empty , so fzf
      -- keeps its default there
      local selected = mode == 'light' and { fg = '#000000', bg = '#d5d8e0' } or {}
      vim.api.nvim_set_hl(0, 'FzfLuaSelected', selected)
    end)

    --[[
    **************************************************************************
                                    KEYMAPS
    **************************************************************************
    --]]

    vim.keymap.set('n', '<leader>fh', fzf.help_tags, { desc = '[F]ind [H]elp' })
    vim.keymap.set('n', '<leader>fk', fzf.keymaps, { desc = '[F]ind [K]eymaps' })
    vim.keymap.set('n', '<leader>f:', fzf.commands, { desc = '[F]ind [:] commands' })
    vim.keymap.set('n', '<leader>fp', fzf.builtin, { desc = '[F]ind [P]icker' })
    vim.keymap.set('n', '<leader>fw', fzf.grep_cword, { desc = '[F]ind [W]ord under cursor' })

    -- <leader>ff and <leader>fg search the marked paths (core/marked_paths.lua).
    -- that's just the cwd by default , so they search it as they always did.
    -- with more folders marked , fd / rg run from nvim's cwd and get every
    -- marked folder as a search path. :Mark / :Marks / <leader>fe change them
    local marked = require 'core.marked_paths'
    local fzf_libuv = require 'fzf-lua.libuv'

    -- the marked folders , or nil when only the cwd is marked (search as usual)
    local function marked_roots()
      if marked.is_default() then
        return nil
      end
      local roots = marked.roots()
      if #roots == 0 then
        vim.notify('No marked paths , searching the cwd (see :Marks)', vim.log.levels.WARN)
        return nil
      end
      return roots
    end

    -- `roots` relative to `cwd` when inside it ('.' for cwd itself) , else absolute
    local function relative_roots(roots, cwd)
      cwd = marked.normalize(cwd)
      local prefix = cwd == '/' and '/' or cwd .. '/'
      return vim.tbl_map(function(p)
        if p == cwd then
          return '.'
        elseif p:sub(1, #prefix) == prefix then
          return p:sub(#prefix + 1)
        end
        return p
      end, roots)
    end

    -- GITIGNORED FILES: when a folder <leader>ff / <leader>fg searches is in a git
    -- repo , gitignored files are hidden. <C-g> shows them and hides them again ,
    -- the grayed out hint says which. outside a repo there's nothing to hide , so
    -- no hint and no <C-g> , and gitignored files are listed like before
    local function in_git(dirs)
      for _, dir in ipairs(dirs) do
        if vim.fs.root(dir, '.git') then
          return true
        end
      end
      return false
    end

    -- picker opts for searching `dirs`. `with_ignored(show)` returns the opts that
    -- change with the toggle (fd's cmd , rg's opts) , `show` = list gitignored files
    local function gitignore_opts(dirs, show, with_ignored)
      if not in_git(dirs) then
        return with_ignored(true)
      end
      local o = with_ignored(show)
      o.headers = false -- no fzf-lua header , ours replaces it
      local hint = '\n<C-g> ' .. (show and 'hide' or 'show') .. ' gitignored files'
      o.fzf_opts = { ['--header'] = hint }
      o.fzf_colors = { ['header'] = { 'fg', 'Comment' } }
      o.actions = {
        -- open the same picker again with the toggle flipped. resume keeps the query
        -- , and in <leader>fg whether it's live grep or fuzzy (<C-f>)
        ['ctrl-g'] = {
          fn = function(_, opts)
            opts.__call_fn(
              vim.tbl_deep_extend(
                'force',
                opts.__call_opts or {},
                gitignore_opts(dirs, not show, with_ignored),
                { resume = true }
              )
            )
          end,
          reuse = true,
          header = false,
        },
      }
      return o
    end

    -- every picker that searches a folder goes through these two , so they all get
    -- the toggle: <leader>ff , <leader>fg , <leader>fn , <leader>fl and ff / fg from
    -- <leader>fe. `o` is the picker's own opts (cwd , title ...) , `dirs` the folders
    -- searched (o.cwd when nil). `search_paths` is fd's extra paths , ex. ' . a b'

    -- fzf.files , gitignored files hidden in a git repo (<C-g> shows them)
    local function find_files(o, dirs, search_paths)
      local toggle = gitignore_opts(dirs or { o.cwd }, false, function(show)
        return { cmd = files_cmd { gitignore = not show } .. (search_paths or '') }
      end)
      fzf.files(vim.tbl_extend('force', o, toggle))
    end

    -- fzf.live_grep , gitignored files hidden in a git repo (<C-g> shows them)
    local function grep_files(o, dirs)
      local toggle = gitignore_opts(dirs or { o.cwd }, false, function(show)
        return { rg_opts = show and ('--no-ignore-vcs ' .. grep_rg_opts) or grep_rg_opts }
      end)
      fzf.live_grep(vim.tbl_extend('force', o, toggle))
    end

    vim.keymap.set('n', '<leader>fg', function()
      local roots = marked_roots()
      local o
      if not roots then
        o = { cwd = vim.g.start_dir }
      elseif #roots == 1 then
        o = { cwd = roots[1] }
      else
        -- fzf-lua makes search_paths relative to nvim's cwd , so run from there
        o = {
          cwd = vim.fn.getcwd(),
          search_paths = roots,
          winopts = { title = ' Grep in ' .. #roots .. ' marked paths ' },
        }
      end
      grep_files(o, roots)
    end, { desc = '[F]ind by [G]rep (marked paths)' })

    vim.keymap.set('n', '<leader>fd', fzf.diagnostics_workspace, { desc = '[F]ind [D]iagnostics' })
    vim.keymap.set('n', '<leader>fa', fzf.resume, { desc = '[F]ind [A]gain' })

    --[[
    **************************************************************************
                          MEMORY PICKER (<leader>fm)
    **************************************************************************
    --]]
    -- memory used by nvim and its child processes (the statusline number),
    -- grouped by process name, biggest first. the preview lists each process
    -- in the group. note: memory is measured before the picker opens, and
    -- opening it discards a hidden picker (and the fzf/fd it was holding).
    -- <Enter> on a group offers to stop/kill it (with a warning first)
    local open_mem_picker -- forward declared, defined below

    local function short(s, n)
      return #s > n and (s:sub(1, n - 1) .. '…') or s
    end

    -- lsp clients whose server executable matches a group name
    local function lsp_clients_for(group_name)
      local clients = {}
      for _, client in ipairs(vim.lsp.get_clients()) do
        local cmd = client.config.cmd
        local exe = type(cmd) == 'table' and cmd[1] and vim.fs.basename(cmd[1]) or nil
        if exe == group_name or client.name == group_name then
          table.insert(clients, client)
        end
      end
      return clients
    end

    -- what killing `p` would do. returns nil, reason for processes that must
    -- never be killed, otherwise the warning to show before killing it
    local function kill_warning(p, ctx)
      if p.is_nvim then
        return nil, 'Cannot kill nvim (this editor). Exit normally instead with :qa'
      end
      if ctx.term_shell[p.pid] then
        return 'Shell of terminal '
          .. ctx.term_shell[p.pid]
          .. '. That terminal closes and everything running in it ends.'
      end
      -- inside a terminal? walk up the parents until a terminal shell or nvim
      local pid = p.ppid
      while pid and pid ~= ctx.nvim_pid do
        if ctx.term_shell[pid] then
          return 'Runs inside terminal '
            .. ctx.term_shell[pid]
            .. '. It ends and its unsaved state is lost (e.g. a claude session). The shell stays open.'
        end
        pid = ctx.by_pid[pid] and ctx.by_pid[pid].ppid
      end
      if ctx.lsp_group then
        return 'Part of LSP server '
          .. ctx.lsp_group
          .. '. Nvim sees it crash and its features stop until you :e the file.'
      end
      if p.name == 'fzf' or p.name == 'fd' or p.name == 'fdfind' or p.args:match 'fzf%-lua' then
        return 'Belongs to a search picker. Safe: that search (and <leader>fa resume) just stops.'
      end
      return 'Started by nvim or a plugin. Whatever uses it may break until it restarts (rerun the command or restart nvim).'
    end

    -- short result message in the regular message area (like :echo / print)
    local function report(what, killed, gone)
      local msg = what
      if gone > 0 then
        msg = msg .. string.format(' (%d had already exited)', gone)
      end
      vim.api.nvim_echo({ { msg } }, true, {})
    end

    local function procs_word(n)
      return n .. (n == 1 and ' process' or ' processes')
    end

    -- word-wrap `text` (paragraphs split on \n) to `width` columns
    local function wrap(text, width)
      local lines = {}
      for para in (text .. '\n'):gmatch '(.-)\n' do
        local line = ''
        for word in para:gmatch '%S+' do
          if line ~= '' and #line + 1 + #word > width then
            table.insert(lines, line)
            line = word
          else
            line = line == '' and word or (line .. ' ' .. word)
          end
        end
        table.insert(lines, line)
      end
      return lines
    end

    -- centered floating window showing `text`. `keys` maps lhs -> callback; any
    -- key in it closes the window first. leaving the window closes it too and
    -- runs `on_leave` (if given), so a confirm defaults to "no"
    local float_box_now -- defined below
    local function float_box(...)
      -- opened on the next tick: when called from a picker callback, fzf-lua
      -- may still be closing its window and moving focus, which would trigger
      -- WinLeave on our float right away
      local args = vim.F.pack_len(...) -- keeps nil arguments (e.g. no buttons)
      vim.schedule(function()
        float_box_now(vim.F.unpack_len(args))
      end)
    end

    -- `buttons`: optional list of { key, label } drawn as a centered row,
    -- e.g. { { 'Y', 'Yes' }, { 'N', 'No' } } -> '[Y] Yes     [N] No'
    float_box_now = function(text, title, buttons, title_hl, keys, on_leave)
      local pad = '  '
      local max_text = math.max(30, math.min(68, vim.o.columns - 12))
      local body = wrap(text, max_text)

      -- button row and where each key/label sits in it (for highlights)
      local row, marks = '', {}
      for i, b in ipairs(buttons or {}) do
        if i > 1 then
          row = row .. '     '
        end
        local key = '[' .. b[1] .. ']'
        table.insert(marks, { #row, #row + #key, #row + #key + 1 + #b[2] })
        row = row .. key .. ' ' .. b[2]
      end

      local inner = #row
      for _, l in ipairs(body) do
        inner = math.max(inner, vim.fn.strdisplaywidth(l))
      end
      local width = inner + 2 * #pad

      local lines = { '' }
      for _, l in ipairs(body) do
        table.insert(lines, pad .. l)
      end
      local row_line, row_col
      if #row > 0 then
        table.insert(lines, '')
        row_col = math.floor((width - #row) / 2)
        table.insert(lines, string.rep(' ', row_col) .. row)
        row_line = #lines - 1
      end
      table.insert(lines, '')

      local buf = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
      vim.bo[buf].modifiable = false
      vim.bo[buf].bufhidden = 'wipe'
      local ns = vim.api.nvim_create_namespace 'fzf_mem_dialog'
      for _, m in ipairs(marks) do
        vim.api.nvim_buf_set_extmark(buf, ns, row_line, row_col + m[1], {
          end_col = row_col + m[2],
          hl_group = 'Title',
        })
        vim.api.nvim_buf_set_extmark(buf, ns, row_line, row_col + m[2] + 1, {
          end_col = row_col + m[3],
          hl_group = 'Normal',
        })
      end

      local height = math.min(#lines, vim.o.lines - 4)
      local win = vim.api.nvim_open_win(buf, true, {
        relative = 'editor',
        width = width,
        height = height,
        row = math.floor((vim.o.lines - height) / 2) - 1,
        col = math.floor((vim.o.columns - width) / 2),
        style = 'minimal',
        border = 'rounded',
        title = { { ' ' .. title .. ' ', title_hl } },
        title_pos = 'center',
        zindex = 200,
      })
      -- same pink border as the fzf pickers
      vim.wo[win].winhighlight = 'FloatBorder:FzfLuaBorder,NormalFloat:Normal'
      vim.wo[win].cursorline = false

      local saved_guicursor = vim.o.guicursor
      local done = false
      local function close(cb)
        if done then
          return
        end
        done = true
        vim.o.guicursor = saved_guicursor
        if vim.api.nvim_win_is_valid(win) then
          vim.api.nvim_win_close(win, true)
        end
        if cb then
          vim.schedule(cb)
        end
      end
      for lhs, cb in pairs(keys) do
        vim.keymap.set('n', lhs, function()
          close(cb)
        end, { buffer = buf, nowait = true })
      end
      vim.api.nvim_create_autocmd('WinLeave', {
        buffer = buf,
        once = true,
        callback = function()
          close(on_leave)
        end,
      })

      -- hide the cursor while the dialog is focused: nvim draws no cursor when
      -- its highlight is fully transparent (blend = 100). done last, so an error
      -- above can never leave the cursor hidden. close() restores it
      vim.api.nvim_set_hl(0, 'FzfMemHiddenCursor', { blend = 100, nocombine = true })
      vim.o.guicursor = 'a:FzfMemHiddenCursor'
    end

    -- floating y/n prompt: runs on_yes only on 'y'. anything else is a no
    local function confirm(msg, on_yes)
      local noop = function() end
      float_box(msg, 'Warning', { { 'Y', 'Yes' }, { 'N', 'No' } }, 'WarningMsg', {
        y = on_yes,
        Y = on_yes,
        n = noop,
        N = noop,
        q = noop,
        ['<Esc>'] = noop,
      })
    end

    -- floating notice, closed with q / Esc / Enter (no buttons shown)
    local function notice(msg, title)
      float_box(msg, title or 'Notice', nil, 'WarningMsg', {
        q = false,
        ['<Esc>'] = false,
        ['<CR>'] = false,
      })
    end

    -- <Enter> on a group: pick what to stop/kill, confirm, do it
    local function kill_menu(g, ctx)
      ctx.lsp_group = nil
      local clients = lsp_clients_for(g.name)
      if #clients > 0 then
        ctx.lsp_group = g.name
      end

      local killable, protected = {}, {}
      for _, p in ipairs(g.procs) do
        table.insert(p.is_nvim and protected or killable, p)
      end

      local items = {}
      if #clients > 0 then
        table.insert(items, { kind = 'lsp' })
      end
      if #killable > 1 then
        table.insert(items, { kind = 'all' })
      end
      for _, p in ipairs(g.procs) do
        table.insert(items, { kind = 'one', proc = p })
      end

      local mem = require('core.utils').format_mem
      local function label(item)
        if item.kind == 'lsp' then
          return string.format(
            'Stop LSP %s (frees %s, :e restarts it)',
            g.name,
            procs_word(#g.procs)
          )
        elseif item.kind == 'all' then
          local total = 0
          for _, p in ipairs(killable) do
            total = total + p.rss
          end
          local note = #protected > 0 and ' (not this nvim)' or ''
          return string.format('Kill all %d processes, %s%s', #killable, mem(total), note)
        end
        local p = item.proc
        local tag = p.is_nvim and '[this nvim, cannot kill]  ' or ''
        return string.format('%6s  pid %-8d %s%s', mem(p.rss), p.pid, tag, short(p.args, 80))
      end

      local function handle(item)
        if not item then
          return
        end
        local utils_core = require 'core.utils'

        if item.kind == 'lsp' then
          local names = vim.tbl_map(function(c)
            return c.name
          end, clients)
          local msg = string.format(
            'Stop LSP %s (%s)?\n\nIts %s will exit, freeing the memory. Completion, diagnostics etc. stop in open buffers until you :e the file (or open another file of that type), which starts it again.',
            table.concat(names, ', '),
            g.name,
            procs_word(#g.procs)
          )
          confirm(msg, function()
            for _, c in ipairs(clients) do
              c:stop()
            end
            -- a clean stop doesn't always make the server exit (lua_ls keeps
            -- running once it's indexing), so anything left after 2s is terminated
            vim.defer_fn(function()
              local pids = vim.tbl_map(function(p)
                return p.pid
              end, g.procs)
              utils_core.terminate_pids(pids, function(killed, _)
                report(
                  'Stopped LSP '
                    .. g.name
                    .. (killed == 0 and '' or ' (forced: it did not exit on its own)'),
                  0,
                  0
                )
              end, 1000)
            end, 2000)
          end)
          return
        end

        if item.kind == 'one' then
          local p = item.proc
          local warning, refusal = kill_warning(p, ctx)
          if not warning then
            notice(refusal, 'Cannot kill')
            return
          end
          local msg =
            string.format('Kill %s (pid %d, %s)?\n\n%s', p.name, p.pid, mem(p.rss), warning)
          confirm(msg, function()
            utils_core.terminate_pids({ p.pid }, function(_, gone)
              local fmt = gone > 0 and '%s (pid %d) had already exited' or 'Killed %s (pid %d)'
              report(string.format(fmt, p.name, p.pid), 0, 0)
            end)
          end)
          return
        end

        -- kill all: show every distinct warning in the group
        local warnings, seen = {}, {}
        for _, p in ipairs(killable) do
          local w = kill_warning(p, ctx)
          if w and not seen[w] then
            seen[w] = true
            table.insert(warnings, '- ' .. w)
          end
        end
        local msg = string.format(
          'Kill all %d %s processes?%s\n\n%s',
          #killable,
          g.name,
          #protected > 0 and ' (this nvim is skipped, it cannot be killed)' or '',
          table.concat(warnings, '\n')
        )
        confirm(msg, function()
          local pids = vim.tbl_map(function(p)
            return p.pid
          end, killable)
          utils_core.terminate_pids(pids, function(killed, gone)
            local word = killed == 1 and 'process' or 'processes'
            report(string.format('Killed %d %s %s', killed, g.name, word), 0, gone)
          end)
        end)
      end

      -- a single process needs no menu: straight to the confirm (or the
      -- cannot-kill notice). for an lsp that's the clean stop, so :e restarts it
      if #g.procs == 1 then
        handle(#clients > 0 and { kind = 'lsp' } or { kind = 'one', proc = g.procs[1] })
        return
      end
      vim.ui.select(items, {
        prompt = 'Stop/kill ' .. g.name .. '> ',
        format_item = label,
      }, handle)
    end

    open_mem_picker = function()
      local core_utils = require 'core.utils'
      local procs = core_utils.mem_processes()
      if #procs == 0 then
        notice('Memory usage is not available on this platform.', 'Memory')
        return
      end

      -- context for kill warnings: processes by pid and terminal shells
      local ctx = { nvim_pid = vim.fn.getpid(), by_pid = {}, term_shell = {} }
      for _, p in ipairs(procs) do
        ctx.by_pid[p.pid] = p
      end
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == 'terminal' then
          local ok, pid = pcall(vim.fn.jobpid, vim.bo[buf].channel)
          if ok and pid > 0 then
            ctx.term_shell[pid] =
              string.format('#%d (%s)', buf, short(vim.api.nvim_buf_get_name(buf), 50))
          end
        end
      end

      local groups, by_name, total = {}, {}, 0
      for _, p in ipairs(procs) do
        local g = by_name[p.name]
        if not g then
          g = { name = p.name, rss = 0, procs = {} }
          by_name[p.name] = g
          table.insert(groups, g)
        end
        g.rss = g.rss + p.rss
        total = total + p.rss
        table.insert(g.procs, p)
      end
      table.sort(groups, function(a, b)
        return a.rss > b.rss
      end)

      local entries, group_of = {}, {} -- group_of: entry line -> group
      for _, g in ipairs(groups) do
        table.sort(g.procs, function(a, b)
          return a.rss > b.rss
        end)
        local count = #g.procs > 1 and (' x' .. #g.procs) or ''
        local entry = string.format('%6s  %s%s', core_utils.format_mem(g.rss), g.name, count)
        group_of[vim.trim(entry)] = g -- trimmed: fzf may strip the padding
        table.insert(entries, entry)
      end

      fzf.fzf_exec(entries, {
        prompt = 'Memory> ',
        winopts = { title = ' Memory: ' .. core_utils.format_mem(total) .. ' total ' },
        fzf_opts = {
          ['--no-sort'] = true,
          ['--header'] = '\n<Enter> stop/kill', -- blank line above the hint
        },
        preview = function(items)
          local g = group_of[vim.trim(items[1] or '')]
          if not g then
            return {}
          end
          local lines = {
            string.format(
              '%s  %s  (%d %s)',
              g.name,
              core_utils.format_mem(g.rss),
              #g.procs,
              #g.procs == 1 and 'process' or 'processes'
            ),
            '',
          }
          for _, p in ipairs(g.procs) do
            local tag = p.is_nvim and '  [this nvim]' or ''
            table.insert(
              lines,
              string.format('%6s  pid %-8d%s', core_utils.format_mem(p.rss), p.pid, tag)
            )
            table.insert(lines, '        ' .. p.args)
          end
          return lines
        end,
        actions = {
          ['enter'] = function(selected)
            local g = group_of[vim.trim((selected or {})[1] or '')]
            if not g then
              return
            end
            local function open_menu()
              kill_menu(g, ctx)
            end
            -- closing this picker queues a stopinsert in fzf-lua. opening the
            -- menu right away would land it in normal mode, so wait for that
            -- first (same as fzf-lua's own actions.run_builtin)
            if _G.fzf_lua_stopinsert_hack then
              _G.fzf_lua_stopinsert_hack(open_menu)
            else
              vim.schedule(open_menu)
            end
          end,
        },
      })
    end

    vim.keymap.set('n', '<leader>fm', function()
      open_mem_picker()
    end, { desc = '[F]ind [M]emory usage' })
    vim.keymap.set('n', '<leader>fr', fzf.oldfiles, { desc = '[F]ind [R]ecently viewed' })
    vim.keymap.set('n', '<leader><leader>', fzf.buffers, { desc = '[ ] Find existing buffers' })

    vim.keymap.set('n', '<leader>fn', function()
      find_files { cwd = vim.fn.stdpath 'config', prompt = 'Find Files in Neovim Config> ' }
    end, { desc = '[F]ind [N]eovim files' })

    -- notes_path: my learn-to-code notes repo
    vim.keymap.set('n', '<leader>fl', function()
      if vim.g.local_settings and vim.g.local_settings.notes_path then
        local notes = vim.fn.expand(vim.g.local_settings.notes_path)
        find_files { cwd = notes, prompt = 'Find Code Notes> ' }
      else
        print 'ERROR (fuzzy.lua): notes_path not set'
      end
    end, { desc = '[F]ind [L]earn-to-code notes' })

    vim.keymap.set('n', '<leader>ff', function()
      local roots = marked_roots()
      local o, search_paths = nil, ''
      if not roots then
        o = { cwd = vim.g.start_dir }
      elseif #roots == 1 then
        o = { cwd = roots[1] }
      else
        -- fd takes several search paths after the pattern. the cwd's files
        -- show as ./file , the others relative to the cwd or absolute
        local cwd = vim.fn.getcwd()
        local paths = vim.tbl_map(fzf_libuv.shellescape, relative_roots(roots, cwd))
        search_paths = ' . ' .. table.concat(paths, ' ')
        o = { cwd = cwd, winopts = { title = ' Files in ' .. #roots .. ' marked paths ' } }
      end
      find_files(o, roots, search_paths)
    end, { desc = '[F]ind [F]iles (marked paths)' })

    -- rarely needed, so no keymap: fuzzy find the whole pc from / across every
    -- mount (/home, /mnt drives, /proc, /sys, ...). slow, fd pauses on hide
    vim.api.nvim_create_user_command('FuzzyAll', function()
      -- WARN: don't be an idiot , why do you even need this ?
      fzf.files {
        cwd = '/',
        cmd = files_cmd { all_filesystems = true },
        prompt = 'Find Files in Whole PC> ',
      }
    end, { desc = 'Fuzzy find files across the whole pc from /' })

    -- vim.keymap.set('n', '<leader>fp', function()
    --   local utils_core = require 'core.utils'
    --   local buf = vim.api.nvim_create_buf(false, true)
    --   local width = 60
    --   local height = 1
    --   local row = math.floor((vim.o.lines - height) / 2)
    --   local col = math.floor((vim.o.columns - width) / 2)
    --
    --   local win = vim.api.nvim_open_win(buf, true, {
    --     relative = 'editor',
    --     width = width,
    --     height = height,
    --     row = row,
    --     col = col,
    --     style = 'minimal',
    --     border = 'rounded',
    --     title = ' Search Path ',
    --     title_pos = 'center',
    --   })
    --
    --   vim.api.nvim_win_set_option(win, 'winhl', 'FloatBorder:FzfLuaBorder')
    --   vim.api.nvim_buf_set_option(buf, 'buftype', 'prompt')
    --   vim.fn.prompt_setprompt(buf, '> ')
    --   vim.api.nvim_buf_set_option(buf, 'modified', false)
    --   vim.api.nvim_buf_set_option(buf, 'bufhidden', 'wipe')
    --   vim.cmd 'startinsert'
    --
    --   vim.keymap.set('i', '<CR>', function()
    --     local input = vim.api.nvim_buf_get_lines(buf, 0, -1, false)[1]
    --     input = input:gsub('^> ', '')
    --     vim.api.nvim_win_close(win, true)
    --
    --     local search_path
    --     if input == '' or input == '/' then
    --       search_path = '/'
    --     elseif input == '.' then
    --       search_path = utils_core.get_git_root(true)
    --       if search_path == '' then
    --         search_path = vim.fn.fnamemodify(vim.fn.expand '%:p', ':h')
    --       end
    --     else
    --       local handle = io.popen('zoxide query ' .. input .. ' 2>/dev/null')
    --       if handle then
    --         local result = handle:read '*a'
    --         handle:close()
    --         search_path = result:gsub('%s+$', '')
    --         if search_path == '' then
    --           search_path = vim.fn.expand(input)
    --         end
    --       else
    --         search_path = vim.fn.expand(input)
    --       end
    --     end
    --
    --     if vim.fn.isdirectory(search_path) == 0 then
    --       vim.notify('Path does not exist: ' .. search_path, vim.log.levels.ERROR)
    --       return
    --     end
    --
    --     fzf.files { cwd = search_path, prompt = 'Find Files in: ' .. search_path .. '> ' }
    --     vim.schedule(function()
    --       vim.cmd 'startinsert'
    --     end)
    --   end, { buffer = buf })
    --
    --   vim.keymap.set('i', '<Esc>', function()
    --     vim.api.nvim_win_close(win, true)
    --   end, { buffer = buf })
    -- end, { desc = '[F]ind files in specific [P]ath (with zoxide)' })

    --[[
    **************************************************************************
                         ZOXIDE + FD PICKER (<leader>fe)
    **************************************************************************
    --]]
    -- left: zoxide's folders with their scores , like fzf-lua's own zoxide
    -- picker (:FzfLua zoxide) , but filtered by zoxide itself (`zoxide query
    -- --list`) instead of fzf , so every row is somewhere `e <words>` could go.
    -- the bottom row (where <Enter> goes) is always where `e <query>` in the
    -- shell would take you: the query itself if it's a folder (absolute , ~/..
    -- or relative to the root , shown with 'cd' as its score) , otherwise
    -- zoxide's best match. no match at all -> no rows and the query turns red.
    -- right: folders under the root (fd , 4 deep , one filesystem , same
    -- excludes as <leader>ff) , fuzzy filtered by the query. <Tab> / <S-Tab> put
    -- the next / previous one in the query ("tab-cycling") without refreshing
    -- that list. typing refreshes it again.
    -- <Enter> asks what to do with the folder: ff , fg , fe (chain) , gg , e ,
    -- cd , m. the root is the cwd , or the folder picked when chaining with fe.
    -- fzf runs with its search disabled , our rpc callbacks do the filtering.
    local fzf_shell = require 'fzf-lua.shell'
    local fzf_path = require 'fzf-lua.path'
    local fz_right_max = 500 -- most folders listed on the right
    local fz_procs = {} -- fd of every open / hidden picker , killed when nvim exits
    local fz_ns = vim.api.nvim_create_namespace 'fzf_zoxide_right'
    local open_zoxide -- forward declared , the fe action chains into it

    theme.on_change(function(colors)
      vim.api.nvim_set_hl(0, 'FzZoxideNoMatch', { fg = colors.danger_red, bold = true })
    end)

    vim.api.nvim_create_autocmd('VimLeavePre', {
      group = vim.api.nvim_create_augroup('FzZoxideFdExit', { clear = true }),
      callback = function()
        for proc in pairs(fz_procs) do
          pcall(vim.uv.kill, proc.pid, 'sigkill') -- may be paused (SIGSTOP)
        end
      end,
    })

    -- run `fn` once a picker has closed. closing queues a stopinsert in
    -- fzf-lua , so wait for that first (same as the memory picker above). the
    -- hack (only there when opened from a terminal buffer) runs its callback in
    -- an autocmd , where other autocmds don't fire and oil's buffer stays empty.
    -- schedule_wrap gets `fn` out of it
    local function after_picker_close(fn)
      if _G.fzf_lua_stopinsert_hack then
        _G.fzf_lua_stopinsert_hack(vim.schedule_wrap(fn))
      else
        vim.schedule(fn)
      end
    end

    -- fzf action taking `cmd` , in a bracket pair the command doesn't contain
    local function fzf_action(name, cmd)
      for _, pair in ipairs { { '(', ')' }, { '[', ']' }, { '{', '}' }, { '<', '>' } } do
        if not cmd:find(pair[2], 1, true) then
          return name .. pair[1] .. cmd .. pair[2]
        end
      end
      return name .. '~' .. cmd .. '~'
    end

    -- small centered box listing `items` ({ keys , label }). reads keys until
    -- they spell one item's keys and returns that item. <Esc> , <CR> or q
    -- return nil , <BS> deletes a key , keys that lead nowhere are ignored
    local function key_menu(title, items)
      local keys_width = 0
      for _, item in ipairs(items) do
        keys_width = math.max(keys_width, #item.keys)
      end
      local indent = '   ' -- left margin inside the box
      -- two blank lines above , one below , so the box isn't cramped
      local lines = { '', '' }
      for _, item in ipairs(items) do
        local pad = string.rep(' ', keys_width - #item.keys + 2)
        table.insert(lines, indent .. item.keys .. pad .. item.label)
      end
      vim.list_extend(lines, { '', indent .. '> ', '' })
      local input_row = #lines - 2 -- 0-based row of the '> ' line
      -- room on the right , and never narrower than 52 columns
      local width = math.max(52, vim.fn.strdisplaywidth(title) + 10)
      for _, line in ipairs(lines) do
        width = math.max(width, vim.fn.strdisplaywidth(line) + 18)
      end
      -- but never wider than the screen
      width = math.min(width, vim.o.columns - 4)

      local buf = vim.api.nvim_create_buf(false, true)
      vim.bo[buf].bufhidden = 'wipe'
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
      local ns = vim.api.nvim_create_namespace 'fzf_key_menu'
      for i, item in ipairs(items) do
        local keys_hl = { end_col = #indent + #item.keys, hl_group = 'Title' }
        vim.api.nvim_buf_set_extmark(buf, ns, i + 1, #indent, keys_hl) -- after 2 blank lines
      end
      -- focused , so the cursor sits on the '> ' line instead of in the window
      -- behind the box. focus goes back there when it closes
      local prev_win = vim.api.nvim_get_current_win()
      local win = vim.api.nvim_open_win(buf, true, {
        relative = 'editor',
        width = width,
        height = #lines,
        row = math.floor((vim.o.lines - #lines) / 2) - 1,
        col = math.floor((vim.o.columns - width) / 2),
        style = 'minimal',
        border = 'rounded',
        title = { { ' ' .. title .. ' ', 'FzfLuaTitle' } },
        title_pos = 'center',
        zindex = 60,
      })
      vim.wo[win].winhighlight = 'FloatBorder:FzfLuaBorder,NormalFloat:Normal'

      local cancel = {
        [vim.keycode '<Esc>'] = true,
        [vim.keycode '<CR>'] = true,
        [vim.keycode '<C-c>'] = true,
        q = true,
      }
      local backspace = { [vim.keycode '<BS>'] = true, [vim.keycode '<C-h>'] = true }
      local typed, picked = '', nil
      while true do
        -- trailing space: room for the cursor after the typed keys
        local input = indent .. '> ' .. typed .. ' '
        vim.api.nvim_buf_set_lines(buf, input_row, input_row + 1, false, { input })
        vim.api.nvim_win_set_cursor(win, { input_row + 1, #input - 1 })
        local prompt_hl = { end_col = #indent + 1, hl_group = 'FzfLuaTitle' }
        vim.api.nvim_buf_set_extmark(buf, ns, input_row, #indent, prompt_hl)
        vim.cmd.redraw()
        -- :redraw doesn't move the screen cursor , this puts it on the '> ' line
        pcall(vim.api.nvim__redraw, { win = win, cursor = true, flush = true })
        -- pcall , since <C-c> while waiting raises an interrupt. cursor 'keep':
        -- leave it on the '> ' line (nvim may otherwise move it elsewhere while
        -- waiting). older nvim has no options argument , so fall back
        local ok, key = pcall(vim.fn.getcharstr, -1, { cursor = 'keep' })
        if not ok and not tostring(key):match 'Interrupt' then
          ok, key = pcall(vim.fn.getcharstr)
        end
        if not ok or cancel[key] then
          break
        end
        if backspace[key] then
          typed = typed:sub(1, -2)
        else
          local try, leads_somewhere = typed .. key, false
          for _, item in ipairs(items) do
            if item.keys == try then
              picked = item
            elseif item.keys:sub(1, #try) == try then
              leads_somewhere = true
            end
          end
          if picked then
            break
          end
          if leads_somewhere then
            typed = try
          end
        end
      end
      pcall(vim.api.nvim_win_close, win, true)
      if vim.api.nvim_win_is_valid(prev_win) then
        vim.api.nvim_set_current_win(prev_win)
      end
      return picked
    end

    local function mark_toggle(p)
      local now = marked.toggle(p)
      vim.notify((now and 'Marked: ' or 'Unmarked: ') .. vim.fn.fnamemodify(p, ':~'))
    end

    -- what can be done with a folder picked in <leader>fe (or :Marks). typed
    -- like a keymap. `go`: counts as visiting it , so zoxide's score goes up
    -- the same way `e` would raise it
    local fz_menu = {
      {
        keys = 'ff',
        label = 'find files',
        go = true,
        run = function(p)
          find_files { cwd = p }
        end,
      },
      {
        keys = 'fg',
        label = 'grep',
        go = true,
        run = function(p)
          grep_files { cwd = p }
        end,
      },
      {
        keys = 'fe',
        label = 'zoxide from here',
        go = true,
        run = function(p)
          open_zoxide(p)
        end,
      },
      {
        keys = 'gg',
        label = 'fugitive',
        go = true,
        run = function(p)
          require('lazy').load { plugins = { 'vim-fugitive' } }
          local git_dir = vim.fn.FugitiveExtractGitDir(p)
          if git_dir == '' then
            vim.notify('Not in a git repo: ' .. vim.fn.fnamemodify(p, ':~'), vim.log.levels.WARN)
            return
          end
          -- what :G runs , for that repo instead of the current buffer's
          -- (:Git doesn't take -C). its last argument is the repo to use
          vim.cmd(vim.fn['fugitive#Command'](vim.fn.line '.', -1, 0, 0, '', '', git_dir))
        end,
      },
      {
        keys = 'e',
        label = 'oil',
        go = true,
        run = function(p)
          require('oil').open(p)
        end,
      },
      {
        keys = 'cd',
        label = 'set as cwd',
        go = true,
        run = function(p)
          -- start_dir too: it's what ff / fg search and the cwd mark follows it
          vim.cmd('cd ' .. vim.fn.fnameescape(p))
          vim.g.start_dir = p
          vim.notify('cwd: ' .. vim.fn.fnamemodify(p, ':~'))
        end,
      },
      {
        keys = 'm',
        label = 'mark for ff / fg',
        run = mark_toggle,
      },
    }
    -- an agent chat in that folder , for each installed agent CLI (core/agents/clis.lua):
    -- cc / cr / co for claude , ac / ar / ao for agy
    local agents = require 'core.agents'
    local clis = require 'core.agents.clis'
    for _, name in ipairs(clis.available()) do
      local key = clis.get(name).key
      vim.list_extend(fz_menu, {
        {
          keys = key .. 'c',
          label = 'continue ' .. name .. ' here',
          go = true,
          run = function(p)
            agents.continue(name, p)
          end,
        },
        {
          keys = key .. 'r',
          label = 'resume ' .. name .. ' here',
          go = true,
          run = function(p)
            agents.resume(name, p)
          end,
        },
        {
          keys = key .. 'o',
          label = 'new ' .. name .. ' here',
          go = true,
          run = function(p)
            agents.start(name, { cwd = p })
          end,
        },
      })
    end

    local function fz_menu_open(p)
      local items = {}
      for _, item in ipairs(fz_menu) do
        local copy = vim.deepcopy(item)
        if copy.keys == 'm' and marked.is_marked(p) then
          copy.label = 'unmark for ff / fg'
        end
        table.insert(items, copy)
      end
      local picked = key_menu(vim.fn.fnamemodify(p, ':~'), items)
      if not picked then
        return
      end
      if picked.go then
        pcall(vim.system, { 'zoxide', 'add', '--', p })
      end
      picked.run(p)
    end

    -- one left pane row , formatted like fzf-lua's zoxide picker: the score
    -- right aligned in 8 columns , a tab , then the folder with its parent dimmed
    local function zoxide_row(score, dir)
      local _, dir_hl = utils.ansi_from_hl('FzfLuaDirPart', 'x')
      local _, file_hl = utils.ansi_from_hl('FzfLuaFilePart', 'x')
      local tail, parent = fzf_path.tail(dir), fzf_path.parent(dir)
      if file_hl and #file_hl > 0 then
        tail = file_hl .. tail .. utils.ansi_escseq.clear
      end
      if parent then
        parent = fzf_path.add_trailing(parent)
        if dir_hl and #dir_hl > 0 then
          parent = dir_hl .. parent .. utils.ansi_escseq.clear
        end
      end
      return string.format('%8s\t%s', score, (parent or '') .. tail)
    end

    -- the folder in a selected left pane row
    local function zoxide_row_path(row)
      return row and utils.strip_ansi_coloring(row):match '[^\t]+$'
    end

    -- `zoxide query --list --score` for `words` , leaving out `exclude` (`e`
    -- leaves out the folder you're in). { { score , path } } , best first
    local function zoxide_query(words, exclude)
      local cmd = { 'zoxide', 'query', '--list', '--score', '--exclude', exclude, '--' }
      vim.list_extend(cmd, words)
      local ok, res = pcall(function()
        return vim.system(cmd, { text = true }):wait()
      end)
      local out = {}
      if not ok then
        return out
      end
      for line in (res.stdout or ''):gmatch '[^\r\n]+' do
        local score, dir = line:match '^%s*(%S+)%s+(.+)$'
        if dir then
          table.insert(out, { score = score, path = dir })
        end
      end
      return out
    end

    -- the query as a folder , which is what `e <query>` tries first (a plain
    -- cd): absolute , ~/... or relative to `root`. nil if it isn't one
    local function query_as_dir(query, root)
      local q = vim.trim(query)
      if q == '' then
        return nil
      end
      if q == '~' or q:match '^~[/\\]' then
        q = vim.uv.os_homedir() .. q:sub(2)
      end
      local absolute = q:match '^[/\\]' or q:match '^%a:[/\\]'
      local p = absolute and q or root .. '/' .. q
      if vim.fn.isdirectory(p) == 1 then
        return marked.normalize(p)
      end
    end

    -- draw the right pane (the folder list) into the picker's preview window
    local function fz_render(st)
      local prev = st.previewer
      if not prev or not prev.win or not prev.win:validate_preview() then
        return
      end
      if not (st.buf and vim.api.nvim_buf_is_valid(st.buf)) then
        st.buf = prev:get_tmp_buffer()
      end
      local winid = prev.win.preview_winid
      if vim.api.nvim_win_get_buf(winid) ~= st.buf then
        prev:set_preview_buf(st.buf, true)
      end

      local lines, dim = {}, false
      if not st.dirs then
        lines, dim = { '  searching ...' }, true
      elseif #st.right == 0 then
        lines, dim = { '  no folders match' }, true
      else
        for i, p in ipairs(st.right) do
          lines[i] = (i == st.cycle and '> ' or '  ') .. p
        end
      end
      vim.api.nvim_buf_set_lines(st.buf, 0, -1, false, lines)
      vim.api.nvim_buf_clear_namespace(st.buf, fz_ns, 0, -1)
      if dim then
        local dim_hl = { end_col = #lines[1], hl_group = 'Comment' }
        vim.api.nvim_buf_set_extmark(st.buf, fz_ns, 0, 0, dim_hl)
      else
        for i, p in ipairs(st.right) do
          local parent = p:match '^(.*[/\\])'
          if parent then
            vim.api.nvim_buf_set_extmark(st.buf, fz_ns, i - 1, 2, {
              end_col = 2 + #parent,
              hl_group = 'FzfLuaDirPart',
            })
          end
        end
      end
      if st.cycle > 0 and st.right[st.cycle] then
        vim.api.nvim_buf_set_extmark(st.buf, fz_ns, st.cycle - 1, 0, {
          end_col = 2,
          hl_group = 'FpZoxideArrow',
          line_hl_group = 'TelescopeSelection',
        })
      end
      -- keep the cycled folder in view
      pcall(vim.api.nvim_win_set_cursor, winid, { math.max(st.cycle, 1), 0 })
      prev.win:update_preview_title(' ' .. vim.fn.fnamemodify(st.root, ':~') .. '  <Tab> cycle ')
    end

    -- new right pane list for `query` (fzf --filter over fd's folders). ends
    -- tab-cycling. stale filters are dropped , so a slow one can't win
    local function fz_refresh_right(st, query)
      st.cycle, st.cycle_query, st.right_query = 0, nil, query
      st.filter_seq = st.filter_seq + 1
      if st.filter then
        pcall(st.filter.kill, st.filter, 'sigterm')
        st.filter = nil
      end
      local q = vim.trim(query)
      if not st.dirs or q == '' then
        st.right = st.dirs and vim.list_slice(st.dirs, 1, fz_right_max) or {}
        fz_render(st)
        return
      end
      local seq = st.filter_seq
      local ok, proc = pcall(vim.system, { 'fzf', '--filter', q, '--scheme=path' }, {
        stdin = table.concat(st.dirs, '\n'),
        text = true,
      }, function(res)
        vim.schedule(function()
          if seq ~= st.filter_seq then
            return
          end
          st.filter = nil
          local out = {}
          for line in (res.stdout or ''):gmatch '[^\r\n]+' do
            table.insert(out, line)
            if #out >= fz_right_max then
              break
            end
          end
          st.right = out
          fz_render(st)
        end)
      end)
      st.filter = ok and proc or nil
    end

    -- list every folder under the root once , in the background
    local function fz_start_fd(st)
      local fd = vim.fn.executable 'fd' == 1 and 'fd' or 'fdfind'
      local cmd = {
        fd,
        '--type',
        'd',
        '--hidden',
        '--no-ignore-vcs',
        '--one-file-system', -- don't wander into /proc , other drives ...
        '--max-depth',
        '4',
        '--color',
        'never',
        '--ignore-file',
        fd_ignore_file(),
      }
      st.dirs, st.fd_restart = nil, false
      local proc
      local ok = pcall(function()
        proc = vim.system(cmd, { cwd = st.root, text = true }, function(res)
          vim.schedule(function()
            fz_procs[proc] = nil
            if st.fd ~= proc then
              return -- killed or replaced
            end
            st.fd = nil
            local dirs, depth = {}, {}
            for line in (res.stdout or ''):gmatch '[^\r\n]+' do
              local dir = line:gsub('[/\\]$', '')
              table.insert(dirs, dir)
              depth[dir] = select(2, dir:gsub('[/\\]', ''))
            end
            -- shallow folders first , then by name
            table.sort(dirs, function(a, b)
              if depth[a] ~= depth[b] then
                return depth[a] < depth[b]
              end
              return a < b
            end)
            st.dirs = dirs
            fz_refresh_right(st, st.right_query or '')
          end)
        end)
      end)
      if ok then
        st.fd = proc
        fz_procs[proc] = true
      else
        st.dirs = {}
      end
    end

    -- picker hidden: pause fd like the other pickers' fd (killed on windows ,
    -- no SIGSTOP there , and started again on resume)
    local function fz_pause_fd(st)
      if not st.fd then
        return
      end
      if is_windows then
        pcall(st.fd.kill, st.fd, 'sigterm')
        fz_procs[st.fd] = nil
        st.fd, st.fd_restart = nil, true
      else
        pcall(vim.uv.kill, st.fd.pid, 'sigstop')
        st.fd_paused = true
      end
    end

    local function fz_resume_fd(st)
      if st.fd and st.fd_paused then
        pcall(vim.uv.kill, st.fd.pid, 'sigcont')
      elseif st.fd_restart then
        fz_start_fd(st)
      end
      st.fd_paused = false
    end

    -- picker thrown away: stop everything it started
    local function fz_kill(st)
      if st.fd then
        pcall(vim.uv.kill, st.fd.pid, 'sigkill') -- also ends a paused one
        fz_procs[st.fd] = nil
        st.fd = nil
      end
      if st.filter then
        pcall(st.filter.kill, st.filter, 'sigterm')
        st.filter = nil
      end
    end

    -- previewer whose window shows the folder list. it ignores the focused
    -- row: the list is redrawn whenever it changes (fz_render)
    local function fz_previewer(st)
      local Base = require('fzf-lua.previewer.builtin').base
      local P = Base:extend()
      function P:new(o, opts)
        P.super.new(self, o, opts)
        st.previewer = self
        return self
      end
      function P:should_clear_preview()
        return false
      end
      function P:populate_preview_buf()
        fz_render(st)
      end
      -- the default clears the preview when no row matches , keep the list
      function P:zero()
        return 'ignore'
      end
      -- a constructor instead of the class itself , so fzf-lua doesn't copy it
      return {
        _new = function()
          return function(o, opts)
            return P:new(o, opts)
          end
        end,
      }
    end

    open_zoxide = function(root)
      if vim.fn.executable 'zoxide' ~= 1 then
        vim.notify('zoxide is not installed', vim.log.levels.WARN)
        return
      end
      root = marked.normalize(root or vim.g.start_dir or vim.fn.getcwd())
      local st = { root = root, rows = {}, right = {}, cycle = 0, filter_seq = 0 }
      -- left pane rows for `query` , see the top of this section
      local function compute_rows(query)
        local words = vim.split(vim.trim(query), '%s+', { trimempty = true })
        local target = query_as_dir(query, root)
        local rows = {}
        if target then
          table.insert(rows, zoxide_row('cd', target))
        end
        for _, entry in ipairs(zoxide_query(words, root)) do
          if entry.path ~= target then
            table.insert(rows, zoxide_row(entry.score, entry.path))
          end
        end
        st.rows = rows
      end

      -- shell commands fzf runs , which call back into nvim (fzf-lua's rpc)
      local rows_cmd = fzf_shell.stringify_data(function()
        return st.rows
      end, {}, '')

      local change_cmd = fzf_shell.stringify_data(function(items)
        local query = items[1] or ''
        if not (st.cycle_query and query == st.cycle_query) then
          fz_refresh_right(st, query)
        end
        compute_rows(query)
        -- search is only ever enabled with no rows (so it filters nothing) ,
        -- to show the query in its 'query' color: bold red. disabled , fzf
        -- uses the 'disabled' color , the usual one
        local no_match = #st.rows == 0 and vim.trim(query) ~= ''
        return (no_match and 'enable-search' or 'disable-search')
          .. '+'
          .. fzf_action('reload', rows_cmd)
          .. '+first'
      end, {}, '{q}')

      -- <Tab> / <S-Tab>: put the next / previous right pane folder in the query
      local function cycle_cmd(step)
        return fzf_shell.stringify_data(function()
          local n = #st.right
          if not st.dirs or n == 0 then
            return 'ignore'
          end
          if st.cycle == 0 then
            st.cycle = step > 0 and 1 or n
          else
            st.cycle = (st.cycle - 1 + step) % n + 1
          end
          st.cycle_query = st.right[st.cycle]
          fz_render(st)
          return 'change-query:' .. st.cycle_query
        end, {}, '')
      end

      fz_start_fd(st)

      fzf.fzf_exec(function(cb)
        cb() -- rows come from the start event below , also when resumed
      end, {
        prompt = '> ',
        header = string.format('%8s\t%s', 'score', 'folder'),
        previewer = fz_previewer(st),
        fzf_opts = {
          ['--no-multi'] = true,
          ['--delimiter'] = '[\t]',
          ['--tabstop'] = '4',
          ['--no-sort'] = true, -- keep zoxide's order
          ['--disabled'] = true,
        },
        fzf_colors = {
          ['query'] = { 'fg', 'FzZoxideNoMatch', 'bold' },
          -- the query color the other pickers use: TelescopePromptNormal (the
          -- global 'query') , or fzf's default when that has no color
          ['disabled'] = #(utils.hexcol_from_hl('TelescopePromptNormal', 'fg') or '') > 0
              and { 'fg', 'TelescopePromptNormal' }
            or '-1:bold',
        },
        keymap = {
          fzf = {
            ['start'] = 'transform:' .. change_cmd,
            ['change'] = 'transform:' .. change_cmd,
            ['tab'] = 'transform:' .. cycle_cmd(1),
            ['shift-tab'] = 'transform:' .. cycle_cmd(-1),
          },
        },
        winopts = {
          title = ' Zoxide ',
          -- same as the global ones , plus pausing this picker's own fd
          on_create = function(e)
            vim.keymap.set('t', '<Esc>', '<Esc>', { buffer = true, nowait = true })
            resume_fzf_fd(e.bufnr)
            fz_resume_fd(st)
            if st.fzf_buf ~= e.bufnr then
              st.fzf_buf = e.bufnr
              -- thrown away while hidden: the next picker's on_create runs this
              on_discard[e.bufnr] = function()
                fz_kill(st)
              end
              vim.api.nvim_create_autocmd('BufWipeout', {
                buffer = e.bufnr,
                once = true,
                callback = function()
                  fz_kill(st)
                end,
              })
            end
          end,
          on_close = function()
            pause_fzf_fd()
            fz_pause_fd(st)
          end,
        },
        actions = {
          ['enter'] = function(selected)
            local p = zoxide_row_path((selected or {})[1])
            if p then
              after_picker_close(function()
                fz_menu_open(p)
              end)
            end
          end,
        },
      })
    end

    vim.keymap.set('n', '<leader>fe', function()
      open_zoxide()
    end, { desc = '[F]ind with zoxid[E] (like e in the shell)' })

    --[[
    **************************************************************************
                           :Mark AND :Marks
    **************************************************************************
    --]]
    -- :Mark marks / unmarks the current buffer's folder for ff / fg. in a git
    -- repo it asks which: (1) the repo root or (2) the buffer's folder
    vim.api.nvim_create_user_command('Mark', function()
      local core_utils = require 'core.utils'
      local dir = marked.normalize(core_utils.buffer_dir())
      local root = core_utils.get_git_root(true)
      root = root ~= '' and marked.normalize(root) or nil
      if not root or root == dir then
        mark_toggle(dir)
        return
      end
      local function label(p, what)
        local verb = marked.is_marked(p) and 'unmark ' or 'mark '
        return verb .. what .. '  ' .. vim.fn.fnamemodify(p, ':~')
      end
      local picked = key_menu('Mark', {
        { keys = '1', label = label(root, 'git root'), path = root },
        { keys = '2', label = label(dir, 'file path'), path = dir },
      })
      if picked then
        mark_toggle(picked.path)
      end
    end, { desc = 'Mark / unmark the buffer folder (or git root) for <leader>ff / <leader>fg' })

    -- :Marks lists the marked paths. the cwd is always listed , marked or not.
    -- <C-d> unmarks (or marks the cwd again) , <Enter> opens the <leader>fe actions
    vim.api.nvim_create_user_command('Marks', function()
      local item_of = {} -- row -> marked_paths.list() item

      local function row(item)
        local text = vim.fn.fnamemodify(item.path, ':~')
        if item.is_cwd then
          text = text .. (item.marked and '  (cwd)' or '  (cwd , not marked)')
        end
        return text
      end

      local function lookup(selected)
        return item_of[vim.trim((selected or {})[1] or '')]
      end

      fzf.fzf_exec(function(cb)
        item_of = {}
        for _, item in ipairs(marked.list()) do
          local text = row(item)
          item_of[text] = item
          cb(text)
        end
        cb()
      end, {
        prompt = '> ',
        winopts = { title = ' Marked paths ', height = 0.4, width = 0.6 },
        previewer = false,
        headers = false,
        fzf_opts = {
          ['--no-sort'] = true,
          ['--header'] = '\n<C-d> unmark / mark  <Enter> actions',
        },
        fzf_colors = { ['header'] = { 'fg', 'Comment' } },
        actions = {
          ['enter'] = function(selected)
            local item = lookup(selected)
            if item then
              after_picker_close(function()
                fz_menu_open(item.path)
              end)
            end
          end,
          ['ctrl-d'] = {
            fn = function(selected)
              local item = lookup(selected)
              if item then
                marked.toggle(item.path)
              end
            end,
            reload = true,
          },
        },
      })
    end, { desc = 'List the marked paths <leader>ff / <leader>fg search' })

    --
    vim.keymap.set('n', '<leader>/', function()
      fzf.blines { previewer = false, winopts = { height = 0.40, width = 0.60 } }
    end, { desc = '[/] Fuzzily search in current buffer' })

    vim.keymap.set('n', '<leader>f/', function()
      local open_files = {}
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(buf) then
          local name = vim.api.nvim_buf_get_name(buf)
          if name ~= '' then
            table.insert(open_files, name)
          end
        end
      end
      fzf.live_grep {
        prompt = 'Live Grep in Open Files> ',
        search_paths = open_files,
      }
    end, { desc = '[F]ind [/] in Open Files' })
  end,
}
