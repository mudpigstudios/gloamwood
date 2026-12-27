package main

import clay "clay-odin"
import "core:c"
import "core:fmt"
import rl "vendor:raylib"

CLAY_WHITE       :: clay.Color{255, 255, 255, 255}
CLAY_GREEN       :: clay.Color{0, 228, 48, 255}
CLAY_RED         :: clay.Color{230, 41, 55, 255}
CLAY_BTN_BG      :: clay.Color{30, 30, 45, 255}
CLAY_BTN_HOVER   :: clay.Color{50, 50, 75, 255}
CLAY_BTN_PRESSED :: clay.Color{20, 20, 30, 255}
CLAY_MODAL_BG    :: clay.Color{10, 10, 20, 245}

clay_error_handler :: proc "c" (errorData: clay.ErrorData) {
	// No-op error handler
}

ui_init :: proc(font: rl.Font) -> [^]u8 {
	min_memory_size := c.size_t(clay.MinMemorySize())
	memory := make([^]u8, min_memory_size)
	arena := clay.CreateArenaWithCapacityAndMemory(min_memory_size, memory)
	clay.Initialize(
		arena,
		{f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight())},
		{handler = clay_error_handler},
	)
	append(&raylib_fonts, Raylib_Font{fontId = 0, font = font})
	clay.SetMeasureTextFunction(measure_text, nil)
	return memory
}

clay_button :: proc(id: clay.ElementId, label: string, width, height: f32, font_size: u16) -> bool {
	hovered := clay.PointerOver(id)
	bg := CLAY_BTN_BG
	if hovered {
		bg = CLAY_BTN_HOVER
		if rl.IsMouseButtonDown(.LEFT) {
			bg = CLAY_BTN_PRESSED
		}
	}

	if clay.UI(id)({
		layout = {
			sizing = {width = clay.SizingFixed(width), height = clay.SizingFixed(height)},
			childAlignment = {x = .Center, y = .Center},
		},
		backgroundColor = bg,
		border = {width = clay.BorderAll(2), color = CLAY_WHITE},
	}) {
		clay.TextDynamic(label, {fontId = 0, fontSize = font_size, letterSpacing = 1, textColor = CLAY_WHITE})
	}

	return hovered && rl.IsMouseButtonReleased(.LEFT)
}

format_int_list :: proc(vals: []i16) -> string {
	buf: [128]u8
	pos := 0
	for val, idx in vals {
		if idx > 0 {
			buf[pos] = ' '
			pos += 1
		}
		s := fmt.bprintf(buf[pos:], "%d", val)
		pos += len(s)
	}
	return fmt.tprintf("%s", string(buf[:pos]))
}

ui_build_layout :: proc(
	world: ^WorldMap,
	monster_textures: ^[10]rl.Texture2D,
	weapon_textures: ^[10]rl.Texture2D,
	menu_open: ^bool,
	r_pressed: ^bool,
	mapw, maph, mines: ^int,
) -> clay.ClayArray(clay.RenderCommand) {
	clay.SetLayoutDimensions({f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight())})
	clay.SetPointerState(transmute(clay.Vector2)rl.GetMousePosition(), rl.IsMouseButtonDown(.LEFT))
	clay.UpdateScrollContainers(false, transmute(clay.Vector2)rl.GetMouseWheelMoveV(), rl.GetFrameTime())

	clay.BeginLayout()

	if clay.UI(clay.ID("Root"))({
		layout = {
			sizing = {width = clay.SizingGrow(), height = clay.SizingGrow()},
			layoutDirection = .TopToBottom,
		},
	}) {
		// Top bar (50px)
		if clay.UI(clay.ID("TopBar"))({
			layout = {
				sizing = {width = clay.SizingGrow(), height = clay.SizingFixed(50)},
				layoutDirection = .LeftToRight,
				childAlignment = {y = .Center},
				padding = {left = 5, right = 5, top = 5, bottom = 5},
				childGap = 10,
			},
		}) {
			if clay_button(clay.ID("MenuBtn"), "Menu", 80, 40, 18) {
				menu_open^ = true
			}

			if world.initialized {
				if clay.UI(clay.ID("ItemInfo"))({
					layout = {
						sizing = {width = clay.SizingFit(), height = clay.SizingFit()},
						layoutDirection = .LeftToRight,
						childAlignment = {y = .Center},
						childGap = 8,
					},
				}) {
					clay.TextDynamic(
						fmt.tprintf("%d", world.item),
						{fontId = 0, fontSize = 28, letterSpacing = 1, textColor = CLAY_WHITE},
					)

					if clay.UI(clay.ID("ItemIconBox"))({
						layout = {
							sizing = {width = clay.SizingFixed(36), height = clay.SizingFixed(36)},
							childAlignment = {x = .Center, y = .Center},
						},
						border = {width = clay.BorderAll(2), color = CLAY_WHITE},
					}) {
						if clay.UI(clay.ID("ItemIcon"))({
							layout = {sizing = {width = clay.SizingFixed(32), height = clay.SizingFixed(32)}},
							image = {imageData = &weapon_textures[world.item]},
						}) {}
					}

					if clay.UI(clay.ID("ItemMatchups"))({
						layout = {
							sizing = {width = clay.SizingFit(), height = clay.SizingFit()},
							layoutDirection = .TopToBottom,
						},
					}) {
						eff_str := format_int_list(EFFECTIVE[world.item])
						clay.TextDynamic(eff_str, {fontId = 0, fontSize = 20, letterSpacing = 1, textColor = CLAY_GREEN})

						ineff_str := format_int_list(INEFFECTIVE[world.item])
						clay.TextDynamic(ineff_str, {fontId = 0, fontSize = 20, letterSpacing = 1, textColor = CLAY_RED})
					}
				}
			}

			if clay.UI(clay.ID("TopSpacerL"))({layout = {sizing = {width = clay.SizingGrow()}}}) {}

			if world.initialized {
				hero := worldmap_hero(world)
				hp_str := fmt.tprintf("HP: %d/%d", hero.hp, world.maxhp)
				clay.TextDynamic(hp_str, {fontId = 0, fontSize = 24, letterSpacing = 1, textColor = CLAY_WHITE})
			}

			if clay.UI(clay.ID("TopSpacerR"))({layout = {sizing = {width = clay.SizingGrow()}}}) {}

			if clay_button(clay.ID("RestartBtn"), "Restart", 90, 40, 18) {
				r_pressed^ = true
			}
		}

		// Middle board spacer
		if clay.UI(clay.ID("BoardSpacer"))({
			layout = {sizing = {width = clay.SizingGrow(), height = clay.SizingGrow()}},
		}) {}

		// Bottom bar (50px)
		if clay.UI(clay.ID("BottomBar"))({
			layout = {
				sizing = {width = clay.SizingGrow(), height = clay.SizingFixed(50)},
				layoutDirection = .LeftToRight,
				childAlignment = {y = .Center},
				padding = {left = 10, right = 10},
				childGap = 8,
			},
		}) {
			for i in 1..=9 {
				if clay.UI(clay.ID("CountGroup", u32(i)))({
					layout = {
						sizing = {width = clay.SizingGrow(), height = clay.SizingFit()},
						layoutDirection = .LeftToRight,
						childAlignment = {y = .Center},
						childGap = 4,
					},
				}) {
					clay.TextDynamic(
						fmt.tprintf("%02dx", world.counts[i]),
						{fontId = 0, fontSize = 24, letterSpacing = 1, textColor = CLAY_WHITE},
					)
					if clay.UI(clay.ID("CountIcon", u32(i)))({
						layout = {sizing = {width = clay.SizingFixed(32), height = clay.SizingFixed(32)}},
						image = {imageData = &monster_textures[i]},
					}) {}
				}
			}
		}

		// Game Over / Win overlay
		if world.game_over == 1 || world.game_over == 2 {
			msg := world.game_over == 1 ? "You Win!" : "Game Over"
			if clay.UI(clay.ID("GameOverOverlay"))({
				layout = {sizing = {width = clay.SizingFit(), height = clay.SizingFit()}},
				floating = {
					attachTo = .Root,
					attachment = {element = .CenterCenter, parent = .CenterCenter},
					zIndex = 5,
				},
			}) {
				clay.TextDynamic(msg, {fontId = 0, fontSize = 48, letterSpacing = 1, textColor = {255, 255, 255, 204}})
			}
		}

		// Menu Modal
		if menu_open^ {
			modal_w := min(f32(rl.GetScreenWidth()) - 40.0, 560.0)
			if clay.UI(clay.ID("MenuModal"))({
				layout = {
					sizing = {width = clay.SizingFixed(modal_w), height = clay.SizingFit()},
					layoutDirection = .TopToBottom,
					childAlignment = {x = .Center},
					padding = clay.PaddingAll(20),
					childGap = 12,
				},
				backgroundColor = CLAY_MODAL_BG,
				cornerRadius = clay.CornerRadiusAll(10),
				border = {width = clay.BorderAll(2), color = CLAY_WHITE},
				floating = {
					attachTo = .Root,
					attachment = {element = .CenterCenter, parent = .CenterCenter},
					zIndex = 10,
				},
			}) {
				clay.Text("GLOAMWOOD MENU", {fontId = 0, fontSize = 24, letterSpacing = 1, textColor = CLAY_WHITE})

				if clay.UI(clay.ID("MenuButtonsRow"))({
					layout = {
						sizing = {width = clay.SizingGrow(), height = clay.SizingFit()},
						layoutDirection = .LeftToRight,
						childAlignment = {x = .Center, y = .Center},
						childGap = 10,
					},
				}) {
					for mode, idx in GAME_MODES {
						mode_str := fmt.tprintf("%dx%d", mode.w, mode.h)
						if clay_button(clay.ID("ModeBtn", u32(idx)), mode_str, 90, 35, 16) {
							mapw^ = mode.w
							maph^ = mode.h
							mines^ = mode.mines
							r_pressed^ = true
							menu_open^ = false
						}
					}

					if clay_button(clay.ID("CloseMenuBtn"), "Close", 90, 35, 16) {
						menu_open^ = false
					}
				}

				for i in 1..=9 {
					if clay.UI(clay.ID("LegendRow", u32(i)))({
						layout = {
							sizing = {width = clay.SizingGrow(), height = clay.SizingFit()},
							layoutDirection = .LeftToRight,
							childAlignment = {y = .Center},
							childGap = 6,
						},
					}) {
						if clay.UI(clay.ID("LegendMon", u32(i)))({
							layout = {sizing = {width = clay.SizingFixed(24), height = clay.SizingFixed(24)}},
							image = {imageData = &monster_textures[i]},
						}) {}
						if clay.UI(clay.ID("LegendWep", u32(i)))({
							layout = {sizing = {width = clay.SizingFixed(24), height = clay.SizingFixed(24)}},
							image = {imageData = &weapon_textures[i]},
						}) {}

						clay.Text("Kill:", {fontId = 0, fontSize = 16, letterSpacing = 1, textColor = CLAY_GREEN})
						for j, idx in EFFECTIVE[i] {
							if clay.UI(clay.ID("LegendEff", u32(i * 10 + idx)))({
								layout = {sizing = {width = clay.SizingFixed(24), height = clay.SizingFixed(24)}},
								image = {imageData = &monster_textures[j]},
							}) {}
						}

						if clay.UI(clay.ID("LegendSpacer", u32(i)))({layout = {sizing = {width = clay.SizingGrow()}}}) {}

						clay.Text("Weak:", {fontId = 0, fontSize = 16, letterSpacing = 1, textColor = CLAY_RED})
						for j, idx in INEFFECTIVE[i] {
							if clay.UI(clay.ID("LegendIneff", u32(i * 10 + idx)))({
								layout = {sizing = {width = clay.SizingFixed(24), height = clay.SizingFixed(24)}},
								image = {imageData = &monster_textures[j]},
							}) {}
						}
					}
				}
			}
		}
	}

	return clay.EndLayout(rl.GetFrameTime())
}
