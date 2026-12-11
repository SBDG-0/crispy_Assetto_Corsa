-- Crispy Setup Loader 0.2.11-csp031-test
-- No setup-file/list listeners, pre-menu loading, or automatic retries.
local config = ac.storage({ safeAutoRestore = false, useLast = false, autoDelay = 1.0 })
local carID = ac.getCarID(0)
local root = ac.getFolder(ac.FolderID.UserSetups) .. '/' .. carID .. '/'
local memory = ac.storage({ preferred = '' }, 'car_' .. carID .. '_')
local preferred = memory.preferred
local entries, selected = {}, 1
local status = 'Waiting for setup menu'
local frame = 0
local firstOpening = false
local observerFrame = -10
local observerCount = 0
local observerID = 'setup_presence_v210'
local observerOpenAttempted = false
local observerActivation = 'not attempted'

local function openObserver()
  observerOpenAttempted = true
  local ok, err = pcall(ac.setWindowOpen, observerID, true)
  observerActivation = ok and 'open requested' or ('open failed: ' .. tostring(err))
end
local pending = nil
-- Capture once per join: toggling the checkbox cannot schedule a late load.
local autoThisJoin = config.safeAutoRestore
local targetThisJoin = config.useLast and 'generic/last.ini' or preferred
local delayThisJoin = config.autoDelay == 0.5 and 0.5 or 1.0
status = autoThisJoin and 'Auto-load armed: waiting for setup-screen observer'
  or 'Auto-load OFF for this join (enable it, then restart the session)' 

local function normalized(path)
  return type(path) == 'string' and path:gsub('\\', '/') or ''
end

local function relativePath(path)
  path = normalized(path)
  local base = normalized(root)
  if path:sub(1, #base):lower() == base:lower() then
    path = path:sub(#base + 1)
  end
  if path == '' or path:sub(1, 1) == '/' or path:find(':', 1, true) then return nil end
  for part in path:gmatch('[^/]+') do
    if part == '..' or part == '.' then return nil end
  end
  return path
end

local function scan()
  local result = {}
  local function add(folder)
    local absolute = root .. folder
    if not io.dirExists(absolute) then return end
    for _, file in ipairs(io.scanDir(absolute, '*.ini') or {}) do
      result[#result + 1] = { path = folder .. '/' .. file, name = folder .. ' / ' .. file }
    end
  end
  add('generic')
  if io.dirExists(root) then
    for _, dir in ipairs(io.scanDir(root, '*') or {}) do
      if dir ~= 'generic' and io.dirExists(root .. dir) then add(dir) end
    end
  end
  table.sort(result, function(a, b) return a.name:lower() < b.name:lower() end)
  entries, selected = result, 1
  local remembered = relativePath(preferred)
  for i, entry in ipairs(entries) do
    if remembered and entry.path:lower() == remembered:lower() then selected = i; break end
  end
end

local function remember(path)
  preferred = path
  memory.preferred = path
end

-- Manual clicks are already user-authorized setup actions. Do not require a
-- historical menu event: scripts can start after that event has happened.
local function loadNow(path, automatic)
  pending = nil
  local relative = relativePath(path)
  if not relative then status = 'No valid remembered setup; choose and remember one'; return end
  if not ac.isSetupAvailableToEdit() then status = 'Setup is not editable'; return end
  if not io.fileExists(root .. relative) then status = 'Setup file missing; refresh the list'; return end
  -- Keep the known manual-button calling context; CSP enforces setup-menu access.
  local ok, loaded = pcall(ac.loadSetup, relative)
  if not ok then status = 'CSP load error: ' .. tostring(loaded); return end
  if loaded ~= true then status = 'CSP rejected load; open the game setup screen and try again'; return end
  if relative:lower() ~= 'generic/last.ini' then remember(relative) end
  status = (automatic and 'Auto-loaded: ' or 'Loaded: ') .. relative
end

-- A SETUP_HIDDEN window is hosted by CSP in the setup screen, independently
-- of the main app window. It draws no controls and performs no load or scan.
-- This replaces onOpenMainMenu, which did not fire in the reported 0.3.1 case.
function script.setupObserver()
  observerFrame = frame
  observerCount = observerCount + 1
  if firstOpening then return end
  if not ac.getSim().isInMainMenu then return end
  firstOpening = true
  if autoThisJoin then
    pending = { path = targetThisJoin, readyAt = os.preciseClock() + delayThisJoin }
    status = 'Setup screen detected; automatic load countdown started'
  end
end

function script.update(dt)
  frame = frame + 1
  -- Secondary windows may start closed. Request activation once, after app
  -- initialization, rather than assuming SETUP_HIDDEN opens the window.
  if not observerOpenAttempted then openObserver() end
  local request = pending
  if not request then return end
  -- Require a recent setup-only heartbeat and an active game menu. The main
  -- app can be closed. Cancel instead of loading after leaving the setup UI.
  if not ac.getSim().isInMainMenu or frame - observerFrame > 2 then
    pending = nil
    status = 'Auto-load cancelled: setup screen closed'
    return
  end
  -- Generic clicks/keyboard capture are not evidence of a setup load/save.
  -- In particular, opening the setup screen must not cancel its countdown.
  local remaining = request.readyAt - os.preciseClock()
  if remaining > 0 then
    status = string.format('Auto-load in %.1f s (leave setup screen open)', remaining)
    return
  end
  -- loadNow consumes pending before the CSP call. There are no retries.
  loadNow(request.path, true)
end

scan()

function script.windowMain()
  ui.text('Crispy Setup Loader 0.2.11 / CSP 0.3.1 test')
  ui.text('Car: ' .. carID)
  ui.textWrapped(status)
  ui.textWrapped('Auto-load this join: ' .. (autoThisJoin and 'ON' or 'OFF') .. ' / delay: ' .. delayThisJoin .. ' s')
  ui.textWrapped('Setup observer calls: ' .. observerCount)
  ui.textWrapped('Observer activation: ' .. observerActivation)
  ui.textWrapped('Observer open: ' .. tostring(ac.isWindowOpen(observerID))
    .. ' / collapsed: ' .. tostring(ac.isWindowCollapsed(observerID)))
  ui.textWrapped('Game menu active: ' .. tostring(ac.getSim().isInMainMenu))
  ui.textWrapped('CSP: ' .. tostring(ac.getPatchVersion()) .. ' / ' .. tostring(ac.getPatchVersionCode()))
  if ui.button('Reopen setup observer') then openObserver() end
  if ui.button('Cancel auto-load this join') then
    firstOpening, pending = true, nil
    status = 'Auto-load cancelled explicitly for this join'
  end
  ui.textWrapped('Join target: ' .. (targetThisJoin ~= '' and targetThisJoin or '(none remembered)'))
  ui.separator()
  if ui.checkbox('Auto-load on first setup opening (next join)', config.safeAutoRestore) then
    config.safeAutoRestore = not config.safeAutoRestore
  end
  if ui.checkbox('Use last.ini for automatic loading (next join)', config.useLast) then
    config.useLast = not config.useLast
  end
  if ui.checkbox('Use 0.5 s delay instead of 1 s (next join)', config.autoDelay == 0.5) then
    config.autoDelay = config.autoDelay == 0.5 and 1.0 or 0.5
  end
  ui.textWrapped('Auto-load runs once after the delay. Wait for it before changing setups in the game, or press Cancel auto-load this join. This main window can be closed. Changes apply next join.')
  ui.separator()
  if #entries > 0 then
    local names = {}
    for i, entry in ipairs(entries) do names[i] = entry.name end
    ui.setNextItemWidth(ui.availableSpaceX())
    selected = ui.combo('##setupList', selected, ui.ComboFlags.None, names)
    local entry = entries[selected]
    if ui.button('Load selected') and entry then loadNow(entry.path, false) end
    ui.sameLine()
    if ui.button('Remember selected') and entry then
      remember(entry.path)
      status = 'Remembered: ' .. entry.name
    end
  else
    ui.textWrapped('No saved setups found for this car.')
  end
  if ui.button('Load remembered') then loadNow(preferred, false) end
  ui.sameLine()
  if ui.button('Refresh list') then scan(); status = 'App list refreshed' end
  if ui.button('Load last.ini') then loadNow('generic/last.ini', false) end
  ui.separator()
  ui.textWrapped('Game saves are not tracked in this build. After saving in the game, refresh this list and explicitly remember your setup. Test build: compatibility requires in-game verification.')
end
