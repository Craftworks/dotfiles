-- File explorer (nvim-tree) settings. init.vim sources this file from next to
-- itself, only in Neovim with the plugins installed.

local api = require("nvim-tree.api")

-- nvim-tree's default maps, except that <C-k> (info) waits for a second key, so
-- that the repo's <C-k><C-k> works here too.
local function on_attach(buf)
  api.map.on_attach.default(buf)
  vim.keymap.set("n", "<C-k>", api.node.show_info_popup, { buffer = buf, desc = "nvim-tree: Info" })
end

-- Icons need a Nerd Font in the terminal, which only the user's side knows:
-- LC_HAS_NERD_FONT=1 shows them (docs/adr/0004). Without the variable only
-- macOS local has them; Neovide opened from Finder gets no shell variables.
local function has_nerd_font()
  local value = vim.env.LC_HAS_NERD_FONT
  if value == nil or value == "" then
    return vim.fn.has("mac") == 1 and vim.g.dotfiles_profile == "local"
  end
  return value == "1"
end

local icons = has_nerd_font()
-- Git status as letters, readable without colour or a Nerd Font. A deleted
-- file has no row; its parent directory carries the D.
local glyphs = {
  git = {
    unstaged = "M",
    staged = "S",
    untracked = "U",
    deleted = "D",
    renamed = "R",
    unmerged = "!",
    ignored = "I",
  },
}
if not icons then
  -- The defaults for these are Nerd Font characters.
  glyphs.folder = { arrow_closed = "▸", arrow_open = "▾" }
  glyphs.bookmark = "*"
end

local width = 18
-- Neovim widens the current window to 'winwidth' (default 20), the tree too.
vim.o.winwidth = width

require("nvim-tree").setup({
  on_attach = on_attach,
  disable_netrw = true,
  -- nvim-tree's own handling of directory buffers puts the tree in place of
  -- the editor window; a directory given at startup is handled below instead.
  hijack_directories = { enable = false },
  view = { width = width },
  tab = { sync = { open = true, close = true } },
  -- Show dotfiles and git-ignored files; U toggles the .git filter.
  filters = { git_ignored = false, custom = { "^\\.git$" } },
  update_focused_file = { enable = true },
  renderer = {
    -- The directory's name only: the full path is cut off at this width.
    root_folder_label = ":t",
    -- A name cut off at this width is shown whole while the cursor is on it.
    full_name = true,
    icons = { show = { file = icons, folder = icons }, glyphs = glyphs },
  },
})

vim.keymap.set("n", "<Space>e", "<Cmd>NvimTreeToggle<CR>", { silent = true })

local group = vim.api.nvim_create_augroup("dotfiles-tree", { clear = true })

-- `nvim <dir>`: the directory becomes the cwd, shown in the sidebar beside an
-- empty editor window.
vim.api.nvim_create_autocmd("VimEnter", {
  group = group,
  nested = true,
  callback = function()
    local dir = vim.api.nvim_buf_get_name(0)
    if vim.fn.isdirectory(dir) ~= 1 then
      return
    end
    local dir_buf = vim.api.nvim_get_current_buf()
    vim.cmd.cd(vim.fn.fnameescape(dir))
    vim.cmd.enew()
    vim.api.nvim_buf_delete(dir_buf, {})
    api.tree.open()
    vim.cmd.wincmd("p")
  end,
})

-- The current tab's windows that show an ordinary file: not the tree, help,
-- quickfix, a terminal or a floating window.
local function file_windows()
  return vim.tbl_filter(function(win)
    return vim.api.nvim_win_get_config(win).relative == ""
      and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
  end, vim.api.nvim_tabpage_list_wins(0))
end

-- Runs fn once the command being executed, and any prompt of it, is over.
local function after_command(fn)
  vim.api.nvim_create_autocmd("SafeState", {
    group = group,
    callback = function()
      -- SafeState also fires at a confirm or hit-enter prompt (mode "r").
      if vim.api.nvim_get_mode().mode:sub(1, 1) == "r" then
        return false
      end
      vim.schedule(fn)
      return true
    end,
  })
end

-- :q, :wq and `confirm quit` close one window, so a tree would stay behind
-- alone. Before the last file window of a tab goes, its tree is closed, and
-- Neovim then treats that window as it would without a tree, unsaved changes
-- included.
vim.api.nvim_create_autocmd("QuitPre", {
  group = group,
  callback = function()
    local win = vim.api.nvim_get_current_win()
    local files = file_windows()
    if vim.bo.filetype == "NvimTree" then
      -- Quitting the tree window closes the tree as q does: in every tab.
      if #files > 0 then
        after_command(function()
          if not vim.api.nvim_win_is_valid(win) then
            api.tree.close()
          end
        end)
      end
    elseif #files == 1 and files[1] == win and api.tree.is_visible() then
      api.tree.close_in_this_tab()
      -- Still here: the quit was refused or cancelled.
      after_command(function()
        if vim.api.nvim_win_is_valid(win) and vim.api.nvim_get_current_win() == win then
          api.tree.toggle({ focus = false, find_file = true })
        end
      end)
    end
  end,
})
