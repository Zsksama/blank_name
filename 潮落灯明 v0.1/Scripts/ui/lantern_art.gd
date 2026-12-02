extends RefCounted

const ART := preload("res://Assets/Art/UI/Management/denghuo.png")
const FRAME_X := {"faint": 0, "warm": 32, "bright": 64}


static func frame(tier: String) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = ART
	texture.region = Rect2(FRAME_X[tier], 0, 32, 11)
	texture.filter_clip = true
	return texture
