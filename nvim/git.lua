-- mini.diff and Neogit settings. init.vim sources this file from next to
-- itself, only in Neovim with the plugins installed.

local MiniDiff = require("mini.diff")

-- Marks on lines not yet staged, from git's index. mini.diff's default maps
-- stay: gh / gH apply and reset hunks, [h ]h [H ]H move between them.
MiniDiff.setup({ view = { style = "sign" } })

-- The whole file's diff in place, toggled. A buffer mini.diff does not follow,
-- such as the file tree, has no diff, and the key does nothing there.
vim.keymap.set("n", "<Space>d", function()
  if MiniDiff.get_buf_data(0) ~= nil then
    MiniDiff.toggle_overlay(0)
  end
end, { silent = true, desc = "Toggle the diff overlay" })

-- Neogit opens in a tab of its own (its default kind). No optional
-- integrations: no diff viewer, log pager or picker is installed.
require("neogit").setup({})

vim.keymap.set("n", "<Space>g", "<Cmd>Neogit<CR>", { silent = true })
