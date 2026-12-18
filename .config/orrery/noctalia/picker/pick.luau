-- orrery's picker (orrery IMP-139), a prototype.
--
-- Opened with a request as the panel context:
--   noctalia msg panel-open orrery/picker:pick '{"kind":"window","prompt":"Attach",
--     "source":["orrery","--json","orphans"],"action":["orrery","attach-window"]}'
--
-- It runs SOURCE, shows its items as KIND says, and runs ACTION with the chosen
-- item's designator ("@id") appended: the list | pick | act pipeline, with the
-- pick in a panel. Nothing goes back to the caller. An optional DELETE (argv)
-- runs the same way on Delete, and the panel stays open over SOURCE fetched again.
-- With "preview":true, opened as orrery/picker:pick-preview (the wide panel), a
-- kind that can shows the selected item's image beside the list (IMP-147).

local ICON_PX = 28
local INDENT_PX = 18
local CARET_PX = 16
local MAX_ROWS = 80
-- Rows have fixed heights, so the list's height is known from its rows: two
-- lines (title and subtitle) or one (a row with no subtitle).
local TWO_LINE_PX = 46
local ONE_LINE_PX = 30
local ROW_GAP_PX = 2
local LIST_SLACK_PX = 16 -- the scroll's own inset, found by trying
local LIST_MAX_PX = 1240 -- what fits in the manifest's max_height, less the header
-- A kind with a preview shows the selected item's image beside the list, in
-- the wide panel (pick-preview). The list keeps the narrow panel's width.
local LIST_PX = 736
local PREVIEW_MIN_PX = 600
local SETTLE_S = "0.12" -- the selection must rest this long before a capture

local request, problem
local items, shown, query, selected = {}, {}, "", 1
local contextNames = {}
local windowsById = {}
local collapsed = {}
local icons = {}
local opens = 0
local listPx -- the list's height, fixed when the source arrives
local previewOf, previewPath -- the preview target last asked for, and its image file
local captures = 0 -- counts capture requests; a later one supersedes the rest
-- noctalia caches an image by its path, so no name may come back, even after a
-- reload resets CAPTURES: names carry the time the script loaded.
local LOADED = tostring(os.time())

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

-- The preview target of window W, the arguments of ./preview: its
-- foreign-toplevel identifier and the size it took (0 when not known, which
-- keeps the capture whole); nil without an identifier.
local function windowTarget(w)
  local identifier = str(w.identifier)
  return identifier and table.concat({ "window", identifier, tostring(w.width or 0), tostring(w.height or 0) }, " ")
end

-- The preview target of the box (a context's area or a container's rect) ID
-- names, composed by ./preview from its windows.
local function boxTarget(id)
  return "box " .. id
end

-- A window no context holds.
local function orphan(w)
  return #(w.contexts or {}) == 0
end

local currentContext -- the current context's id, from the window kind's lookup

-- A window minimised in the current context, itself or by a container around it.
local function minimisedHere(w)
  return table.find(w.minimised or {}, currentContext) ~= nil
end

-- How a row marks an item out of sight, by the state's name: the lead dims, and
-- the badge names the state in the state's colour. Orphan and minimised rows
-- of every kind read alike.
local OUT_OF_SIGHT = { orphan = "tertiary", minimised = "secondary" }

local function outOfSight(row, state, badge)
  state = state or nil
  row.muted = state ~= nil
  row.badge = state and (badge ~= "" and badge .. "  " or "") .. state or badge
  row.badgeColor = state and OUT_OF_SIGHT[state]
  return row
end

local function contextNamesOf(ids)
  local names = {}
  for _, id in ipairs(ids or {}) do
    table.insert(names, contextNames[id] or id)
  end
  return names
end

-- A tree item (`orrery --json tree`) carries its rule, title, weight, width,
-- focus and whether it is minimised only in its TEXT, the line `orrery tree`
-- prints: a focus `*`, the label, then the marks `  ×W`, `  width X` and
-- `  minimised`, each optional, in that order. This reads them back onto ITEM
-- (promotion candidate: the marks as fields of the tree query).
local function parseTreeLine(item)
  local text = item.text
  item.focused = item.kind == "window" and text:match("^%s*%*") ~= nil
  item.minimised = text:match("%s+minimised$") ~= nil
  text = text:gsub("%s+minimised$", ""):gsub("%s+width [%d.]+$", "")
  local weight = text:match("%s+×([%d.]+)$")
  item.weight = weight and ("×" .. weight) or ""
  item.label = text:gsub("%s+×[%d.]+$", ""):gsub("^%s*%*?%s*", "")
end

-- Whether ITEM is out of sight: minimised itself, or in a minimised container.
local function treeMinimised(item)
  local node = item
  while node do
    if node.minimised then
      return true
    end
    node = node.parent
  end
  return false
end

local function treeText(item)
  local w = windowsById[item.id] or {}
  return table.concat({ str(w.title) or item.label, str(w.app_id) or "" }, " ")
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
-- shows, and VIEWS what Tab cycles through. A view sorts by a numeric FIELD,
-- smallest first, keeps only the items KEEP accepts, or both; a view whose
-- field the source does not serve is skipped. A view's START is the row
-- selected while the query is empty.
--
-- A kind may also have LOOKUP, a second query fetched on open for ROW to read;
-- LOAD, which turns the source's JSON into items; ROWS, which replaces the
-- view and the fuzzy ranking; FIRST, the row ROWS selects first; and KEYS,
-- handlers by chord for the selected item. A handler returns the item to
-- select after it, or nil when the key does nothing there (then Enter picks,
-- Tab cycles the view and Delete runs the request's DELETE, as for every kind).
local kinds = {
  window = {
    lookup = {
      argv = { "orrery", "--json", "contexts" },
      take = function(contexts)
        for _, c in ipairs(contexts) do
          contextNames[c.id] = str(c.name) or tostring(c.position)
          if c.current then
            currentContext = c.id
          end
        end
      end,
    },
    text = function(w)
      return table.concat({ str(w.title) or "", str(w.app_id) or "", table.concat(contextNamesOf(w.contexts), " ") }, " ")
    end,
    preview = windowTarget,
    row = function(w)
      return outOfSight({
        icon = iconFor(str(w.app_id)),
        glyph = "app-window",
        title = str(w.title) or str(w.app_id) or w.id,
        subtitle = str(w.app_id) or "",
      }, (orphan(w) and "orphan") or (minimisedHere(w) and "minimised") or nil,
        table.concat(contextNamesOf(w.contexts), " · ") .. (w.focused and "  ●" or ""))
    end,
    views = {
      { name = "all", label = "All windows" },
      { name = "orphans", label = "Orphans only", keep = orphan },
      { name = "minimised", label = "Minimised here", keep = minimisedHere },
    },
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
    preview = function(c)
      return boxTarget(c.id)
    end,
    views = {
      { name = "sequence", label = "In sequence", field = "position" },
      { name = "recent", label = "Most recent", field = "recency", start = 2 },
    },
  },
  -- The current context's tree. Containers start expanded; a query opens the
  -- containers of every match. Enter on a window picks it.
  tree = {
    lookup = {
      argv = { "orrery", "--json", "windows-with-identifier" },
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
          parseTreeLine(item)
          table.insert(out, item)
        end
      end
      return out
    end,
    rows = treeRows,
    -- A window row's capture, from the lookup; a container's windows, composed.
    preview = function(item)
      if item.kind == "container" then
        return boxTarget(item.id)
      end
      return windowTarget(windowsById[item.id] or {})
    end,
    first = function(rows)
      for index, item in ipairs(rows) do
        if item.kind == "window" and (query ~= "" or item.focused) then
          return index
        end
      end
      return nil
    end,
    row = function(item)
      local w = windowsById[item.id] or {}
      local row = item.kind == "container" and {
        caret = collapsible(item) and ((query == "" and collapsed[item.id]) and "chevron-right" or "chevron-down") or nil,
        glyph = "layout-columns",
        title = item.label,
      } or {
        icon = iconFor(str(w.app_id)),
        glyph = "app-window",
        title = str(w.title) or item.label,
        subtitle = str(w.app_id) or "",
      }
      row.depth = item.depth
      -- The pill sits on the minimised item; everything inside it dims too.
      outOfSight(row, item.minimised and "minimised", item.weight .. (item.focused and "  ●" or ""))
      row.muted = treeMinimised(item)
      return row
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
      -- Delete runs on a window only: a container stays.
      delete = function(item)
        return item.kind ~= "window" and item or nil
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

-- The view chosen for each kind, by name, kept across opens and restarts.
local viewNames = {}

local function viewsPath()
  local dir = noctalia.pluginDataDir()
  return dir and (dir .. "/views.json")
end

local function loadViewNames()
  local path = viewsPath()
  local raw = path and noctalia.readFile(path)
  local value = raw and noctalia.json.decode(raw)
  viewNames = type(value) == "table" and value or {}
end

local function saveViewNames()
  local path = viewsPath()
  if path then
    noctalia.writeFile(path, noctalia.json.encode(viewNames))
  end
end

local function views()
  local served = {}
  for _, view in ipairs(kind() and kind().views or {}) do
    if not view.field or items[1] == nil or type(items[1][view.field]) == "number" then
      table.insert(served, view)
    end
  end
  return served
end

local function currentView()
  local served = views()
  for _, view in ipairs(served) do
    if view.name == viewNames[request.kind] then
      return view
    end
  end
  return served[1]
end

local function cycleView()
  local served = views()
  if #served < 2 then
    return
  end
  local next = served[1]
  for index, view in ipairs(served) do
    if view == currentView() then
      next = served[index % #served + 1]
    end
  end
  viewNames[request.kind] = next.name
  saveViewNames()
end

-- The items as the current view has them: kept, then sorted.
local function viewed()
  local view = currentView()
  if not view then
    return items
  end
  local out = {}
  for _, item in ipairs(items) do
    if not view.keep or view.keep(item) then
      table.insert(out, item)
    end
  end
  if view.field then
    table.sort(out, function(a, b)
      return a[view.field] < b[view.field]
    end)
  end
  return out
end

local function resetSelection()
  local view, first = currentView(), kind() and kind().first
  selected = (first and first(kind().rows(items))) or (query == "" and view and view.start) or 1
end

local function matching()
  local base = viewed()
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

-- The rows to show: the kind's own, or its items as viewed and ranked.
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

local function rowHeight(r)
  return r.subtitle and TWO_LINE_PX or ONE_LINE_PX
end

-- The height of ROWS as a list, up to what the panel holds. Fixed while the
-- panel is open: it is centred, so a resize moves the search box.
local function listHeight(rows)
  local px = LIST_SLACK_PX
  for index = 1, math.min(#rows, MAX_ROWS) do
    px += rowHeight(kind().row(rows[index])) + ROW_GAP_PX
  end
  return math.min(px, LIST_MAX_PX)
end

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
  local leadOpacity = r.muted and 0.5 or 1 -- opacity keeps its last value, so always set
  table.insert(cells, r.icon and ui.image({ path = r.icon, width = ICON_PX, height = ICON_PX, fit = "contain", opacity = leadOpacity })
    or ui.glyph({ name = r.glyph, size = 22, color = "on_surface_variant", opacity = leadOpacity }))
  table.insert(cells, ui.column({ gap = 2, flexGrow = 1 }, {
    ui.label({ text = r.title, maxLines = 1, color = on and "primary" or "on_surface" }),
    r.subtitle and ui.label({ text = r.subtitle, maxLines = 1, fontSize = 11, color = "on_surface_variant" }) or nil,
  }))
  table.insert(cells, ui.label({ text = r.badge, maxLines = 1, fontSize = 11, color = r.badgeColor or "on_surface_variant" }))
  return ui.row({
    key = rowKey(index),
    height = rowHeight(r),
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

local function removeFile(path)
  if path then
    noctalia.runAsync({ "rm", "-f", path })
  end
end

-- Shows PATH as the preview, removing the image it replaces.
local function setPreview(path)
  if path ~= previewPath then
    removeFile(previewPath)
    previewPath = path
  end
end

local render

-- Makes the image TARGET names (see windowTarget) once the selection has
-- rested on it, unless the selection or the panel moves on first; with none,
-- clears the preview. Each image gets a new file name.
local function requestPreview(target)
  captures += 1
  local ticket, open = captures, opens
  local current = function()
    return ticket == captures and open == opens
  end
  if not target then
    setPreview(nil)
    return
  end
  noctalia.runAsync({ "sleep", SETTLE_S }, function()
    if not current() then
      return
    end
    local path = noctalia.pluginDataDir() .. "/preview-" .. LOADED .. "-" .. ticket .. ".jpg"
    local argv = string.split(target, " ")
    table.insert(argv, 1, noctalia.pluginDir() .. "/preview")
    table.insert(argv, path)
    noctalia.runAsync(argv, function(result)
      if not current() then
        removeFile(path)
        return
      end
      setPreview(result.exitCode == 0 and path or nil)
      render()
    end)
  end)
end

-- Whether to show the selected item's preview: the request asks for one (and
-- opens the wide panel), and the kind can make one.
local function previewing()
  return request ~= nil and request.preview == true and kind().preview ~= nil
end

-- The list, beside the selected item's preview when previewing.
local function body(list)
  if not previewing() then
    return list
  end
  -- Follows the target, not the row: a lookup arriving after the source
  -- gives the same row one.
  local item = shown[selected]
  local target = item and kind().preview(item)
  if target ~= previewOf then
    previewOf = target
    requestPreview(target)
  end
  return ui.row({ gap = 12, flexGrow = 1, align = "stretch" }, {
    ui.column({ width = LIST_PX, align = "stretch" }, { list }),
    ui.column({ flexGrow = 1, align = "center", justify = "center", radius = 8, fill = "surface_container" }, {
      previewPath and ui.image({ path = previewPath, width = 800, height = math.max(listPx or 0, PREVIEW_MIN_PX), fit = "contain" })
        or ui.label({ text = target and "…" or "", color = "on_surface_variant" }),
    }),
  })
end

render = function()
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
        text = (#views() > 1 and currentView()) and (currentView().label .. "  ·  Tab") or "",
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
    -- A column holds the list's height: noctalia sizes a scroll by its rows alone.
    body(ui.column({ height = previewing() and math.max(listPx or 0, PREVIEW_MIN_PX) or listPx, flexGrow = 1, align = "stretch" }, {
      ui.scroll({ key = "rows", flexGrow = 1, gap = ROW_GAP_PX, align = "stretch", revealKey = rowKey(selected) }, rows),
    })),
  }))
end

-- The source's JSON as the kind's items.
local function loadItems(value)
  items = kind().load and kind().load(value) or value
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

-- Delete: run the request's DELETE on the selected item, then fetch the
-- source again. The panel stays open, and the selection stays on its row.
local function deleteSelected()
  local item = shown[selected]
  if not (item and request.delete) then
    return
  end
  local argv = table.clone(request.delete)
  table.insert(argv, "@" .. item.id)
  noctalia.runAsync(argv, function()
    fetch(request.source, loadItems)
  end)
end

-- What a chord does when the kind's handler does not act.
local defaults = {
  enter = choose,
  tab = function()
    cycleView()
    resetSelection()
    render()
  end,
  delete = deleteSelected,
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
  loadViewNames()
  items, shown, query, selected, problem = {}, {}, "", 1, nil
  windowsById, collapsed, listPx = {}, {}, nil
  previewOf = nil
  setPreview(nil)
  local decoded, err = noctalia.json.decode(context or "")
  request = decoded
  if type(request) ~= "table" or not kinds[request.kind]
    or type(request.source) ~= "table" or type(request.action) ~= "table"
    or (request.delete ~= nil and type(request.delete) ~= "table") then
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
    loadItems(value)
    listPx = listHeight(visibleItems())
    resetSelection()
  end)
  render()
end
