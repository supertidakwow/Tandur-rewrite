class_name DebtSystem
extends RefCounted
## Aturan utang warisan musiman di atas Dictionary GameState (murni, dapat diuji headless).

const START_DEBT: int = 6000
const INSTALLMENT: int = 300
const BASE_RATE: float = 0.05
const RATE_STEP: float = 0.01
const MAX_RATE: float = 0.09
const LATE_FEE: float = 0.10

var state: Dictionary


func _init(game_state: Dictionary) -> void:
	state = game_state
	if not state.has("debt"):
		state["debt"] = START_DEBT
	if not state.has("debt_start"):
		state["debt_start"] = START_DEBT
	if not state.has("debt_paid"):
		state["debt_paid"] = 0
	if not state.has("debt_season_paid"):
		state["debt_season_paid"] = 0
	if not state.has("debt_missed"):
		state["debt_missed"] = 0
	if not state.has("debt_rate"):
		state["debt_rate"] = BASE_RATE
	if not state.has("debt_grace"):
		state["debt_grace"] = 1


func remaining() -> int:
	return int(state.get("debt", 0))


func is_free() -> bool:
	return remaining() <= 0


func rate() -> float:
	return float(state.get("debt_rate", BASE_RATE))


func season_paid() -> int:
	return int(state.get("debt_season_paid", 0))


func minimum() -> int:
	return mini(INSTALLMENT, remaining())


func season_left() -> int:
	return maxi(0, minimum() - season_paid())


func paid_fraction() -> float:
	var start: float = float(maxi(1, int(state.get("debt_start", START_DEBT))))
	return clampf(float(int(state.get("debt_paid", 0))) / start, 0.0, 1.0)


static func days_until_visit(day_num: int) -> int:
	return GameClock.DAYS_PER_SEASON - ((day_num - 1) % GameClock.DAYS_PER_SEASON)


func pay(amount: int) -> int:
	var gold: int = int(state.get("gold", 0))
	var paid: int = clampi(amount, 0, mini(gold, remaining()))
	if paid > 0:
		state["gold"] = gold - paid
		state["debt"] = remaining() - paid
		state["debt_paid"] = int(state.get("debt_paid", 0)) + paid
		state["debt_season_paid"] = int(state.get("debt_season_paid", 0)) + paid
		if remaining() <= 0:
			state["debt_free"] = true
	return paid


func new_season() -> Dictionary:
	if is_free():
		return {}
	var before: int = remaining()
	if int(state.get("debt_grace", 0)) > 0:
		state["debt_grace"] = int(state["debt_grace"]) - 1
		state["debt_season_paid"] = 0
		return {
			"grace": true,
			"interest": 0,
			"fee": 0,
			"missed": false,
			"shortfall": 0,
			"remaining": remaining(),
			"rate": rate(),
			"minimum": minimum(),
		}
	var owed_min: int = mini(INSTALLMENT, before)
	var shortfall: int = maxi(0, owed_min - season_paid())
	var interest: int = roundi(float(before) * rate())
	state["debt"] = before + interest
	var fee: int = 0
	if shortfall > 0:
		fee = roundi(float(shortfall) * LATE_FEE)
		state["debt"] = int(state["debt"]) + fee
		state["debt_missed"] = int(state.get("debt_missed", 0)) + 1
		state["debt_rate"] = minf(MAX_RATE, snappedf(rate() + RATE_STEP, 0.0001))
	else:
		state["debt_missed"] = 0
		state["debt_rate"] = BASE_RATE
	state["debt_season_paid"] = 0
	return {
		"grace": false,
		"interest": interest,
		"fee": fee,
		"missed": shortfall > 0,
		"shortfall": shortfall,
		"remaining": remaining(),
		"rate": rate(),
		"minimum": minimum(),
	}
