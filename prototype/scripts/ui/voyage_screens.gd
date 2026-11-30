class_name VoyageScreens
extends RefCounted
## The Weekly Voyage screens: the week's twist, hearts and five stages before playing, and the result of a
## stage. The screen manager (main.gd) provides the shared helpers, so `m` is left untyped on purpose.

const BROWN := Color("6b4a2f")
const SOFT := Color("8a5a30")

var m  # the screen manager (main.gd)


func _init(main) -> void:
	m = main


func _panel(box: VBoxContainer) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.parchment_style())
	box.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	panel.add_child(inner)
	return inner


func _line(inner: VBoxContainer, text: String, size: int, color: Color, bold: bool = false) -> Label:
	var l: Label = m._label(text, size, color, HORIZONTAL_ALIGNMENT_CENTER, bold, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(l)
	return l


## The hearts of the week: full ones left, empty ones spent.
func _hearts(left: int, total: int) -> Control:
	var c := Control.new()
	c.name = "hearts"
	c.set_meta("left", left)
	c.custom_minimum_size = Vector2(0, 34)
	c.draw.connect(func() -> void:
		for k in total:
			var at := Vector2(c.size.x / 2.0 + (k - (total - 1) / 2.0) * 38.0, 17.0)
			var fill := Color("ef476f") if k < left else Color(0.42, 0.3, 0.2, 0.35)
			c.draw_circle(at + Vector2(-6.0, -4.0), 8.0, fill)
			c.draw_circle(at + Vector2(6.0, -4.0), 8.0, fill)
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-13.6, -1.0), at + Vector2(13.6, -1.0), at + Vector2(0.0, 14.0)]), fill))
	return c


func _reward_text(number: int) -> String:
	var reward: Dictionary = Voyage.REWARDS.get(number, {})
	if reward.has("doubloons"):
		return Lang.t("%d Doubloons") % int(reward["doubloons"])
	if reward.has("chest"):
		return str(PackConfig.chest(reward["chest"])["name"])
	return ""


## One of the five stages: its number, picture, reward and whether it is done.
func _stage_row(week: int, k: int, cleared: int) -> PanelContainer:
	var done := k < cleared
	var next := k == cleared
	var plate := PanelContainer.new()
	var fill := Color(0.16, 0.24, 0.14, 0.94) if done else Color(0.2, 0.12, 0.07, 0.94 if next else 0.72)
	var style := UiKit.panel_style(fill, UiKit.GOLD if next else Color("a8743f"), 3, 12)
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	plate.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	plate.add_child(row)
	var words: Label = m._label("%d. %s" % [k + 1, Lang.t(Stages.picture(Voyage.stages(week)[k])["name"])], 17,
		UiKit.CREAM, HORIZONTAL_ALIGNMENT_LEFT, true, false)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.clip_text = true
	row.add_child(words)
	var prize := _reward_text(k + 1)
	if prize != "":
		var reward: Label = m._label(prize, 13, UiKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, true, false)
		reward.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(reward)
	var mark: Label = m._label(Lang.t("done") if done else "", 13, Color("9be08a"), HORIZONTAL_ALIGNMENT_RIGHT, true, false)
	mark.autowrap_mode = TextServer.AUTOWRAP_OFF
	mark.custom_minimum_size = Vector2(52, 0)
	row.add_child(mark)
	return plate


func show_start() -> void:
	var state := SaveData.voyage()
	var week := int(state["week"])
	var kind := Voyage.twist(week)
	var cleared := int(state["cleared"])
	var box: VBoxContainer = m._new_screen(8)
	var ribbon := RibbonLabel.new("Weekly Voyage", 38)
	ribbon.custom_minimum_size = Vector2(0, 80)
	box.add_child(ribbon)
	var inner := _panel(box)
	_line(inner, Lang.t("Week %d  -  ends Sunday night") % (week % 100), 15, SOFT)
	_line(inner, Voyage.TEXT[kind][0], 30, UiKit.INK, true)
	_line(inner, Voyage.TEXT[kind][1], 16, BROWN)
	inner.add_child(_hearts(int(state["hearts"]), Voyage.hearts_for(week)))
	_line(inner, "A lost or abandoned stage costs a heart. No Last Shot.", 13, SOFT)
	for k in Voyage.STAGES:
		box.add_child(_stage_row(week, k, cleared))
	box.add_child(m._spacer())
	if Voyage.complete(state):
		box.add_child(m._label("Voyage complete! A new one starts on Monday.", 17, UiKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER, true))
	elif not Voyage.can_start(state):
		box.add_child(m._label("No hearts left. A new voyage starts on Monday.", 17, UiKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER, true))
	else:
		var go: Button = m._button(Lang.t("Sail stage %d") % (cleared + 1), func() -> void: m._begin_voyage())
		go.name = "sail"
		box.add_child(go)
	box.add_child(m._button("Back", m.show_menu, m.WOOD))


## After a voyage stage. `reward` is what the win just paid ({} when nothing).
func show_result(won: bool, reward: Dictionary) -> void:
	var state := SaveData.voyage_now()  # the week just played, even if a new one has begun meanwhile
	var week := int(state["week"])
	var box: VBoxContainer = m._new_screen(10)
	var ribbon := RibbonLabel.new("Weekly Voyage", 38)
	ribbon.custom_minimum_size = Vector2(0, 96)
	box.add_child(ribbon)
	var inner := _panel(box)
	var title := ("Voyage complete!" if Voyage.complete(state) else "Stage cleared!") if won else "Out of cannonballs"
	_line(inner, title, 34, UiKit.INK, true)
	_line(inner, Lang.t("%d of %d stages cleared") % [int(state["cleared"]), Voyage.STAGES], 17, BROWN)
	inner.add_child(_hearts(int(state["hearts"]), Voyage.hearts_for(week)))
	if reward.has("doubloons"):
		_line(inner, Lang.t("+%d Doubloons") % int(reward["doubloons"]), 23, Color("a8651a"), true)
	elif reward.has("chest"):
		_line(inner, Lang.t("%s added to the Treasury") % PackConfig.chest(reward["chest"])["name"], 21, Color("a8651a"), true)
	box.add_child(m._spacer())
	if Voyage.can_start(state):
		box.add_child(m._button("Next voyage stage" if won else "Try again", func() -> void: m._begin_voyage()))
	box.add_child(m._button("Back to the voyage", show_start, Color("2a9d8f")))
	box.add_child(m._button("Menu", m.show_menu, m.WOOD))
