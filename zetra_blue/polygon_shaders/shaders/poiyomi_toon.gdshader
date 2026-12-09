// Poiyomi Toon -> Godot 4 canvas_item (2D polygon) port.
//
// Property names and defaults come from Poiyomi Toon 10.0.27 as published at
// https://github.com/poiyomi/PoiyomiToonShader (MIT License, (c) Poiyomi Labs).
// This is NOT a line-for-line translation: Poiyomi's HLSL is ~70k lines of
// 3D-only code (lights, normals, view vectors, geometry passes). This file ports
// the parts that make sense on a flat 2D polygon, using a synthetic "dome" normal
// so lighting, rim and matcap still have something to work with.
//
// Ported:  base color/texture/tint, alpha mode + cutoff, color adjust + hue shift,
//          toon lighting (Texture Ramp / Multilayer Math / Wrapped / Flat),
//          rim light, matcap, emission, normal map.
// Not ported: outlines, PBR/reflections, glitter, audio link, distortion, stencils,
//          anything needing a mesh, camera or world position.
//
// The Unity -> Godot converter (Tools > Convert Unity/VRChat Shader...) reuses this
// file as a template and swaps in the defaults from your own Poiyomi Toon / Pro
// material file, so settings carry over.

shader_type canvas_item;

// ---- Plugin-provided (not Poiyomi properties) ----
uniform vec2 poly_min = vec2(0.0);
uniform vec2 poly_size = vec2(1.0);
// 2D has no real surface: a dome normal is synthesized across the polygon's bounds.
// 0 = flat (no lighting/rim/matcap variation), 1 = full dome.
uniform float poly_bulge : hint_range(0.0, 1.0) = 0.85;
// Direction TO the light in polygon space (x right, y down, z toward viewer).
uniform vec3 poly_light_dir = vec3(-0.4, -0.6, 0.7);
uniform vec4 poly_light_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

// ---- Main ----
uniform vec4 _Color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D _MainTex : source_color, hint_default_white, repeat_enable;
uniform vec4 _MainTex_ST = vec4(1.0, 1.0, 0.0, 0.0); // tiling xy, offset zw
uniform vec4 _MainTexPan = vec4(0.0, 0.0, 0.0, 0.0); // pan speed xy
uniform sampler2D _BumpMap : hint_normal, repeat_enable;
uniform float _BumpScale : hint_range(0.0, 10.0) = 1.0;

// ---- Alpha ----
// 0 Opaque, 1 Cutout, 9 TransClipping, 2 Fade, 3 Transparent. 4-7 (additive / multiply)
// are applied by the converter as a render_mode because Godot fixes blending at compile time.
// Bundled default is Fade (2) so textured sprites keep their transparency; Poiyomi's own default is 0.
uniform int _Mode = 2;
uniform float _Cutoff : hint_range(0.0, 1.001) = 0.5;
uniform float _AlphaMod : hint_range(-1.0, 1.0) = 0.0;
uniform float _AlphaForceOpaque : hint_range(0.0, 1.0, 1.0) = 1.0;

// ---- Color adjust ----
uniform float _MainColorAdjustToggle : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform float _Saturation : hint_range(-1.0, 10.0) = 0.0;
uniform float _MainBrightness : hint_range(-1.0, 2.0) = 0.0;
uniform float _MainGamma : hint_range(0.01, 5.0) = 1.0;
uniform float _MainColorAdjustClamp : hint_range(0.0, 1.0, 1.0) = 1.0;
uniform float _MainHueShiftToggle : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform float _MainHueShift : hint_range(0.0, 1.0) = 0.0;
uniform float _MainHueShiftSpeed = 0.0;

// ---- Lighting (toon) ----
// 0 TextureRamp, 1 Multilayer Math, 2 Wrapped, 5 Flat (unlit). 3,4,6,7,8 fall back to Multilayer Math.
uniform int _LightingMode : hint_enum("TextureRamp", "Multilayer Math", "Wrapped", "Skin", "ShadeMap", "Flat", "Realistic", "Cloth", "SDF") = 5;
uniform float _LightingMinLightBrightness : hint_range(0.0, 1.0) = 0.0;
uniform float _LightingMonochromatic : hint_range(0.0, 1.0) = 0.0;
uniform float _ShadowStrength : hint_range(0.0, 1.0) = 1.0;
uniform float _ShadowMainStrength : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D _ToonRamp : source_color, hint_default_white, filter_linear, repeat_disable;
uniform float _ShadowOffset : hint_range(-1.0, 1.0) = 0.0;
uniform vec4 _ShadowColor : source_color = vec4(0.82, 0.76, 0.85, 1.0);
uniform float _ShadowBorder : hint_range(0.0, 1.0) = 0.5;
uniform float _ShadowBlur : hint_range(0.0, 1.0) = 0.1;
uniform vec4 _Shadow2ndColor : source_color = vec4(0.68, 0.66, 0.79, 1.0);
uniform float _Shadow2ndBorder : hint_range(0.0, 1.0) = 0.15;
uniform float _Shadow2ndBlur : hint_range(0.0, 1.0) = 0.1;
uniform vec4 _Shadow3rdColor : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform float _Shadow3rdBorder : hint_range(0.0, 1.0) = 0.25;
uniform float _Shadow3rdBlur : hint_range(0.0, 1.0) = 0.1;

// ---- Matcap ----
uniform float _MatcapEnable : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform vec4 _MatcapColor : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D _Matcap : source_color, hint_default_white, filter_linear, repeat_disable;
uniform sampler2D _MatcapMask : hint_default_white, repeat_enable;
uniform float _MatcapIntensity : hint_range(0.0, 5.0) = 1.0;
uniform float _MatcapReplace : hint_range(0.0, 1.0) = 1.0;
uniform float _MatcapMultiply : hint_range(0.0, 1.0) = 0.0;
uniform float _MatcapAdd : hint_range(0.0, 1.0) = 0.0;

// ---- Rim lighting ----
// _RimPoiBlendMode: 0 Add, 1 Replace, 2 Multiply, 3 Mixed, 4 Screen
uniform float _EnableRimLighting : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform vec4 _RimLightColor : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform int _RimPoiBlendMode = 0;
uniform float _RimBlendStrength : hint_range(0.0, 1.0) = 1.0;
uniform float _RimBaseColorMix : hint_range(0.0, 1.0) = 0.0;
uniform float _RimBrightness : hint_range(0.0, 10.0) = 1.0;
uniform float _RimStrength : hint_range(0.0, 20.0) = 0.0;
uniform float _RimWidth : hint_range(0.0, 1.0) = 0.8;
uniform float _RimBlur : hint_range(0.0, 1.0) = 0.65;
uniform float _RimPower : hint_range(0.0, 10.0) = 1.0;

// ---- Emission ----
uniform float _EnableEmission : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform vec4 _EmissionColor : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D _EmissionMap : source_color, hint_default_white, repeat_enable;
uniform sampler2D _EmissionMask : hint_default_white, repeat_enable;
uniform float _EmissionStrength : hint_range(0.0, 20.0) = 0.0;
uniform float _EmissionBaseColorAsMap : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform float _EmissionReplace0 : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform float _EmissionHueShiftEnabled : hint_range(0.0, 1.0, 1.0) = 0.0;
uniform float _EmissionHueShift : hint_range(0.0, 1.0) = 0.0;
uniform float _EmissionHueShiftSpeed = 0.0;

varying vec2 local_uv;

void vertex() {
	local_uv = (VERTEX - poly_min) / poly_size;
}

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.b, c.g, K.w, K.z), vec4(c.g, c.b, K.x, K.y), step(c.b, c.g));
	vec4 q = mix(vec4(p.x, p.y, p.w, c.r), vec4(c.r, p.y, p.z, p.x), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec3 hue_shift(vec3 c, float shift) {
	vec3 h = rgb2hsv(c);
	h.x = fract(h.x + shift);
	return hsv2rgb(h);
}

float layer_factor(float light, float border, float blur, float strength) {
	float f = smoothstep(border - blur * 0.5, border + blur * 0.5 + 0.0001, light);
	return mix(1.0, f, clamp(strength, 0.0, 1.0));
}

void fragment() {
	vec2 uv = local_uv * _MainTex_ST.xy + _MainTex_ST.zw + _MainTexPan.xy * TIME;

	// ---- Main color ----
	vec4 tex = texture(TEXTURE, UV) * texture(_MainTex, uv);
	vec3 base = tex.rgb * _Color.rgb * COLOR.rgb;
	float alpha = tex.a * _Color.a * COLOR.a + _AlphaMod;

	if (_MainColorAdjustToggle > 0.5) {
		base = pow(max(base, vec3(0.0)), vec3(_MainGamma)) + vec3(_MainBrightness);
		base = mix(vec3(luma(base)), base, _Saturation + 1.0);
		if (_MainColorAdjustClamp > 0.5) {
			base = clamp(base, vec3(0.0), vec3(1.0));
		}
	}
	if (_MainHueShiftToggle > 0.5) {
		base = hue_shift(base, _MainHueShift + _MainHueShiftSpeed * TIME);
	}

	// ---- Synthetic 2D surface ----
	vec2 p = local_uv * 2.0 - 1.0;
	vec2 dome = p * poly_bulge;
	vec3 n = vec3(dome, sqrt(max(1.0 - dot(dome, dome), 0.0001)));
	vec3 nm = texture(_BumpMap, uv).xyz * 2.0 - 1.0;
	n = normalize(n + vec3(nm.xy * _BumpScale, 0.0));
	float light = dot(n, normalize(poly_light_dir)) * 0.5 + 0.5;

	// ---- Toon lighting ----
	vec3 col = base;
	if (_LightingMode != 5) {
		vec3 lc = poly_light_color.rgb;
		lc = mix(lc, vec3(luma(lc)), _LightingMonochromatic);
		lc = max(lc, vec3(_LightingMinLightBrightness));
		vec3 shaded;
		if (_LightingMode == 0) {
			shaded = base * texture(_ToonRamp, vec2(clamp(light + _ShadowOffset, 0.0, 1.0), 0.5)).rgb;
		} else {
			vec3 s1 = mix(_ShadowColor.rgb, _ShadowColor.rgb * base, _ShadowMainStrength);
			vec3 s2 = mix(_Shadow2ndColor.rgb, _Shadow2ndColor.rgb * base, _ShadowMainStrength);
			vec3 s3 = mix(_Shadow3rdColor.rgb, _Shadow3rdColor.rgb * base, _ShadowMainStrength);
			shaded = mix(s1, base, layer_factor(light, _ShadowBorder, _ShadowBlur, _ShadowColor.a));
			if (_LightingMode != 2) {
				shaded = mix(s2, shaded, layer_factor(light, _Shadow2ndBorder, _Shadow2ndBlur, _Shadow2ndColor.a));
				shaded = mix(s3, shaded, layer_factor(light, _Shadow3rdBorder, _Shadow3rdBlur, _Shadow3rdColor.a));
			}
		}
		col = mix(base, shaded, _ShadowStrength) * lc;
	}

	// ---- Matcap ----
	if (_MatcapEnable > 0.5) {
		vec3 mc = texture(_Matcap, vec2(n.x, -n.y) * 0.5 + 0.5).rgb * _MatcapColor.rgb * _MatcapIntensity;
		float mask = texture(_MatcapMask, uv).r;
		col = mix(col, mc, clamp(_MatcapReplace * mask, 0.0, 1.0));
		col *= mix(vec3(1.0), mc, clamp(_MatcapMultiply * mask, 0.0, 1.0));
		col += mc * _MatcapAdd * mask;
	}

	// ---- Rim light ----
	if (_EnableRimLighting > 0.5) {
		float rim = pow(1.0 - clamp(n.z, 0.0, 1.0), max(_RimPower, 0.0001));
		float edge = 1.0 - _RimWidth;
		rim = smoothstep(edge - _RimBlur * 0.5, edge + _RimBlur * 0.5 + 0.0001, rim);
		vec3 rc = mix(_RimLightColor.rgb, _RimLightColor.rgb * base, _RimBaseColorMix) * _RimBrightness;
		float a = rim * _RimBlendStrength * _RimLightColor.a;
		if (_RimPoiBlendMode == 0) {
			col += rc * a;
		} else if (_RimPoiBlendMode == 2) {
			col = mix(col, col * rc, a);
		} else if (_RimPoiBlendMode == 4) {
			col = mix(col, vec3(1.0) - (vec3(1.0) - col) * (vec3(1.0) - rc), a);
		} else {
			col = mix(col, rc, a);
		}
		col += rc * rim * _RimStrength;
	}

	// ---- Emission ----
	if (_EnableEmission > 0.5) {
		vec3 e = (_EmissionBaseColorAsMap > 0.5 ? base : texture(_EmissionMap, uv).rgb) * _EmissionColor.rgb;
		if (_EmissionHueShiftEnabled > 0.5) {
			e = hue_shift(e, _EmissionHueShift + _EmissionHueShiftSpeed * TIME);
		}
		float emask = texture(_EmissionMask, uv).r;
		if (_EmissionReplace0 > 0.5) {
			col = mix(col, e * _EmissionStrength, clamp(emask, 0.0, 1.0));
		} else {
			col += e * _EmissionStrength * emask;
		}
	}

	// ---- Alpha ----
	if (_Mode == 1 || _Mode == 9) {
		if (alpha < _Cutoff) {
			discard;
		}
		alpha = 1.0;
	} else if (_Mode == 0 && _AlphaForceOpaque > 0.5) {
		alpha = 1.0;
	}

	COLOR = vec4(col, clamp(alpha, 0.0, 1.0));
}
