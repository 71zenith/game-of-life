package game_of_life

import "core:fmt"
import "core:math/rand"
import gl "vendor:glfw"
import rl "vendor:raylib"

cells :: map[rl.Vector2]struct{}

BOX_SIZE :: 45
WINDOW_WIDTH :: 2944
WINDOW_HEIGHT :: 1840
SLIDER :: 5

COLORS := []int {
	0x00AFAF,
	0x5FD7D7,
	0xFFAF00,
	0xFF5F87,
	0x5FAFFF,
	0xFF87AF,
	0x5FAF5F,
	0xAF87FF,
	0x87D7FF,
	0xFFFFFF,
}


MODE :: enum {
	DRAW,
	SIMULATE,
}

hexToRL :: proc "contextless" (hex: int) -> rl.Color {
	return rl.Color{u8((hex >> 16) & 0xFF), u8((hex >> 8) & 0xFF), u8(hex & 0xFF), 255}
}

BACKGROUND := hexToRL(0x121212)
HEAD_COLOR := hexToRL(0x87D7FF)
STAT_COLOR := hexToRL(0xFFAF00)
FOREGROUND : rl.Color


nearest :: proc() -> rl.Vector2 {
	pos := rl.GetMousePosition()
	return {f32(int(pos.x / BOX_SIZE) * BOX_SIZE), f32(int(pos.y / BOX_SIZE) * BOX_SIZE)}
}

draw_grid :: proc() {
	for i in 0 ..= WINDOW_WIDTH / BOX_SIZE {
		rl.DrawLineEx({f32(i * BOX_SIZE), 0}, {f32(i * BOX_SIZE), WINDOW_HEIGHT}, 1, FOREGROUND)
	}
	for i in 0 ..= WINDOW_HEIGHT / BOX_SIZE {
		rl.DrawLineEx({0, f32(i * BOX_SIZE)}, {WINDOW_WIDTH, f32(i * BOX_SIZE)}, 1, FOREGROUND)
	}
}

draw_cur :: proc(near: rl.Vector2) {
	rl.DrawRectangleLinesEx({near.x, near.y, BOX_SIZE, BOX_SIZE}, 3, HEAD_COLOR)
}

alive_next_state_for_alive :: proc(
	point: rl.Vector2,
	alive, near: ^cells,
) -> bool {
	count := 0
	for dy in -1 ..= 1 {
		for dx in -1 ..= 1 {
			if dx == 0 && dy == 0 do continue
			neighbor := rl.Vector2{point.x + f32(dx * BOX_SIZE), point.y + f32(dy * BOX_SIZE)}
			if neighbor in alive {
				count += 1
			} else {
				near[neighbor] = {}
			}
		}
	}
	return count == 2 || count == 3
}

alive_next_state_for_dead :: proc(point: rl.Vector2, alive: ^cells) -> bool {
	count := 0
	for dy in -1 ..= 1 {
		for dx in -1 ..= 1 {
			if dx == 0 && dy == 0 do continue
			neighbor := rl.Vector2{point.x + f32(dx * BOX_SIZE), point.y + f32(dy * BOX_SIZE)}
			if neighbor in alive {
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


	// state variables
	alive := make(map[rl.Vector2]struct{})
	defer delete(alive)

	near := make(map[rl.Vector2]struct{})
	defer delete(near)

	dies: [dynamic]rl.Vector2
	defer delete(dies)

	revives: [dynamic]rl.Vector2
	defer delete(revives)

	// simulation vars
	mode: MODE

	fps: f32 = 30.0
	delta: f32 = 1.0 / fps
	time: f32 = 0

	generation := 0

	color_ptr := 0

	// raylib
    FOREGROUND = hexToRL(COLORS[rand.int_max(len(COLORS))])

	gl.InitHint(gl.PLATFORM, gl.PLATFORM_X11)
	rl.InitWindow(WINDOW_WIDTH, WINDOW_HEIGHT, "Game of Life")

	for (!rl.WindowShouldClose()) {
		// Simulate the next state
		if mode == .SIMULATE {
			frameTime := rl.GetFrameTime()
			time += frameTime
			for time >= delta {
				generation += 1
				time -= delta
				for cell in alive {
					if !alive_next_state_for_alive(cell, &alive, &near) ||
					   cell.y > (WINDOW_HEIGHT * 1.3) ||
					   cell.x > (WINDOW_WIDTH * 1.3) {
						append(&dies, cell)
					}
				}
				for cell in near {
					if alive_next_state_for_dead(cell, &alive) {
						append(&revives, cell)
					}
				}
				for cell in dies {
					delete_key(&alive, cell)
				}
				for cell in revives {
					alive[cell] = {}
				}
				clear(&dies)
				clear(&revives)
				clear(&near)
			}
		}
		rl.BeginDrawing()
		rl.ClearBackground(BACKGROUND)
		draw_grid()

		// Draw cells
		if mode == .DRAW {
			rl.DrawText("Drawing...", 10, 10, 50, HEAD_COLOR)
			cursor := nearest()
			if rl.IsMouseButtonDown(rl.MouseButton.LEFT) {
				alive[cursor] = {}
			}
			if rl.IsMouseButtonDown(rl.MouseButton.RIGHT) {
				delete_key(&alive, cursor)
			}
			for cells in alive {
				rl.DrawRectangleV(cells, {BOX_SIZE, BOX_SIZE}, FOREGROUND)
			}
			draw_cur(cursor)
		} else {
			rl.DrawText("Simulating....", 10, 10, 50, HEAD_COLOR)
			for cell in alive {
				rl.DrawRectangleV(cell, {BOX_SIZE, BOX_SIZE}, FOREGROUND)
			}
		}

		// Draw Stats
		rl.DrawText(fmt.ctprintfln("Generation: %d", generation), 10, 80, 50, STAT_COLOR)
		rl.DrawText(fmt.ctprintfln("Speed: %2.2f/s", 1 / delta), 10, 150, 50, STAT_COLOR)
		rl.DrawText(fmt.ctprintfln("Alive: %.2d", len(alive)), 10, 220, 50, STAT_COLOR)

		rl.EndDrawing()

		// Handle Keys
		#partial switch key := rl.GetKeyPressed(); key {
		case .Q:
			rl.CloseWindow()
		case .SPACE:
			mode = .DRAW if mode == .SIMULATE else .SIMULATE
		case .H:
			fps -= SLIDER
			delta = 1 / max(1, fps)
			if (delta == 1) do fps = 0
		case .L:
			fps += SLIDER
			delta = 1 / fps
		case .S:
			fps = 30
			delta = 1 / fps
		case .C:
			color_ptr = (color_ptr + 1) % len(COLORS)
			FOREGROUND = hexToRL(COLORS[color_ptr])
		case .CAPS_LOCK:
			clear(&alive)
		}
	}
}


//  Rules for Conway's game of life
//  1. Living cell with 0 or 1 live neighbours **dies**
//  2. Living cell with 2 or 3 live neighbours **lives**
//  3. Living cell with 3 or more live neighbours **dies**
//  4. Dead cell with 3 live neighbours **lives**

