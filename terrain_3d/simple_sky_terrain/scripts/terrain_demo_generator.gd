@tool
class_name TerrainDemoGenerator
extends RefCounted

## Builds a small procedural island for Terrain3D so the demo scene works without any authored data.
## Everything is created through plain Image / ClassDB calls, so it keeps working with whatever
## Terrain3D build is installed. Your own terrain never goes through this file.

## Returns {"height": Image(RF), "color": Image(RGBA8)} for a square region of `size` pixels.
static func build_maps(seed_value: int, size: int, spacing: float, peak_height: float, seabed_depth: float) -> Dictionary:
	var hills := FastNoiseLite.new()
	hills.seed = seed_value
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	hills.fractal_octaves = 5
	hills.frequency = 3.0 / float(size)

	var ridges := FastNoiseLite.new()
	ridges.seed = seed_value + 17
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 4
	ridges.frequency = 5.0 / float(size)

	var tint := FastNoiseLite.new()
	tint.seed = seed_value + 91
	tint.frequency = 24.0 / float(size)

	var heights := PackedFloat32Array()
	heights.resize(size * size)
	for j in size:
		var z: float = (float(j) + 0.5) / float(size) * 2.0 - 1.0
		for i in size:
			var x: float = (float(i) + 0.5) / float(size) * 2.0 - 1.0
			var d: float = sqrt(x * x + z * z)
			var n: float = hills.get_noise_2d(i, j)                      # -1..1
			var r: float = clampf(ridges.get_noise_2d(i, j) * 0.5 + 0.5, 0.0, 1.0)
			var mask: float = 1.0 - smoothstep(0.30, 0.92, d + 0.20 * n)  # 1 inland .. 0 open sea
			var h: float = lerpf(-seabed_depth, 0.0, smoothstep(0.0, 0.5, mask))
			var inland: float = smoothstep(0.5, 1.0, mask)
			var peaks: float = r * r * smoothstep(0.65, 1.0, mask)
			h += inland * (6.0 + peak_height * (0.30 * (n * 0.5 + 0.5) + 0.70 * peaks))
			heights[j * size + i] = h

	var color_img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var inv_2s: float = 1.0 / (2.0 * spacing)
	for j in size:
		for i in size:
			var h: float = heights[j * size + i]
			var hx: float = heights[j * size + mini(i + 1, size - 1)] - heights[j * size + maxi(i - 1, 0)]
			var hz: float = heights[mini(j + 1, size - 1) * size + i] - heights[maxi(j - 1, 0) * size + i]
			var slope: float = sqrt(hx * hx + hz * hz) * inv_2s            # rise / run
			var t: float = tint.get_noise_2d(i, j) * 0.5 + 0.5
			var c: Color
			if h < -2.0:
				c = Color(0.55, 0.62, 0.50).lerp(Color(0.40, 0.46, 0.42), clampf(-h / 30.0, 0.0, 1.0))
			elif h < 3.5:
				c = Color(0.86, 0.80, 0.62)                                # beach
			else:
				var grass := Color(0.38, 0.52, 0.24).lerp(Color(0.52, 0.58, 0.30), t)
				c = Color(0.86, 0.80, 0.62).lerp(grass, smoothstep(3.5, 14.0, h))
				c = c.lerp(Color(0.55, 0.53, 0.50), smoothstep(0.55, 1.0, slope))  # bare rock on steep ground
				c = c.lerp(Color(0.95, 0.96, 0.98), smoothstep(peak_height * 0.70, peak_height * 0.90, h) * (1.0 - smoothstep(0.7, 1.3, slope)))
			c.a = 0.5                                                      # neutral roughness modifier
			color_img.set_pixel(i, j, c)

	var height_img := Image.create_from_data(size, size, false, Image.FORMAT_RF, heights.to_byte_array())
	return {"height": height_img, "color": color_img}


## Two neutral detail textures (ground, rock). The colour map supplies the real colours.
## Returns an Array of [albedo_height_texture, normal_roughness_texture, name, uv_scale].
static func build_textures(seed_value: int, tex_size: int = 256) -> Array:
	var out: Array = []
	var specs := [
		{"name": "Ground", "freq": 9.0, "base": 0.78, "var": 0.16, "rough": 0.90, "uv": 0.08},
		{"name": "Rock", "freq": 5.0, "base": 0.55, "var": 0.30, "rough": 0.80, "uv": 0.05},
	]
	for k in specs.size():
		var s: Dictionary = specs[k]
		var n := FastNoiseLite.new()
		n.seed = seed_value + 300 + k
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 4
		n.frequency = float(s["freq"]) / float(tex_size)
		var field: Image = n.get_seamless_image(tex_size, tex_size, false, false, 0.1, true)  # L8, tileable
		field.convert(Image.FORMAT_RF)
		var albedo := Image.create(tex_size, tex_size, true, Image.FORMAT_RGBA8)
		var normal := Image.create(tex_size, tex_size, true, Image.FORMAT_RGBA8)
		for j in tex_size:
			for i in tex_size:
				var v: float = field.get_pixel(i, j).r                     # 0..1
				var g: float = clampf(float(s["base"]) + (v - 0.5) * float(s["var"]) * 2.0, 0.0, 1.0)
				albedo.set_pixel(i, j, Color(g, g, g, v))                  # alpha = height for blending
				var vx: float = field.get_pixel((i + 1) % tex_size, j).r - field.get_pixel((i - 1 + tex_size) % tex_size, j).r
				var vz: float = field.get_pixel(i, (j + 1) % tex_size).r - field.get_pixel(i, (j - 1 + tex_size) % tex_size).r
				var nrm := Vector3(-vx * 6.0, -vz * 6.0, 1.0).normalized()
				normal.set_pixel(i, j, Color(nrm.x * 0.5 + 0.5, nrm.y * 0.5 + 0.5, nrm.z * 0.5 + 0.5, float(s["rough"])))
		albedo.generate_mipmaps()
		normal.generate_mipmaps()
		out.append([ImageTexture.create_from_image(albedo), ImageTexture.create_from_image(normal), s["name"], s["uv"]])
	return out
