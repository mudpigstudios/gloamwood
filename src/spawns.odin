package main

SPAWNS := [11][]int{
	{1, 3, 4, 6, 9},          // deep
	{1, 2, 3, 4, 6},          // shallow
	{1, 2, 3, 4, 6, 8},       // swamp
	{1, 2, 3, 6},             // plain
	{1, 2, 3, 4, 5, 6},       // forest
	{1, 2, 3, 4, 5, 6},       // darkforest
	{1, 2, 3, 4, 5, 6, 7},    // hill
	{1, 2, 4, 5, 6, 7, 8, 9}, // mountain
	{1, 2, 4, 6, 7, 8, 9},    // clouds
	{1, 2, 4, 6, 7, 8, 9},    // peak
	{1, 6, 7, 9},             // lava
}

SPAWN_ALLOWED: [10][11]bool

init_spawns :: proc() {
	for spawns, i in SPAWNS {
		for s in spawns {
			SPAWN_ALLOWED[s][i] = true
		}
	}
}

SPAWN_DIST := [9]f32{3, 5, 6, 8, 13, 21, 34, 55, 89}
