extends RefCounted

const SOLID := preload("res://Assets/Art/Ammo/solid.png")
const ANTI_SAIL := preload("res://Assets/Art/Ammo/anti_sail.png")
const EXPLOSIVE := preload("res://Assets/Art/Ammo/explosive.png")

const BY_TYPE := {
	ShipParts.Ammo.SOLID: SOLID,
	ShipParts.Ammo.ANTI_SAIL: ANTI_SAIL,
	ShipParts.Ammo.EXPLOSIVE: EXPLOSIVE,
}

const BY_STOCK := {"round": SOLID, "chain": ANTI_SAIL, "grape": EXPLOSIVE}
