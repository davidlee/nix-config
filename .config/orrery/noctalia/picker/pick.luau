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
local INDENT_PX = 18
local CARET_PX = 16
local MAX_ROWS = 80

local request, problem
local items, shown, query, selected = {}, {}, "", 1
local contextNames = {}
local windowsById = {}
local collapsed = {}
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

-- A tree item (`orrery --json tree`) carries its rule, title, weight and focus
-- only in its TEXT, the line `orrery tree` prints. These read them back out.
local function treeLabel(item)
  local label = item.text:gsub("^%s*%*?%s*", ""):gsub("%s+×[%d.]+$", "")
  return label
end

local function treeWeight(item)
  local weight = item.text:match("×([%d.]+)$")
  return weight and ("×" .. weight) or ""
end

local function treeFocused(item)
  return item.kind == "window" and item.text:match("^%s*%*") ~= nil
end

local function treeText(item)
  local w = windowsById[item.id] or {}
  return table.concat({ str(w.title) or treeLabel(item), str(w.app_id) or "" }, " ")
end

-- Whether a collapsed container hides ITEM.
local function folded(item)
  local parent = item.parent
  while parent do
    if collapsed[parent.id] then
      return true
    end
    parent = parent.parent
  end
  return false
end

-- The tree's rows: with no query, every item no collapsed container hides;
-- with one, the matching windows and their containers, in tree order.
local function treeRows(all)
  local wanted = {}
  if query ~= "" then
    for _, item in ipairs(all) do
      if item.kind == "window" and noctalia.fuzzyScore(query, treeText(item)) then
        local node = item
        while node and not wanted[node] do
          wanted[node] = true
          node = node.parent
        end
      end
    end
  end
  local rows = {}
  for _, item in ipairs(all) do
    if wanted[item] or (query == "" and not folded(item)) then
      table.insert(rows, item)
    end
  end
  return rows
end

-- Whether ITEM can collapse: any container but the root, which would only
-- hide everything.
local function collapsible(item)
  return item.kind == "container" and item.parent ~= nil
end

-- Collapses every container but the root (STATE true), or expands every one (STATE nil). The selection stays on ITEM, or
-- moves to the container that now hides it.
local function foldAll(state)
  return function(item)
    if state then
      for _, each in ipairs(items) do
        if collapsible(each) then
          collapsed[each.id] = true
        end
      end
    else
      collapsed = {}
    end
    local target = item
    while query == "" and folded(target) do
      target = target.parent
    end
    return target
  end
end

-- Steps from row INDEX to the next container among the shown ROWS, down for
-- STEP 1 and up for -1, wrapping. Stays put when there is no other.
local function containerStep(step)
  return function(_, rows, index)
    for offset = 1, #rows - 1 do
      local row = rows[(index - 1 + step * offset) % #rows + 1]
      if row.kind == "container" then
        return row
      end
    end
    return rows[index]
  end
end

-- How each kind of item reads: TEXT is what the query matches, ROW what a row
-- shows, and ORDERS the sorts Tab cycles through, by a numeric FIELD, smallest
-- first. An order whose field the source does not serve is skipped. START is
-- the row selected while the query is empty.
--
-- A kind may also have LOOKUP, a second query fetched on open for ROW to read;
-- LOAD, which turns the source's JSON into items; ROWS, which replaces the
-- order and the fuzzy ranking; FIRST, the row ROWS selects first; and KEYS,
-- handlers by chord for the selected item. A handler returns the item to
-- select after it, or nil when the key does nothing there (then Enter picks
-- and Tab cycles the order, as for every kind).
local kinds = {
  window = {
    lookup = {
      argv = { "orrery", "--json", "contexts" },
      take = function(contexts)
        for _, c in ipairs(contexts) do
          contextNames[c.id] = str(c.name) or tostring(c.position)
        end
      end,
    },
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
  -- The current context's tree. Containers start expanded; a query opens the
  -- containers of every match. Enter on a window picks it.
  tree = {
    lookup = {
      argv = { "orrery", "--json", "windows" },
      take = function(windows)
        for _, w in ipairs(windows) do
          windowsById[w.id] = w
        end
      end,
    },
    -- Drops the context's own line and links each item to its parent: the
    -- nearest earlier item one level up, since the tree comes depth first.
    load = function(value)
      local out, path = {}, {}
      for _, item in ipairs(value) do
        if item.kind ~= "context" then
          path[item.depth + 1] = item
          item.parent = path[item.depth]
          table.insert(out, item)
        end
      end
      return out
    end,
    rows = treeRows,
    first = function(rows)
      for index, item in ipairs(rows) do
        if item.kind == "window" and (query ~= "" or treeFocused(item)) then
          return index
        end
      end
      return nil
    end,
    row = function(item)
      if item.kind == "container" then
        return {
          depth = item.depth,
          caret = collapsible(item) and ((query == "" and collapsed[item.id]) and "chevron-right" or "chevron-down") or nil,
          glyph = "layout-columns",
          title = treeLabel(item),
          subtitle = "",
          badge = treeWeight(item),
        }
      end
      local w = windowsById[item.id] or {}
      return {
        depth = item.depth,
        icon = iconFor(str(w.app_id)),
        glyph = "app-window",
        title = str(w.title) or treeLabel(item),
        subtitle = str(w.app_id) or "",
        badge = treeWeight(item) .. (treeFocused(item) and "  ●" or ""),
      }
    end,
    keys = {
      -- Toggle a container (the root stays open); a window falls through to a pick.
      enter = function(item)
        if collapsible(item) then
          collapsed[item.id] = not collapsed[item.id] or nil
        end
        return item.kind == "container" and item or nil
      end,
      -- Expand a collapsed container, else step to its first child.
      right = function(item, rows, index)
        if item.kind ~= "container" then
          return nil
        end
        if query == "" and collapsed[item.id] then
          collapsed[item.id] = nil
          return item
        end
        local next = rows[index + 1]
        return (next and next.parent == item) and next or nil
      end,
      ["shift+left"] = foldAll(true),
      ["shift+right"] = foldAll(nil),
      tab = containerStep(1),
      ["shift+tab"] = containerStep(-1),
      -- Collapse an expanded container, else step to the parent.
      left = function(item)
        if collapsible(item) and query == "" and not collapsed[item.id] then
          collapsed[item.id] = true
          return item
        end
        return item.parent
      end,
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
  local order, first = currentOrder(), kind() and kind().first
  selected = (first and first(kind().rows(items))) or (query == "" and order and order.start) or 1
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

-- The rows to show: the kind's own, or its items ordered and ranked.
local function visibleItems()
  local k = kind()
  if not k then
    return {}
  end
  return k.rows and k.rows(items) or matching()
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

local press -- a chord on the selected row, defined with the keys below

local function rowKey(index)
  return "row-" .. index .. (index == selected and "|sel" or "")
end

local function rowView(item, index)
  local r = kind().row(item)
  local on = index == selected
  local cells = {}
  if r.depth then
    table.insert(cells, ui.box({ width = r.depth * INDENT_PX, height = 1 }))
    table.insert(cells, r.caret and ui.glyph({ name = r.caret, size = CARET_PX, width = CARET_PX, color = "on_surface_variant" })
      or ui.box({ width = CARET_PX, height = 1 }))
  end
  table.insert(cells, r.icon and ui.image({ path = r.icon, width = ICON_PX, height = ICON_PX, fit = "contain" })
    or ui.glyph({ name = r.glyph, size = 22, color = "on_surface_variant" }))
  table.insert(cells, ui.column({ gap = 2, flexGrow = 1 }, {
    ui.label({ text = r.title, maxLines = 1, color = on and "primary" or "on_surface" }),
    ui.label({ text = r.subtitle, maxLines = 1, fontSize = 11, color = "on_surface_variant" }),
  }))
  table.insert(cells, ui.label({ text = r.badge, maxLines = 1, fontSize = 11, color = "on_surface_variant" }))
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
      press("enter")
    end,
  }, cells)
end

local function render()
  shown = visibleItems()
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

-- What a chord does when the kind's handler does not act.
local defaults = {
  enter = choose,
  tab = function()
    cycleOrder()
    resetSelection()
    render()
  end,
}

-- The kind's handler for CHORD, where it acts on the selected row; else the default.
press = function(chord)
  local handler = kind() and kind().keys and kind().keys[chord]
  local target = handler and shown[selected] and handler(shown[selected], shown, selected)
  if target then
    shown = visibleItems()
    selected = table.find(shown, target) or selected
    render()
  elseif defaults[chord] then
    defaults[chord]()
  end
end

function onKey(chord, pressed)
  if not pressed then
    return
  end
  if moves[chord] then
    selected += moves[chord]
    render()
  else
    press(chord)
  end
end

function onOpen(context)
  opens += 1
  loadOrderNames()
  items, shown, query, selected, problem = {}, {}, "", 1, nil
  windowsById, collapsed = {}, {}
  local decoded, err = noctalia.json.decode(context or "")
  request = decoded
  if type(request) ~= "table" or not kinds[request.kind]
    or type(request.source) ~= "table" or type(request.action) ~= "table" then
    request = nil
    problem = "bad request: " .. tostring(err or context)
    render()
    return
  end
  local lookup = kind().lookup
  if lookup then
    fetch(lookup.argv, lookup.take)
  end
  fetch(request.source, function(value)
    items = kind().load and kind().load(value) or value
    resetSelection()
  end)
  render()
end
