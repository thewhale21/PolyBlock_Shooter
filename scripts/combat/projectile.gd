class_name Projectile
extends RefCounted
## One live round, rocket or grenade.

var pos: Vector3 = Vector3.ZERO
var prev: Vector3 = Vector3.ZERO
var origin: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
var gravity: float = 9.8
var life: float = 2.0
var shooter: Soldier = null
var def: WeaponDef = null
var blast: float = 0.0
var damage: float = 0.0
var pierce: float = 0.0
var bounces: bool = false
var smoke: bool = false
var label: String = ""
var age: float = 0.0
## How far behind the battle its shooter was seeing, in seconds; targets are tested where they were then.
var rewind: float = 0.0
