hl.window_rule({
	name = "suppress-maximize-events",
	match = { class = ".*" },
	suppress_event = "maximize",
})

hl.window_rule({ match = { class = "^io.github.tanaybhomia.Whisp$" }, float = true, size = "800 500", center = true })
hl.window_rule({ match = { class = "^vlc$" }, float = true })
hl.window_rule({ match = { class = "^org.gnome.Loupe$" }, float = true, size = "1200 800", center = true })
hl.window_rule({ match = { class = "^org.pulseaudio.pavucontrol$" }, float = true, size = "920 450", center = true })
hl.window_rule({ match = { class = "^blueman-manager$" }, float = true, size = "700 600", center = true })
hl.window_rule({ match = { class = "^org.gnome.Calculator$" }, float = true, size = "920 450", center = true })
hl.window_rule({ match = { class = "^kitty-floating$" }, float = true, size = "1000 600", center = true })
hl.window_rule({ match = { class = "^xdg-desktop-portal-gtk$" }, float = true, size = "900 600", center = true })
hl.window_rule({
	match = { title = "^Open File|Save As|Save File|.*wants to open.*|.*wants to save.*$" },
	float = true,
	size = "900 600",
	center = true,
})

hl.window_rule({
	match = { class = "^steam$", title = "^Friends List.*$|^Lista de amigos.*$" },
	float = true,
	size = "420 750",
	center = true,
	rounding = 16,
})
hl.window_rule({
	match = { class = "^steam$", title = "^Steam Settings$|^Parámetros.*$|^Settings$" },
	float = true,
	size = "950 680",
	center = true,
	rounding = 16,
})
hl.window_rule({ match = { class = "^steam$", title = "^notificationtoasts_.*$" }, float = true, rounding = 16 })
hl.window_rule({ match = { class = "^steam$", title = "^$" }, rounding = 16 })
hl.window_rule({
	match = { class = "^steam$", title = "^Steam - News$|^Special Offers$|^CD key.*$|^Steam Guard.*$" },
	float = true,
	center = true,
	rounding = 16,
})

hl.window_rule({ match = { title = "^Select a File|Choose wallpaper|Open Folder|Library|File Upload$" }, float = true })
hl.window_rule({ match = { title = "^Minflair Settings$" }, float = true, size = "1200 750", center = true })
hl.window_rule({ match = { title = "^Minflair Keybinds Cheat Sheet$" }, float = true, size = "1100 700", center = true })
hl.window_rule({ match = { title = "^Minflair Package Manager" }, float = true, size = "1300 800", center = true })
hl.window_rule({ match = { title = "^Minflair Pomodoro" }, float = true, size = "1100 700", center = true })

-- Minflair's own layers. The convex HUD's top band (`quickshell`, split T6) resizes with its capsule:
-- `no_anim` as the split's layers below (`animation = "off"` alone still animates a resize, the
-- buffer stretched).
hl.layer_rule({
	match = { namespace = "quickshell" },
	blur = true,
	xray = false,
	ignore_alpha = 0.45,
	animation = "off",
	no_anim = true,
})

-- The convex HUD in several Top layers (its split, perf audit n° 3): their stacking is fixed here, by
-- rule, never by the order Quickshell creates them in (a child window before its parent; a hot
-- reload adds new ones on top). A larger `order` is drawn lower and hit lower; Minflair's own
-- `quickshell` layers stay at 0, on top. Bottom to top: the outside catcher, the panels and the
-- minimap, the frame's bands. No animation (these layers resize: `animation = "off"` alone still
-- animates a resize, the buffer stretched), and as `quickshell` a blur behind what they draw past
-- ignore_alpha; not the catcher, which draws nothing.
-- The one source of these names and orders: the HUD checks the order at load
-- (Core/Utils/HudLayer.js ORDER), toile's session declares nothing when these rules are here (it
-- fills in only for an installed copy that predates them), and tests/test_hud_layers.py checks
-- that all of them agree. Plain names (letters and dashes), joined into one anchored pattern.
local HUD_LAYERS = {
	{ order = 40, blur = false, names = { "minflair-outside" } },
	{ order = 30, blur = true, names = { "minflair-panel-left", "minflair-panel-right", "minflair-panel-bottom", "minflair-minimap" } },
	{ order = 20, blur = true, names = { "minflair-frame-left", "minflair-frame-right", "minflair-frame-bottom" } },
}

for _, group in ipairs(HUD_LAYERS) do
	local rule = {
		match = { namespace = "^(" .. table.concat(group.names, "|") .. ")$" },
		order = group.order,
		no_anim = true,
	}
	if group.blur then
		rule.blur, rule.xray, rule.ignore_alpha = true, false, 0.45
	end
	hl.layer_rule(rule)
end
