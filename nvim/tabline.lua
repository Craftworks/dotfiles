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

-- One tab's part of 'tabline' and its width in cells: at most `width`, unless
-- the window count and the + alone take more, and never more than `left` (at
-- least 4), the cells there are for it.
local function tab_item(tab, width, left)
  local count, modified = 0, false
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
    -- Like the default, leave out popups that are hidden or cannot be entered.
    local config = vim.api.nvim_win_get_config(win)
    if config.focusable and not config.hide then
      count = count + 1
      modified = modified or vim.fn.getbufinfo(vim.api.nvim_win_get_buf(win))[1].changed == 1
    end
  end
  local windows = count > 1 and tostring(count) or ""
  local mark = modified and "+" or ""
  local gap = (windows .. mark) ~= "" and " " or ""
  local highlight = tab == vim.api.nvim_get_current_tabpage() and "%#TabLineSel#" or "%#TabLine#"
  if #windows >= left - 3 then
    -- Like the default, only start a tab whose window count does not fit.
    return highlight .. "%T ", left
  end

  -- %f is the name the default shows, [No Name] and the like included.
  local file = vim.api.nvim_eval_statusline("%f", { winid = label_window(tab), maxwidth = 4096 }).str
  local name = vim.fn.pathshorten(file)
  local used = 1 + #windows + #mark + #gap
  local room = math.max(width - used - 1, 0)
  while vim.fn.strdisplaywidth(name) > room do
    -- With its combining characters: macOS file names have them.
    name = vim.fn.strcharpart(name, 1, #name, true)
  end
  -- The precision of %S counts cells.
  name = vim.fn.printf("%." .. (left - used) .. "S", name .. " ")

  return table.concat({
    highlight,
    "%" .. vim.api.nvim_tabpage_get_number(tab) .. "T ",
    windows ~= "" and "%$Title$" .. windows .. highlight or "",
    mark .. gap,
    (name:gsub("%%", "%%%%")),
  }), used + vim.fn.strdisplaywidth(name)
end

-- The value of 'tabline', evaluated by Neovim at each redraw. Global because
-- the option can only name a global function.
function _G.dotfiles_tabline()
  local tabs = vim.api.nvim_list_tabpages()
  -- The last cell is for the X, which closes the current tab. As in the default
  -- line, a tab's share of the others is rounded to the nearest cell, and tabs
  -- that do not fit are left out on the right.
  local cells = vim.o.columns - 1
  local width = math.max(math.floor((cells + math.floor(#tabs / 2)) / #tabs), 6)
  local line, drawn = "", 0
  for _, tab in ipairs(tabs) do
    if cells - drawn < 4 then
      break
    end
    local item, item_cells = tab_item(tab, width, cells - drawn)
    line, drawn = line .. item, drawn + item_cells
  end
  local close = #tabs > 1 and "%=%#TabLine#%999XX" or ""
  return line .. "%#TabLineFill#%T" .. close
end

vim.o.tabline = "%!v:lua.dotfiles_tabline()"

return { file_windows = file_windows }
