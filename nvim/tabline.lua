-- The tab line: Neovim's default one, except that a tab with the cursor in the
-- file tree is named after a file of that tab. Loading this file turns it on;
-- it needs no plugin. tree.lua loads it and shares its file_windows.

-- The windows of a tab (a tabpage handle; 0 is the current one) that show an
-- ordinary file: not the tree, help, quickfix, a terminal or a floating window.
local function file_windows(tab)
  return vim.tbl_filter(function(win)
    return vim.api.nvim_win_get_config(win).relative == ""
      and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
  end, vim.api.nvim_tabpage_list_wins(tab))
end

-- The window a tab is named after: its current one. For the tree it is the file
-- window used before it, else the tab's first file window, if there is one.
local function label_window(tab)
  local current = vim.api.nvim_tabpage_get_win(tab)
  if vim.bo[vim.api.nvim_win_get_buf(current)].filetype ~= "NvimTree" then
    return current
  end
  local files = file_windows(tab)
  local number = vim.api.nvim_tabpage_get_number(tab)
  local previous = vim.fn.win_getid(vim.fn.tabpagewinnr(number, "#"), number)
  return vim.tbl_contains(files, previous) and previous or files[1] or current
end

-- One tab's part of 'tabline', at most `width` cells wide unless the window
-- count and the + alone take more.
local function tab_item(tab, width)
  local count, modified = 0, false
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
    -- Like the default, leave out popups that cannot be entered.
    if vim.api.nvim_win_get_config(win).focusable then
      count = count + 1
      modified = modified or vim.fn.getbufinfo(vim.api.nvim_win_get_buf(win))[1].changed == 1
    end
  end
  local windows = count > 1 and tostring(count) or ""
  local mark = modified and "+" or ""
  local gap = (windows .. mark) ~= "" and " " or ""

  -- %f is the name the default shows, [No Name] and the like included.
  local file = vim.api.nvim_eval_statusline("%f", { winid = label_window(tab), maxwidth = 4096 }).str
  local name = vim.fn.pathshorten(file)
  local room = math.max(width - #windows - #mark - #gap - 2, 0)
  while vim.fn.strdisplaywidth(name) > room do
    name = vim.fn.strcharpart(name, 1)
  end

  local highlight = tab == vim.api.nvim_get_current_tabpage() and "%#TabLineSel#" or "%#TabLine#"
  return table.concat({
    highlight,
    "%" .. vim.api.nvim_tabpage_get_number(tab) .. "T ",
    windows ~= "" and "%$Title$" .. windows .. highlight or "",
    mark .. gap,
    (name:gsub("%%", "%%%%")),
    " ",
  })
end

-- The value of 'tabline', evaluated by Neovim at each redraw. Global because
-- the option can only name a global function.
function _G.dotfiles_tabline()
  local tabs = vim.api.nvim_list_tabpages()
  -- The last cell is for the X, which closes the current tab. Tabs that do not
  -- fit are cut off on the right.
  local width = math.max(math.floor((vim.o.columns - 1) / #tabs), 6)
  local items = vim.tbl_map(function(tab)
    return tab_item(tab, width)
  end, tabs)
  local close = #tabs > 1 and "%=%#TabLine#%999XX" or ""
  return table.concat(items) .. "%<%#TabLineFill#%T" .. close
end

vim.o.tabline = "%!v:lua.dotfiles_tabline()"

return { file_windows = file_windows }
