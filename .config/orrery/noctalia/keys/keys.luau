-- Key help for orrery's modal keymaps (orrery IDE-029), a prototype.
--
-- orrery opens it on entering a mode and closes it on leaving, with the mode
-- as the panel context:
--   noctalia msg panel-open orrery-config/keys:keys '{"name":"resize-mode","doc":"…","exit":"sticky",
--     "binds":[{"keys":["Left","h"],"command":"grow-left","summary":"…"}],
--     "cancel":["Escape","Ctrl+g"]}'
--
-- It never takes the keyboard: orrery keeps handling the keys.

local KEYS_PX = 300
local COMMAND_PX = 170

local function str(value)
  if type(value) == "string" and value ~= "" then
    return value
  end
  return nil
end

-- A label in a column of fixed width: a label ignores its own width.
local function cell(px, props)
  return ui.row({ width = px }, { ui.label(props) })
end

local function bindRow(bind)
  return ui.row({ gap = 12, align = "center", height = 22 }, {
    cell(KEYS_PX, { text = table.concat(bind.keys or {}, "  "), maxLines = 1, fontWeight = "bold" }),
    cell(COMMAND_PX, { text = str(bind.command) or "λ", maxLines = 1, color = "primary" }),
    ui.label({ text = str(bind.summary) or "", flexGrow = 1, maxLines = 1, fontSize = 11, color = "on_surface_variant" }),
  })
end

local function render(mode, problem)
  local rows = {}
  for _, bind in ipairs(mode and mode.binds or {}) do
    table.insert(rows, bindRow(bind))
  end
  local leave = mode and #(mode.cancel or {}) > 0 and ("leave: " .. table.concat(mode.cancel, "  ")) or ""
  panel.render(ui.column({ padding = 12, gap = 6, align = "stretch" }, {
    ui.row({ gap = 8, align = "center" }, {
      ui.label({ text = (mode and str(mode.name)) or "keys", fontSize = 15, fontWeight = "bold" }),
      ui.label({ text = (mode and str(mode.exit)) or "", fontSize = 11, color = "on_surface_variant" }),
      ui.label({ text = (mode and str(mode.doc)) or "", maxLines = 1, fontSize = 12 }),
      ui.label({
        text = problem or leave,
        flexGrow = 1,
        textAlign = "end",
        maxLines = 1,
        fontSize = 11,
        color = problem and "error" or "on_surface_variant",
      }),
    }),
    ui.column({ gap = 2, align = "stretch" }, rows),
  }))
end

function onOpen(context)
  local mode, err = noctalia.json.decode(context or "")
  if type(mode) ~= "table" then
    render(nil, "bad request: " .. tostring(err or context))
  else
    render(mode)
  end
end
