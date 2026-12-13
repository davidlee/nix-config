-- orrery's picker (orrery IMP-139), a prototype.
--
-- Opened with a request as the panel context:
--   noctalia msg panel-open orrery/picker:pick '{"kind":"window","prompt":"Attach",
--     "source":["orrery","--json","orphans"],"action":["orrery","attach-window"]}'
--
-- It runs SOURCE, shows its items as KIND says, and runs ACTION with the chosen
-- item's designator ("@id") appended: the list | pick | act pipeline, with the
-- pick in a panel. Nothing goes back to the caller.

local ICON_PX = 28
local MAX_ROWS = 80

local request, problem
local items, shown, query, selected = {}, {}, "", 1
local contextNames = {}
local icons = {}
local opens = 0

local function str(value)
  if type(value) == "string" and value ~= "" then
    return value
  end
  return nil
end

local function iconFor(appId)
  if not appId then
    return nil
  end
  if icons[appId] == nil then
    icons[appId] = noctalia.appIconPath(appId, ICON_PX) or false
  end
  return icons[appId] or nil
end

local function contextNamesOf(ids)
  local names = {}
  for _, id in ipairs(ids or {}) do
    table.insert(names, contextNames[id] or id)
  end
  return names
end

-- How each kind of item reads: TEXT is what the query matches, ROW what a row
-- shows, and ORDERS the sorts Tab cycles through, by a numeric FIELD, smallest
-- first. An order whose field the source does not serve is skipped. START is
-- the row selected while the query is empty.
local kinds = {
  window = {
    text = function(w)
      return table.concat({ str(w.title) or "", str(w.app_id) or "", table.concat(contextNamesOf(w.contexts), " ") }, " ")
    end,
    row = function(w)
      local where = contextNamesOf(w.contexts)
      return {
        icon = iconFor(str(w.app_id)),
        glyph = "app-window",
        title = str(w.title) or str(w.app_id) or w.id,
        subtitle = str(w.app_id) or "",
        badge = (#where > 0 and table.concat(where, " · ") or "orphan") .. (w.focused and "  ●" or ""),
      }
    end,
  },
  context = {
    text = function(c)
      return str(c.name) or tostring(c.position)
    end,
    row = function(c)
      return {
        glyph = "layout-grid",
        title = str(c.name) or ("context " .. tostring(c.position)),
        subtitle = tostring(#(c.windows or {})) .. " windows",
        badge = tostring(c.position) .. (c.current and "  ●" or ""),
      }
    end,
    orders = {
      { name = "sequence", label = "In sequence", field = "position" },
      { name = "recent", label = "Most recent", field = "recency", start = 2 },
    },
  },
}

local function kind()
  return request and kinds[request.kind]
end

-- The order chosen for each kind, by name, kept across opens and restarts.
local orderNames = {}

local function ordersPath()
  local dir = noctalia.pluginDataDir()
  return dir and (dir .. "/orders.json")
end

local function loadOrderNames()
  local path = ordersPath()
  local raw = path and noctalia.readFile(path)
  local value = raw and noctalia.json.decode(raw)
  orderNames = type(value) == "table" and value or {}
end

local function saveOrderNames()
  local path = ordersPath()
  if path then
    noctalia.writeFile(path, noctalia.json.encode(orderNames))
  end
end

local function orders()
  local served = {}
  for _, order in ipairs(kind() and kind().orders or {}) do
    if items[1] == nil or type(items[1][order.field]) == "number" then
      table.insert(served, order)
    end
  end
  return served
end

local function currentOrder()
  local served = orders()
  for _, order in ipairs(served) do
    if order.name == orderNames[request.kind] then
      return order
    end
  end
  return served[1]
end

local function cycleOrder()
  local served = orders()
  if #served < 2 then
    return
  end
  local next = served[1]
  for index, order in ipairs(served) do
    if order == currentOrder() then
      next = served[index % #served + 1]
    end
  end
  orderNames[request.kind] = next.name
  saveOrderNames()
end

local function ordered()
  local order = currentOrder()
  if not order then
    return items
  end
  local out = table.clone(items)
  table.sort(out, function(a, b)
    return a[order.field] < b[order.field]
  end)
  return out
end

local function resetSelection()
  local order = currentOrder()
  selected = (query == "" and order and order.start) or 1
end

local function matching()
  local base = ordered()
  if query == "" then
    return base
  end
  local scored = {}
  for index, item in ipairs(base) do
    local score = noctalia.fuzzyScore(query, kind().text(item))
    if score then
      table.insert(scored, { item = item, score = score, index = index })
    end
  end
  table.sort(scored, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.index < b.index
  end)
  local out = {}
  for _, s in ipairs(scored) do
    table.insert(out, s.item)
  end
  return out
end

local function choose()
  local item = shown[selected]
  if not item then
    return
  end
  local argv = table.clone(request.action)
  table.insert(argv, "@" .. item.id)
  noctalia.runAsync(argv)
  panel.close()
end

local function rowKey(index)
  return "row-" .. index .. (index == selected and "|sel" or "")
end

local function rowView(item, index)
  local r = kind().row(item)
  local on = index == selected
  local lead = r.icon and ui.image({ path = r.icon, width = ICON_PX, height = ICON_PX, fit = "contain" })
    or ui.glyph({ name = r.glyph, size = 22, color = "on_surface_variant" })
  return ui.row({
    key = rowKey(index),
    gap = 10,
    align = "center",
    paddingH = 10,
    paddingV = 6,
    radius = 8,
    fill = on and "primary/0.25" or nil,
    onClick = function()
      selected = index
      choose()
    end,
  }, {
    lead,
    ui.column({ gap = 2, flexGrow = 1 }, {
      ui.label({ text = r.title, maxLines = 1, color = on and "primary" or "on_surface" }),
      ui.label({ text = r.subtitle, maxLines = 1, fontSize = 11, color = "on_surface_variant" }),
    }),
    ui.label({ text = r.badge, maxLines = 1, fontSize = 11, color = "on_surface_variant" }),
  })
end

local function render()
  shown = kind() and matching() or {}
  local limit = math.min(#shown, MAX_ROWS)
  selected = math.clamp(selected, math.min(1, limit), limit)
  local rows = {}
  for index = 1, limit do
    table.insert(rows, rowView(shown[index], index))
  end
  panel.render(ui.column({ padding = 12, gap = 8, flexGrow = 1, align = "stretch" }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.label({ text = (request and str(request.prompt)) or "Pick", fontSize = 15, fontWeight = "bold" }),
      ui.label({
        text = (#orders() > 1 and currentOrder()) and (currentOrder().label .. "  ·  Tab") or "",
        fontSize = 11,
        color = "on_surface_variant",
      }),
      ui.label({
        text = problem or (#shown .. " of " .. #items),
        fontSize = 11,
        color = problem and "error" or "on_surface_variant",
        flexGrow = 1,
        textAlign = "end",
        maxLines = 2,
      }),
    }),
    ui.input({
      key = "query-" .. opens,
      value = "",
      placeholder = "Search",
      focus = true,
      flexGrow = 0,
      onChange = function(text)
        query = text
        resetSelection()
        render()
      end,
    }),
    ui.scroll({ key = "rows", flexGrow = 1, gap = 2, align = "stretch", revealKey = rowKey(selected) }, rows),
  }))
end

-- Run ARGV and hand its decoded JSON to TAKE, unless the panel has been opened again since.
local function fetch(argv, take)
  local open = opens
  noctalia.runAsync(argv, function(result)
    if open ~= opens then
      return
    end
    local value, err = nil, nil
    if result.exitCode ~= 0 then
      err = str(result.stderr) or ("exit " .. tostring(result.exitCode))
    else
      value, err = noctalia.json.decode(result.stdout)
    end
    if value == nil then
      problem = table.concat({ table.concat(argv, " "), tostring(err) }, ": ")
    else
      take(value)
    end
    render()
  end)
end

local moves = { up = -1, down = 1, ["ctrl+p"] = -1, ["ctrl+n"] = 1 }

function onKey(chord, pressed)
  if not pressed then
    return
  end
  if moves[chord] then
    selected += moves[chord]
    render()
  elseif chord == "tab" then
    cycleOrder()
    resetSelection()
    render()
  elseif chord == "enter" then
    choose()
  end
end

function onOpen(context)
  opens += 1
  loadOrderNames()
  items, shown, query, selected, problem = {}, {}, "", 1, nil
  local decoded, err = noctalia.json.decode(context or "")
  request = decoded
  if type(request) ~= "table" or not kinds[request.kind]
    or type(request.source) ~= "table" or type(request.action) ~= "table" then
    request = nil
    problem = "bad request: " .. tostring(err or context)
    render()
    return
  end
  if request.kind == "window" then
    fetch({ "orrery", "--json", "contexts" }, function(contexts)
      for _, c in ipairs(contexts) do
        contextNames[c.id] = str(c.name) or tostring(c.position)
      end
    end)
  end
  fetch(request.source, function(value)
    items = value
    resetSelection()
  end)
  render()
end
