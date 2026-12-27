package main

import "core:fmt"
import "core:math"
import "vendor:raylib"

rl :: raylib

OUTER_BG_COLOR := rl.Color{10, 10, 15, 255}
BG_COLOR       := rl.Color{25, 25, 37, 255}
TERRAIN_TINT   := rl.Color{255, 255, 255, 220}

GameMode :: struct {
	w:     int,
	h:     int,
	mines: int,
}

GAME_MODES := [4]GameMode{
	{16, 16, 64},  // small
	{30, 16, 120}, // med
	{25, 25, 156}, // big
	{50, 25, 313}, // bigger
}

draw_button :: proc(text: cstring, x, y, width, height: f32, font: rl.Font, font_size: f32) -> bool {
	mouse := rl.GetMousePosition()
	rect := rl.Rectangle{x, y, width, height}
	hover := rl.CheckCollisionPointRec(mouse, rect)

	bg_color := rl.Color{30, 30, 45, 255}
	if hover {
		bg_color = rl.Color{50, 50, 75, 255}
		if rl.IsMouseButtonDown(.LEFT) {
			bg_color = rl.Color{20, 20, 30, 255}
		}
	}

	rl.DrawRectangleRec(rect, bg_color)
	rl.DrawRectangleLinesEx(rect, 1.5, rl.WHITE)

	text_size := rl.MeasureTextEx(font, text, font_size, 1)
	text_pos := rl.Vector2{
		x + (width - text_size.x) / 2.0,
		y + (height - text_size.y) / 2.0,
	}
	rl.DrawTextEx(font, text, text_pos, font_size, 1, rl.WHITE)

	return hover && rl.IsMouseButtonReleased(.LEFT)
}

draw_tile_text :: proc(text: cstring, j, i: int, font: rl.Font, font_size: f32, color: rl.Color) {
	text_size := rl.MeasureTextEx(font, text, font_size, 1)
	x_pos := f32(j) * 32.0 + (32.0 - text_size.x) / 2.0
	y_pos := f32(i) * 32.0 + 50.0 + (32.0 - text_size.y) / 2.0
	rl.DrawTextEx(font, text, {x_pos, y_pos}, font_size, 1, color)
}

init_game :: proc(w: ^WorldMap, mapw, maph, mines: int, seed_counter: ^u64) {
	if w.mapw != 0 {
		worldmap_destroy(w)
	}

	rl.SetWindowSize(i32(mapw * 32), i32(maph * 32 + 100))

	terrains := make([]i16, mapw * maph)
	genmap_spread(terrains, mapw, maph, seed_counter^)

	// Verify contiguous terrain constraint
	valid := true
	for i in 0..<maph {
		for j in 0..<mapw {
			val := terrains[i * mapw + j]
			nb := neighbors(j, i, mapw, maph)
			for idx in 0..<nb.count {
				nx := nb.coords[idx].x
				ny := nb.coords[idx].y
				nval := terrains[ny * mapw + nx]
				diff := val - nval
				if diff < -1 || diff > 1 {
					valid = false
				}
			}
		}
	}
	if valid {
		fmt.println("Contiguous terrain validation: PASSED")
	} else {
		fmt.println("Contiguous terrain validation: FAILED")
	}

	worldmap_init(w, mapw, maph)
	worldmap_set_terrain(w, terrains)
	delete(terrains)

	worldmap_init_mines(w, mines, seed_counter^)
}

init_game_loop :: proc(w: ^WorldMap, mapw, maph, mines: int, seed_counter: ^u64) {
	init_game(w, mapw, maph, mines, seed_counter)
	for w.incomplete {
		seed_counter^ += 1
		init_game(w, mapw, maph, mines, seed_counter)
	}
}

main :: proc() {
	init_spawns()

	mapw := GAME_MODES[1].w
	maph := GAME_MODES[1].h
	mines := GAME_MODES[1].mines

	rl.InitWindow(i32(mapw * 32), i32(maph * 32 + 100), "Gloamwood")
	rl.SetTargetFPS(60)
	defer rl.CloseWindow()

	font := rl.LoadFontEx("assets/SyneMono-Regular.ttf", 32, nil, 0)
	defer rl.UnloadFont(font)

	tiles_tex := rl.LoadTexture("assets/tiles.png")
	chars_tex := rl.LoadTexture("assets/chars.png")
	interface_tex := rl.LoadTexture("assets/interface.png")

	defer rl.UnloadTexture(tiles_tex)
	defer rl.UnloadTexture(chars_tex)
	defer rl.UnloadTexture(interface_tex)

	rl.SetTextureFilter(tiles_tex, .POINT)
	rl.SetTextureFilter(chars_tex, .POINT)
	rl.SetTextureFilter(interface_tex, .POINT)

	seed_counter: u64 = 0
	world: WorldMap
	init_game_loop(&world, mapw, maph, mines, &seed_counter)
	defer worldmap_destroy(&world)

	menu_open := false
	r_pressed := false
	last_game_time := rl.GetTime()
	right_click_t := last_game_time
	flagged_t := last_game_time
	min_flag_cd := 0.02
	flag_cd := min_flag_cd

	for !rl.WindowShouldClose() {
		free_all(context.temp_allocator)

		t := rl.GetTime()

		mouse_pos := rl.GetMousePosition()
		mouse_tile_x := int(math.floor(mouse_pos.x / 32.0))
		mouse_tile_y := int(math.floor((mouse_pos.y - 50.0) / 32.0))

		left_click := rl.IsMouseButtonPressed(.LEFT)
		right_click := rl.IsMouseButtonPressed(.RIGHT)
		mid_click := rl.IsMouseButtonPressed(.MIDDLE)
		right_down := rl.IsMouseButtonDown(.RIGHT)

		if rl.IsMouseButtonReleased(.RIGHT) {
			flag_cd = min_flag_cd
		}

		if rl.IsKeyPressed(.R) {
			r_pressed = true
		}

		if menu_open {
			left_click = false
			right_click = false
			mid_click = false
		}

		if r_pressed {
			r_pressed = false
			init_game_loop(&world, mapw, maph, mines, &seed_counter)
		}

		if world.game_over == 0 {
			if mouse_tile_x >= 0 && mouse_tile_x < world.mapw && mouse_tile_y >= 0 && mouse_tile_y < world.maph {
				x := mouse_tile_x
				y := mouse_tile_y

				if left_click {
					if world.flags[y * world.mapw + x] == 0 {
						worldmap_open_tile(&world, x, y)
					}
				}

				if mid_click {
					worldmap_chord_tile(&world, x, y)
				}

				if right_click {
					worldmap_flag_tile_inc(&world, x, y)
					flagged_t = t
				} else if t - right_click_t > 0.2 && right_down {
					if t - flagged_t > flag_cd {
						worldmap_flag_tile_inc(&world, x, y)
						flagged_t = t
						flag_cd = flag_cd * 1.5 + 0.01
					}
				}

				num_flag := -1
				if rl.IsKeyPressed(.ZERO) || rl.IsKeyPressed(.APOSTROPHE) {
					num_flag = 0
				} else if rl.IsKeyPressed(.ONE) {
					num_flag = 1
				} else if rl.IsKeyPressed(.TWO) {
					num_flag = 2
				} else if rl.IsKeyPressed(.THREE) {
					num_flag = 3
				} else if rl.IsKeyPressed(.FOUR) {
					num_flag = 4
				} else if rl.IsKeyPressed(.FIVE) {
					num_flag = 5
				} else if rl.IsKeyPressed(.SIX) {
					num_flag = 6
				} else if rl.IsKeyPressed(.SEVEN) {
					num_flag = 7
				} else if rl.IsKeyPressed(.EIGHT) {
					num_flag = 8
				} else if rl.IsKeyPressed(.NINE) {
					num_flag = 9
				}

				if num_flag >= 0 {
					worldmap_flag_tile(&world, x, y, i16(num_flag))
				}
			}
		}

		if right_click {
			right_click_t = t
		}
		last_game_time = t

		rl.BeginDrawing()
		rl.ClearBackground(OUTER_BG_COLOR)

		rl.DrawRectangle(0, 50, i32(world.mapw * 32), i32(world.maph * 32), BG_COLOR)

		for i in 0..<world.maph {
			for j in 0..<world.mapw {
				terrain := world.terrains[i * world.mapw + j]
				trow := terrain / 16
				tmod := terrain % 16
				wavex: f32 = 0
				wavey: f32 = 0

				if terrain == 0 {
					wavey = math.sin(4.0 * (f32(t) + f32(i) / 20.0 + f32(j) / 3.0))
				}
				if terrain == 1 {
					wavex = math.sin(2.0 * (f32(t) + f32(j) / 20.0)) * 0.4
				}

				source_rect := rl.Rectangle{f32(tmod) * 16.0, f32(trow) * 16.0, 16.0, 16.0}
				dest_rect := rl.Rectangle{f32(j) * 32.0 + wavex * 2.0, f32(i) * 32.0 + 50.0 + wavey * 2.0, 32.0, 32.0}
				rl.DrawTexturePro(tiles_tex, source_rect, dest_rect, {0, 0}, 0, TERRAIN_TINT)
			}
		}

		for i in 0..<world.maph {
			for j in 0..<world.mapw {
				eid := world.entities[i * world.mapw + j]
				ent := world.entity_store[eid]
				if ent.breed == -1 do continue

				level := ent.level
				trow := level / 16
				tmod := level % 16

				source_rect := rl.Rectangle{f32(tmod) * 16.0, f32(trow) * 16.0, 16.0, 16.0}
				dest_rect := rl.Rectangle{f32(j) * 32.0, f32(i) * 32.0 + 50.0, 32.0, 32.0}
				rl.DrawTexturePro(chars_tex, source_rect, dest_rect, {0, 0}, 0, rl.WHITE)
			}
		}

		for i in 0..<world.maph {
			for j in 0..<world.mapw {
				aura := world.auras[i * world.mapw + j]
				if aura == 0 do continue

				ent := world.entity_store[world.entities[i * world.mapw + j]]
				if ent.level > 0 do continue

				if world.terrains[i * world.mapw + j] == 8 {
					draw_tile_text("?", j, i, font, 24, rl.WHITE)
					continue
				}

				aura_str := fmt.ctprintf("%d", aura)
				font_size: f32 = aura < 10 ? 24 : 22
				draw_tile_text(aura_str, j, i, font, font_size, rl.WHITE)
			}
		}

		for i in 0..<world.maph {
			for j in 0..<world.mapw {
				opened := world.open[i * world.mapw + j]
				if !opened {
					rl.DrawRectangle(
						i32(j) * 32,
						i32(i) * 32 + 50,
						32,
						32,
						BG_COLOR,
					)

					rl.DrawTexturePro(
						tiles_tex,
						{0, 16, 32, 32},
						{f32(j) * 32.0, f32(i) * 32.0 + 50.0, 32.0, 32.0},
						{0, 0},
						0,
						rl.BLACK,
					)

					if world.show_terrain[i * world.mapw + j] {
						terrain := world.terrains[i * world.mapw + j]
						rl.DrawTexturePro(
							tiles_tex,
							{f32(terrain) * 16.0, 0, 16, 16},
							{f32(j) * 32.0, f32(i) * 32.0 + 50.0, 32.0, 32.0},
							{0, 0},
							0,
							rl.Color{255, 255, 255, 80},
						)
					}

					if i > 0 && world.open[(i - 1) * world.mapw + j] {
						rl.DrawLineEx({f32(j) * 32.0, f32(i) * 32.0 + 50.0}, {f32(j + 1) * 32.0, f32(i) * 32.0 + 50.0}, 1, rl.WHITE)
					}
					if i < world.maph - 1 && world.open[(i + 1) * world.mapw + j] {
						rl.DrawLineEx({f32(j) * 32.0, f32(i + 1) * 32.0 + 50.0}, {f32(j + 1) * 32.0, f32(i + 1) * 32.0 + 50.0}, 1, rl.WHITE)
					}
					if j < world.mapw - 1 && world.open[i * world.mapw + (j + 1)] {
						rl.DrawLineEx({f32(j + 1) * 32.0, f32(i) * 32.0 + 50.0}, {f32(j + 1) * 32.0, f32(i + 1) * 32.0 + 50.0}, 1, rl.WHITE)
					}
					if j > 0 && world.open[i * world.mapw + (j - 1)] {
						rl.DrawLineEx({f32(j) * 32.0, f32(i) * 32.0 + 50.0}, {f32(j) * 32.0, f32(i + 1) * 32.0 + 50.0}, 1, rl.WHITE)
					}
				}
			}
		}

		for i in 0..<world.maph {
			for j in 0..<world.mapw {
				flag := world.flags[i * world.mapw + j]
				if flag == 0 do continue

				trow := flag / 16
				tmod := flag % 16

				source_rect := rl.Rectangle{f32(tmod) * 16.0, f32(trow) * 16.0, 16.0, 16.0}
				dest_rect := rl.Rectangle{f32(j) * 32.0, f32(i) * 32.0 + 50.0, 32.0, 32.0}
				rl.DrawTexturePro(interface_tex, source_rect, dest_rect, {0, 0}, 0, rl.WHITE)
			}
		}

		for i in 1..=9 {
			counts_cstr := fmt.ctprintf("%02dx", world.counts[i])
			text_x := f32(i - 1) * 100.0 + 10.0
			text_y := f32(world.maph) * 32.0 + 50.0 + 15.0
			rl.DrawTextEx(font, counts_cstr, {text_x, text_y}, 24, 1, rl.WHITE)

			icon_offset: f32 = world.counts[i] > 99 ? 64.0 : 48.0
			icon_x := f32(i - 1) * 100.0 + icon_offset
			icon_y := f32(world.maph) * 32.0 + 50.0 + 11.0

			source_rect := rl.Rectangle{f32(i) * 16.0, 0.0, 16.0, 16.0}
			dest_rect := rl.Rectangle{icon_x, icon_y, 32.0, 32.0}
			rl.DrawTexturePro(chars_tex, source_rect, dest_rect, {0, 0}, 0, rl.WHITE)
		}

		if world.initialized {
			hero := worldmap_hero(&world)
			hp_cstr := fmt.ctprintf("HP: %d/%d", hero.hp, world.maxhp)
			hp_w := rl.MeasureTextEx(font, hp_cstr, 24, 1).x
			rl.DrawTextEx(font, hp_cstr, {f32(rl.GetScreenWidth()) / 2.0 - hp_w / 2.0, 13}, 24, 1, rl.WHITE)

			rl.DrawRectangleLinesEx(rl.Rectangle{100, 9, 32, 32}, 2, rl.WHITE)
			rl.DrawTexturePro(
				chars_tex,
				{f32(world.item) * 16.0, 16.0, 16.0, 16.0},
				{100, 9, 32, 32},
				{0, 0},
				0,
				rl.WHITE,
			)

			item_cstr := fmt.ctprintf("%d", world.item)
			rl.DrawTextEx(font, item_cstr, {75, 9}, 28, 1, rl.WHITE)

			eff_buf: [128]u8
			eff_len := 0
			for val, idx in EFFECTIVE[world.item] {
				if idx > 0 {
					eff_buf[eff_len] = ' '
					eff_len += 1
				}
				num_str := fmt.bprintf(eff_buf[eff_len:], "%d", val)
				eff_len += len(num_str)
			}
			eff_cstr := fmt.ctprintf("%s", string(eff_buf[:eff_len]))
			rl.DrawTextEx(font, eff_cstr, {140, 5}, 20, 1, rl.GREEN)

			ineff_buf: [128]u8
			ineff_len := 0
			for val, idx in INEFFECTIVE[world.item] {
				if idx > 0 {
					ineff_buf[ineff_len] = ' '
					ineff_len += 1
				}
				num_str := fmt.bprintf(ineff_buf[ineff_len:], "%d", val)
				ineff_len += len(num_str)
			}
			ineff_cstr := fmt.ctprintf("%s", string(ineff_buf[:ineff_len]))
			rl.DrawTextEx(font, ineff_cstr, {140, 25}, 20, 1, rl.RED)
		}

		if world.game_over == 1 {
			text_w := rl.MeasureTextEx(font, "You Win!", 48, 1).x
			x_pos := f32(rl.GetScreenWidth()) / 2.0 - text_w / 2.0
			y_pos := f32(rl.GetScreenHeight()) / 2.0 - 24.0
			rl.DrawTextEx(font, "You Win!", {x_pos, y_pos}, 48, 1, rl.Color{255, 255, 255, 204})
		} else if world.game_over == 2 {
			text_w := rl.MeasureTextEx(font, "Game Over", 48, 1).x
			x_pos := f32(rl.GetScreenWidth()) / 2.0 - text_w / 2.0
			y_pos := f32(rl.GetScreenHeight()) / 2.0 - 24.0
			rl.DrawTextEx(font, "Game Over", {x_pos, y_pos}, 48, 1, rl.Color{255, 255, 255, 204})
		}

		// Menu button
		if draw_button("Menu", 5, 5, 80, 40, font, 18) {
			menu_open = true
		}

		// Restart button
		if draw_button("Restart", f32(rl.GetScreenWidth() - 95), 5, 90, 40, font, 18) {
			r_pressed = true
		}

		if menu_open {
			menu_w := min(f32(rl.GetScreenWidth()) - 40.0, 560.0)
			menu_h := min(f32(rl.GetScreenHeight()) - 40.0, 560.0)
			menu_x := (f32(rl.GetScreenWidth()) - menu_w) / 2.0
			menu_y := (f32(rl.GetScreenHeight()) - menu_h) / 2.0

			rl.DrawRectangleRounded({menu_x, menu_y, menu_w, menu_h}, 0.05, 4, rl.Color{10, 10, 20, 245})
			rl.DrawRectangleRoundedLines({menu_x, menu_y, menu_w, menu_h}, 0.05, 4, rl.WHITE)

			title_w := rl.MeasureTextEx(font, "GLOAMWOOD MENU", 24, 1).x
			rl.DrawTextEx(font, "GLOAMWOOD MENU", {menu_x + (menu_w - title_w) / 2.0, menu_y + 20}, 24, 1, rl.WHITE)

			btn_w: f32 = 90
			btn_h: f32 = 35
			start_x := menu_x + (menu_w - (4.0 * btn_w + 3.0 * 10.0)) / 2.0
			btn_y := menu_y + 60

			for mode, idx in GAME_MODES {
				mode_str := fmt.ctprintf("%dx%d", mode.w, mode.h)
				bx := start_x + f32(idx) * (btn_w + 10.0)
				if draw_button(mode_str, bx, btn_y, btn_w, btn_h, font, 16) {
					mapw = mode.w
					maph = mode.h
					mines = mode.mines
					r_pressed = true
					menu_open = false
				}
			}

			close_bx := menu_x + menu_w - 90.0 - 20.0
			if draw_button("Close", close_bx, btn_y, 90.0, btn_h, font, 16) {
				menu_open = false
			}

			for i in 1..=9 {
				ry := menu_y + 120.0 + f32(i - 1) * 44.0
				rx := menu_x + 20.0

				rl.DrawTexturePro(chars_tex, {f32(i) * 16.0, 0, 16, 16}, {rx, ry, 24, 24}, {0, 0}, 0, rl.WHITE)
				rl.DrawTexturePro(chars_tex, {f32(i) * 16.0, 16.0, 16.0, 16.0}, {rx + 28.0, ry, 24, 24}, {0, 0}, 0, rl.WHITE)
				rl.DrawTextEx(font, "Kill:", {rx + 60.0, ry + 4.0}, 16, 1, rl.GREEN)

				for j, idx in EFFECTIVE[i] {
					icon_x := rx + 95.0 + f32(idx) * 26.0
					rl.DrawTexturePro(chars_tex, {f32(j) * 16.0, 0, 16, 16}, {icon_x, ry, 24, 24}, {0, 0}, 0, rl.WHITE)
				}

				rl.DrawTextEx(font, "Weak:", {rx + 215.0, ry + 4.0}, 16, 1, rl.RED)

				for j, idx in INEFFECTIVE[i] {
					icon_x := rx + 265.0 + f32(idx) * 26.0
					rl.DrawTexturePro(chars_tex, {f32(j) * 16.0, 0, 16, 16}, {icon_x, ry, 24, 24}, {0, 0}, 0, rl.WHITE)
				}
			}
		}

		rl.EndDrawing()
	}
}
