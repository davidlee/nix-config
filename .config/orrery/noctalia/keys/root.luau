-- Every key bound at root, in columns under headings (orrery IDE-038), a
-- prototype. orrery opens it on entering root-keys-mode and closes it on
-- leaving, with the groups as the panel context:
--   noctalia msg panel-open orrery-config/keys:root '[{"heading":"Focus",
--     "rows":[{"command":"focus","keys":["Super+← → ↑ ↓"]}]}]'
--
-- It never takes the keyboard: orrery keeps handling the keys.

local COLUMNS = 4
local COLUMN_PX = 465
local KEYS_PX = 245
local ROW_PX = 24
local FONT = 15
local HEADING_LINES = 2 -- a heading and the space above it

-- The lines GROUP takes: one for each key label, and its heading.
local function lines(group)
  local count = HEADING_LINES
  for _, row in ipairs(group.rows) do
    count = count + math.max(1, #row.keys)
  end
  return count
end

-- GROUPS in order, split over at most COUNT columns of about the same length.
-- A group is never split.
local function columns(groups, count)
  local left = 0
  for _, group in ipairs(groups) do
    left = left + lines(group)
  end
  local result, column, used = {}, {}, 0
  for _, group in ipairs(groups) do
    local size = lines(group)
    local share = (used + left) / (count - #result)
    if #column > 0 and #result < count - 1 and used + size / 2 > share then
      table.insert(result, column)
      column, used = {}, 0
    end
    table.insert(column, group)
    used, left = used + size, left - size
  end
  table.insert(result, column)
  return result
end

local function line(keys, command)
  return ui.row({ gap = 10, align = "center", height = ROW_PX }, {
    ui.row({ width = KEYS_PX }, { ui.label({ text = keys, maxLines = 1, fontSize = FONT, fontWeight = "bold" }) }),
    ui.label({ text = command, flexGrow = 1, maxLines = 1, fontSize = FONT, color = "on_surface_variant" }),
  })
end

local function groupLines(group)
  local out = {
    ui.row({ height = ROW_PX * HEADING_LINES, align = "end" }, {
      ui.label({ text = group.heading, fontSize = FONT + 1, fontWeight = "bold", color = "primary" }),
    }),
  }
  for _, row in ipairs(group.rows) do
    for index, keys in ipairs(row.keys) do
      table.insert(out, line(keys, index == 1 and row.command or ""))
    end
  end
  return ui.column({ gap = 0, align = "stretch" }, out)
end

function onOpen(context)
  local groups, err = noctalia.json.decode(context or "")
  if type(groups) ~= "table" then
    panel.render(ui.label({ text = "bad request: " .. tostring(err or context), color = "error" }))
    return
  end
  local drawn = {}
  for _, column in ipairs(columns(groups, COLUMNS)) do
    local out = {}
    for _, group in ipairs(column) do
      table.insert(out, groupLines(group))
    end
    table.insert(drawn, ui.column({ gap = 0, align = "stretch", width = COLUMN_PX }, out))
  end
  panel.render(ui.row({ padding = 16, gap = 24, align = "start" }, drawn))
end
