return { -- file icons for oil , fzf-lua and the statusline
  'nvim-tree/nvim-web-devicons',
  opts = {
    -- devicons has no icon for quarto , so .qmd files showed a blank. use its
    -- notebook glyph (same as .ipynb) in quarto's blue
    override_by_extension = {
      qmd = { icon = '\u{e80f}', color = '#75AADB', cterm_color = '74', name = 'Quarto' },
    },
  },
}
