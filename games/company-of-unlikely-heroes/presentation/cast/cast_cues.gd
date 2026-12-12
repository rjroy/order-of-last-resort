extends RefCounted
## Turns the successful action groups of one committed round into board cues.
## The caller owns the commit boundary; inspecting a forecast never plays it.

const Catalog = preload("res://content/catalog.gd")
const Board = preload("res://rules/board.gd")
const ShieldWall = preload("res://rules/shield_wall.gd")
const Statuses = preload("res://rules/statuses.gd")
const FittedCastBindings = preload("res://presentation/cast/fitted_cast_bindings.gd")
const ReactionMarks := preload("res://presentation/battle/reaction_marks.gd")
const AlchemyReactions := preload("res://rules/alchemy_reactions.gd")
# [expected rules handler, clip]. Catalog authors can redefine an ability ID.
const CLIPS := {
	"blacksmith": {"blacksmith_try_this": ["fit", "try_this"],
		"blacksmith_hammer_time": ["attack", "hammer_time"], "blacksmith_sweep": ["attack", "sweep"],
		"move": ["move", "pursue"],
		"healer_bonk": ["bonk", "bonk"], "alchemist_acid": ["acid", "acid"]},
	"knight": {"knight_push": ["push", "push"], "knight_aura": ["apply_status", "guard"], "knight_shield_throw": ["attack", "shield_throw"],
		"knight_rescue_line": ["hook", "rescue_line"], "healer_bonk": ["bonk", "bonk"]},
	"healer": {"healer_heal": ["heal", "ally_heal"], "healer_field_dressing": ["heal", "ally_heal"],
		"healer_apply_padding": ["padding", "ally_heal"],
		"healer_bonk": ["bonk", "bonk"], "wizard_blast": ["blast", "blast"]},
	"wizard": {"wizard_blast": ["blast", "blast"], "wizard_through_shot": ["blast", "blast"],
		"wizard_pull": ["pull", "pull"],
		"wizard_ring_sparks": ["sweep", "ring_sparks"], "rogue_confusing_dodge": ["swap_furthest", "dodge"]},
	"rogue": {"move": ["move", "retreat"], "rogue_confusing_dodge": ["swap_furthest", "swap"],
		"rogue_wasnt_me": ["misdirect", "misdirect"],
		"rogue_blame_furniture": ["misdirect", "misdirect"], "rogue_tripwire": ["stop_target", "tripwire"],
		"alchemist_potion": ["healing_potion", "potion"]},
	"bard": {"inspiring_melody": ["perform", "inspiring_melody"], "healing_sonnet": ["perform", "healing_sonnet"],
		"bard_take_the_stage": ["perform", "healing_sonnet"], "knight_push": ["push", "push"]},
	"necromancer": {"summon_skeleton": ["summon", "summon_skeleton"],
		"necro_stay_friend": ["summon", "summon_skeleton"], "raise_dead": ["summon", "raise_dead"],
		"necro_grave_bell": ["repel", "grave_bell"], "inspiring_melody": ["perform", "melody"],
		"necromancer_say_hello_to_that_one": ["nominate", "nominate"]},
	"skeleton": {"wave": ["sweep", "wave"], "dont_go": ["stop_target", "dont_go"]},
	"zombie": {"say_hello": ["repel", "say_hello"], "offer_flower": ["attack", "offer_flower"]},
	"alchemist": {"alchemist_potion": ["healing_potion", "potion"],
		"alchemist_acid": ["acid", "acid"], "alchemist_shared_sample": ["acid", "acid"],
		"alchemist_etching_paste": ["acid", "etching_paste"],
		"alchemist_plain_tonic": ["plain_tonic", "potion"],
		"alchemist_repeat_batch": ["repeat_batch", "potion"], "wizard_pull": ["pull", "pull"]},
	"harpooner": {"move": ["move", "pursue"], "enemy_attack": ["attack", "close_thrust"],
		"enemy_harpoon": ["attack", "ranged_cast"]},
	"ferryman": {"move": ["move", "travel"]},
}
const STRIKES := ["bonk", "blast", "push", "shield_throw", "offer_flower", "healing_sonnet", "wave", "hammer_time"]
const GUILD_HEROES := ["knight", "healer", "wizard", "bard", "rogue", "necromancer", "alchemist", "blacksmith"]
const LAST_FLIGHT_CENTER_PLATE := Vector2i(3, 2)
const LAST_FLIGHT_PREFERRED_LANDING := Vector2i(5, 2)
# At board scale the descent sweeps about 250 × 192 px around its foot point.
# Keep the neighboring columns, two rows above, and one below clear of figures.
const LAST_FLIGHT_CLEARANCE := Rect2i(-1, -2, 3, 4)


static func cast_key_for(state: Dictionary, unit: Dictionary, profile := {}) -> String:
	var definitions: Dictionary = state.catalog.defs
	var character_id: String = unit.get("character_id", "")
	var character: Dictionary = definitions.characters.get(character_id, {})
	var key: Variant = character.get("cast_key")
	if character.has("cast_presentation") and not _valid_presentation(character.cast_presentation):
		return ""
	if not key is String or key.is_empty() \
			or (not CLIPS.has(key) and not character.get("cast_presentation") is Dictionary):
		return ""
	if profile.is_empty():
		profile = Catalog.profile(definitions, character_id)
	# Metadata is per character, not inherited. A newly authored art key or
	# variant takes precedence even if a custom bundle copies the stock record.
	if profile.get("team") != character.get("cast_team", "heroes") \
			or character.get("cast_art_key") != profile.get("art_key") \
			or _cast_variant(profile.get("art_variant", "")) != _cast_variant(character.get("cast_variant", "")):
		return ""
	return key


static func _cast_variant(value: String) -> String:
	# Unqualified stock art and the explicit default variant share an identity.
	return "default" if value.is_empty() else value


static func _valid_presentation(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for field in value:
		if field not in ["actions", "hit", "defeat", "events", "holds"]:
			return false
	var events: Variant = value.get("events", {})
	if not events is Dictionary or not _valid_clip_map(value.get("holds", {}), Catalog.CAST_HOLDS):
		return false
	for kind in events:
		if kind not in Catalog.CAST_EVENTS or Catalog.cast_event_binding(events[kind]).is_empty():
			return false
	var actions: Variant = value.get("actions", {})
	if not actions is Dictionary:
		return false
	for id in actions:
		var binding: Variant = actions[id]
		if not id is String or id.strip_edges().is_empty() or not binding is Dictionary:
			return false
		for field in binding:
			if field not in ["handler", "clip", "impact_frame", "bonus"]:
				return false
		if binding.get("handler") not in Catalog.CAST_ACTION_HANDLERS or not _presentation_clip(binding.get("clip")):
			return false
		if binding.has("impact_frame"):
			var frame: Variant = binding.impact_frame
			if not (frame is int or frame is float) or not is_finite(float(frame)) \
					or frame < 1 or frame > 2147483647 or floorf(frame) != frame:
				return false
		if binding.has("bonus"):
			var bonus: Variant = binding.bonus
			if not bonus is Dictionary or bonus.size() != 2 \
					or not _presentation_clip(bonus.get("clip")) \
					or bonus.get("stat") != Catalog.CAST_BONUS_STATS.get(binding.handler):
				return false
	for field in ["hit", "defeat"]:
		if value.has(field) and not _presentation_clip(value[field]):
			return false
	return true


static func _valid_clip_map(value: Variant, kinds: Array) -> bool:
	if not value is Dictionary:
		return false
	for kind in value:
		if kind not in kinds or not _presentation_clip(value[kind]):
			return false
	return true


static func _presentation_clip(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty() and value != "ready"


## Optional ordinary-actor presentation is character-owned, never inherited.
## A missing or incompatible identity retains the normal fallback.
static func presentation_for(state: Dictionary, unit: Dictionary, profile := {}) -> Dictionary:
	if cast_key_for(state, unit, profile).is_empty():
		return {}
	var character: Dictionary = state.catalog.defs.characters.get(unit.get("character_id", ""), {})
	var data: Variant = character.get("cast_presentation")
	return data if data is Dictionary else {}


static func has_presentation(state: Dictionary, unit: Dictionary) -> bool:
	if cast_key_for(state, unit).is_empty():
		return false
	var character: Dictionary = state.catalog.defs.characters.get(unit.get("character_id", ""), {})
	return character.has("cast_presentation")


## A held pose is derived from the current committed objective, not a queued event.
static func held_clip_for(state: Dictionary, owner: Dictionary, presentation: Dictionary) -> String:
	var holds: Dictionary = presentation.get("holds", {})
	var objective: Dictionary = state.get("objective", {})
	if int(owner.get("hp", 0)) > 0 and _sheep_in_pen(objective, owner.id, owner.position):
		return holds.get("sheep_penned", "")
	if objective.get("handler") == "wagon" and objective.get("subject") == owner.get("id") \
			and int(owner.get("hp", 1)) <= 0:
		return holds.get("wagon_wreck", "")
	if _at_dragon_roost(state, owner.get("id", ""), owner.get("position"), int(owner.get("hp", 0))):
		return holds.get("dragon_roost", "")
	return ""


static func build(before: Dictionary, after: Dictionary, events: Array, include_silent := false,
		board_beats: Dictionary = {}, project_borrowed_armor := false) -> Array:
	if events.is_empty():
		return []
	var positions := {}
	var actors := {}
	for unit in before.units:
		actors[unit.id] = unit
	for unit in after.units:
		actors[unit.id] = unit
	for entity in before.units + before.obstacles:
		positions[entity.id] = entity.position
	var health := {}
	var prone := {}
	var shield_away := {}
	var walls := {}
	for obstacle in before.obstacles:
		if obstacle.has("hp"):
			health[obstacle.id] = int(obstacle.hp)
		if obstacle.get("object_id") == ShieldWall.OBJECT_ID:
			walls[obstacle.id] = true
	for unit in before.units:
		health[unit.id] = int(unit.hp)
		prone[unit.id] = int(unit.hp) <= 0 or Statuses.knocked_down(before, unit)
		shield_away[unit.id] = unit.get("shield_position") is Vector2i
	var cues := []
	var last_shift := {}
	var pull_recoils := {}
	var fall_cues := {}
	var blast_falls := {}
	var loose_detonation := -1
	var alchemy_spends := _alchemy_spend_beats(events)
	var index := 0
	var next_action := {}
	var rockfall_strike_cue := -1
	while index < events.size():
		var echo := not next_action.is_empty()
		var action: Dictionary = next_action if echo else events[index].get("resolved_action", {})
		next_action = {}
		var windup := {}
		if action.is_empty() and events[index].get("type") == "windup_strike":
			windup = _windup_cue(after, events[index], actors, positions)
			if not windup.is_empty():
				action = {"unit_id": windup.unit_id, "source_cell": windup.source_cell,
					"actor_cell": windup.actor_cell, "event_count": _windup_span(events, index)}
		var actor: Dictionary = actors.get(action.get("unit_id", ""), {})
		var end := index + int(action.get("event_count", 1))
		if end <= index or end > events.size():
			push_error("Invalid resolved action span at event %d." % index)
			return []
		if action.is_empty() and events[index].get("type") == "status_expired" and include_silent:
			var expiration: Dictionary = events[index]
			var affected: String = expiration.target_id
			cues.append({"unit_id": affected, "presentation_boundary": true,
				"performance": {"actor_id": affected, "cast_key": cast_key_for(after, actors.get(affected, {})),
					"source_ability_id": "", "form_id": "", "source_handler": "", "branch": "boundary",
					"effects": [{"kind": "status_expired", "source_id": affected, "target_id": affected,
						"cell": positions.get(affected), "event_index": index, "status_id": expiration.status_id,
						"timing": expiration.timing, "removed": true}]}})
		var loose_event: Dictionary = events[index]
		if project_borrowed_armor and action.is_empty() and include_silent and loose_event.get("type") == "borrowed_armor" \
				and loose_event.has("amount"):
			var armor_effect := {"kind": "borrowed_armor", "source_id": loose_event.unit_id,
				"target_id": loose_event.target_id, "cell": positions.get(loose_event.target_id),
				"event_index": index, "consumed": true}
			cues.append({"unit_id": loose_event.unit_id, "presentation_boundary": true,
				"performance": _effect_performance(loose_event.unit_id, "", armor_effect, "boundary")})
		if board_beats.has(index):
			var board_effect: Dictionary = board_beats[index]
			if board_effect.kind == "side_road_rockfall":
				rockfall_strike_cue = cues.size()
			cues.append({"unit_id": "", "presentation_boundary": true, "board_boundary": true,
				"performance": _effect_performance("", "", board_effect, "boundary")})
		var follows_fall: bool = loose_event.get("type") == "heal" \
			and fall_cues.has(loose_event.get("source_id", loose_event.get("unit_id", "")))
		var lethal_boundary := -1
		var rockfall_hit_cue := -1
		var loose_blast_hit_cue := -1
		if action.is_empty() and include_silent and not follows_fall and loose_event.get("type") in ["damage", "heal"]:
			var hp := _hp_effect(events[index], index, positions, health)
			var source: String = loose_event.get("source_id",
				loose_event.get("unit_id", loose_event.get("target_id", "")))
			var spends := _alchemy_spend_effects(events, alchemy_spends.get(index, []), source, positions)
			if not hp.is_empty() or not spends.is_empty():
				var effects := spends if hp.is_empty() else [hp] + spends
				var hit_cue := cues.size()
				if loose_detonation >= 0 and loose_event.get("damage_cause") == "death_blast" \
						and loose_event.get("effect_timing") == "round_end" \
						and cues[loose_detonation].unit_id == source:
					# A round-end blast can cross several loose events. All its
					# damage still lands at the one detonation, not later falls.
					loose_blast_hit_cue = loose_detonation
					hit_cue = loose_detonation
					_attach_hit_projection(cues[hit_cue], cast_key_for(after, actors.get(source, {})), effects)
				else:
					var projection := _project_effects(after, actors.get(source, {}), source, effects, "boundary")
					projection["presentation_boundary"] = true
					if rockfall_strike_cue >= 0 and source.is_empty() and loose_event.get("damage_cause") == "rockfall":
						# Each direct hit projects at the one strike, not after another victim's reaction.
						projection["board_boundary"] = true
						projection["after_cue"] = rockfall_strike_cue
						rockfall_hit_cue = hit_cue
					cues.append(projection)
				if hp.get("kind") == "damage" and int(hp.get("hp_before", 0)) > 0 and hp.get("hp_after") == 0:
					lethal_boundary = hit_cue
		if action.is_empty() and include_silent and events[index].get("type") == "collapse_fall":
			var fall: Dictionary = events[index]
			var fallen_id: String = fall.unit_id
			if walls.has(fallen_id):
				var effect := {"kind": "collapse_fall", "source_id": fallen_id, "target_id": fallen_id,
					"cell": fall.position, "event_index": index, "timing": "round_end", "hp_after": 0}
				var projection := _project_effects(after, {}, fallen_id, [effect], "boundary")
				projection["presentation_boundary"] = true
				cues.append(projection)
				health[fallen_id] = 0
		var branch := "converted" if action.has("source_ability_id") else "ordinary"
		if echo:
			branch = "echo"
		elif not action.is_empty():
			for event_index in range(index, end):
				if events[event_index].get("type") == "fitted_fallback":
					branch = "fallback"
				if next_action.is_empty() and events[event_index].get("song_echo", false):
					var performer: String = action.unit_id
					next_action = {"unit_id": performer, "ability_id": events[event_index].ability_id,
						"source_cell": positions.get(performer), "actor_cell": positions.get(performer),
						"event_count": end - event_index}
			if not next_action.is_empty():
				end -= int(next_action.event_count)
		var cue := windup if not windup.is_empty() else ({} if branch == "converted" else _start_cue(after, actor, action))
		if cue.is_empty() and not actor.is_empty() and action.has("ability_id") \
				and (include_silent or action.ability_id == "move"):
			cue = {"unit_id": actor.id, "cast_key": cast_key_for(after, actor), "clip": "",
				"source_cell": action.get("source_cell"), "actor_cell": action.get("actor_cell"),
				"target_id": "", "recipients": [], "silent_action": true}
			if action.get("ability_id") == "move":
				cue["ordinary_handler"] = "move"
		if not cue.is_empty():
			cue["action_beat"] = true
			if not action.is_empty():
				var form_id: String = action.get("ability_id", "")
				var source_id: String = action.get("source_ability_id", form_id)
				var source_definition: Dictionary = after.catalog.defs.abilities.get(source_id, {})
				cue["performance"] = {"actor_id": actor.id, "cast_key": cue.cast_key,
					"source_ability_id": source_id, "form_id": form_id,
					"source_handler": source_definition.get("handler", ""),
					"branch": "reaction" if not windup.is_empty() else branch,
					"source_cell": action.source_cell, "actor_cell": action.actor_cell, "effects": []}
				if cue.cast_key == "knight":
					cue.performance["shield_away"] = shield_away.get(actor.id, false)
		if cue.get("cast_key") == "knight" and cue.get("clip") in ["rescue_line", "bonk"]:
			cue["shield_away"] = shield_away.get(actor.id, actor.get("shield_position") is Vector2i)
		elif cue.get("cast_key") == "knight" and cue.get("clip") == "shield_throw":
			cue["shield_away"] = actor.get("shield_position") is Vector2i
		if include_silent and not cue.is_empty() and not action.is_empty() \
				and events.slice(index, end).any(func(event): return event.get("type") != "wait"):
			_audio_action(cue, after, action)
		var reactions := []
		var prelude := {}
		var steps := 0
		var moved := {}
		var retaliations := {}
		var detonations := {}
		var detonation_impacts: Array[int] = []
		var follow_through_motion := {}
		var pull_recoil_pending := false
		while index < end:
			var event: Dictionary = events[index]
			var source_id: String = event.get("source_id", event.get("unit_id", ""))
			var spends := _alchemy_spend_effects(events, alchemy_spends.get(index, []),
				action.get("unit_id", source_id) if event.type == "status" else source_id, positions)
			var dependent_hp: bool = event.type in ["damage", "heal"] \
				and (source_id != action.get("unit_id") or event.get("damage_cause") in ["retaliate", "death_blast"] \
					or (event.type == "heal" and fall_cues.has(source_id)))
			if prelude.is_empty() and action.has("ability_id") and cue.get("ordinary_handler") == "attack" \
					and event.get("type") == "health_damage_bonus" and event.get("unit_id") == cue.unit_id \
					and int(event.get("amount", 0)) > 0:
				prelude = _event_cue(after, actor, "health_damage_bonus", positions.get(cue.unit_id))
			if event.get("type") == "death_blast":
				var owner: String = event.get("unit_id", "")
				var detonation := int(detonations.get(owner, -1))
				if detonation >= 0:
					detonation_impacts.append(detonation)
				var fall: Dictionary = blast_falls.get(owner, {})
				loose_detonation = -1
				if not fall.is_empty():
					if action.is_empty() and event.get("effect_timing") == "round_end":
						loose_detonation = cues.find(fall)
					# The original Bomber's defeat clip already depicts the blast.
					# Other falling actors need separate ink at the actual event cell.
					if fall.get("clip") != "detonate_on_defeat" and event.get("position") is Vector2i:
						fall["death_blast_cell"] = event.position
					blast_falls.erase(owner)
			if event.get("type") == "pull" and event.get("unit_id") == action.get("unit_id") \
					and event.get("recoil_position") is Vector2i and action.get("ability_id") == "wizard_pull":
				pull_recoil_pending = true
			if event.get("type") == "move" and event.get("unit_id") == action.get("unit_id") \
					and event.get("position") is Vector2i \
					and event.get("position") != positions.get(action.get("unit_id")):
				steps += 1
				if event.get("tactical_retreat", false) and cue.get("ordinary_handler") == "move":
					_tactical_retreat(cue, after, actor, positions.get(actor.id), event.position)
			if not cue.is_empty():
				if not dependent_hp and event.type not in ["move", "push", "pull", "repel", "swap", "recall"]:
					cue.get("performance", {}).get("effects", []).append_array(spends)
				_observe_performance(cue, event, index, positions, health, actors, after,
					int(before.round), project_borrowed_armor)
				if branch != "converted" and not cue.get("performance", {}).get("fitted_dose_replay", false):
					_observe(cue, event, positions)
					if cue.get("silent_action", false):
						_observe_silent(cue, event, positions)
			var position_changes := _position_changes(event, positions)
			moved.merge(position_changes, true)
			var event_cues := _ordinary_events(after, event, action, actors, positions,
				health, position_changes, cue, project_borrowed_armor)
			var dragon_step: bool = not event_cues.is_empty() and event_cues[0].get("ordinary_role") == "dragon_advance"
			if dragon_step or (include_silent and (not action.is_empty() or event.has("objective_movement"))):
				var motion_owner := cue
				if motion_owner.is_empty() and not event_cues.is_empty():
					motion_owner = event_cues[0]
				if motion_owner.is_empty() and not position_changes.is_empty():
					var owner: String = position_changes.keys()[0]
					var moved_actor: Dictionary = actors.get(owner, {})
					if not moved_actor.is_empty():
						motion_owner = {"unit_id": owner, "cast_key": cast_key_for(after, moved_actor),
							"clip": "", "silent_action": true, "action_beat": true,
							"source_cell": positions.get(owner), "actor_cell": position_changes[owner],
							"target_id": "", "recipients": []}
						event_cues.append(motion_owner)
				for moved_id in position_changes:
					if not motion_owner.is_empty() \
							and positions.get(moved_id) is Vector2i:
						var follows := bool(event.get("follow_through", false))
						var motion := {"unit_id": moved_id, "from": positions[moved_id],
							"to": position_changes[moved_id],
							"before_impact": event.get("type") == "move" and not follows \
								and (moved_id == action.get("unit_id") or action.is_empty())}
						if event.type == "recall":
							motion["mode"] = "cut"
						elif action.get("ability_id") == "clear_jump":
							motion["mode"] = "jump"
						elif action.get("ability_id") == "smith_quick_release":
							motion["mode"] = "release_step"
							motion["before_impact"] = false
						if motion_owner.has("performance"):
							motion["event_index"] = index
							for spend: Dictionary in spends:
								if spend.target_id == moved_id:
									spend["phase"] = "landing"
									spend["motion_event_index"] = index
									motion_owner.performance.effects.append(spend)
						if follows and not detonation_impacts.is_empty():
							follow_through_motion = motion
						else:
							if not motion_owner.has("motions"):
								motion_owner["motions"] = []
							motion_owner.motions.append(motion)
			if event.get("type") == "retaliate":
				var retaliator: String = event.unit_id
				if event_cues.is_empty():
					retaliations.erase(retaliator)
				else:
					retaliations[retaliator] = reactions.size()
			reactions.append_array(event_cues)
			if event.get("type") == "damage":
				var victim: String = event.get("target_id", "")
				var source: String = event.get("source_id", "")
				var cause: String = event.get("damage_cause", "")
				var amount := int(event.get("amount", 0))
				var lethal_pull_recoil: bool = pull_recoil_pending and victim == cue.get("unit_id") \
					and source == victim and cause.is_empty() and cue.get("cast_key") in ["wizard", "alchemist"] \
					and cue.get("clip") == "pull" and int(health.get(victim, 0)) > 0 \
					and amount >= int(health[victim])
				if lethal_pull_recoil:
					# Lethal recoil cannot apply the living knockdown status,
					# but the committed Pull still finishes in its seated pose.
					cue["pull_recoil_happened"] = true
					pull_recoil_pending = false
				if not cue.get("ordinary_presentation", false) \
						and cue.get("cast_key") in ["wizard", "alchemist"] and cue.get("clip") == "pull" \
						and victim == cue.get("unit_id") and source == victim \
						and not prone.get(victim, false) and int(health.get(victim, 0)) > amount \
						and event.get("presentation_cause") == "pull_recoil" \
						and Statuses.is_knockdown(after, event.get("status_id", "")):
					cue["pull_recoil_down"] = true
					cue["pull_recoil_happened"] = true
					pull_recoils[victim] = cue
				var dependency := -1
				match cause:
					"retaliate":
						dependency = int(retaliations.get(source, -1))
					"death_blast":
						dependency = int(detonations.get(source, -1))
				if include_silent and not action.is_empty() and dependent_hp:
					var hp := _hp_effect(event, index, positions, health)
					var effects := spends if hp.is_empty() else spends + [hp]
					if not effects.is_empty():
						if dependency < 0:
							dependency = reactions.size()
							reactions.append(_project_effects(after, actors.get(source, {}), source, effects, "reaction"))
						else:
							_attach_hit_projection(reactions[dependency], cast_key_for(after, actors.get(source, {})), effects)
				var hit_owner: Dictionary = reactions[dependency] if dependency >= 0 else \
					(cues[loose_blast_hit_cue] if loose_blast_hit_cue >= 0 else {})
				if amount > 0 and not str(hit_owner.get("clip", "")).is_empty():
					_recipient(hit_owner, victim, positions.get(victim), "hit")
				if health.has(victim):
					var was_alive: bool = int(health[victim]) > 0
					health[victim] = maxi(0, int(health[victim]) - amount)
					var target: Dictionary = actors.get(victim, {})
					var key := cast_key_for(after, target)
					var presentation := presentation_for(after, target)
					var hero_key := guild_hero_key(after, target)
					if was_alive and amount > 0 and int(health[victim]) <= 0 and not hero_key.is_empty():
						var defeat := _guild_reaction(victim, hero_key, "defeat", positions.get(victim),
							bool(shield_away.get(victim, false)))
						defeat.erase("hero_knockdown")
						defeat["hero_defeat"] = true
						defeat["was_prone"] = bool(prone.get(victim, false))
						if lethal_pull_recoil:
							defeat["start_grounded"] = true
							var source_cell: Variant = cue.get("source_cell")
							var target_cell: Variant = cue.get("target_cell")
							if source_cell is Vector2i and target_cell is Vector2i \
									and source_cell.x != target_cell.x:
								defeat["facing"] = signi(target_cell.x - source_cell.x)
						if dependency >= 0:
							defeat["after_reaction"] = dependency
						detonations[victim] = reactions.size()
						reactions.append(defeat)
					var new_knockdown: bool = Statuses.is_knockdown(after, event.get("status_id", "")) \
						and not prone.get(victim, false) and int(health[victim]) > 0
					var own_pull: bool = event.get("presentation_cause") == "pull_recoil" \
						and cue.get("unit_id") == victim and cue.get("cast_key") == hero_key \
						and hero_key in ["wizard", "alchemist"] and cue.get("clip") == "pull"
					if new_knockdown and not hero_key.is_empty() and not own_pull:
						var falling := _guild_reaction(victim, hero_key, "down", positions.get(victim),
							bool(shield_away.get(victim, false)))
						if dependency >= 0:
							falling["after_reaction"] = dependency
						reactions.append(falling)
					elif hero_key == "blacksmith" and amount > 0 \
							and health[victim] > 0 and not prone.get(victim, false):
						var hit := _guild_reaction(victim, hero_key, "hit", positions.get(victim), false)
						hit.erase("hero_knockdown")
						if dependency >= 0:
							hit["after_reaction"] = dependency
						reactions.append(hit)
					if was_alive and amount > 0 and not presentation.is_empty() \
							and "damageable" in Catalog.profile(after.catalog.defs, target.get("character_id", "")).get("capabilities", []):
						var reaction_clip: Variant = presentation.get("defeat" if health[victim] <= 0 else "hit")
						if reaction_clip is String and not reaction_clip.is_empty():
							var reaction := {"unit_id": victim, "cast_key": key, "clip": reaction_clip,
								"ordinary_presentation": true,
								"ordinary_role": "defeat" if health[victim] <= 0 else "hit",
								"was_prone": bool(prone.get(victim, false)),
								"source_cell": positions.get(victim), "actor_cell": positions.get(victim),
								"target_id": "", "recipients": []}
							if dependency >= 0:
								reaction["after_reaction"] = dependency
							if health[victim] <= 0:
								detonations[victim] = reactions.size()
								blast_falls[victim] = reaction
								if not _event_clip(after, target, "death_heal").is_empty():
									fall_cues[victim] = {"cue": reaction, "boundary": lethal_boundary}
							reactions.append(reaction)
					var knocked := key == "ferryman" and Statuses.is_knockdown(after, event.get("status_id", ""))
					if not has_presentation(after, target) and key in ["harpooner", "ferryman"] \
							and (amount > 0 or knocked) \
							and (key != "ferryman" or not prone.get(victim, false)):
						var down: bool = health[victim] <= 0 or (key == "ferryman" \
							and knocked)
						var reaction := {"unit_id": victim, "cast_key": key,
							"clip": ("defeat" if down else "hit") if key == "harpooner" else ("down" if down else "flinch"),
							"source_cell": positions.get(victim), "actor_cell": positions.get(victim),
							"target_id": "", "recipients": []}
						if dependency >= 0:
							reaction["after_reaction"] = dependency
						reactions.append(reaction)
					if Statuses.is_knockdown(after, event.get("status_id", "")) or health[victim] <= 0:
						prone[victim] = true
			elif event.get("type") == "heal":
				var healed: String = event.get("target_id", "")
				var source: String = event.get("source_id", event.get("unit_id", ""))
				if fall_cues.has(source):
					var effect := _hp_effect(event, index, positions, health)
					if not effect.is_empty() or not spends.is_empty():
						var fall: Dictionary = fall_cues[source]
						_add_death_heal(fall.cue, after, actors[source], effect, spends)
						if fall.boundary >= 0:
							# This is the loose damage that killed the heal's source,
							# not another actor's damage or an action impact.
							fall.cue["after_cue"] = fall.boundary
				elif include_silent and not action.is_empty() and source != action.unit_id:
					var hp := _hp_effect(event, index, positions, health)
					var effects := spends if hp.is_empty() else spends + [hp]
					if not effects.is_empty():
						reactions.append(_project_effects(after, actors.get(source, {}), source, effects, "reaction"))
				if health.has(healed):
					health[healed] += int(event.get("amount", 0))
			elif event.get("type") == "summon" and event.has("hp"):
				health[event.summon_id] = int(event.hp)
			elif event.get("type") == "shield_wall_placed":
				walls[event.wall_id] = true
				health[event.wall_id] = int(event.hp)
				positions[event.wall_id] = event.position
			elif (event.get("type") == "status" and Statuses.is_knockdown(after, event.get("status_id", ""))) \
					or (event.get("type") == "alchemy_reaction" and event.get("reaction_id") == "jelly_knees" \
					and event.get("applied", false)):
				var victim: String = event.get("target_id", "")
				var target: Dictionary = actors.get(victim, {})
				var hero_key := guild_hero_key(after, target)
				if not hero_key.is_empty() and not prone.get(victim, false) and int(health.get(victim, 0)) > 0:
					reactions.append(_guild_reaction(victim, hero_key, "down", positions.get(victim),
						bool(shield_away.get(victim, false))))
				if cast_key_for(after, target) == "ferryman" and not has_presentation(after, target):
					if not prone.get(victim, false):
						reactions.append({"unit_id": victim, "cast_key": "ferryman", "clip": "down",
							"source_cell": positions.get(victim), "actor_cell": positions.get(victim),
							"target_id": "", "recipients": []})
				if prone.has(victim):
					prone[victim] = true
			elif event.get("type") == "recover":
				var recovered: String = event.get("unit_id", "")
				var target: Dictionary = actors.get(recovered, {})
				var knocked: bool = event.get("reaction_id") == "jelly_knees"
				for status_id in event.get("status_ids", []):
					knocked = knocked or Statuses.is_knockdown(after, status_id)
				if knocked and prone.get(recovered, false) and int(health.get(recovered, 0)) > 0:
					if pull_recoils.has(recovered):
						pull_recoils[recovered].erase("pull_recoil_down")
						pull_recoils.erase(recovered)
					if guild_hero_key(after, target) in ["wizard", "alchemist"] \
							or (cast_key_for(after, target) == "alchemist" and not has_presentation(after, target)):
						# This can happen between two committed prone board snapshots.
						# Preserve its ordering relative to other queued actions.
						reactions.append({"unit_id": recovered, "control": "clear_pull_recoil"})
					var hero_key := guild_hero_key(after, target)
					if not hero_key.is_empty():
						var clip := "seated_recover" if hero_key in ["wizard", "alchemist"] \
							and event.get("presentation_cause") == "pull_recoil" else "recover"
						var rising := _guild_reaction(recovered, hero_key, clip, positions.get(recovered),
							bool(shield_away.get(recovered, false)))
						var direction: Variant = event.get("presentation_facing")
						if clip == "seated_recover" and (direction is int or direction is float) \
								and absf(float(direction)) == 1.0:
							rising["facing"] = int(direction)
						reactions.append(rising)
					if cast_key_for(after, target) == "ferryman" and not has_presentation(after, target):
						reactions.append({"unit_id": recovered, "cast_key": "ferryman", "clip": "recover",
							"source_cell": positions.get(recovered), "actor_cell": positions.get(recovered),
							"target_id": "", "recipients": []})
					else:
						var getting_up := _event_cue(after, target, "recover", positions.get(recovered))
						if not getting_up.is_empty():
							reactions.append(getting_up)
				if knocked and prone.has(recovered):
					prone[recovered] = false
			elif event.get("type") == "victory" and after.get("outcome") == "victory":
				var objective: Dictionary = after.get("objective", {})
				var subject: String = event.get("target_id", "")
				var target: Dictionary = actors.get(subject, {})
				if objective.get("handler") == "escort" and objective.get("subject") == subject \
						and event.get("position") == objective.get("destination") \
						and target.get("position") == objective.get("destination") \
						and cast_key_for(after, target) == "ferryman" \
						and not has_presentation(after, target):
					reactions.append({"unit_id": subject, "cast_key": "ferryman", "clip": "safe_bank",
						"source_cell": target.position, "actor_cell": target.position,
						"target_id": "", "recipients": []})
			if event.get("type") == "shield_drop":
				shield_away[event.get("unit_id", "")] = true
			elif event.get("type") == "shield_retrieve":
				shield_away[event.get("unit_id", "")] = false
			elif event.get("type") == "play_dead":
				positions.erase(event.summon_id)
				health.erase(event.summon_id)
				positions[event.target_id] = event.position
			positions.merge(position_changes, true)
			index += 1
		if not cue.is_empty() and not cue.get("ordinary_presentation", false) \
				and cue.clip == "travel" and steps == 0:
			cue.clear()
		if cue.get("ordinary_handler") == "move" and steps == 0:
			var effects: Array = cue.get("performance", {}).get("effects", [])
			if effects.any(func(effect): return effect.kind == "shield_retrieve"):
				cue["clip"] = ""
				cue["silent_action"] = true
			elif effects.any(func(effect): return effect.kind == "alchemy_consumed"):
				cue["board_boundary"] = true
				cue["presentation_boundary"] = true
			else:
				cue.clear()
		var bonus: String = action.get("ally_death_bonus", "")
		if bonus == "damage" or (bonus == "movement" and steps > 1):
			_replace_clip(cue, str(cue.get("bonus_clip", "")))
		cue.erase("bonus_clip")
		if not cue.is_empty() and not cue.get("ordinary_presentation", false) \
				and cue.cast_key == "harpooner" and cue.clip == "ranged_cast" \
				and cue.get("target_cell") is Vector2i:
			var offset: Vector2i = cue.target_cell - cue.source_cell
			if absi(offset.x) + absi(offset.y) <= 1:
				cue.clip = "close_thrust"
		var aim: Dictionary = cue.get("performance", {}).get("aim", {})
		if cue.get("cast_key") == "blacksmith" and not aim.is_empty() and not cue.has("target_cell"):
			_aim(cue, aim.id, aim.cell)
		if _ordinary_knight_push(cue) and not aim.is_empty():
			_aim(cue, aim.id, aim.cell)
		var parent_index := -1
		if not cue.is_empty():
			if not prelude.is_empty():
				_aim(prelude, cue.target_id, cue.get("target_cell"))
				prelude["wait_for_actor_landing"] = true
				cue["after_cue"] = cues.size()
				cues.append(prelude)
			parent_index = cues.size()
			cues.append(cue)
		var first_reaction := cues.size()
		for reaction in reactions:
			if reaction.get("ordinary_role") == "defeat" and reaction.get("projection_fallback", false):
				_preserve_later_hp(cue, reaction)
			if reaction.has("after_reaction"):
				reaction["after_cue"] = first_reaction + int(reaction.after_reaction)
				reaction.erase("after_reaction")
			elif parent_index >= 0:
				reaction["after_cue"] = parent_index
			elif rockfall_hit_cue >= 0:
				reaction["after_cue"] = rockfall_hit_cue
			elif loose_blast_hit_cue >= 0:
				reaction["after_cue"] = loose_blast_hit_cue
			if reaction.has("after_movement"):
				var mover: String = reaction.get("unit_id", "")
				var movement: int = last_shift.get(mover, -1)
				if movement >= 0 and not reaction.has("after_cue"):
					reaction["after_cue"] = movement
				reaction.erase("after_movement")
			if reaction.get("source_cell") != reaction.get("actor_cell") \
					or reaction.get("ordinary_role") == "reserve_arrival":
				last_shift[reaction.unit_id] = cues.size()
			cues.append(reaction)
		if not follow_through_motion.is_empty():
			# A detonation is an impact on its owner's defeat cue. Join all
			# detonations in this action, not later actions or cosmetic falls.
			var after_impacts: Array[int] = []
			if parent_index >= 0:
				after_impacts.append(parent_index)
			for dependency in detonation_impacts:
				after_impacts.append(first_reaction + dependency)
			last_shift[follow_through_motion.unit_id] = cues.size()
			cues.append({"unit_id": follow_through_motion.unit_id, "motion": follow_through_motion,
				"performance": cue.get("performance", {}),
				"parent_cue": parent_index, "after_impacts": after_impacts,
				"audio_ability": cue.get("audio_ability", "move")})
		for id in moved:
			if id == follow_through_motion.get("unit_id"):
				continue
			if not reactions.any(func(reaction): return reaction.get("unit_id") == id \
					and reaction.get("actor_cell") == moved[id] \
					and reaction.get("actor_cell") != reaction.get("source_cell")):
				if parent_index >= 0:
					last_shift[id] = parent_index
				else:
					last_shift.erase(id)
	if include_silent:
		var expired := _alchemy_at_round_boundary(before, after, events)
		if not expired.is_empty():
			var effect := {"kind": "alchemy_boundary", "source_id": "", "target_id": "",
				"expired": expired}
			cues.append({"unit_id": "", "presentation_boundary": true, "board_boundary": true,
				"performance": _effect_performance("", "", effect, "boundary")})
	for id in pull_recoils:
		var actor: Dictionary = actors.get(id, {})
		if actor.is_empty() or int(actor.get("hp", 0)) <= 0 or not Statuses.knocked_down(after, actor):
			pull_recoils[id].erase("pull_recoil_down")
	for cue in cues:
		if not cue.get("ordinary_presentation", false) \
				and cue.get("cast_key") in ["wizard", "alchemist"] and cue.get("clip") == "pull":
			if cue.get("cast_key") == "alchemist" and not cue.get("pull_recoil_happened", false):
				cue["clip"] = "pull_upright"
			cue.erase("pull_recoil_happened")
	if before.get("outcome") == "ongoing" and events.back().get("type") == "victory":
		var descent := _last_flight_descent(after)
		if not descent.is_empty():
			cues.append(descent)
	return cues


static func _alchemy_at_round_boundary(before: Dictionary, after: Dictionary, events: Array) -> Dictionary:
	# Some round-end reactions do nothing (for example Good Company alone).
	# Compare the actual surviving statuses instead of requiring a heal or damage event.
	var candidates := {}
	for unit: Dictionary in before.units:
		for id: String in unit.get("alchemy_statuses", {}):
			if ReactionMarks.show_pending(id):
				candidates.get_or_add(unit.id, []).append(id)
	for event: Dictionary in events:
		if event.type == "alchemy_reaction" and event.get("applied", false) \
				and ReactionMarks.show_pending(event.reaction_id):
			var ids: Array = candidates.get_or_add(event.target_id, [])
			if not event.reaction_id in ids:
				ids.append(event.reaction_id)
	var expired := {}
	for target: String in candidates:
		var remaining: Dictionary = Board.entity(after, target).get("alchemy_statuses", {}) \
			if after.get("outcome") == "ongoing" else {}
		for id: String in candidates[target]:
			if not remaining.has(id):
				expired.get_or_add(target, []).append(id)
	return expired


static func _last_flight_descent(state: Dictionary) -> Dictionary:
	var objective: Dictionary = state.get("objective", {})
	var plates: Array = objective.get("circles", [])
	if state.get("mission_id") != "one_last_flight" or state.get("board_id") != "dragon_last_flight_board" \
			or state.get("outcome") != "victory" or objective.get("handler") != "ritual" \
			or LAST_FLIGHT_CENTER_PLATE not in plates:
		return {}
	var key := cast_key_for(state, {"character_id": "dragon_retiree"})
	if key != "dragon_retiree":
		return {}
	var landing: Variant = _last_flight_landing(state, plates)
	if landing == null:
		return {} # Keep the victory even if the board has no room for the art.
	return {"unit_id": "@last_flight_descent", "cast_key": key, "clip": "descent", "impact_frame": 56,
		"ordinary_presentation": true, "ordinary_role": "dragon_descent", "after_round": true,
		"source_cell": landing, "actor_cell": landing,
		"target_id": "", "recipients": []}


static func _last_flight_landing(state: Dictionary, plates: Array) -> Variant:
	var protected_cells: Array[Vector2i] = []
	protected_cells.assign(plates)
	for entity: Dictionary in state.units + state.obstacles:
		if Board.alive(entity):
			protected_cells.append_array(Board.occupied_cells(entity))
	var board_bounds := Rect2i(0, 0, state.width, state.height)
	var best: Variant = null
	var best_coverage := -1
	var best_distance := 0
	for y in state.height:
		for x in state.width:
			var cell := Vector2i(x, y)
			var screen := Rect2i(cell + LAST_FLIGHT_CLEARANCE.position, LAST_FLIGHT_CLEARANCE.size)
			if not Board.passable(state, cell) or protected_cells.any(
					func(at: Vector2i) -> bool: return screen.has_point(at)):
				continue
			if cell == LAST_FLIGHT_PREFERRED_LANDING:
				return cell
			# Keep more of the silhouette over the board, then stay near F3.
			# With equal scores, the first cell in reading order wins.
			var coverage := board_bounds.intersection(screen).get_area()
			var distance := Board.distance(cell, LAST_FLIGHT_PREFERRED_LANDING)
			if coverage > best_coverage or (coverage == best_coverage and distance < best_distance):
				best = cell
				best_coverage = coverage
				best_distance = distance
	return best


static func guild_hero_key(state: Dictionary, unit: Dictionary) -> String:
	if unit.is_empty() or has_presentation(state, unit):
		return ""
	var key := cast_key_for(state, unit)
	return key if key in GUILD_HEROES and unit.get("character_id") == key else ""


static func _guild_reaction(id: String, key: String, clip: String, cell: Variant, away: bool) -> Dictionary:
	return {"unit_id": id, "cast_key": key, "clip": clip, "hero_knockdown": clip,
		"source_cell": cell, "actor_cell": cell, "target_id": "", "recipients": [],
		"shield_away": away}


static func _replace_clip(cue: Dictionary, replacement: String) -> void:
	if not cue.is_empty() and not replacement.is_empty() and cue.clip != replacement:
		if not cue.has("fallback_clip"):
			cue["fallback_clip"] = cue.clip
		cue.clip = replacement


static func _event_binding(state: Dictionary, owner: Dictionary, kind: String) -> Dictionary:
	if owner.is_empty():
		return {}
	return Catalog.cast_event_binding(presentation_for(state, owner).get("events", {}).get(kind))


static func _event_clip(state: Dictionary, owner: Dictionary, kind: String) -> String:
	return _event_binding(state, owner, kind).get("clip", "")


static func _event_cue(state: Dictionary, owner: Dictionary, kind: String, cell: Variant) -> Dictionary:
	if not cell is Vector2i:
		return {}
	var binding := _event_binding(state, owner, kind)
	if binding.is_empty():
		return {}
	return {"unit_id": owner.id, "cast_key": cast_key_for(state, owner),
		"ordinary_presentation": true, "ordinary_role": kind, "source_cell": cell, "actor_cell": cell,
		"target_id": "", "recipients": []}.merged(binding)


static func _tactical_retreat(cue: Dictionary, state: Dictionary, actor: Dictionary,
		from: Vector2i, destination: Vector2i) -> void:
	var binding := _event_binding(state, actor, "tactical_retreat")
	if binding.is_empty():
		return
	var event_only: bool = cue.clip.is_empty()
	_replace_clip(cue, binding.clip)
	if binding.has("impact_frame"):
		cue["fallback_impact_frame"] = cue.get("impact_frame")
		cue["impact_frame"] = binding.impact_frame
	cue.erase("silent_action")
	cue["ordinary_presentation"] = true
	cue["ordinary_role"] = "tactical_retreat"
	cue["target_cell"] = destination
	if event_only and from.x != destination.x:
		cue["facing"] = signi(from.x - destination.x)


static func _add_death_heal(fall: Dictionary, state: Dictionary, actor: Dictionary, effect: Dictionary,
		spends: Array) -> void:
	var effects := spends if effect.is_empty() else spends + [effect]
	if not fall.has("performance"):
		var binding := _event_binding(state, actor, "death_heal")
		_replace_clip(fall, binding.clip)
		if binding.has("impact_frame"):
			fall["fallback_impact_frame"] = null
			fall["impact_frame"] = binding.impact_frame
		fall["performance"] = _effect_performance(actor.id, fall.cast_key, effects[0], "reaction")
		fall.performance.effects = effects
		fall["projection_fallback"] = true
	else:
		fall.performance.effects.append_array(effects)
	if not effect.is_empty():
		_recipient(fall, effect.target_id, effect.cell, "heal")


static func _preserve_later_hp(action: Dictionary, fall: Dictionary) -> void:
	# Multiple contacts of an ordinary action share one impact. Never rewind a
	# recipient's HP at the later gesture if that impact already showed a
	# subsequent HP change on the same recipient. The heal ink is still shown.
	var contacts: Array = action.get("performance", {}).get("effects", [])
	for heal: Dictionary in fall.performance.effects:
		if heal.kind == "heal" and contacts.any(func(effect): return effect.kind in ["damage", "heal"] \
				and effect.target_id == heal.target_id and effect.event_index > heal.event_index):
			heal["hp_superseded"] = true


static func _windup_cue(state: Dictionary, event: Dictionary, actors: Dictionary, positions: Dictionary) -> Dictionary:
	var owner: String = event.unit_id
	var cue := _event_cue(state, actors.get(owner, {}), "windup_strike", positions.get(owner))
	if not cue.is_empty():
		cue["ordinary_handler"] = "attack"
		cue["projection_fallback"] = true
		_aim(cue, "", event.position)
	return cue


static func _windup_span(events: Array, start: int) -> int:
	# The trait fires outside _execute_action. Only its contiguous combat
	# effects belong to the smash, never the next turn or round-end HP loss.
	var end := start + 1
	while end < events.size():
		var event: Dictionary = events[end]
		if event.has("resolved_action") or event.get("effect_timing") == "round_end" \
				or event.type not in ["damage", "heal", "reflect", "reflect_exhausted", "body_double",
					"status", "adjacent_damage_bonus", "health_damage_bonus", "adjacent_guard",
					"ally_death_guard", "ally_death_bonus", "borrowed_armor", "corpse_bell_marked",
					"death_blast", "retaliate"]:
			break
		end += 1
	return end - start


static func _ordinary_events(state: Dictionary, event: Dictionary, action: Dictionary, actors: Dictionary,
		positions: Dictionary, health: Dictionary, shifts: Dictionary, action_cue: Dictionary,
		project_borrowed_armor: bool) -> Array:
	var result := []
	var owner: String = event.get("unit_id", "")
	var target: String = event.get("target_id", "")
	var objective: Dictionary = state.get("objective", {})
	var kind: String = event.get("type", "")
	match kind:
		"borrowed_armor":
			if not event.has("amount"):
				var cue := _event_cue(state, actors.get(owner, {}), kind, positions.get(owner))
				if not cue.is_empty():
					_aim(cue, target, positions.get(target))
					_recipient(cue, target, positions.get(target), "guard")
				if project_borrowed_armor:
					var effect := {"kind": kind, "source_id": owner, "target_id": target,
						"cell": positions.get(target), "consumed": false}
					if not cue.is_empty():
						cue["performance"] = _effect_performance(owner, cue.cast_key, effect, "reaction")
						cue["projection_fallback"] = true
					else:
						cue = {"unit_id": owner, "presentation_boundary": true,
							"performance": _effect_performance(owner, "", effect, "boundary")}
				if not cue.is_empty():
					result.append(cue)
		"corpse_bell_raised":
			if not positions.has(owner):
				var cue := _event_cue(state, actors.get(owner, {}), kind, event.get("position"))
				if not cue.is_empty():
					var spawn := {"kind": "summon", "source_id": owner, "target_id": owner,
						"cell": event.position, "corpse_id": objective.get("corpse_bell", {}).get("corpse_id", "")}
					cue["performance"] = _effect_performance(owner, cue.cast_key, spawn, "reaction")
					cue["projection_fallback"] = true
					cue["reveal_at_start"] = true
					result.append(cue)
		"adjacent_guard", "adjacent_damage_bonus", "ally_death_guard", "retaliate":
			var cue := _event_cue(state, actors.get(owner, {}), kind, positions.get(owner))
			if not cue.is_empty():
				_aim(cue, target, positions.get(target))
				var feedback := "guard" if kind in ["adjacent_guard", "ally_death_guard"] else "status"
				# Retaliation damage has a separate event; mark its actual hit there.
				if kind != "retaliate":
					_recipient(cue, target, positions.get(target), feedback)
				result.append(cue)
		"reserve_arrival":
			var arrival: Dictionary = actors.get(owner, {})
			var vent: bool = arrival.get("character_id") == "mountain_vent_creature" \
				and state.get("mission_id") in ["empty_mountain", "one_last_flight"]
			if not positions.has(owner) and objective.get("handler") == "report_race" \
					and not arrival.is_empty() and arrival.get("character_id") == objective.get("guard_character") \
					and event.get("position") is Vector2i and event.position in objective.get("guard_entries", []):
				result.append({"unit_id": owner, "cast_key": cast_key_for(state, arrival), "clip": "",
					"ordinary_presentation": true, "ordinary_role": kind, "source_cell": event.position,
					"actor_cell": event.position, "target_id": "", "recipients": [],
					"presentation_kind": "projection", "reveal_at_start": true,
					"after_round": true, "action_beat": false})
			elif not positions.has(owner) and (vent or objective.get("handler") == "survive"):
				var cue := _event_cue(state, arrival, kind, event.get("position"))
				if not cue.is_empty():
					if vent:
						cue["reveal_at_start"] = true
					result.append(cue)
		"victory":
			var at: Variant = positions.get(target)
			if objective.get("handler") == "leave_zone" and objective.get("subject") == target \
					and state.get("outcome") == "victory" and int(health.get(target, 0)) > 0 \
					and at is Vector2i and event.get("position") == at \
					and not Board.in_zone(state, objective.zone, at):
				var cue := _event_cue(state, actors.get(target, {}), "leave_zone", at)
				if not cue.is_empty():
					cue["after_movement"] = true
					result.append(cue)
			var subject: String = objective.get("subject", "")
			if _at_dragon_roost(state, subject, positions.get(subject), int(health.get(subject, 0))):
				var cue := _event_cue(state, actors.get(subject, {}), "dragon_roost", positions[subject])
				if not cue.is_empty():
					cue["after_movement"] = true
					cue["wait_for_actor_landing"] = true
					result.append(cue)
		"move":
			var movement: String = event.get("objective_movement", "")
			if shifts.has(owner):
				if action.is_empty() and (_is_wagon(objective, owner, movement, "wagon_advance") \
						or (movement == "sheep_flee" and _is_sheep(objective, owner))):
					_append_motion(result, state, actors, positions, owner, movement, shifts[owner])
				elif action.is_empty() and objective.get("handler") == "dragon_escort" \
						and objective.get("subject") == owner:
					_append_motion(result, state, actors, positions, owner, "dragon_advance", shifts[owner])
				elif action_cue.is_empty() and event.get("tactical_retreat", false) \
						and action.get("unit_id") == owner:
					_append_motion(result, state, actors, positions, owner, "tactical_retreat", shifts[owner])
		"wait":
			if action.is_empty() and _is_wagon(objective, owner, event.get("objective_movement", ""), "wagon_stall"):
				var cue := _event_cue(state, actors.get(owner, {}), "wagon_stall", positions.get(owner))
				if not cue.is_empty():
					result.append(cue)
		"push", "pull", "repel", "swap":
			var reaction := "swapped" if kind == "swap" else "displaced"
			if shifts.has(target):
				_append_motion(result, state, actors, positions, target, reaction, shifts[target])
	for id in shifts:
		if int(health.get(id, 0)) > 0 and _sheep_in_pen(objective, id, shifts[id]) \
				and not _sheep_in_pen(objective, id, positions.get(id)):
			var settle := _event_cue(state, actors.get(id, {}), "sheep_entry", shifts[id])
			if not settle.is_empty():
				result.append(settle)
	return result


static func _append_motion(cues: Array, state: Dictionary, actors: Dictionary, positions: Dictionary,
		owner: String, kind: String, destination: Vector2i) -> void:
	var cue := _event_cue(state, actors.get(owner, {}), kind, positions.get(owner))
	if not cue.is_empty():
		cue["actor_cell"] = destination
		_aim(cue, "", destination)
		cues.append(cue)


static func _is_sheep(objective: Dictionary, id: String) -> bool:
	return objective.get("handler") == "herd_sheep" and id in objective.get("subjects", [])


static func _sheep_in_pen(objective: Dictionary, id: String, position: Variant) -> bool:
	return _is_sheep(objective, id) and position in objective.get("pen", [])


static func _is_wagon(objective: Dictionary, owner: String, movement: String, expected: String) -> bool:
	return objective.get("handler") == "wagon" and objective.get("subject") == owner and movement == expected


static func _at_dragon_roost(state: Dictionary, id: String, cell: Variant, hp: int) -> bool:
	var objective: Dictionary = state.get("objective", {})
	return hp > 0 and state.get("outcome") == "victory" and objective.get("handler") == "dragon_escort" \
		and objective.get("subject") == id and objective.get("destination") == cell


static func _start_cue(state: Dictionary, actor: Dictionary, action: Dictionary) -> Dictionary:
	if actor.is_empty():
		return {}
	var key := cast_key_for(state, actor)
	var presentation := presentation_for(state, actor)
	var ordinary := has_presentation(state, actor)
	var binding: Array = [] if ordinary else CLIPS.get(key, {}).get(action.ability_id, [])
	var ordinary_handler := ""
	var impact_frame: Variant = null
	if ordinary:
		var actions: Variant = presentation.get("actions", {})
		var declared: Variant = actions.get(action.ability_id) if actions is Dictionary else null
		if declared is Dictionary and declared.get("handler") in Catalog.CAST_ACTION_HANDLERS \
				and declared.get("clip") is String and not declared.clip.is_empty():
			ordinary_handler = declared.handler
			binding = [ordinary_handler, declared.clip]
			impact_frame = declared.get("impact_frame")
	if binding.is_empty():
		return {}
	var definitions: Dictionary = state.catalog.defs
	var ability: Dictionary = definitions.abilities.get(action.ability_id, {})
	var clip: String = binding[1]
	if ability.get("handler", "") != binding[0] \
			or (not ordinary and not _supports_shape(definitions, ability, clip)):
		return {}
	if ability.get("handler") == "repeat_batch":
		var recipe: Dictionary = definitions.abilities.get(action.get("recipe_id", ""), {})
		if recipe.get("handler") == "acid":
			clip = "etching_paste" if action.get("recipe_id") == "alchemist_etching_paste" else "acid"
		elif recipe.get("handler") != "healing_potion":
			return {}
	var cue := {"unit_id": actor.id, "cast_key": key, "clip": clip, "target_id": "",
		"source_cell": action.source_cell, "actor_cell": action.actor_cell, "recipients": []}
	if not ordinary_handler.is_empty():
		cue["ordinary_handler"] = ordinary_handler
		cue["ordinary_presentation"] = true
		cue["ordinary_role"] = "action"
		if impact_frame != null:
			cue["impact_frame"] = int(impact_frame)
		var action_bonus: Dictionary = presentation.actions[action.ability_id].get("bonus", {})
		if action.get("ally_death_bonus", "") == action_bonus.get("stat"):
			cue["bonus_clip"] = action_bonus.clip
		if ordinary_handler == "move":
			cue["target_cell"] = action.actor_cell
	elif clip == "retreat":
		cue["target_cell"] = action.actor_cell
	elif clip in ["pursue", "travel"]:
		cue["target_cell"] = action.actor_cell
		if key == "blacksmith":
			cue["ordinary_handler"] = "move"
	return cue


static func _supports_shape(definitions: Dictionary, ability: Dictionary, clip: String) -> bool:
	var params: Dictionary = ability.params
	var status: Dictionary = definitions.statuses.get(params.get("status", ""), {})
	match clip:
		"guard":
			return status.get("handler") == "reflect"
		"inspiring_melody", "melody":
			return status.get("handler") == "skip_action"
		"healing_sonnet":
			return not params.has("status")
		"summon_skeleton":
			return ability.targeting.kind == "cell" and params.get("character") == "skeleton"
		"raise_dead":
			return ability.targeting.kind == "entity" and params.get("character") == "zombie"
		_:
			return true


static func _observe_silent(cue: Dictionary, event: Dictionary, positions: Dictionary) -> void:
	var target: String = event.get("target_id", "")
	var cell: Variant = event.get("impact_position", positions.get(target))
	match event.get("type", ""):
		"damage":
			if int(event.get("amount", 0)) > 0 and event.get("source_id") == cue.unit_id:
				_recipient(cue, target, cell, "hit")
		"heal":
			if int(event.get("amount", 0)) > 0 and event.get("unit_id") == cue.unit_id:
				_recipient(cue, target, cell, "heal")
		"push", "pull", "repel", "swap":
			var destination: Variant = event.get("target_position") if event.type == "swap" \
				else event.get("position")
			if event.get("unit_id") == cue.unit_id and destination is Vector2i:
				_recipient(cue, target, destination, "shift")


static func _audio_action(cue: Dictionary, state: Dictionary, action: Dictionary) -> void:
	if action.has("source_ability_id"):
		return # The committed performance is available; don't dispatch the source sound.
	var ability: String = action.get("ability_id", "")
	var definition: Dictionary = state.catalog.defs.abilities.get(ability, {})
	if definition.is_empty():
		return
	cue["audio_ability"] = ability
	var handler: String = definition.get("handler", "")
	# A zero-damage gesture is not a physical hit, even when implemented by
	# the generic attack handler.
	if handler == "attack" and definition.get("params", {}).get("damage") == 0:
		handler = "harmless_attack"
	cue["audio_handler"] = handler
	cue["audio_recipe"] = action.get("recipe_id", "")


## Collect rules facts once, even when no clip or sound is bound. Effect
## cells are sampled before the event changes the local position ledger.
static func _observe_performance(cue: Dictionary, event: Dictionary, index: int,
		positions: Dictionary, health: Dictionary, actors: Dictionary, state: Dictionary,
		round_number: int, project_borrowed_armor: bool) -> void:
	if not cue.has("performance"):
		return
	var use: Dictionary = cue.performance
	var actor: String = use.actor_id
	var owner: String = event.get("unit_id", "")
	var source: String = event.get("source_id", owner)
	var target: String = event.get("target_id", "")
	var cell: Variant = event.get("impact_position", positions.get(target))
	if event.has("dose_delivery"):
		use["dose"] = event.dose_delivery.duplicate()
		_set_aim(use, use.dose.recipient_id, use.dose.cell, true)
		if FittedCastBindings.replays_fitted_dose(use):
			# Still an ordinary Repeat or ordinary fallback: only the bottled
			# delivery is fitted. Do not inherit the stock recipe's ink or sound.
			use["fitted_dose_replay"] = true
			cue["recipients"] = []
			for field in ["audio_ability", "audio_handler", "audio_recipe"]:
				cue.erase(field)
			_aim(cue, use.dose.recipient_id, use.dose.cell)
	var effect := {"source_id": source, "target_id": target, "cell": cell,
		"event_index": index, "kind": event.type}
	match event.type:
		"fitted_conversion", "performance":
			if owner == actor:
				_set_aim(use, target, cell)
			if event.type != "performance" or not event.has("status_id"):
				return
			effect["status_id"] = event.status_id
		"damage", "heal":
			if source != actor or event.get("damage_cause") in ["retaliate", "death_blast"]:
				return
			_set_aim(use, target, cell)
			effect = _hp_effect(event, index, positions, health)
			if effect.is_empty():
				return
		"borrowed_armor":
			if not project_borrowed_armor or not event.has("amount"):
				return
			effect["source_id"] = owner
			effect["consumed"] = true
		"reflect", "body_double":
			var ward: String = event.get("ward_id", owner if event.type == "body_double" else "")
			if ward.is_empty() or owner.is_empty():
				return
			_set_aim(use, ward, positions.get(ward))
			effect.merge({"ward_id": ward, "ward_cell": positions.get(ward), "target_id": target})
		"push", "repel", "pull":
			if owner != actor and target != actor:
				return
			_set_aim(use, target if owner == actor else owner, cell if owner == actor else positions.get(owner))
			effect.merge({"from": event.get("from_position", cell), "to": event.position, "phase": "landing"})
			if event.get("recoil_position") is Vector2i:
				use.effects.append(effect.merged({"kind": "recoil", "target_id": owner,
					"cell": positions.get(owner), "from": positions.get(owner), "to": event.recoil_position}, true))
		"move":
			if owner != actor:
				return
			_set_aim(use, target, cell)
			effect.merge({"target_id": owner, "cell": positions.get(owner),
				"from": event.get("from_position", positions.get(owner)), "to": event.position, "phase": "landing"}, true)
		"swap":
			if owner != actor:
				return
			_set_aim(use, target, cell)
			effect.merge({"from": cell, "to": event.target_position, "phase": "landing"})
			use.effects.append(effect.merged({"target_id": owner, "cell": positions.get(owner),
				"from": positions.get(owner), "to": event.position}, true))
		"fit", "nominate", "rally", "taunt":
			if source != actor:
				return
			_set_aim(use, target, cell)
			for field in ["status_id", "replaced_target_id"]:
				if event.has(field):
					effect[field] = event[field]
		"fitted_release":
			if owner != actor:
				return
			effect.merge({"source_id": owner, "fitting_source_id": source, "target_id": owner,
				"cell": positions.get(owner), "status_id": event.status_id}, true)
		"status":
			if event.get("consumed", false):
				if event.get("status_id") not in ["keep_your_head_down", "lend_a_shield", "steady_hands",
						"inspired", "cork_soles"]:
					return
				var affected: String = event.get("resisted_target_id", owner if target.is_empty() else target)
				effect.merge({"target_id": affected, "cell": positions.get(affected)}, true)
				if event.get("reaction_id") == "cork_soles":
					effect["resisted"] = true
					_set_aim(use, affected, effect.cell)
			elif owner == actor and not target.is_empty():
				_set_aim(use, target, cell)
			elif owner == actor and event.get("status_id") == "steady_hands":
				effect.merge({"target_id": actor, "cell": positions.get(actor)}, true)
			else:
				return
			for field in ["status_id", "status_ids", "removed", "consumed", "amount"]:
				if event.has(field):
					effect[field] = event[field]
		"primary_improvement":
			if owner != actor or event.get("status_id") != "inspired" or not event.get("consumed", false):
				return
			effect.merge({"target_id": actor, "cell": positions.get(actor), "status_id": "inspired",
				"consumed": true, "amount": event.get("amount", 0)}, true)
		"alchemy_reaction":
			if owner != actor:
				return
			effect.merge({"cell": use.get("dose", {}).get("cell", event.position),
				"reaction_id": event.reaction_id, "category": event.category, "applied": event.applied}, true)
			if event.applied and ReactionMarks.show_pending(event.reaction_id):
				effect["expires_after_round"] = round_number + int(not AlchemyReactions.ROUND_END.has(event.reaction_id))
		"shield_drop":
			if owner != actor:
				return
			effect["cell"] = event.position
			if use.form_id == "lend_a_shield":
				cue["shield_drop_cell"] = event.position
				effect["target_id"] = use.get("aim", {}).get("id", "")
		"shield_retrieve":
			effect.merge({"target_id": owner, "cell": event.position,
				"recipient_cell": positions.get(owner)}, true)
			# Retrieval is emitted just after its triggering motion. A direct
			# adjacent pickup has no such motion and stays at its own impact.
			for earlier: Dictionary in use.effects:
				if earlier.get("phase") == "landing" and earlier.target_id == owner \
						and earlier.to == positions.get(owner):
					effect["phase"] = "landing"
					effect["motion_event_index"] = earlier.event_index
		"shield_wall_placed":
			if owner != actor:
				return
			_set_aim(use, event.wall_id, event.position)
			effect.merge({"target_id": event.wall_id, "cell": event.position, "cells": event.cells.duplicate(),
				"hp_after": event.hp, "facing": event.get("facing", Vector2i.ZERO),
				"art_key": state.catalog.defs.objects[ShieldWall.OBJECT_ID].art_key}, true)
		"summon":
			if owner != actor:
				return
			_set_aim(use, target, event.position)
			effect.merge({"target_id": event.summon_id, "cell": event.position}, true)
			if event.has("corpse_id"):
				effect["corpse_id"] = event.corpse_id
			if event.has("hp"):
				effect["hp_after"] = event.hp
		"recall":
			_set_aim(use, target, event.position, true)
			effect.merge({"from": event.from_position, "to": event.position, "phase": "landing",
				"cast_key": cast_key_for(state, actors.get(target, {}))})
		"play_dead":
			var retired: String = event.summon_id
			_set_aim(use, retired, event.position, true)
			effect.merge({"cell": event.position, "phase": "handoff", "retired_id": retired,
				"retired_cast_key": cast_key_for(state, actors.get(retired, {})),
				"corpse_cast_key": cast_key_for(state, actors.get(target, {}))}, true)
		_:
			return
	use.effects.append(effect)
	if use.branch != "converted":
		return
	if use.has("aim"):
		_aim(cue, use.aim.id, use.aim.cell)
	# Neutral feedback only for the changes already supported by the board.
	match effect.kind:
		"damage", "heal":
			_recipient(cue, target, cell, "hit" if effect.kind == "damage" else "heal")
		"push", "repel", "pull":
			_recipient(cue, target, effect.to, "shift")


## Spending records don't carry a source. Match the next outcome for the
## same recipient before routing it through that outcome's existing cue.
static func _alchemy_spend_beats(events: Array) -> Dictionary:
	var by_beat := {}
	var hits := {}
	var heals := {}
	var moves := {}
	for index in range(events.size() - 1, -1, -1):
		var event: Dictionary = events[index]
		var target: String = event.get("target_id", "")
		match event.type:
			"damage":
				hits[target] = index
			"heal":
				heals[target] = index
			"move", "push", "pull", "repel", "swap", "recall":
				for id in _position_changes(event, {}):
					moves[id] = index
			"status":
				var reaction_id: String = event.get("reaction_id", "")
				if not event.get("consumed", false) or not ReactionMarks.show_pending(reaction_id):
					continue
				var beat := index
				match ReactionMarks.motif_for(reaction_id):
					"hit":
						beat = hits.get(target, index)
					"heal":
						beat = heals.get(target, index)
					"move":
						# A blocked move has no landing; it spends at the attempt.
						if reaction_id == "ball_bearings":
							beat = moves.get(target, index)
				by_beat.get_or_add(beat, []).push_front(index)
	return by_beat


static func _alchemy_spend_effects(events: Array, spends: Array, source: String, positions: Dictionary) -> Array:
	var effects := []
	for index: int in spends:
		var event: Dictionary = events[index]
		var effect := {"kind": "alchemy_consumed", "reaction_id": event.reaction_id,
			"source_id": source, "target_id": event.target_id, "cell": positions.get(event.target_id),
			"event_index": index}
		if event.has("effect_timing"):
			effect["timing"] = event.effect_timing
		effects.append(effect)
	return effects


static func _hp_effect(event: Dictionary, index: int, positions: Dictionary, health: Dictionary) -> Dictionary:
	var amount := int(event.get("amount", 0))
	if amount <= 0:
		return {}
	var target: String = event.get("target_id", "")
	var source: String = event.get("source_id", event.get("unit_id", target))
	var effect := {"kind": event.type, "source_id": source, "target_id": target,
		"cell": event.get("impact_position", positions.get(target)), "event_index": index, "amount": amount}
	if event.has("effect_timing"):
		effect["timing"] = event.effect_timing
	if health.has(target):
		effect["hp_before"] = int(health[target])
		var delta := amount if event.type == "heal" else -amount
		effect["hp_after"] = maxi(0, effect.hp_before + delta)
	return effect


static func _attach_hit_projection(cue: Dictionary, cast_key: String, effects: Array) -> void:
	if not cue.has("performance"):
		cue["performance"] = _effect_performance(cue.unit_id, cast_key, effects[0], "reaction")
		cue.performance.effects = effects
		cue["presentation_kind"] = "projection"
	else:
		cue.performance.effects.append_array(effects)


static func _project_effects(state: Dictionary, unit: Dictionary, source: String, effects: Array,
		branch: String) -> Dictionary:
	var key := cast_key_for(state, unit)
	var performance := _effect_performance(source, key, effects[0], branch)
	performance.effects = effects
	return {"unit_id": source, "cast_key": key, "clip": "", "recipients": [],
		"presentation_kind": "projection", "performance": performance}


static func _effect_performance(source: String, key: String, effect: Dictionary, branch: String) -> Dictionary:
	return {"actor_id": source, "cast_key": key, "source_ability_id": "", "form_id": "",
		"source_handler": "", "branch": branch, "effects": [effect]}


static func _set_aim(use: Dictionary, id: String, cell: Variant, replace := false) -> void:
	if cell is Vector2i and (replace or not use.has("aim")):
		use["aim"] = {"id": id, "cell": cell}


static func _ordinary_knight_push(cue: Dictionary) -> bool:
	var use: Dictionary = cue.get("performance", {})
	return cue.get("cast_key") == "knight" and use.get("branch") in ["ordinary", "fallback"] \
		and use.get("form_id") == "knight_push" and use.get("source_ability_id") == "knight_push" \
		and use.get("source_handler") == "push"


static func _ordinary_wasnt_me(cue: Dictionary) -> bool:
	var use: Dictionary = cue.get("performance", {})
	return cue.get("cast_key") == "rogue" and cue.get("clip") == "misdirect" \
		and use.get("branch") in ["ordinary", "fallback"] \
		and use.get("form_id") == "rogue_wasnt_me" \
		and use.get("source_ability_id") == "rogue_wasnt_me"


static func _observe(cue: Dictionary, event: Dictionary, positions: Dictionary) -> void:
	if event.type == "swap" and event.unit_id == cue.unit_id \
			and event.position == cue.actor_cell and event.position != cue.source_cell:
		cue["swap_partner_id"] = event.target_id
	if cue.get("ordinary_presentation", false):
		_observe_ordinary_action(cue, event, positions)
		return
	var id: String = event.get("target_id", "")
	var cell: Variant = event.get("impact_position", positions.get(id))
	var actor: String = cue.unit_id
	var clip: String = cue.clip
	var own_action: bool = event.get("unit_id") == actor
	match event.type:
		"heal":
			if own_action and clip == "ally_heal":
				_observe_heal(cue, event, cell)
			elif own_action and clip == "potion":
				_aim(cue, id, cell)
				if event.amount > 0:
					_recipient(cue, id, cell, "heal")
			elif own_action and clip in ["inspiring_melody", "melody"] and event.amount > 0:
				_recipient(cue, id, cell, "heal")
		"performance":
			if own_action and clip in ["inspiring_melody", "melody"]:
				_aim(cue, id, cell)
				if event.has("status_id"):
					_recipient(cue, id, cell, "status")
		"aura":
			if own_action and clip == "guard":
				_recipient(cue, actor, cue.source_cell, "guard")
		"reflect":
			if _ordinary_wasnt_me(cue) and not cue.has("target_cell"):
				var ward: String = event.get("ward_id", "")
				_aim(cue, ward, positions.get(ward))
			if clip in ["close_thrust", "ranged_cast"]:
				var ward: String = event.get("ward_id", "")
				if not cue.has("target_cell"):
					_aim(cue, ward, positions.get(ward))
				_recipient(cue, ward, positions.get(ward), "guard")
			if clip in STRIKES and not cue.has("target_cell"):
				# A fully absorbed strike still took place. Use the ward as
				# the aiming point; only an actual damage event overrides it.
				var ward: String = event.get("ward_id", "")
				_aim(cue, ward, positions.get(ward))
		"body_double":
			if _ordinary_wasnt_me(cue) and not cue.has("target_cell"):
				var original: String = event.get("unit_id", "")
				_aim(cue, original, positions.get(original))
			if clip in ["close_thrust", "ranged_cast"]:
				var original: String = event.get("unit_id", "")
				_aim(cue, original, positions.get(original))
		"damage":
			if _ordinary_knight_push(cue):
				if event.get("source_id") == actor and int(event.get("amount", 0)) > 0:
					_recipient(cue, id, cell, "hit")
			elif _ordinary_wasnt_me(cue) and event.get("source_id") == actor \
					and not event.has("damage_cause"):
				if not cue.has("target_cell"):
					_aim(cue, id, cell)
				if int(event.get("amount", 0)) > 0:
					_recipient(cue, id, cell, "hit")
			elif cue.get("cast_key") == "blacksmith" and clip == "sweep" \
					and cue.get("performance", {}).get("form_id") == "blacksmith_sweep" \
					and event.get("source_id") == actor and int(event.get("amount", 0)) > 0:
				# Performance aim keeps the chosen primary, even when armor
				# absorbs that hit and only a secondary takes damage.
				_recipient(cue, id, cell, "hit")
			elif clip in ["close_thrust", "ranged_cast"] \
					and event.get("source_id") == actor:
				if not cue.has("target_cell"):
					_aim(cue, id, cell)
				_recipient(cue, id, cell, "hit")
			elif clip in STRIKES and event.get("source_id") == actor:
				if clip != "wave" and not _has_recipient(cue, "hit"):
					_aim(cue, id, cell)
				_recipient(cue, id, cell, "hit")
			elif clip in ["acid", "etching_paste"] and event.get("source_id") == actor:
				if not cue.has("target_cell"):
					_aim(cue, id, cell)
				_recipient(cue, id, cell, "hit")
			elif clip == "ring_sparks" and event.get("source_id") == actor:
				_recipient(cue, id, cell, "hit")
		"alchemy_reaction":
			var use: Dictionary = cue.get("performance", {})
			var shared_sample: bool = cue.get("cast_key") == "alchemist" \
				and use.get("form_id") == "alchemist_shared_sample" \
				and use.get("source_ability_id") == "alchemist_shared_sample" \
				and use.get("branch") in ["ordinary", "fallback"]
			if own_action and shared_sample and clip == "acid":
				# Performance collection runs first; the first reaction is the
				# selected primary, even if another event preceded it.
				var reactions: Array = use.get("effects", []).filter(func(effect):
					return effect.get("kind") == "alchemy_reaction" and effect.get("source_id") == actor)
				if reactions.size() == 1:
					_aim(cue, id, event.get("position", cell))
			elif own_action and not shared_sample and (clip in ["potion", "acid"] \
					or (clip == "etching_paste" and not cue.has("target_cell"))):
				_aim(cue, id, event.get("position", cell))
		"shield_drop":
			if own_action and clip == "shield_throw":
				cue["shield_drop_cell"] = event.position
				if not cue.has("target_cell"):
					cue["target_cell"] = event.position
		"pull":
			if clip in ["pull", "rescue_line"]:
				# Dig In reverses the geometry and names the defender as
				# the event's unit, not as the initiator of the cast.
				if own_action:
					_aim(cue, id, cell)
				else:
					var defender: String = event.unit_id
					_aim(cue, defender, positions.get(defender))
				_recipient(cue, id, event.position, "shift")
		"repel", "push":
			if own_action and clip in ["say_hello", "grave_bell"]:
				_aim(cue, id, cell)
				_recipient(cue, id, event.position, "shift")
			elif own_action and clip == "push":
				_aim(cue, id, cell)
				if not _ordinary_knight_push(cue) or event.position != cell:
					_recipient(cue, id, event.position, "shift")
			elif own_action and clip == "blast":
				_recipient(cue, id, event.position, "shift")
		"swap":
			if own_action and clip in ["swap", "dodge"]:
				_aim(cue, id, cell)
				_recipient(cue, id, event.target_position, "shift")
		"misdirect":
			var use: Dictionary = cue.get("performance", {})
			var furniture_mark: bool = cue.get("cast_key") == "rogue" \
				and use.get("form_id") == "rogue_blame_furniture" \
				and use.get("branch") in ["ordinary", "fallback"] \
				and event.get("status_id") == "furniture_misdirected"
			if own_action and clip == "misdirect" and (event.has("victim_id") or furniture_mark):
				if not _ordinary_wasnt_me(cue) or not cue.has("target_cell"):
					_aim(cue, id, cell)
				_recipient(cue, id, cell, "status")
		"status":
			var use: Dictionary = cue.get("performance", {})
			var padding_mark: bool = own_action and cue.get("cast_key") == "healer" \
				and clip == "ally_heal" and use.get("form_id") == "healer_apply_padding" \
				and use.get("source_ability_id") == "healer_apply_padding" \
				and use.get("branch") in ["ordinary", "fallback"] \
				and event.get("status_id") == "padding" \
				and not event.get("consumed", false) and not event.get("removed", false) \
				and int(event.get("amount", 0)) > 0 and not id.is_empty() and positions.get(id) is Vector2i
			if padding_mark:
				if id == actor:
					cue["clip"] = "self_heal"
				_aim(cue, id, positions.get(id))
				_recipient(cue, id, positions.get(id), "guard")
			elif own_action and clip in ["dont_go", "tripwire"]:
				_aim(cue, id, cell)
				_recipient(cue, id, cell, "status")
			elif clip in ["rescue_line", "grave_bell", "push", "pull"] and event.get("reaction_id") == "cork_soles":
				var resisted: String = event.get("resisted_target_id", id)
				_aim(cue, resisted, positions.get(resisted))
		"summon":
			if own_action and clip in ["summon_skeleton", "raise_dead"]:
				_aim(cue, id, event.position)
				_recipient(cue, event.summon_id, event.position, "summon")
		"nominate":
			if own_action and clip == "nominate":
				_aim(cue, id, cell)
				_recipient(cue, id, cell, "status")


static func _observe_ordinary_action(cue: Dictionary, event: Dictionary, positions: Dictionary) -> void:
	var handler: String = cue.ordinary_handler
	var actor: String = cue.unit_id
	var target: String = event.get("target_id", "")
	var cell: Variant = positions.get(target)
	var owner: String = event.get("unit_id", "")
	if handler in ["attack", "blast", "push", "perform", "sweep"]:
		_observe_ordinary_strike(cue, event, positions)
	match event.get("type"):
		"pull":
			if handler != "hook":
				return
			if owner == actor:
				_aim(cue, target, cell)
			elif target == actor:
				# Dig In names the reversing defender as owner; the Hookhand still cast.
				_aim(cue, owner, positions.get(owner))
			else:
				return
			_observe_shift(cue, target, cell, event.position)
		"push", "repel":
			if owner == actor and handler in ["push", "blast"]:
				if not cue.has("target_cell"):
					_aim(cue, target, cell)
				_observe_shift(cue, target, cell, event.position)
		"swap":
			if handler == "swap_ally" and owner == actor:
				_aim(cue, target, cell)
				_observe_shift(cue, target, cell, event.target_position)
		"heal":
			if owner == actor and handler in ["enemy_heal", "perform"]:
				if not cue.has("target_cell"):
					_aim(cue, target, cell)
				if int(event.get("amount", 0)) > 0:
					_recipient(cue, target, cell, "heal")
		"performance":
			if handler == "perform" and owner == actor:
				_aim(cue, target, cell)
				if event.has("status_id"):
					_recipient(cue, target, cell, "status")
		"status":
			if handler == "perform" and owner == actor and target != actor:
				if not cue.has("target_cell"):
					_aim(cue, target, cell)
				_recipient(cue, target, cell, "status")
			elif handler in ["push", "hook"] and event.get("reaction_id") == "cork_soles":
				var intended: String = event.get("resisted_target_id", "")
				_aim(cue, intended, positions.get(intended))
		"wait":
			if handler == "push" and owner == actor and not cue.has("target_cell"):
				_aim(cue, target, cell)


static func _observe_shift(cue: Dictionary, target: String, from: Variant, destination: Vector2i) -> void:
	if destination != from:
		_recipient(cue, target, destination, "shift")


static func _observe_ordinary_strike(cue: Dictionary, event: Dictionary, positions: Dictionary) -> void:
	match event.get("type"):
		"body_double":
			var original: String = event.get("unit_id", "")
			_aim(cue, original, positions.get(original))
		"reflect":
			var ward: String = event.get("ward_id", "")
			if not cue.has("target_cell"):
				_aim(cue, ward, positions.get(ward))
			_recipient(cue, ward, positions.get(ward), "guard")
		"damage":
			if event.get("source_id") == cue.unit_id and not event.has("damage_cause"):
				var target: String = event.get("target_id", "")
				var cell: Variant = event.get("impact_position", positions.get(target))
				if not cue.has("target_cell"):
					_aim(cue, target, cell)
				if int(event.get("amount", 0)) > 0:
					_recipient(cue, target, cell, "hit")


static func _observe_heal(cue: Dictionary, event: Dictionary, cell: Variant) -> void:
	var id: String = event.get("target_id", "")
	if id == cue.unit_id:
		cue.clip = "self_heal"
	# Prefer an ally who actually restored HP over an earlier full-health
	# allocation. A successful wasted cast still plays its animation.
	if not cue.has("target_cell") or (event.amount > 0 and not _has_recipient(cue, "heal")):
		_aim(cue, id, cell)
	if event.amount > 0:
		_recipient(cue, id, cell, "heal")


static func _aim(cue: Dictionary, id: String, cell: Variant) -> void:
	if cell is Vector2i:
		cue.target_id = id
		cue["target_cell"] = cell


static func _recipient(cue: Dictionary, id: String, cell: Variant, kind: String) -> void:
	if id.is_empty() or not cell is Vector2i:
		return
	var entry := {"id": id, "cell": cell, "kind": kind}
	if entry not in cue.recipients:
		cue.recipients.append(entry)


static func _has_recipient(cue: Dictionary, kind: String) -> bool:
	return cue.recipients.any(func(recipient: Dictionary) -> bool: return recipient.kind == kind)


static func _position_changes(event: Dictionary, positions: Dictionary) -> Dictionary:
	var changes := {}
	match event.get("type"):
		"move", "reserve_arrival", "corpse_bell_raised":
			changes[event.unit_id] = event.position
		"push", "repel":
			changes[event.target_id] = event.position
		"pull":
			changes[event.target_id] = event.position
			if event.has("recoil_position"):
				changes[event.unit_id] = event.recoil_position
		"swap":
			changes[event.unit_id] = event.position
			changes[event.target_id] = event.target_position
		"summon":
			changes[event.summon_id] = event.position
		"recall":
			changes[event.target_id] = event.position
	for id in changes.keys():
		if changes[id] == positions.get(id):
			changes.erase(id)
	return changes
