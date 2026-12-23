extends Node
## story_time — K7 (EXPANSION §3 K7; docs/systems/story.md §kit K7): story days and seasons, a child of the kit.
## A step's `card` shows the calendar card (ui/screens/calendar.gd) when the step begins (not when a save rebuilds it);
## its `season` sets the story season from then on (saved; props with `seasons` rows follow).
##   await T.card({day, of?, season?, text?}) · T.season · T.set_season(s) · T.showing · T.shown (cards shown)
## Save: state.story.kit.season ("" = the world's own). Event story:season {season}.

const CALENDAR := "res://ui/screens/calendar.gd"
const SEASONS := ["spring", "summer", "autumn", "winter"]

var S
var kit
var season := ""
var _pending := 0           # cards asked for and not yet faded back (waiting or up)
## a card is on its way or up: no step completes under it
var showing: bool:
	get: return _pending > 0
var shown := 0


func _init(story, k) -> void:
	S = story
	kit = k
	name = "time"


func _kit_state() -> Dictionary:
	var st: Dictionary = S.story_state()
	if not (st.get("kit") is Dictionary):
		st["kit"] = {}
	return st.kit


func start(_loaded: bool) -> void:
	# a card still up from the journey before (quit to the title, a load) is put away; a new one comes with its step
	var ui = G.sys("ui")
	var scr = ui.screens.get("calendar") if ui and ui.get("screens") is Dictionary else null
	if scr and scr.is_open:
		scr.drop()
	season = str(_kit_state().get("season", ""))
	if kit and kit.props:
		kit.props.apply_season(season)


func set_season(s: String) -> void:
	if s != "" and not SEASONS.has(s):
		push_warning("[kit] unknown season " + s)
		return
	_kit_state()["season"] = s
	if s == season:
		return
	season = s
	if kit and kit.props:
		kit.props.apply_season(s)
	G.emit("story:season", {"season": s})


## A step begins: its season, then its card (only when it begins in play, not on a load), after the scene before it.
func enter_step(st: Dictionary, c: Dictionary) -> void:
	if st.has("season"):
		set_season(str(st.season))
	var cd = st.get("card")
	if cd is Dictionary and not c.get("restore", false):
		card(cd, true)


## The calendar card; returns when it has faded back (at once without a ui, e.g. a bare test world). Called by a
## scene (its own day cut) it shows now; `between` (a step's card): a cut between scenes, once the journey is up and
## after the scene's own talk or cutscene, never over it (at most 20 s of waiting). A card still waiting when its
## journey ends (the title, a load) is let go.
func card(o: Dictionary, between := false) -> void:
	var opts := o.duplicate()
	if not opts.has("season") and season != "":
		opts["season"] = season
	shown += 1
	var scr = _screen()
	if scr == null:
		return
	_pending += 1
	if between:
		# the page stops the world: the step's cast, props and light take their places first, one turn of the story
		await G.frame
		await G.frame
	var sv = G.sys("save")
	var was_up: bool = sv == null or sv.started
	var wait := 20.0 if between else 0.0
	while wait > 0.0 and (S.busy or G.mode != "play" or (sv != null and not sv.started)) and is_inside_tree():
		await G.frame
		wait -= get_process_delta_time()
		if sv != null:
			if was_up and not sv.started:
				_pending -= 1   # its journey ended while it waited
				return
			was_up = was_up or sv.started
	await scr.show_card(opts)
	_pending -= 1


func _screen():
	var ui = G.sys("ui")
	if ui == null or not (ui.get("screens") is Dictionary) or not (ui.get("layers") is Dictionary):
		return null
	if ui.screens.has("calendar"):
		return ui.screens.calendar
	if not ui.layers.has("host") or not ResourceLoader.exists(CALENDAR):
		return null
	var s = load(CALENDAR).new()
	s.name = "calendar"
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.layers.host.add_child(s)
	ui.screens["calendar"] = s
	s.setup(ui)
	return s
