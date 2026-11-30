local api = vim.api
local keys = vim.keymap.set

vim.opt.autoread = true
vim.opt.exrc = false
vim.opt.modeline = false
vim.opt.swapfile = false
vim.opt.wrap = true
vim.opt.linebreak = true
vim.opt.breakindent = true
vim.opt.shiftwidth = 2
vim.opt.mouse = 'a'
vim.opt.showmode = false
vim.opt.showcmd = false
vim.opt.laststatus = 2
vim.opt.fillchars:append({ eob = ' ' })

require('markview').setup({
  preview = { ignore_buftypes = {}, modes = { 'n', 'no', 'c', 'v', 'V' }, map_gx = false },
  markdown = { list_items = { wrap = false, indent_size = 2, shift_width = 2 }, headings = { heading_1 = { sign = '', icon = '' } } },
  markdown_inline = {
    tags = { enable = false },
    hyperlinks = { default = { icon = '' } },
    checkboxes = {
      unchecked = { text = '□' },
      ['/'] = { text = '◩' },
      checked = { text = '✓' },
    },
  },
})

local recovery_path
api.nvim_create_user_command('ChecklistDraft', function()
  print(recovery_path or 'No recovered checklist draft this session')
end, {})

function _G.checklist_help()
  if recovery_path then return ' Disk updated · draft saved · :ChecklistDraft for path' end
  if api.nvim_get_mode().mode:sub(1, 1) == 'i' then
    return ' Esc Preview    ^S Save'
  elseif api.nvim_win_get_width(0) < 68 then
    return ' SPC State  ↵ Link  e Edit  ^S Save  q Quit'
  end
  return ' Space Cycle status   Enter Open link   e Edit   ^S Save   q Quit'
end

vim.opt.statusline = '%{v:lua.checklist_help()}%<%=%m'

local function cycle_status()
  local line = api.nvim_get_current_line()
  local next_state = { [' '] = '/', ['/'] = 'x', x = ' ', X = ' ' }
  local updated, count = line:gsub('^(%s*[-+*]%s+%[)([ /xX])(%])', function(before, state, after)
    return before .. next_state[state] .. after
  end, 1)
  if count ~= 0 then
    api.nvim_set_current_line(updated)
  end
end

local function link_at(row, col)
  local node = vim.treesitter.get_node({ pos = { row, col }, ignore_injections = false })
  while node and node:type() ~= 'inline_link' do
    node = node:parent()
  end
  return node
end

local function jump_to_task(col)
  local line = api.nvim_get_current_line()
  for start, id, stop in line:gmatch('()#([a-z]+)%f[^%w_]()') do
    if start <= col + 1 and col + 1 < stop then
      for i, task in ipairs(api.nvim_buf_get_lines(0, 0, -1, false)) do
        if task:match('^%s*[-+*]%s+%[[ /xX]%]%s+#' .. id .. '%f[^%w_]') then
          vim.cmd("normal! m'")
          api.nvim_win_set_cursor(0, { i, 0 })
          return true
        end
      end
      vim.notify('No task #' .. id .. ' in this checklist')
      return true
    end
  end
end

local function open_link()
  if vim.bo.filetype ~= 'markdown' then
    return
  end
  local cursor = api.nvim_win_get_cursor(0)
  local row = cursor[1] - 1
  local node = link_at(row, cursor[2])
  if not node and jump_to_task(cursor[2]) then return end
  if not node then
    -- A single runbook link is usually at the end of the task row.
    for col in api.nvim_get_current_line():gmatch('()%[') do
      node = link_at(row, col - 1)
      if node then
        break
      end
    end
  end
  if not node then
    vim.notify('No link on this line')
    return
  end
  for child in node:iter_children() do
    if child:type() == 'link_destination' then
      local dest = vim.treesitter.get_node_text(child, 0):gsub('^<(.*)>$', '%1')
      if dest:match('^https?://') then
        vim.ui.open(dest)
      elseif not dest:match('^[%a][%w+.-]*:') then
        local path = dest:match('^[^#]+')
        if not path then
          return
        end
        path = path:gsub('%%(%x%x)', function(hex)
          return string.char(tonumber(hex, 16))
        end)
        if path:sub(1, 1) ~= '/' then
          path = vim.fs.dirname(api.nvim_buf_get_name(0)) .. '/' .. path
        end
        path = vim.fs.normalize(path, { expand_env = false })
        if vim.fn.filereadable(path) == 1 then
          api.nvim_cmd({ cmd = 'edit', args = { path }, mods = { hide = true }, magic = { file = false } }, {})
        else
          vim.notify('Link target not found: ' .. path, vim.log.levels.WARN)
        end
      end
      return
    end
  end
end

-- Concealed Markdown destinations still count toward Neovim's wrap column.
-- Preview link labels in a scratch buffer; all edits and writes use the source.
local source, preview, offsets, rendered_tick
local links = vim.treesitter.query.parse('markdown_inline', '(inline_link (link_text) @label) @link')
local function show_preview()
  source = api.nvim_get_current_buf()
  if vim.bo[source].filetype ~= 'markdown' then return end
  local pos = api.nvim_win_get_cursor(0)
  rendered_tick = api.nvim_buf_get_changedtick(source)
  local lines = api.nvim_buf_get_lines(source, 0, -1, false)
  offsets = {}
  local parser = vim.treesitter.get_parser(source)
  parser:parse(true)
  parser:for_each_tree(function(tree, lang)
    if lang:lang() ~= 'markdown_inline' then return end
    for _, match in links:iter_matches(tree:root(), source) do
      local label, link = match[1][1], match[2][1]
      local row, first, last_row, last = link:range()
      if row == last_row then
        local _, start, _, stop = label:range()
        offsets[row + 1] = offsets[row + 1] or {}
        table.insert(offsets[row + 1], { first = first, last = last, start = start, stop = stop })
      end
    end
  end)
  for row, spans in pairs(offsets) do
    table.sort(spans, function(a, b) return a.first < b.first end)
    local line = lines[row]
    for i = #spans, 1, -1 do
      local v = spans[i]
      line = line:sub(1, v.first) .. line:sub(v.start + 1, v.stop) .. line:sub(v.last + 1)
      if pos[1] == row and pos[2] >= v.first then
        pos[2] = pos[2] >= v.last and pos[2] - (v.last - v.first - v.stop + v.start)
          or v.first + math.max(0, math.min(pos[2], v.stop) - v.start)
      end
    end
    lines[row] = line
  end
  preview = preview or api.nvim_create_buf(false, true)
  vim.bo[preview].modifiable = true
  api.nvim_buf_set_lines(preview, 0, -1, false, lines)
  vim.bo[preview].modifiable = false
  vim.bo[preview].modified = false
  api.nvim_set_current_buf(preview)
  if vim.bo[preview].filetype ~= 'markdown' then
    vim.bo[preview].filetype = 'markdown'
    vim.cmd.Markview('attach')
  end
  api.nvim_win_set_cursor(0, pos)
  vim.cmd.Markview('render')
end

local function show_source()
  if api.nvim_get_current_buf() ~= preview then return end
  local pos = api.nvim_win_get_cursor(0)
  for _, v in ipairs(offsets[pos[1]] or {}) do
    if pos[2] < v.first then break end
    if pos[2] < v.first + v.stop - v.start then
      pos[2] = pos[2] + v.start - v.first
      break
    end
    pos[2] = pos[2] + v.last - v.first - v.stop + v.start
  end
  api.nvim_set_current_buf(source)
  pos[1] = math.min(pos[1], api.nvim_buf_line_count(source))
  api.nvim_win_set_cursor(0, pos)
end

vim.opt.hidden = true
keys('n', '<Space>', function() show_source(); cycle_status(); show_preview() end)
keys('n', '<CR>', function() show_source(); open_link(); show_preview() end)
keys('n', 'e', function() show_source(); vim.cmd.startinsert() end)
keys('n', '<C-s>', function() show_source(); vim.cmd.write(); show_preview() end)
keys('i', '<C-s>', '<Esc><Cmd>write<CR>')
keys('n', 'q', '<Cmd>qall<CR>')
api.nvim_create_autocmd('InsertLeave', { callback = function()
  vim.schedule(function()
    if api.nvim_get_current_buf() == source then show_preview() end
  end)
end })

-- Prefer the externally updated checklist without throwing away a local draft.
api.nvim_create_autocmd('FileChangedShell', { callback = function(event)
  if event.buf ~= source or vim.v.fcs_reason == 'deleted' then
    vim.v.fcs_choice = 'ask'
    return
  end
  if vim.v.fcs_reason == 'conflict' then
    local ok, path = pcall(function()
      local dir = vim.fn.stdpath('state') .. '/drafts'
      vim.fn.mkdir(dir, 'p', 448)
      local fd, name = vim.uv.fs_mkstemp(dir .. '/checklist-XXXXXX')
      assert(fd, name)
      assert(vim.uv.fs_close(fd))
      local lines = api.nvim_buf_get_lines(source, 0, -1, false)
      assert(vim.fn.writefile(lines, name, vim.bo[source].endofline and 's' or 'bs') == 0)
      return name
    end)
    if not ok then
      vim.notify('Could not preserve checklist edits: ' .. path, vim.log.levels.ERROR)
      vim.v.fcs_choice = 'ask'
      return
    end
    recovery_path = path
  end
  vim.v.fcs_choice = 'reload'
end })

-- Focus events are not enough: the checklist must update while the pane is idle.
api.nvim_create_autocmd('VimEnter', {
  once = true,
  callback = function()
    show_preview()
    local timer = assert(vim.uv.new_timer())
    timer:start(1000, 1000, vim.schedule_wrap(function()
      local buf = source
      if api.nvim_get_current_buf() == preview and api.nvim_get_mode().mode == 'n' then
        vim.cmd.checktime(buf)
        if vim.bo[buf].filetype == 'markdown' and api.nvim_buf_get_changedtick(buf) ~= rendered_tick then
          show_source()
          show_preview()
        end
      end
    end))
    api.nvim_create_autocmd('VimLeavePre', {
      once = true,
      callback = function()
        timer:close()
      end,
    })
  end,
})
