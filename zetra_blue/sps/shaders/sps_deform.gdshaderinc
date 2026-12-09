// SPS-style deformation for Godot 4 spatial shaders.
//
// Include this in any spatial shader and call from vertex():
//     sps_apply(VERTEX, NORMAL);
// The SpsPlug / SpsSocket nodes write the uniforms below through
// SpsMaterials.set_param(), so every plug or body mesh needs its own copy of the
// material (SpsMaterials does this for you). Plain uniforms are used on purpose:
// instance uniforms do not exist in the Compatibility renderer.
//
// Plug side  : bends the mesh along a curve so it follows a socket.
// Socket side: stretches the surrounding vertices open around a plug.
// A mesh can be both (a body with sockets that also carries a plug).

// ---- plug uniforms (mesh-local units) --------------------------------------
uniform float sps_engage = 0.0;                 // 0 = untouched, 1 = fully bent
uniform vec3 sps_entry = vec3(0.0, 0.0, 1.0);   // socket entry, mesh space
uniform vec3 sps_dir = vec3(0.0, 0.0, 1.0);     // socket inward direction, mesh space
uniform float sps_length = 0.2;                 // plug length along its axis
uniform float sps_depth = 0.1;                  // how deep the socket lets it go
uniform float sps_axis = 0.0;                   // 0 +Z, 1 -Z, 2 +X, 3 -X, 4 +Y, 5 -Y

// ---- socket uniforms (mesh-local units) ------------------------------------
uniform float sps_sock_open = 0.0;              // 0 = closed, 1 = fully opened
uniform vec3 sps_sock_pos = vec3(0.0);          // entry position, mesh space
uniform vec3 sps_sock_dir = vec3(0.0, 0.0, 1.0);// inward direction, mesh space
uniform float sps_sock_ring = 0.02;             // rest radius of the opening
uniform float sps_sock_reach = 0.06;            // how far the stretch spreads
uniform float sps_sock_plug_radius = 0.03;      // radius of the plug inside
uniform float sps_sock_pull = 0.5;              // 0..1 how much the rim follows the plug inward


// Each mapping is a proper rotation (determinant +1), so meshes never mirror.
vec3 sps_to_frame(vec3 v, int a) {
	if (a == 1) return vec3(-v.x, v.y, -v.z);
	if (a == 2) return vec3(-v.z, v.y, v.x);
	if (a == 3) return vec3(v.z, v.y, -v.x);
	if (a == 4) return vec3(v.x, -v.z, v.y);
	if (a == 5) return vec3(v.x, v.z, -v.y);
	return v;
}

vec3 sps_from_frame(vec3 f, int a) {
	if (a == 1) return vec3(-f.x, f.y, -f.z);
	if (a == 2) return vec3(f.z, f.y, -f.x);
	if (a == 3) return vec3(-f.z, f.y, f.x);
	if (a == 4) return vec3(f.x, f.z, -f.y);
	if (a == 5) return vec3(f.x, -f.z, f.y);
	return f;
}

// Minimal rotation taking unit vector a onto unit vector b, applied to v.
vec3 sps_rotate_to(vec3 v, vec3 a, vec3 b) {
	float c = dot(a, b);
	if (c < -0.999) {
		return -v; // plug folded straight back on itself; any flip will do
	}
	vec3 axis = cross(a, b);
	return v * c + cross(axis, v) + axis * (dot(axis, v) / (1.0 + c));
}

vec3 sps_bezier(vec3 p0, vec3 p1, vec3 p2, vec3 p3, float t) {
	float u = 1.0 - t;
	return u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3;
}

vec3 sps_bezier_tangent(vec3 p0, vec3 p1, vec3 p2, vec3 p3, float t) {
	float u = 1.0 - t;
	return 3.0 * u * u * (p1 - p0) + 6.0 * u * t * (p2 - p1) + 3.0 * t * t * (p3 - p2);
}


void sps_plug(inout vec3 vertex, inout vec3 normal) {
	if (sps_engage <= 0.0001) {
		return;
	}
	int a = int(sps_axis + 0.5);
	vec3 v = sps_to_frame(vertex, a);
	vec3 n = sps_to_frame(normal, a);
	vec3 entry = sps_to_frame(sps_entry, a);
	vec3 dir = normalize(sps_to_frame(sps_dir, a));

	float len = max(sps_length, 0.0001);
	float dist = max(length(entry), 0.001);

	// Telescope: if the plug is longer than the socket allows, shorten the path
	// so the tip stops at the socket's depth instead of poking out the back.
	float path_scale = clamp((dist + sps_depth) / len, 0.05, 1.0);
	float s = v.z * path_scale;

	vec3 p0 = vec3(0.0);
	vec3 p1 = vec3(0.0, 0.0, dist * 0.4);
	vec3 p2 = entry - dir * (dist * 0.4);
	vec3 p3 = entry;

	vec3 center;
	vec3 tangent;
	if (s <= dist) {
		float t = clamp(s / dist, 0.0, 1.0);
		center = sps_bezier(p0, p1, p2, p3, t);
		tangent = normalize(sps_bezier_tangent(p0, p1, p2, p3, t) + vec3(0.0, 0.0, 0.00001));
	} else {
		center = entry + dir * (s - dist);
		tangent = dir;
	}

	vec3 z = vec3(0.0, 0.0, 1.0);
	vec3 offset = sps_rotate_to(vec3(v.x, v.y, 0.0), z, tangent);
	vec3 bent_v = center + offset;
	vec3 bent_n = sps_rotate_to(n, z, tangent);

	vertex = mix(vertex, sps_from_frame(bent_v, a), sps_engage);
	normal = normalize(mix(normal, sps_from_frame(bent_n, a), sps_engage));
}


void sps_socket(inout vec3 vertex, inout vec3 normal) {
	if (sps_sock_open <= 0.0001) {
		return;
	}
	vec3 dir = normalize(sps_sock_dir);
	vec3 rel = vertex - sps_sock_pos;
	float reach = max(sps_sock_reach, 0.0001);
	float falloff = 1.0 - smoothstep(0.0, reach, length(rel));
	if (falloff <= 0.0) {
		return;
	}
	float along = dot(rel, dir);
	vec3 radial = rel - dir * along;
	float r = length(radial);
	vec3 outward = r > 0.00001 ? radial / r : vec3(0.0);

	float grow = max(sps_sock_plug_radius - sps_sock_ring, 0.0) * sps_sock_open * falloff;
	vec3 offset = outward * grow;
	offset += dir * (sps_sock_pull * grow);

	vertex += offset;
	// Surface tilts toward the plug as the rim is pushed out.
	normal = normalize(normal + outward * (grow / reach) * 2.0);
}


void sps_apply(inout vec3 vertex, inout vec3 normal) {
	sps_socket(vertex, normal);
	sps_plug(vertex, normal);
}
