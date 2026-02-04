package game_of_life

import "core:fmt"
import "core:mem"
import gl "vendor:glfw"
import rl "vendor:raylib"


BOX_SIZE :: 40
WINDOW_WIDTH :: 1200
WINDOW_HEIGHT :: 800
PHY_FPS :: 60.0

MODE :: enum {
	DRAW,
	SIMULATE,
}

hexToRL :: proc "contextless" (hex: int) -> rl.Color {
	return rl.Color{u8((hex >> 16) & 0xFF), u8((hex >> 8) & 0xFF), u8(hex & 0xFF), 255}
}

BG := hexToRL(0x121212)
FG := hexToRL(0xEEEEEE)
HG := hexToRL(0x87D7FF)


nearest :: proc() -> rl.Vector2 {
	pos := rl.GetMousePosition()
	return {f32(int(pos.x / BOX_SIZE) * BOX_SIZE), f32(int(pos.y / BOX_SIZE) * BOX_SIZE)}
}

draw_grid :: proc() {
	for i in 0 ..= WINDOW_WIDTH / BOX_SIZE {
		rl.DrawLineEx({f32(i * BOX_SIZE), 0}, {f32(i * BOX_SIZE), WINDOW_HEIGHT}, 1, FG)
	}
	for i in 0 ..= WINDOW_HEIGHT / BOX_SIZE {
		rl.DrawLineEx({0, f32(i * BOX_SIZE)}, {WINDOW_WIDTH, f32(i * BOX_SIZE)}, 1, FG)
	}
}

draw_cur :: proc(near: rl.Vector2) {
	rl.DrawRectangleLinesEx({near.x, near.y, BOX_SIZE, BOX_SIZE}, 3, HG)
}


alive_next_state_for_alive :: proc(
	point: rl.Vector2,
	cells, near: ^map[rl.Vector2]struct{},
) -> bool {
	count := 0
	for dy in -1 ..= 1 {
		for dx in -1 ..= 1 {
			if dx == 0 && dy == 0 do continue
			neighbor := rl.Vector2{point.x + f32(dx * BOX_SIZE), point.y + f32(dy * BOX_SIZE)}
			if neighbor in cells {
				count += 1
			} else {
				near[neighbor] = {}
			}
		}
	}
	return count == 2 || count == 3
}

alive_next_state_for_dead :: proc(point: rl.Vector2, cells: ^map[rl.Vector2]struct{}) -> bool {
	count := 0
	for dy in -1 ..= 1 {
		for dx in -1 ..= 1 {
			if dx == 0 && dy == 0 do continue
			neighbor := rl.Vector2{point.x + f32(dx * BOX_SIZE), point.y + f32(dy * BOX_SIZE)}
			if neighbor in cells {
				count += 1
			}
		}
	}
	return count == 3
}

main :: proc() {
	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintf("=== %v allocations not freed: ===\n", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
				}
			}
			if len(track.bad_free_array) > 0 {
				fmt.eprintf("=== %v incorrect frees: ===\n", len(track.bad_free_array))
				for entry in track.bad_free_array {
					fmt.eprintf("- %p @ %v\n", entry.memory, entry.location)
				}
			}
			mem.tracking_allocator_destroy(&track)
		}
	}

	alive := make(map[rl.Vector2]struct{})
	defer delete(alive)

	near := make(map[rl.Vector2]struct{})
	defer delete(near)

	dies: [dynamic]rl.Vector2
	defer delete(dies)

	revives: [dynamic]rl.Vector2
	defer delete(revives)

	mode: MODE

	delta: f32 = 1.0 / PHY_FPS
	time: f32 = 0

	gl.InitHint(gl.PLATFORM, gl.PLATFORM_X11)
	rl.InitWindow(WINDOW_WIDTH, WINDOW_HEIGHT, "Game of Life")

	for (!rl.WindowShouldClose()) {
		if mode == .SIMULATE {
			frameTime := rl.GetFrameTime()
			time += frameTime
			for time >= delta {
                time-=delta
				for p in alive {
					if !alive_next_state_for_alive(p, &alive, &near) {
						append_elem(&dies, p)
					}
				}
				for p in near {
					if alive_next_state_for_dead(p, &alive) {
						append_elem(&revives, p)
					}
				}
				for p in dies {
					delete_key(&alive, p)
				}
				for p in revives {
					alive[p] = {}
				}
				clear(&dies)
				clear(&revives)
				clear(&near)
			}
		}
		rl.BeginDrawing()
		rl.ClearBackground(BG)
		draw_grid()
		if mode == .DRAW {
			rl.DrawText("Drawing...", 10, 10, 50, HG)
			cursor := nearest()
			if rl.IsMouseButtonDown(rl.MouseButton.LEFT) {
				alive[cursor] = {}
			}
			if rl.IsMouseButtonDown(rl.MouseButton.RIGHT) {
				delete_key(&alive, cursor)
			}
			for box in alive {
				rl.DrawRectangleV(box, {BOX_SIZE, BOX_SIZE}, FG)
			}
			draw_cur(cursor)
		} else {
			rl.DrawText("Simulating....", 10, 10, 50, HG)
			for box in alive {
				rl.DrawRectangleV(box, {BOX_SIZE, BOX_SIZE}, FG)
			}
		}

		rl.EndDrawing()

		#partial switch key := rl.GetKeyPressed(); key {
		case .Q:
			rl.CloseWindow()
		case .SPACE:
			mode = .DRAW if mode == .SIMULATE else .SIMULATE
		case .ESCAPE:
			clear(&alive)
		}
	}
}


//  Rules for Conway's game of life
//  1. Living cell with 0 or 1 live neighbours **dies**
//  2. Living cell with 2 or 3 live neighbours **lives**
//  3. Living cell with 3 or more live neighbours **dies**
//  4. Dead cell with 3 live neighbours **lives**

