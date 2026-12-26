class_name Grain
extends RefCounted
## Makes shader materials, and the one small texture of random values they share. Looking values up is far less work
## than computing them for every pixel, and work per pixel is what counts most on integrated graphics.

const SIDE: int = 256

static var _texture: ImageTexture = null


static func texture() -> ImageTexture:
	if _texture == null:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 90210
		var data: PackedByteArray = PackedByteArray()
		data.resize(SIDE * SIDE)
		for i in range(data.size()):
			data[i] = rng.randi_range(0, 255)
		var image: Image = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, data)
		image.generate_mipmaps()
		_texture = ImageTexture.create_from_image(image)
	return _texture


static func material(shader: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://shaders/" + shader + ".gdshader")
	m.set_shader_parameter("noise_map", texture())
	return m
