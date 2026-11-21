-- focus.lua: macOS / Windows-like focus for Minflair.
--
-- What it does:
--   * A click focuses and raises a window; hovering never steals focus.
--   * SUPER + arrows go to the nearest window in that direction, tiled or
--     floating, on any monitor. Nothing in that direction: nothing happens.
--   * A maximized or fullscreen window STAYS maximized when another window of
--     its workspace gets the focus: that window is shown on top of it, at its
--     own size. Focus the maximized window again (click, arrows)
--     and everything shown over it goes behind it: tiled windows back to
--     their exact tile slot, floating windows hidden until focused again (arrows).
--   * Closing a window gives the focus back to the one used just before.
--   * SUPER + W: a window that starts floating takes a 16:9 size, centered.
--   * SUPER + P: back in the tiles, filling its slot.
--
-- How the "on top of a maximized window" part works: Hyprland only draws
-- floating windows over a fullscreen/maximized one, so a tiled window that is
-- brought forward is floated temporarily ("lifted") and re-tiled in its
-- original slot when the maximized window gets the focus back.

local M = {}

hl.config({
	misc = {
		-- 0 = a tiled window asking for focus does not knock the maximized one
		-- out of its state. This file decides what comes forward instead.
		on_focus_under_fullscreen = 0,
		-- An app that asks to be shown (link opened from a terminal...) comes
		-- to the front, like on macOS / Windows.
		focus_on_activate = true,
	},
	input = {
		-- After closing a window, focus the most recently used one.
		focus_on_close = 2,
	},
	binds = {
		movefocus_cycles_fullscreen = false,
	},
})

-- address -> { ws = workspace name, sib = sibling address|nil, dir = "l"|"r"|"u"|"d", seq = order }
local lifted = {}
local seq = 0
-- Set while this file dispatches, so its own events are ignored.
local busy = false

local function sel(w)
	return "address:" .. w.address
end

local function run(d)
	hl.dispatch(d)
end

local function rect(w)
	local a, s = w.at, w.size
	return { x = a.x or a[1], y = a.y or a[2], w = s.x or s[1], h = s.y or s[2] }
end

local function center(r)
	return r.x + r.w / 2, r.y + r.h / 2
end

local function find(address)
	for _, w in ipairs(hl.get_windows()) do
		if w.address == address then
			return w
		end
	end
end

-- The maximized / fullscreen window of a workspace, if any.
local function cover(ws)
	if ws and ws.has_fullscreen then
		return ws.fullscreen_window
	end
end

local function tiled_on(wsname, except)
	local out = {}
	for _, w in ipairs(hl.get_workspace_windows(wsname)) do
		if not w.floating and w.address ~= except and (w.fullscreen or 0) == 0 then
			out[#out + 1] = w
		end
	end
	return out
end

-- Side of `r` relative to `ref` (where r sits next to ref).
local function side(r, ref)
	if r.x >= ref.x + ref.w - 2 then
		return "r"
	elseif r.x + r.w <= ref.x + 2 then
		return "l"
	elseif r.y >= ref.y + ref.h - 2 then
		return "d"
	end
	return "u"
end

-- Float a tiled window over the maximized one, remembering its tile slot.
local function lift(w, fs)
	local ws = w.workspace.name
	local before = {}
	for _, t in ipairs(tiled_on(ws, w.address)) do
		before[t.address] = rect(t)
	end
	local mine = rect(w)

	-- Find the tile this one was split from: a neighbour that, together with
	-- it, forms one rectangle. Failing that, the neighbour sharing the longest
	-- edge. Re-tiling next to it with the same side restores the slot.
	local near = 24 -- gaps between tiles
	local function close(a, b)
		return math.abs(a - b) <= near
	end
	local sib, sibrect, bestshare
	for _, t in ipairs(tiled_on(ws, w.address)) do
		local r = before[t.address]
		local share = 0
		if close(r.x + r.w, mine.x) or close(mine.x + mine.w, r.x) then
			share = math.min(r.y + r.h, mine.y + mine.h) - math.max(r.y, mine.y)
			if close(r.y, mine.y) and close(r.h, mine.h) then
				share = share + 1e6
			end
		elseif close(r.y + r.h, mine.y) or close(mine.y + mine.h, r.y) then
			share = math.min(r.x + r.w, mine.x + mine.w) - math.max(r.x, mine.x)
			if close(r.x, mine.x) and close(r.w, mine.w) then
				share = share + 1e6
			end
		end
		if share > 0 and (not bestshare or share > bestshare) then
			sib, sibrect, bestshare = t, r, share
		end
	end
	-- No tiled neighbour (only the maximized window left): place by screen side.

	run(hl.dsp.window.float({ action = "set", window = sel(w) }))
	-- Keep exactly the tile's size and place (not the last floating size).
	run(hl.dsp.window.resize({ x = mine.w, y = mine.h, window = sel(w) }))
	run(hl.dsp.window.move({ x = mine.x, y = mine.y, window = sel(w) }))

	local cx, cy = center(mine)
	local dir
	if sib then
		dir = side(mine, sibrect)
	else
		-- Only the maximized window is left in the layout: place by screen side.
		local fx, fy = center(rect(fs))
		local dx, dy = cx - fx, cy - fy
		if math.abs(dx) >= math.abs(dy) then
			dir = dx >= 0 and "r" or "l"
		else
			dir = dy >= 0 and "d" or "u"
		end
	end
	seq = seq + 1
	lifted[w.address] = { ws = ws, sib = sib and sib.address, dir = dir, seq = seq }
end

-- Put a lifted window back in its tile slot, keeping the maximized window
-- (if any) maximized. Runs inside one Lua call, so no frame shows the
-- intermediate states.
local function retile(address, refocus)
	local info = lifted[address]
	lifted[address] = nil
	local w = find(address)
	if not (w and info and w.floating) then
		return
	end
	local prev = hl.get_active_window()
	local fs = cover(w.workspace)
	local mode = fs and fs.fullscreen
	if fs then
		-- The fullscreen dispatcher acts on the focused window only.
		run(hl.dsp.focus({ window = sel(fs) }))
		run(hl.dsp.window.fullscreen({ mode = mode == 2 and "fullscreen" or "maximized", action = "unset" }))
	end
	local sib = info.sib and find(info.sib)
	if not (sib and not sib.floating and sib.workspace.name == w.workspace.name) then
		sib = fs
	end
	if sib then
		run(hl.dsp.focus({ window = sel(sib) }))
		run(hl.dsp.layout("preselect " .. info.dir))
	end
	run(hl.dsp.window.float({ action = "unset", window = sel(w) }))
	if fs then
		run(hl.dsp.focus({ window = sel(fs) }))
		run(hl.dsp.window.fullscreen({ mode = mode == 2 and "fullscreen" or "maximized", action = "set" }))
	end
	refocus = refocus or (not fs and prev)
	if refocus and find(refocus.address) then
		run(hl.dsp.focus({ window = sel(refocus) }))
	end
end

-- Last lifted goes back first: each window's sibling is then already tiled.
local function retile_workspace(wsname, refocus)
	local order = {}
	for address, info in pairs(lifted) do
		if info.ws == wsname then
			order[#order + 1] = { address = address, seq = info.seq }
		end
	end
	table.sort(order, function(a, b)
		return a.seq > b.seq
	end)
	for _, item in ipairs(order) do
		retile(item.address, refocus)
	end
end

-- Send the floating windows shown over a maximized/fullscreen window back
-- behind it, as a click on a maximized window does on macOS / Windows.
-- Re-applying the fullscreen state is what tells Hyprland to hide them;
-- focusing one of them later (arrows) brings it forward again.
local function bury(fs)
	fs = fs and find(fs.address)
	if not fs or (fs.fullscreen or 0) == 0 then
		return
	end
	local shown = false
	for _, w in ipairs(hl.get_workspace_windows(fs.workspace.name)) do
		if w.address ~= fs.address and w.allowed_over_fullscreen and not w.pinned then
			shown = true
		end
	end
	if not shown then
		return
	end
	local mode = fs.fullscreen == 2 and "fullscreen" or "maximized"
	run(hl.dsp.focus({ window = sel(fs) }))
	run(hl.dsp.window.fullscreen({ mode = mode, action = "unset" }))
	run(hl.dsp.window.fullscreen({ mode = mode, action = "set" }))
end

-- Drop bookkeeping that no longer matches reality (window closed, moved,
-- unfloated by hand, or its maximized window is gone).
local function sweep()
	busy = true
	local single, whole = {}, {}
	for address, info in pairs(lifted) do
		local w = find(address)
		if not w or not w.floating then
			lifted[address] = nil
		elseif w.workspace.name ~= info.ws or (w.fullscreen or 0) > 0 then
			single[#single + 1] = address
		elseif not cover(w.workspace) then
			whole[info.ws] = true
		end
	end
	for _, address in ipairs(single) do
		retile(address)
	end
	for wsname in pairs(whole) do
		retile_workspace(wsname)
	end
	busy = false
end

local function later(fn)
	hl.timer(fn, { timeout = 1, type = "oneshot" })
end

-- Bring a window to the front and give it the keyboard focus.
function M.present(w)
	if not w then
		return
	end
	busy = true
	local fs = cover(w.workspace)
	if fs and fs.address ~= w.address and not w.floating and not w.pinned then
		lift(w, fs)
	elseif fs and fs.address == w.address then
		retile_workspace(w.workspace.name)
		bury(fs)
	end
	run(hl.dsp.focus({ window = sel(w) }))
	run(hl.dsp.window.bring_to_top())
	busy = false
end

-- Share of the usable screen width a window takes when it starts floating.
local FLOAT_WIDTH = 0.7

-- Size a floating window to 16:9 and center it on its monitor, inside the
-- area left by the bar and the screen margins.
local function float_16_9(w)
	local m = w.monitor
	if not m then
		return
	end
	local scale = m.scale or 1
	local res = type(m.reserved) == "table" and m.reserved or {}
	local left, right = res.left or 0, res.right or 0
	local top, bottom = res.top or 0, res.bottom or 0
	local mw = m.size.width / scale - left - right
	local mh = m.size.height / scale - top - bottom
	local width = mw * FLOAT_WIDTH
	local height = width * 9 / 16
	if height > mh * 0.9 then
		height = mh * 0.9
		width = height * 16 / 9
	end
	width, height = math.floor(width), math.floor(height)
	local x = math.floor(m.position.x + left + (mw - width) / 2)
	local y = math.floor(m.position.y + top + (mh - height) / 2)
	run(hl.dsp.window.resize({ x = width, y = height, window = sel(w) }))
	run(hl.dsp.window.move({ x = x, y = y, window = sel(w) }))
end

-- SUPER + W. A window that starts floating gets a 16:9 size, centered.
-- A window shown over a maximized one already floats: it becomes a real
-- floating window (16:9, centered) instead of going back into the tiles
-- behind the maximized window.
function M.toggle_float()
	local w = hl.get_active_window()
	if not w then
		return
	end
	busy = true
	if lifted[w.address] then
		lifted[w.address] = nil
		float_16_9(w)
	elseif w.floating then
		run(hl.dsp.window.float({ action = "unset" }))
	else
		run(hl.dsp.window.float({ action = "set" }))
		float_16_9(find(w.address) or w)
		run(hl.dsp.window.bring_to_top())
	end
	busy = false
end

-- SUPER + P. Put the focused window back in the tiles, filling its slot:
-- out of floating, out of maximized/fullscreen, out of pseudo-tiling.
function M.tile()
	local w = hl.get_active_window()
	if not w then
		return
	end
	busy = true
	if lifted[w.address] then
		-- Shown over a maximized window: back to its own tile slot.
		retile(w.address)
		busy = false
		return
	end
	if (w.fullscreen or 0) > 0 then
		run(hl.dsp.window.fullscreen({ mode = w.fullscreen == 2 and "fullscreen" or "maximized", action = "unset" }))
	end
	if w.floating then
		run(hl.dsp.window.float({ action = "unset" }))
	end
	-- Hyprland can only toggle pseudo-tiling and does not report it: toggle,
	-- and undo the toggle if the window did not grow (it was not pseudo).
	w = find(w.address)
	if w and not w.floating then
		local before = rect(w)
		run(hl.dsp.window.pseudo())
		local after = rect(find(w.address))
		if after.w * after.h <= before.w * before.h then
			run(hl.dsp.window.pseudo())
		end
	end
	busy = false
end

-- ## Directional focus

local function visible_windows()
	local out = {}
	for _, w in ipairs(hl.get_windows()) do
		local ws = w.workspace
		if w.mapped and not w.hidden and ws and not ws.special and ws.active then
			out[#out + 1] = w
		end
	end
	return out
end

function M.focus_dir(dir)
	local cur = hl.get_active_window()
	if not cur then
		run(hl.dsp.focus({ monitor = dir }))
		return
	end
	local c = rect(cur)
	local cx, cy = center(c)
	local horizontal = dir == "l" or dir == "r"
	local sign = (dir == "r" or dir == "d") and 1 or -1

	-- A maximized window spans the whole screen, so it is "in every direction".
	-- Only aim at it when nothing else lies that way.
	local best, bestscore, under, underscore
	for _, w in ipairs(visible_windows()) do
		local covering = (w.fullscreen or 0) > 0
		if w.address ~= cur.address then
			local r = rect(w)
			local wx, wy = center(r)
			local primary = ((horizontal and wx - cx) or (wy - cy)) * sign
			if primary > 1 then
				-- Distance across the axis; 0 when the two windows overlap on it.
				local gap
				if horizontal then
					gap = math.max(0, r.y - (c.y + c.h), c.y - (r.y + r.h))
				else
					gap = math.max(0, r.x - (c.x + c.w), c.x - (r.x + r.w))
				end
				-- Prefer windows that line up, then the most recently used one.
				local offset = math.abs(horizontal and (wy - cy) or (wx - cx))
				local score = primary + gap * 3 + offset * 0.25 + (w.focus_history_id or 0) * 0.01
				if covering then
					if not underscore or score < underscore then
						under, underscore = w, score
					end
				elseif not bestscore or score < bestscore then
					best, bestscore = w, score
				end
			end
		end
	end

	best = best or under
	if best then
		M.present(best)
	else
		run(hl.dsp.focus({ monitor = dir }))
	end
end

-- ## Events

hl.on("window.active", function(w)
	if busy or not w then
		return
	end
	local fs = cover(w.workspace)
	if fs and fs.address == w.address then
		-- The maximized window is back in front: everything shown over it
		-- goes behind it.
		later(function()
			busy = true
			retile_workspace(w.workspace.name)
			bury(w)
			busy = false
		end)
	elseif w.floating then
		run(hl.dsp.window.bring_to_top())
	end
end)

hl.on("window.open", function(w)
	if busy or not w then
		return
	end
	-- A new tiled window opened under a maximized one: show it on top.
	later(function()
		local nw = find(w.address)
		if nw and not nw.floating then
			local fs = cover(nw.workspace)
			if fs and fs.address ~= nw.address and nw.workspace.active then
				M.present(nw)
			end
		end
	end)
end)

for _, ev in ipairs({ "window.close", "window.destroy", "window.fullscreen", "window.move_to_workspace" }) do
	hl.on(ev, function()
		if not busy and next(lifted) then
			later(sweep)
		end
	end)
end

hl.on("window.update_state", function(w, changes)
	if busy or not w or not changes or changes.float == nil then
		return
	end
	-- A lifted window tiled again by hand (SUPER + W): it is the user's now.
	-- (Lifting itself also reports a float change; the window is floating then.)
	local now = lifted[w.address] and find(w.address)
	if now and not now.floating then
		lifted[w.address] = nil
	end
end)

-- For debugging from `hyprctl repl`.
MinflairFocus = M
M._lifted = lifted

return M
