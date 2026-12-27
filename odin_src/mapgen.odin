package main

import "core:math"
import "core:time"

Rand :: struct {
	state: u64,
}

rand_init :: proc(r: ^Rand, seed: u64) {
	r.state = seed
}

rand_u64 :: proc(r: ^Rand) -> u64 {
	r.state += 0x9e3779b97f4a7c15
	z := r.state
	z = (z ~ (z >> 30)) * 0xbf58476d1ce4e5b9
	z = (z ~ (z >> 27)) * 0x94d049bb133111eb
	return z ~ (z >> 31)
}

rand_range_int :: proc(r: ^Rand, min_val, max_val: int) -> int {
	if min_val >= max_val do return min_val
	diff := u64(max_val - min_val)
	return min_val + int(rand_u64(r) % diff)
}

rand_shuffle :: proc(slice: []$T, r: ^Rand) {
	for i := len(slice) - 1; i > 0; i -= 1 {
		j := rand_range_int(r, 0, i + 1)
		slice[i], slice[j] = slice[j], slice[i]
	}
}

genmap_fissure :: proc(terrain: []f32, w, h: int, seed_counter: u64) {
	rng: Rand
	now_sec := u64(time.time_to_unix(time.now()))
	rand_init(&rng, now_sec + seed_counter)

	times := 1000

	for _ in 0..<times {
		p1_x := rand_range_int(&rng, 0, w)
		p1_y := rand_range_int(&rng, 0, h)

		p2_x := p1_x
		p2_y := p1_y
		for p1_x == p2_x && p1_y == p2_y {
			p2_x = rand_range_int(&rng, 0, w - 1)
			p2_y = rand_range_int(&rng, 0, h - 1)
		}

		dx := f32(p2_x - p1_x)
		dy := f32(p2_y - p1_y)

		if math.abs(dy) > math.abs(dx) {
			m := dx / dy
			b := f32(p1_x) - m * f32(p1_y)

			y := 0
			x := b

			for y < h {
				xx := int(math.round(x))
				split := clamp(xx, 0, w)
				if p1_y > p2_y {
					for j in 0..<split {
						terrain[y * w + j] += 1.0
					}
					for j in split..<w {
						terrain[y * w + j] -= 1.0
					}
				} else {
					for j in 0..<split {
						terrain[y * w + j] -= 1.0
					}
					for j in split..<w {
						terrain[y * w + j] += 1.0
					}
				}

				y += 1
				x += m
			}
		} else {
			m := dy / dx
			b := f32(p1_y) - m * f32(p1_x)

			x := 0
			y := b

			for x < w {
				yy := int(math.round(y))
				split := clamp(yy, 0, h)
				if p1_x > p2_x {
					for i in 0..<split {
						terrain[i * w + x] += 1.0
					}
					for i in split..<h {
						terrain[i * w + x] -= 1.0
					}
				} else {
					for i in 0..<split {
						terrain[i * w + x] -= 1.0
					}
					for i in split..<h {
						terrain[i * w + x] += 1.0
					}
				}

				x += 1
				y += m
			}
		}
	}

	for i in 0..<h {
		for j in 0..<w {
			terrain[i * w + j] = terrain[i * w + j] / f32(times)
		}
	}
}

genmap_spread :: proc(terrain: []i16, w, h: int, seed_counter: u64) {
	rng: Rand
	now_sec := u64(time.time_to_unix(time.now()))
	rand_init(&rng, now_sec + seed_counter)

	sx := rand_range_int(&rng, 0, w)
	sy := rand_range_int(&rng, 0, h)
	start_val := i16(rand_range_int(&rng, 0, 11))

	weights := make([]f32, w * h)
	defer delete(weights)
	for i in 0..<w*h {
		weights[i] = 0.4 + f32(rand_u64(&rng) % 1000) / 1000.0 * 0.6
	}

	dist := make([]f32, w * h)
	defer delete(dist)
	visited := make([]bool, w * h)
	defer delete(visited)

	for i in 0..<w*h {
		dist[i] = 1e9
		visited[i] = false
	}

	dist[sy * w + sx] = 0.0

	for _ in 0..<w*h {
		min_d := f32(1e9)
		u := -1
		for idx in 0..<w*h {
			if !visited[idx] && dist[idx] < min_d {
				min_d = dist[idx]
				u = idx
			}
		}

		if u == -1 do break
		visited[u] = true

		uy := u / w
		ux := u % w

		for dy in -1..=1 {
			ny := uy + dy
			if ny < 0 || ny >= h do continue
			for dx in -1..=1 {
				nx := ux + dx
				if nx < 0 || nx >= w do continue
				if dx == 0 && dy == 0 do continue

				v := ny * w + nx
				if visited[v] do continue

				weight := weights[v]
				if dx != 0 && dy != 0 {
					weight *= 1.414
					if weight > 1.0 do weight = 1.0
				}

				if dist[u] + weight < dist[v] {
					dist[v] = dist[u] + weight
				}
			}
		}
	}

	sgn := rand_range_int(&rng, 0, 2) == 0 ? i16(1) : i16(-1)

	for i in 0..<w*h {
		val := start_val + sgn * i16(dist[i])
		if val < 0 do val = 0
		if val > 10 do val = 10
		terrain[i] = val
	}
}
