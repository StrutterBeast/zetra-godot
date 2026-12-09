extends Control
## {{TITLE}}: a card battler (deckbuilder) starter made with Zetra Templates.
## Each turn you draw 5 cards and have 3 energy. Play cards by clicking them, then End turn. The enemy
## shows what it will do next (its intent). Win a fight, pick one of three new cards, go deeper.
## Add cards in CARDS (name, cost, kind, amount, text). Kinds: attack, block, heal, draw, energy.

const START_HP := {{HP}}
const FIGHTS := {{FIGHTS}}
const HAND := 5
const ENERGY := 3
const CARDS := {
	"Strike": [1, "attack", 6, "Deal 6 damage"],
	"Heavy Blow": [2, "attack", 14, "Deal 14 damage"],
	"Defend": [1, "block", 5, "Gain 5 block"],
	"Bulwark": [2, "block", 12, "Gain 12 block"],
	"Bandage": [1, "heal", 4, "Heal 4"],
	"Insight": [0, "draw", 2, "Draw 2 cards"],
	"Adrenaline": [0, "energy", 1, "Gain 1 energy"],
	"Flurry": [0, "attack", 3, "Deal 3 damage"],
}
const ENEMY_NAMES := ["Goblin", "Skeleton", "Cave Troll", "Wraith", "Dragon", "Lich", "Demon"]

var deck: Array = []
var draw_pile: Array = []
var discard: Array = []
var hand: Array = []
var hp := START_HP
var block := 0
var energy := ENERGY
var fight := 0
var e_name := ""
var e_hp := 0
var e_max := 0
var e_block := 0
var e_intent: Array = []     # ["attack", n] or ["block", n]
var rewards: Array = []
var message := ""
var state := "fight"          # fight, reward, over

var info: Label
var hand_box: HBoxContainer
var end_btn: Button
var reward_box: HBoxContainer


func _ready() -> void:
	randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for n in ["Strike", "Strike", "Strike", "Strike", "Defend", "Defend", "Defend", "Defend", "Bandage", "Heavy Blow"]:
		deck.append(n)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 14)
	add_child(v)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 20)
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	reward_box = HBoxContainer.new()
	reward_box.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(reward_box)
	hand_box = HBoxContainer.new()
	hand_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_box.add_theme_constant_override("separation", 10)
	v.add_child(hand_box)
	end_btn = Button.new()
	end_btn.text = "End turn"
	end_btn.pressed.connect(_end_turn)
	v.add_child(end_btn)
	_start_fight()


func _start_fight() -> void:
	e_name = ENEMY_NAMES[mini(fight, ENEMY_NAMES.size() - 1)]
	e_max = 20 + fight * 12
	e_hp = e_max
	e_block = 0
	draw_pile = deck.duplicate()
	draw_pile.shuffle()
	discard.clear()
	hand.clear()
	state = "fight"
	_start_turn()


func _start_turn() -> void:
	block = 0
	energy = ENERGY
	e_block = 0
	var dmg := 5 + fight * 2 + randi() % 4
	e_intent = ["attack", dmg] if randf() < 0.7 else ["block", 6 + fight * 2]
	_draw_cards(HAND)
	message = "Your turn."
	_refresh()


func _draw_cards(n: int) -> void:
	for i in n:
		if draw_pile.is_empty():
			draw_pile = discard.duplicate()
			discard.clear()
			draw_pile.shuffle()
		if draw_pile.is_empty():
			return
		hand.append(draw_pile.pop_back())


func _play(i: int) -> void:
	if state != "fight":
		return
	var card_name: String = hand[i]
	var c: Array = CARDS[card_name]
	if energy < int(c[0]):
		message = "Not enough energy."
		_refresh()
		return
	energy -= int(c[0])
	hand.remove_at(i)
	discard.append(card_name)
	match String(c[1]):
		"attack":
			var d := int(c[2])
			var absorbed := mini(d, e_block)
			e_block -= absorbed
			e_hp -= d - absorbed
		"block":
			block += int(c[2])
		"heal":
			hp = mini(START_HP, hp + int(c[2]))
		"draw":
			_draw_cards(int(c[2]))
		"energy":
			energy += int(c[2])
	if e_hp <= 0:
		_won()
		return
	message = "Played %s." % card_name
	_refresh()


func _end_turn() -> void:
	if state != "fight":
		return
	discard.append_array(hand)
	hand.clear()
	if e_intent[0] == "attack":
		var d := int(e_intent[1])
		var absorbed := mini(d, block)
		hp -= d - absorbed
		message = "%s hits for %d (%d blocked)." % [e_name, d, absorbed]
	else:
		e_block += int(e_intent[1])
		message = "%s defends." % e_name
	if hp <= 0:
		state = "over"
		_refresh()
		return
	_start_turn()
	message = "Enemy turn done. Your turn."
	_refresh()


func _won() -> void:
	fight += 1
	if fight >= FIGHTS:
		state = "over"
		message = "You cleared all %d fights! Victory!" % FIGHTS
		_refresh()
		return
	state = "reward"
	rewards.clear()
	var names := CARDS.keys()
	for i in 3:
		rewards.append(names[randi() % names.size()])
	message = "Victory! Pick a card to add to your deck."
	hp = mini(START_HP, hp + 6)
	_refresh()


func _pick_reward(i: int) -> void:
	deck.append(rewards[i])
	_start_fight()


func _refresh() -> void:
	for ch in hand_box.get_children():
		ch.queue_free()
	for ch in reward_box.get_children():
		ch.queue_free()
	end_btn.visible = state == "fight"
	if state == "fight":
		for i in hand.size():
			hand_box.add_child(_card_button(String(hand[i]), func(): _play(i)))
		var intent := "Attack %d" % e_intent[1] if e_intent[0] == "attack" else "Defend %d" % e_intent[1]
		info.text = "%s  (fight %d/%d)\nEnemy HP %d/%d   Block %d\nIntent: %s\n\nYou: HP %d/%d   Block %d   Energy %d/%d   Deck %d  Draw %d  Discard %d\n\n%s" % [e_name, fight + 1, FIGHTS, e_hp, e_max, e_block, intent, hp, START_HP, block, energy, ENERGY, deck.size(), draw_pile.size(), discard.size(), message]
	elif state == "reward":
		for i in rewards.size():
			reward_box.add_child(_card_button(String(rewards[i]), func(): _pick_reward(i)))
		info.text = "%s\nHP %d/%d" % [message, hp, START_HP]
	else:
		info.text = (message if hp > 0 else "You were defeated in fight %d." % (fight + 1)) + "\n\nPress F5 or restart the scene to try again."


func _card_button(card_name: String, cb: Callable) -> Button:
	var c: Array = CARDS[card_name]
	var b := Button.new()
	b.text = "%s\nCost %d\n%s" % [card_name, c[0], c[3]]
	b.custom_minimum_size = Vector2(130, 150)
	b.pressed.connect(cb)
	return b
