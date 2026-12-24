extends Node2D
## Names that mean two things in one function: a parameter, a local or a matched part called like a member, a
## member used before and after a local of its name, and a local that two blocks declare differently. Also
## names with letters beyond a-z, one-line blocks, several statements in a line, and calls without arguments.

var hp := 10
var count := 7
var kind := "none"
var größe := 1.5
var цель := "a"
var путь := "b"
var log_: Array = []
var total := 0


func _ready() -> void:
	var child := Node.new()
	child.name = "Hey"
	add_child(child)
	child.owner = self
	child.unique_name_in_owner = true
	setup(50, "boss")
	log_.append([hp, kind])
	heal(5)
	log_.append(hp)
	before_and_after()
	log_.append(size())
	log_.append(own_size())
	for flag in [true, false]:
		one_block(flag)
		log_.append(sibling_text(flag))
	log_.append(sibling_number(1))
	log_.append(sibling_number(2))
	log_.append(sibling_number(3))
	matched([4, 1])
	matched([5, 2])
	lambdas()
	move(Vector2(3, 4))
	log_.append(one_line(3))
	log_.append(waiting_line(3))
	log_.append(together(4))
	log_.append(together(5))
	größe = fläche(größe)
	цель = путь + цель
	log_.append([größe, цель, путь])
	log_.append(keys())
	print()
	prints()


func setup(hp: int, kind := "") -> void:
	self.hp = hp
	self.kind = kind


func heal(hp: int) -> void:
	self.hp += hp
	log_.append([hp, self.hp])


func before_and_after() -> void:
	for i in 3:
		log_.append(count)
		var count := i * 10
		log_.append(count)
	log_.append(count)
	count += 1
	log_.append(count)


func size() -> int:
	return 3


func own_size() -> int:
	var size := size() + 1
	return size


func one_block(flag: bool) -> void:
	if flag:
		var hp := 1
		log_.append(hp)
	else:
		hp = 7
	log_.append("many" if hp > 6 else "few")


func sibling_text(flag: bool) -> Variant:
	if flag:
		var text := "a"
		return text
	else:
		var text
		log_.append(text)
		text = 3
		return text


func sibling_number(which: int) -> Variant:
	if which == 1:
		var x := 2.5
		return x
	elif which == 2:
		var x: float = 1
		return x / 2
	var x = 1
	return x


func matched(value: Array) -> void:
	match value:
		[var hp, 1]:
			self.hp = hp
			log_.append([hp, self.hp])
		_:
			log_.append(hp)


func lambdas() -> void:
	var take := func(hp: int): self.hp = hp + 1
	take.call(20)
	log_.append(hp)
	var read := func(): return hp
	log_.append(read.call())


func move(position: Vector2) -> void:
	self.position = position
	self.position.x += 1.0
	log_.append([position, self.position])


func one_line(n: int) -> int:
	if n > 0: get_node("%Hey").set_meta("seen", n)
	if n > 1: $"%Hey".set_meta("seen", n + 1)
	if n > 2: %"Hey".set_meta("seen", n + 2)
	return get_node("Hey").get_meta("seen")


func waiting_line(n: int) -> int:
	while n > 0: %"Hey".set_meta("left", n); n -= 1
	return get_node("Hey").get_meta("left")


func together(n: int) -> Array:
	var o := []
	n += 1; o.append(String($"%Hey".name) if n > 5 else "a")
	o.append(n)
	return o


func fläche(länge: float) -> float:
	return länge * länge


func keys() -> Dictionary:
	return {hp = 1, "count" = 2, kind = hp}
