-- PROTOTYPE, throwaway (issue #47). Started by run.sh; not installed anywhere.
-- The repo's init.vim is loaded first, so its maps can clash with the explorer
-- exactly as they would after adoption.
local base = vim.env.PROTO_BASE
local variant = vim.env.PROTO_VARIANT
local icons = vim.env.PROTO_ICONS == "1"
local width = 25

local function add(name)
  vim.opt.rtp:prepend(base .. "/plugins/" .. name)
end

vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

vim.cmd("silent source " .. vim.fn.fnameescape(vim.env.PROTO_REPO .. "/nvim/init.vim"))
add("molokai")
vim.cmd.colorscheme("molokai")
vim.cmd("highlight WhitespaceEOL ctermbg=red guibg=red")

if variant == "none" then
  return
end

local name, open, toggle

if icons then
  add("nvim-web-devicons")
end

-- Same git letters in all three, so the comparison is not about glyph choice.
-- M modified, S staged, U untracked, D deleted, R renamed, A added,
-- ! conflict, I ignored.

if variant == "a" then
  name = "A: nvim-tree.lua"
  add("nvim-tree.lua")
  local glyphs = {
    git = {
      unstaged = "M", staged = "S", unmerged = "!", renamed = "R",
      untracked = "U", deleted = "D", ignored = "I",
    },
  }
  if not icons then
    glyphs.folder = { arrow_closed = "▸", arrow_open = "▾" }
  end
  require("nvim-tree").setup({
    view = { width = width },
    filters = { custom = { "^\\.git$" } },
    update_focused_file = { enable = true },
    renderer = {
      root_folder_label = ":t",
      icons = {
        show = { file = icons, folder = icons, folder_arrow = true, git = true },
        glyphs = glyphs,
      },
    },
  })
  local api = require("nvim-tree.api")
  open = function() api.tree.open() end
  toggle = function() api.tree.toggle() end
elseif variant == "b" then
  name = "B: neo-tree.nvim"
  add("plenary.nvim")
  add("nui.nvim")
  add("neo-tree.nvim")
  local components = {
    git_status = {
      symbols = {
        added = "A", modified = "M", deleted = "D", renamed = "R",
        untracked = "U", ignored = "I", unstaged = "", staged = "S", conflict = "!",
      },
    },
  }
  if not icons then
    components.icon = {
      folder_closed = "▸", folder_open = "▾", folder_empty = "▸",
      folder_empty_open = "▾", default = " ",
    }
  end
  require("neo-tree").setup({
    window = { width = width },
    default_component_configs = components,
    filesystem = {
      follow_current_file = { enabled = true },
      use_libuv_file_watcher = true,
      filtered_items = { hide_dotfiles = false, never_show = { ".git" } },
    },
  })
  open = function() vim.cmd("Neotree focus") end
  toggle = function() vim.cmd("Neotree toggle") end
elseif variant == "c" then
  name = "C: snacks.nvim explorer"
  add("snacks.nvim")
  local picker_icons = {
    git = {
      added = "A", modified = "M", deleted = "D", renamed = "R",
      untracked = "U", ignored = "I", staged = "S", unmerged = "!",
    },
  }
  if not icons then
    picker_icons.files = { dir = "▸ ", dir_open = "▾ ", file = "  " }
  end
  require("snacks").setup({
    explorer = { enabled = true },
    picker = {
      enabled = true,
      icons = picker_icons,
      sources = {
        explorer = {
          hidden = true,
          layout = { layout = { width = width, min_width = width } },
        },
      },
    },
  })
  open = function() Snacks.explorer() end
  toggle = open
end

vim.keymap.set("n", "<Space>e", toggle, { desc = "toggle the explorer" })

vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    vim.schedule(function()
      open()
      print(name .. " | Space-e toggle | Ctrl-w w switch window | :qa quit")
    end)
  end,
})
