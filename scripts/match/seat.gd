class_name Seat
extends RefCounted
## One person in the battle: the soldier they play, their score and the squad that takes their orders. Playing alone there
## is one of these; in a battle with friends there is one for each of them.

var soldier: Soldier
var tally: Tally
var leadership: Leadership
