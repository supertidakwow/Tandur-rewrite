class_name Iso
extends RefCounted
## Proyeksi isometrik 2:1. Grid (gx, gy) <-> piksel dunia (wx, wy).

const TILE_W: float = 32.0
const TILE_H: float = 16.0
const LEVEL_PX: float = 16.0
const MAX_LEVEL: int = 2


static func grid_to_world(gx: float, gy: float) -> Vector2:
	return Vector2((gx - gy) * TILE_W * 0.5, (gx + gy) * TILE_H * 0.5)


static func world_to_grid(wx: float, wy: float) -> Vector2:
	return Vector2(wx / TILE_W + wy / TILE_H, wy / TILE_H - wx / TILE_W)
