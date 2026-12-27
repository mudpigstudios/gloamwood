package main

import "core:fmt"
import "core:math"
import "core:time"

WorldMap :: struct {
	mapw:           int,
	maph:           int,
	terrains:       []i16,      // length mapw * maph
	entities:       []int,      // length mapw * maph
	auras:          []i16,      // length mapw * maph
	open:           []bool,     // length mapw * maph
	show_terrain:   []bool,     // length mapw * maph
	flags:          []i16,      // length mapw * maph
	game_over:      u16,
	hero_pos:       [2]int,
	entity_store:   [dynamic]Entity,
	item:           int,
	maxhp:          i16,
	search_buffer:  [][2]int,   // length mapw * maph
	search_visited: []bool,     // length mapw * maph
	gen_pool:       []int,      // length mapw * maph
	gen_i:          int,
	incomplete:     bool,
	initialized:    bool,
	counts:         [10]i16,
}

Neighbor_Result :: struct {
	coords: [9][2]int,
	count:  int,
}

neighbors :: proc(x, y, w, h: int, n := 1) -> Neighbor_Result {
	res := Neighbor_Result{}
	for dy := -n; dy <= n; dy += 1 {
		yy := y + dy
		if yy < 0 || yy >= h do continue
		for dx := -n; dx <= n; dx += 1 {
			xx := x + dx
			if xx < 0 || xx >= w do continue
			res.coords[res.count] = {xx, yy}
			res.count += 1
		}
	}
	return res
}

abs_int :: proc(val: int) -> int {
	return val < 0 ? -val : val
}

slice_contains :: proc(slice: []i16, val: i16) -> bool {
	for x in slice {
		if x == val do return true
	}
	return false
}

worldmap_init :: proc(w: ^WorldMap, mapw, maph: int) {
	w.mapw = mapw
	w.maph = maph
	size := mapw * maph

	w.terrains = make([]i16, size)
	w.entities = make([]int, size)
	w.auras = make([]i16, size)
	w.open = make([]bool, size)
	w.show_terrain = make([]bool, size)
	w.flags = make([]i16, size)
	w.search_buffer = make([][2]int, size)
	w.search_visited = make([]bool, size)

	w.entity_store = make([dynamic]Entity)
	append(&w.entity_store, NONE)
	append(&w.entity_store, MONSTERS[0]) // hero

	w.gen_pool = make([]int, size)
	for i in 0..<size {
		w.gen_pool[i] = i
	}

	w.hero_pos = {0, 0}
	w.item = 1
	w.game_over = 0
	w.maxhp = 10
	w.gen_i = 0
	w.initialized = false
	w.incomplete = true
	w.counts = {}
}

worldmap_destroy :: proc(w: ^WorldMap) {
	delete(w.terrains)
	delete(w.entities)
	delete(w.auras)
	delete(w.open)
	delete(w.show_terrain)
	delete(w.flags)
	delete(w.search_buffer)
	delete(w.search_visited)
	delete(w.entity_store)
	delete(w.gen_pool)
}

worldmap_init_mines :: proc(w: ^WorldMap, mines: int, seed_counter: u64) {
	rng: Rand
	now_sec := u64(time.time_to_unix(time.now()))
	rand_init(&rng, now_sec + seed_counter)

	rand_shuffle(w.gen_pool, &rng)
	total := 0
	count := 0

	monster_bank: [9]i16
	for x, i in SPAWN_DIST {
		monster_bank[i] = i16(math.ceil(f32(mines) / x))
	}
	fmt.println(monster_bank)

	for w.gen_i < len(w.gen_pool) && count < mines {
		n := w.gen_pool[w.gen_i]
		w.gen_i += 1
		y := n / w.mapw
		x := n % w.mapw
		t := w.terrains[y * w.mapw + x]

		spawn := 1
		#reverse for val, i in monster_bank {
			if val == 0 do continue
			if SPAWN_ALLOWED[i + 1][t] {
				monster_bank[i] -= 1
				spawn = i + 1
				break
			}
		}
		total += spawn
		count += 1

		next_id := len(w.entity_store)
		append(&w.entity_store, MONSTERS[spawn])
		worldmap_set_monster(w, x, y, next_id)
		w.counts[spawn] += 1
	}

	w.incomplete = false
	for i in 1..<9 {
		if monster_bank[i] > 0 {
			w.incomplete = true
			break
		}
	}

	fmt.println(monster_bank)
	_, evil_sum := worldmap_evil_count(w)
	fmt.println(evil_sum, "/", total)
}

worldmap_set_terrain :: proc(w: ^WorldMap, terrains: []i16) {
	copy(w.terrains, terrains)
	for i in 0..<w.maph {
		for j in 0..<w.mapw {
			w.show_terrain[i * w.mapw + j] = w.terrains[i * w.mapw + j] == 9
		}
	}
}

worldmap_set_monster :: proc(w: ^WorldMap, x, y: int, eid: int) {
	old_idx := w.entities[y * w.mapw + x]
	w.entities[y * w.mapw + x] = eid

	nb := neighbors(x, y, w.mapw, w.maph)
	for i in 0..<nb.count {
		xx := nb.coords[i].x
		yy := nb.coords[i].y
		w.auras[yy * w.mapw + xx] += w.entity_store[eid].level - w.entity_store[old_idx].level
	}
}

worldmap_flag_tile_inc :: proc(w: ^WorldMap, x, y: int) {
	if x < 0 || x >= w.mapw || y < 0 || y >= w.maph do return
	if w.open[y * w.mapw + x] do return

	w.flags[y * w.mapw + x] = (w.flags[y * w.mapw + x] + 1) % 10
}

worldmap_flag_tile :: proc(w: ^WorldMap, x, y: int, num: i16) {
	if x < 0 || x >= w.mapw || y < 0 || y >= w.maph do return
	if w.open[y * w.mapw + x] do return

	if w.flags[y * w.mapw + x] == num {
		w.flags[y * w.mapw + x] = 0
	} else {
		w.flags[y * w.mapw + x] = num
	}
}

worldmap_remine :: proc(w: ^WorldMap, x, y: int) {
	nb := neighbors(x, y, w.mapw, w.maph)
	for idx in 0..<nb.count {
		xx := nb.coords[idx].x
		yy := nb.coords[idx].y

		monidx := w.entities[yy * w.mapw + xx]
		worldmap_set_monster(w, xx, yy, 0)
		mon := w.entity_store[monidx]

		if mon.level > 0 {
			for w.gen_i < len(w.gen_pool) {
				n := w.gen_pool[w.gen_i]
				w.gen_i += 1
				i := n / w.mapw
				j := n % w.mapw

				if abs_int(i - y) < 2 do continue
				if abs_int(j - x) < 2 do continue

				worldmap_set_monster(w, j, i, monidx)
				break
			}
		}
	}
}

worldmap_hero :: proc(w: ^WorldMap) -> ^Entity {
	return &w.entity_store[w.entities[w.hero_pos.y * w.mapw + w.hero_pos.x]]
}

worldmap_entity :: proc(w: ^WorldMap, x, y: int) -> ^Entity {
	return &w.entity_store[w.entities[y * w.mapw + x]]
}

worldmap_end_game :: proc(w: ^WorldMap, win: u16) {
	w.game_over = win
	for i in 0..<w.maph {
		for j in 0..<w.mapw {
			idx := w.entities[i * w.mapw + j]
			if w.entity_store[idx].level > 0 {
				w.open[i * w.mapw + j] = true
			}
		}
	}
}

worldmap_open_tile_internal :: proc(w: ^WorldMap, x, y: int) -> int {
	if x < 0 || x >= w.mapw || y < 0 || y >= w.maph do return 0

	if !w.initialized {
		worldmap_remine(w, x, y)
		worldmap_set_monster(w, x, y, 1)
		w.hero_pos = {x, y}
	}
	w.initialized = true

	for i in 0..<len(w.search_visited) {
		w.search_visited[i] = false
	}

	j := 0
	w.search_buffer[j] = {x, y}
	w.search_visited[y * w.mapw + x] = true
	j += 1

	opened := 0

	for j > 0 {
		curr := w.search_buffer[j - 1]
		j -= 1
		cx := curr.x
		cy := curr.y

		if w.open[cy * w.mapw + cx] do continue

		w.open[cy * w.mapw + cx] = true
		eid := w.entities[cy * w.mapw + cx]
		w.entity_store[eid].active = true
		opened += 1
		w.flags[cy * w.mapw + cx] = 0

		if w.auras[cy * w.mapw + cx] > 0 {
			nb := neighbors(cx, cy, w.mapw, w.maph)
			for idx in 0..<nb.count {
				xx := nb.coords[idx].x
				yy := nb.coords[idx].y
				w.show_terrain[yy * w.mapw + xx] = true
			}
			continue
		}

		nb := neighbors(cx, cy, w.mapw, w.maph)
		for idx in 0..<nb.count {
			xx := nb.coords[idx].x
			yy := nb.coords[idx].y

			if xx == cx && yy == cy do continue
			if w.open[yy * w.mapw + xx] do continue
			if w.search_visited[yy * w.mapw + xx] do continue

			w.search_visited[yy * w.mapw + xx] = true
			w.search_buffer[j] = {xx, yy}
			j += 1
		}
	}

	return opened
}

worldmap_open_tile :: proc(w: ^WorldMap, x, y: int) -> bool {
	if x < 0 || x >= w.mapw || y < 0 || y >= w.maph do return false

	if w.open[y * w.mapw + x] {
		if w.entities[y * w.mapw + x] > 1 {
			worldmap_loot(w, x, y)
			worldmap_step(w, x, y)
		}
		return false
	} else {
		opened := worldmap_open_tile_internal(w, x, y)
		if w.entities[y * w.mapw + x] > 1 {
			worldmap_attack(w, x, y)
			worldmap_step(w, x, y)
		}
		return opened > 0
	}
}

worldmap_loot :: proc(w: ^WorldMap, x, y: int) {
	eid := w.entities[y * w.mapw + x]
	target := w.entity_store[eid]
	heroid := w.entities[w.hero_pos.y * w.mapw + w.hero_pos.x]

	if target.hp == 0 && target.breed >= 0 {
		if target.breed == 1 {
			if w.entity_store[heroid].hp < w.maxhp {
				w.entity_store[heroid].hp = min(w.maxhp, w.entity_store[heroid].hp + 2)
			} else {
				w.entity_store[heroid].hp += 1
				w.maxhp += 1
			}
		} else {
			w.item = int(target.breed)
		}
		worldmap_set_monster(w, x, y, 0)
		w.counts[target.breed] -= 1
	}
}

worldmap_attack :: proc(w: ^WorldMap, x, y: int) {
	eid := w.entities[y * w.mapw + x]
	target := w.entity_store[eid]
	heroid := w.entities[w.hero_pos.y * w.mapw + w.hero_pos.x]

	if eid > 1 {
		if w.item >= 0 && w.item <= 9 {
			ineff := INEFFECTIVE[w.item]
			eff := EFFECTIVE[w.item]

			if slice_contains(ineff, target.breed) {
				w.entity_store[heroid].hp -= 2 * w.entity_store[eid].breed
			} else if slice_contains(eff, target.breed) {
				// do nothing
			} else {
				w.entity_store[heroid].hp -= w.entity_store[eid].breed
			}

			w.entity_store[eid].hp = 0
		}
	}
}

worldmap_chord_tile :: proc(w: ^WorldMap, x, y: int) {
	if w.terrains[y * w.mapw + x] == 8 do return
	if !w.open[y * w.mapw + x] do return

	aura := w.auras[y * w.mapw + x]
	if aura < 1 do return

	sum: i16 = 0
	nb := neighbors(x, y, w.mapw, w.maph)
	for idx in 0..<nb.count {
		xx := nb.coords[idx].x
		yy := nb.coords[idx].y

		eid := w.entities[yy * w.mapw + xx]
		if w.open[yy * w.mapw + xx] {
			sum += w.entity_store[eid].level
		} else {
			sum += w.flags[yy * w.mapw + xx]
		}
	}

	if sum == aura {
		for idx in 0..<nb.count {
			xx := nb.coords[idx].x
			yy := nb.coords[idx].y

			if w.flags[yy * w.mapw + xx] > 0 do continue
			if w.open[yy * w.mapw + xx] do continue

			worldmap_open_tile(w, xx, yy)
		}
	}
}

worldmap_evil_count :: proc(w: ^WorldMap) -> (i16, i16) {
	evil_count: i16 = 0
	evil_sum: i16 = 0
	for value, i in w.counts {
		if i % 2 == 0 {
			evil_count += value
			evil_sum += i16(i) * value
		}
	}
	return evil_count, evil_sum
}

worldmap_step :: proc(w: ^WorldMap, x, y: int) {
	heroid := w.entities[w.hero_pos.y * w.mapw + w.hero_pos.x]
	evil_count, _ := worldmap_evil_count(w)

	if w.entity_store[heroid].hp < 1 {
		worldmap_end_game(w, 2)
	}

	if evil_count == 0 {
		worldmap_end_game(w, 1)
	}
}
