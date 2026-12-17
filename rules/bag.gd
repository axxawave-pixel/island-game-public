class_name Bag
extends RefCounted
## A bag or a chest: fixed slots of {id, count}. Stack sizes come from items.json.
## Unknown item ids (from an older or newer game) are kept, never dropped.

var data: RulesData
var slots: Array = []   # each: {} for empty, or {"id": String, "count": int}

func _init(d: RulesData, slot_count: int = -1) -> void:
	data = d
	if slot_count < 0:
		slot_count = int(d.get_value("bag", "bagSlots"))
	slots.resize(slot_count)
	for i in slot_count:
		slots[i] = {}

func stack_of(id: String) -> int:
	return max(1, int(data.item(id).get("stack", 99)))

func count(id: String) -> int:
	var n := 0
	for s in slots:
		if s.get("id", "") == id:
			n += int(s["count"])
	return n

## How many of id would fit right now.
func room_for(id: String) -> int:
	var room := 0
	var st := stack_of(id)
	for s in slots:
		if s.is_empty():
			room += st
		elif s["id"] == id:
			room += max(0, st - int(s["count"]))
	return room

## Adds what fits; returns what did not fit (0 = all in).
func add(id: String, n: int) -> int:
	var st := stack_of(id)
	for s in slots:   # top up existing stacks first
		if n <= 0:
			break
		if not s.is_empty() and s["id"] == id and s["count"] < st:
			var put: int = min(n, st - s["count"])
			s["count"] += put
			n -= put
	for i in slots.size():
		if n <= 0:
			break
		if slots[i].is_empty():
			var put: int = min(n, st)
			slots[i] = {"id": id, "count": put}
			n -= put
	return n

## Removes up to n; returns how many were removed. Takes from the last stacks first.
func remove(id: String, n: int) -> int:
	var took := 0
	for i in range(slots.size() - 1, -1, -1):
		if took >= n:
			break
		var s: Dictionary = slots[i]
		if not s.is_empty() and s["id"] == id:
			var t: int = min(n - took, s["count"])
			s["count"] -= t
			took += t
			if s["count"] == 0:
				slots[i] = {}
	return took

func to_dict() -> Array:
	var out := []
	for s in slots:
		out.append(s.duplicate())
	return out

static func from_dict(d: RulesData, saved: Array, slot_count: int = -1) -> Bag:
	var b := Bag.new(d, max(slot_count, saved.size()))
	for i in saved.size():
		var s: Dictionary = saved[i]
		b.slots[i] = {} if s.is_empty() else {"id": String(s["id"]), "count": int(s["count"])}
	return b


## The 8 gear slots (STANDARDS rule 6). Only items whose "slot" matches go in.
class Gear:
	extends RefCounted
	var data: RulesData
	var worn: Dictionary = {}

	func _init(d: RulesData) -> void:
		data = d
		for slot in d.get_value("bag", "gearSlots"):
			worn[slot] = ""

	## Returns the id that was in the slot before ("" if none), or null if it can't go there.
	func wear(id: String):
		var slot: String = data.item(id).get("slot", "")
		if slot == "" or not worn.has(slot):
			return null
		var old: String = worn[slot]
		worn[slot] = id
		return old


## Put a kite part on the player's kite (character["kite"]). Returns the part it replaced,
## or null if the item isn't a kite part. Showing, folding and the off setting are drawing rules.
static func fit_kite_part(d: RulesData, character: Dictionary, id: String):
	var part: String = d.item(id).get("kitePart", "")
	if part == "":
		return null
	var kite: Dictionary = character.get_or_add("kite", (d.get_value("bag", "kiteStart") as Dictionary).duplicate())
	var old: String = kite.get(part, "")
	kite[part] = id
	return old
