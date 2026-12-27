package main

Entity :: struct {
	proto:  ^Entity,
	breed:  i16,
	level:  i16,
	hp:     i16,
	active: bool,
}

NONE :: Entity {
	proto  = nil,
	breed  = -1,
	level  = 0,
	hp     = 999,
	active = false,
}

MONSTERS := [10]Entity{
	{proto = nil, breed = 0, level = 0, hp = 10, active = false},
	{proto = nil, breed = 1, level = 1, hp = 1, active = false},
	{proto = nil, breed = 2, level = 2, hp = 2, active = false},
	{proto = nil, breed = 3, level = 3, hp = 3, active = false},
	{proto = nil, breed = 4, level = 4, hp = 4, active = false},
	{proto = nil, breed = 5, level = 5, hp = 5, active = false},
	{proto = nil, breed = 6, level = 6, hp = 6, active = false},
	{proto = nil, breed = 7, level = 7, hp = 7, active = false},
	{proto = nil, breed = 8, level = 8, hp = 8, active = false},
	{proto = nil, breed = 9, level = 9, hp = 9, active = false},
}
