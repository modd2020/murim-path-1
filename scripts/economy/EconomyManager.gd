extends Node
## 3-tier money (อีแปะ copper / ตำลึงเงิน silver / ตำลึงทอง gold), shop buy / sell and the
## Information Guild (หอข่าวสารหมื่นรู้). Autoload (Sprint 6).
## Money is stored as ONE integer copper total (PartyManager.copper_cash) so conversion can never
## drift; gold / silver are only for input and display. Rates, prices and intel live in
## economy.json / items.json (DataManager). All results are {"ok", "message", ...}.

const TIERS: Array[String] = ["gold", "silver", "copper"]
## Sanity cap per coin tier so a bad value can never overflow the copper total.
const MAX_COINS_PER_TIER := 1_000_000_000


func _dm() -> Node:
	return get_node("/root/DataManager")


func _party() -> Node:
	return get_node("/root/PartyManager")


func _bus() -> Node:
	return get_node_or_null("/root/EventBus")


func _currency() -> Dictionary:
	return _dm().get_economy_rule("currency", {})


# --- Conversion ---

func copper_per_silver() -> int:
	return maxi(1, int(_currency().get("copper_per_silver", 100)))


func copper_per_gold() -> int:
	return copper_per_silver() * maxi(1, int(_currency().get("silver_per_gold", 10)))


## Total copper of an amount given as an int (already copper) or a {gold, silver, copper}
## dictionary. Returns -1 for invalid input (negative or non-integer parts, unknown keys).
func to_copper(amount: Variant) -> int:
	if amount is int:
		return amount if amount >= 0 else -1
	if amount is float:
		var f: float = amount
		return int(f) if f >= 0.0 and f == floorf(f) else -1
	if not (amount is Dictionary):
		return -1
	var total := 0
	for key: Variant in (amount as Dictionary).keys():
		var part: Variant = amount[key]
		var n := -1
		if part is int:
			n = part
		elif part is float and float(part) == floorf(float(part)):
			n = int(part)  # JSON numbers parse as float
		if n < 0 or n > MAX_COINS_PER_TIER:
			return -1
		match String(key):
			"gold":
				total += n * copper_per_gold()
			"silver":
				total += n * copper_per_silver()
			"copper":
				total += n
			_:
				return -1
	return total


## Splits a copper total into {gold, silver, copper} (largest coins first).
func from_copper(total: int) -> Dictionary:
	var t := maxi(0, total)
	var gold := t / copper_per_gold()
	t -= gold * copper_per_gold()
	var silver := t / copper_per_silver()
	return {"gold": gold, "silver": silver, "copper": t - silver * copper_per_silver()}


## "1 ตำลึงทอง 2 ตำลึงเงิน 35 อีแปะ" (zero tiers skipped; "0 อีแปะ" for nothing).
func format_money(total: int, english: bool = false) -> String:
	var names: Dictionary = _currency().get("names_en" if english else "names_th", {})
	var parts: Array[String] = []
	var split := from_copper(total)
	for tier in TIERS:
		if int(split[tier]) > 0:
			parts.append("%d %s" % [split[tier], names.get(tier, tier)])
	if parts.is_empty():
		parts.append("0 %s" % names.get("copper", "copper"))
	return " ".join(parts)


# --- Wallet ---

func get_balance() -> int:
	return int(_party().copper_cash)


func get_balance_split() -> Dictionary:
	return from_copper(get_balance())


func can_afford(amount: Variant) -> bool:
	var c := to_copper(amount)
	return c >= 0 and c <= get_balance()


## Adds money (int copper or {gold, silver, copper}). Invalid amounts are refused.
func add_money(amount: Variant) -> bool:
	var c := to_copper(amount)
	if c < 0:
		push_warning("EconomyManager: invalid amount %s" % str(amount))
		return false
	return _party().add_copper(c) if c > 0 else true


## Spends money atomically: either the whole amount is paid or nothing changes.
func spend_money(amount: Variant) -> bool:
	var c := to_copper(amount)
	if c < 0 or c > get_balance():
		return false
	return _party().add_copper(-c) if c > 0 else true


# --- Shop (prices from items.json via DataManager) ---

func get_buy_price(item_id: String, quantity: int = 1) -> int:
	var item: Dictionary = _dm().get_item_data(item_id)
	if item.is_empty() or quantity <= 0:
		return -1
	var shop: Dictionary = _dm().get_economy_rule("shop", {})
	return roundi(int(item.get("price_copper", 0)) * float(shop.get("buy_price_mult", 1.0))) * quantity


func get_sell_price(item_id: String, quantity: int = 1) -> int:
	var item: Dictionary = _dm().get_item_data(item_id)
	if item.is_empty() or quantity <= 0:
		return -1
	var shop: Dictionary = _dm().get_economy_rule("shop", {})
	if String(item.get("type", "")) in (shop.get("unsellable_types", []) as Array):
		return -1
	var each := maxi(int(shop.get("min_sell_price", 1)), floori(int(item.get("price_copper", 0)) * float(shop.get("sell_price_ratio", 0.5))))
	return each * quantity


func buy_item(item_id: String, quantity: int = 1) -> Dictionary:
	var item: Dictionary = _dm().get_item_data(item_id)
	if item.is_empty():
		return _result(false, "ไม่มีสินค้า %s" % item_id)
	if quantity <= 0:
		return _result(false, "จำนวนไม่ถูกต้อง")
	var cost := get_buy_price(item_id, quantity)
	if not spend_money(cost):
		return _result(false, "เงินไม่พอซื้อ%s x%d (ราคา %s มีอยู่ %s)" % [_name(item), quantity, format_money(cost),
			format_money(get_balance())], {"cost": cost})
	_party().add_item(item_id, quantity)
	var bus := _bus()
	if bus:
		bus.item_bought.emit(item_id, quantity, cost)
	return _result(true, "ซื้อ%s x%d ราคา %s" % [_name(item), quantity, format_money(cost)], {"cost": cost})


func sell_item(item_id: String, quantity: int = 1) -> Dictionary:
	var item: Dictionary = _dm().get_item_data(item_id)
	if item.is_empty() or quantity <= 0:
		return _result(false, "ขายไม่ได้")
	var income := get_sell_price(item_id, quantity)
	if income < 0:
		return _result(false, "%s ขายไม่ได้" % _name(item))
	if not _party().remove_item(item_id, quantity):
		return _result(false, "มี%sไม่พอขาย" % _name(item))
	add_money(income)
	var bus := _bus()
	if bus:
		bus.item_sold.emit(item_id, quantity, income)
	return _result(true, "ขาย%s x%d ได้ %s" % [_name(item), quantity, format_money(income)], {"income": income})


# --- Information Guild (หอข่าวสารหมื่นรู้) ---

func get_intel_price(intel_id: String) -> int:
	var intel: Dictionary = _dm().get_intel_data(intel_id)
	return to_copper(intel.get("price", {})) if not intel.is_empty() else -1


## Buys a piece of intel (re-reading known intel is free). Returns {"ok", "message",
## "already_known", "intel": report} — see get_intel_report().
func buy_intel(intel_id: String) -> Dictionary:
	var intel: Dictionary = _dm().get_intel_data(intel_id)
	if intel.is_empty():
		return _result(false, "หอข่าวสารไม่มีข่าวเรื่องนี้ (%s)" % intel_id)
	var p := _party()
	if p.knows_intel(intel_id):
		return _result(true, "ทบทวนข่าว: %s" % _name(intel), {"already_known": true, "cost": 0,
			"intel": get_intel_report(intel_id)})
	var cost := get_intel_price(intel_id)
	if cost < 0 or not spend_money(cost):
		return _result(false, "เงินไม่พอซื้อข่าว '%s' (ราคา %s)" % [_name(intel), format_money(maxi(cost, 0))], {"cost": cost})
	p.add_known_intel(intel_id)
	var broker: Dictionary = _dm().get_economy_rule("intel_broker", {})
	if broker.has("faction_id"):
		p.change_faction_relation(String(broker["faction_id"]), int(broker.get("relation_gain_per_purchase", 0)))
	if intel.has("reveals_flag"):
		p.set_world_flag(String(intel["reveals_flag"]), true)
	var bus := _bus()
	if bus:
		bus.intel_purchased.emit(intel_id)
	return _result(true, "ซื้อข่าว '%s' จาก%s ราคา %s" % [_name(intel), String(broker.get("name_th", "หอข่าวสาร")),
		format_money(cost)], {"already_known": false, "cost": cost, "intel": get_intel_report(intel_id)})


## Readable report: title, weakness, statuses it is weak to (names + resist stat from statuses.json),
## advice, and for enemy intel the target class and its skills (classes.json / skills.json).
func get_intel_report(intel_id: String) -> Dictionary:
	var intel: Dictionary = _dm().get_intel_data(intel_id)
	if intel.is_empty():
		return {}
	var statuses: Array[Dictionary] = []
	for sid: Variant in intel.get("exploit_statuses", []):
		var s: Dictionary = _dm().get_status_data(String(sid))
		statuses.append({"id": String(sid), "name_th": String(s.get("name_th", sid)),
			"resist_stat": String(s.get("resist_stat", "")), "description": String(s.get("description", ""))})
	var report := {"id": intel_id, "category": String(intel.get("category", "")), "title": _name(intel),
		"weakness": String(intel.get("weakness_th", "")), "statuses": statuses, "advice": String(intel.get("advice_th", ""))}
	if intel.has("target_class"):
		var cd: Dictionary = _dm().get_class_data(String(intel["target_class"]))
		var skills: Array[String] = []
		for sk in _dm().get_skills_for_class(String(intel["target_class"])):
			skills.append(String(sk.get("name_th", sk["id"])))
		report["enemy_class"] = String(cd.get("name_th", intel["target_class"]))
		report["enemy_skills"] = skills
	if intel.has("target_quest"):
		report["quest"] = String(_dm().get_quest_data(String(intel["target_quest"])).get("name_th", intel["target_quest"]))
	return report


func _name(d: Dictionary) -> String:
	return String(d.get("name_th", d.get("id", "?")))


func _result(ok: bool, message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": ok, "message": message}
	out.merge(extra)
	return out
