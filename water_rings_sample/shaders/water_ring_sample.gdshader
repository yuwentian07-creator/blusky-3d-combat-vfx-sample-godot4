shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;

// Locked to 01_IceWater (Free Single-Move Sample). Full pack exposes 5 presets + 9 color/scalar controls.
const vec3 ICE_BASE_SRGB = vec3(0.153, 0.290, 0.388);
const vec3 ICE_DEEP_SRGB = vec3(0.018, 0.057, 0.100);
const vec3 ICE_FOAM_SRGB = vec3(0.816, 0.938, 1.000);
const vec3 ICE_SPEC_SRGB = vec3(0.937, 0.985, 1.000);
const vec3 ICE_INNER_SRGB = vec3(0.400, 0.600, 0.731);
const vec3 ICE_EDGE_SRGB = vec3(0.630, 0.890, 1.000);

uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform bool film_space = false;
uniform float frame = 0.0;
uniform int layer_mode : hint_enum("Refractive silk", "Absorbing cut", "Edge and filaments") = 0;
uniform vec4 polar = vec4(2.4, -2.83616003, 1.0, 5.67232007);
uniform vec4 shape_params = vec4(72.0, 0.40142573, 0.85, 1.0);
uniform float contact_frame = 3.5;
uniform float stress_offset = 22.0;
uniform sampler2D stress : filter_nearest, repeat_disable;
uniform sampler2D noise_fbm : filter_linear, repeat_enable;
uniform sampler2D plate : hint_screen_texture, filter_linear, repeat_disable;

varying vec2 v;
varying vec3 pt;
varying vec3 Nv;
varying float born;

vec3 encode_rgb(vec3 x) {
	x = max(x, vec3(0.0));
	return mix(12.92 * x, 1.055 * pow(x, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), x));
}
vec3 linear_rgb(vec3 x) {
	return mix(x / 12.92, pow(max((x + 0.055) / 1.055, vec3(0.0)), vec3(2.4)), step(vec3(0.04045), x));
}
vec3 scene_rgb(vec3 c) { return film_space ? c : encode_rgb(c); }
vec3 output_rgb(vec3 c) {
	c *= intensity;
	return film_space ? c : linear_rgb(c);
}
float sat(float x) { return clamp(x, 0.0, 1.0); }
float ss(float a, float b, float x) { return smoothstep(a, b, x); }
float h(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.zyx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float n(vec2 p) {
	vec2 a = floor(p), d = fract(p);
	d = d * d * (3.0 - 2.0 * d);
	return mix(mix(h(a), h(a + vec2(1.0, 0.0)), d.x), mix(h(a + vec2(0.0, 1.0)), h(a + 1.0), d.x), d.y);
}
const mat2 ROT = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
float fb(vec2 p) {
	float val = 0.52 * n(p); p = ROT * p * 2.13;
	val += 0.26 * n(p); p = ROT * p * 2.19;
	val += 0.14 * n(p); p = ROT * p * 2.45;
	return val + 0.08 * n(p);
}
vec3 yup(vec3 v0) { return vec3(v0.x, v0.z, -v0.y); }
float band(float x, float span, float w) { return 1.0 - ss(span - w, span + w, abs(x)); }

float puncture(vec2 st, float fr) {
	int j = int(floor(st.x * 78.0));
	float keep = 1.0;
	for (int k = -1; k <= 1; k++) {
		vec4 ev = texelFetch(stress, ivec2(clamp(j + k, 0, 77), 0), 0);
		float tau = fr + stress_offset - ev.z;
		if (tau < 0.0) continue;
		vec2 dv = st - ev.xy;
		dv.x *= 17.0;
		dv.y += 0.28 * dv.x * cos(ev.x * 75.0 + fr * 0.06);
		float rad = length(dv * vec2(0.8, 1.34));
		float spd = mix(0.12, 0.236, ev.w);
		float torn = rad - spd * ss(0.0, 8.0 + 6.0 * ev.w, tau);
		keep = min(keep, ss(-0.025, 0.025, torn + 0.11 * (n(st * vec2(258.0, 12.0) - fr * 0.011) - 0.5)));
	}
	return keep;
}

void vertex() {
	float F = frame;
	vec2 uv = UV;
	vec4 origin = vec4(VERTEX, UV2.x);
	vec3 blade = CUSTOM0.xyz;
	float phi = CUSTOM0.w;
	float u = uv.x, b = uv.y;
	float age = max(F - origin.w, 0.0);
	float wake = ss(0.0, 2.4, age);
	float life = ss(shape_params.x - 36.0, shape_params.x + 3.0, F);
	vec3 r = vec3(cos(phi), sin(phi), 0.0);
	vec3 normal = vec3(0.0, 0.0, 1.0);
	vec3 rest = polar.x * r;
	float theta = shape_params.y;
	float energy = 0.52 + 0.21 * sin(u * 13.8 - 0.045 * age) + 0.14 * sin(30.0 * u + 0.071 * age) + 0.07 * sin(61.0 * u - 0.083 * age);
	float sway = 0.013 * sin(27.0 * u - 0.153 * age) + 0.009 * sin(68.0 * u + 0.05 * age);
	float wide = shape_params.z * (0.65 + 0.68 * energy);
	float fade = ss(0.001, 0.21, u) * (1.0 - ss(0.89, 1.0, u));
	float offset = wide * (b - 0.108) * (0.15 + 0.85 * pow(fade, 0.56));
	float wr = n(vec2(u * 16.0, b * 1.2 + age * 0.016)) - 0.5;
	float bow = sin(3.93 * b - 0.49) * sin(theta) * wide * (0.81 + 0.42 * sin(22.0 * u + 0.081 * age));
	float rv = 0.34 * sway + 0.019 * wr + 0.004 * sin(79.0 * u + age * 0.12);
	float shell = layer_mode == 0 ? -0.008 : (layer_mode == 1 ? 0.001 : 0.008);
	vec3 root = mix(origin.xyz, rest, ss(0.0, 5.4, age) * 0.998);
	vec3 dir = mix(blade, r, ss(0.0, 4.5, age));
	vec3 p_local = root - offset * dir + (rv + bow + 0.23 * wr * b + shell - 0.26 * life * life) * normal * wake;
	p_local += r * (rv + 0.156 * sin(9.0 * u + 7.0 * b - 0.072 * age) * b * b + 0.088 * ss(0.0, 15.0, age) + 0.075 * life) * wake;
	vec3 n_local = normalize(normal + dir * cos(3.93 * b - 0.49) * sin(theta) * 2.6);

	VERTEX = yup(p_local);
	pt = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	Nv = MODEL_NORMAL_MATRIX * yup(n_local);
	v = uv;
	born = origin.w;
}

void fragment() {
	float F = frame;
	float px = VIEWPORT_SIZE.x / 2560.0;
	vec3 eye = CAMERA_POSITION_WORLD;
	float u = v.x, b = v.y, age = F - born, t = F - contact_frame;
	if (age < 0.0) discard;
	float l = shape_params.x + (born - contact_frame) * 0.62;
	float life = ss(l - 39.0, l, F);
	float nick = ss(l - 41.0, l + 8.0, F);
	float head = (1.0 - ss(0.79, 1.0, u)) * ss(0.001, 0.27, u);
	vec2 uv = vec2(u * 12.0 - 0.017 * age, b * 3.45);
	float large = fb(uv * vec2(0.66, 0.56)) - 0.5;
	float mid = fb(uv * vec2(2.01, 1.75) + large * 3.8 + vec2(-age * 0.035, 0.0)) - 0.5;
	float turbulence = large + 0.42 * mid;
	float twist = mix(0.04, 0.30, ss(0.08, 0.79, b));
	vec2 flow = vec2(u * 12.0 - 0.028 * age + large, b * 3.7 + twist * (large * 5.0 + mid * 2.84));
	vec4 fibre = textureLod(noise_fbm, flow * 0.12 + vec2(age * -0.0015, 0.0), 0.0);
	float detail = fb(flow * vec2(4.0, 3.6) + mid * 2.0) - 0.5 + 0.036 * (fibre.b - 0.5);
	float razor = n(flow * vec2(15.0, 17.0)) - 0.5;
	float strip = fb(flow * vec2(1.13, 7.0) + vec2(age * -0.033, 0.0)) - 0.5;
	float score = large + 0.6 * mid + 0.41 * detail + 0.145 * razor;
	float jag = twist * mix(0.47, 1.0, ss(0.075, 0.46, b)) * (mid + 0.52 * detail + 0.23 * razor + 1.15 * strip);
	float ridge = 0.105 + 0.013 * sin(21.0 * u - age * 0.086) + 0.037 * large + jag;
	float aa = max(0.0008, fwidth(b) * 0.57);
	float side = abs(dot(normalize(eye - pt), normalize(Nv)));
	float edge_on = mix(0.64, 1.0, ss(0.025, 0.32, side));
	float width = ss(0.0, 1.56, age) * head;
	float endmask = ss(0.0001, 0.036, u) * (1.0 - ss(0.964, 1.0, u)) * ss(0.0, 0.53, age);
	float spike = (1.0 - ss(4.0, 6.0, age)) * (0.6 + 0.4 * ss(-8.0, -0.4, t));
	float bright = shape_params.w;
	float shape = 0.43 + 0.43 * head + 0.15 * sin(29.0 * u - 0.048 * age) + 0.17 * large;
	float rip = 0.67 - b + 1.17 * turbulence + detail * 0.63 + 0.32 * strip + razor * 0.166;
	float erode = -0.105 + 0.89 * life + 0.63 * life * life + 0.26 * (1.0 - width);
	float field = rip - erode;
	float solid = puncture(v, F);
	field = min(field, solid * 0.23 - 0.062);
	float noise = fb(vec2(7.0 * flow.x, 2.0 * flow.y) + turbulence * 1.2);
	float duct = ss(0.28, 0.72, noise);
	float mask = ss(0.0, 0.061, field);
	float caustic = ss(0.09, 0.32, strip + 0.53 * detail + 0.42 * mid - 0.2 * large);
	float fleck = ss(0.08, 0.37, mid + 0.6 * razor + 0.4 * strip);
	float tear = solid * ss(-0.15, 0.09, 0.46 + score * 0.85 - 0.79 * life - 0.12 * (1.0 - width));
	float cut = b - ridge;
	vec2 st = SCREEN_UV;
	vec3 rgb;
	float alpha;
	if (layer_mode == 0) {
		float silk = ss(-0.085, 0.0, cut) * (1.0 - ss(0.86, 1.0, b));
		float foam = band(field - 0.034, 0.018 + 0.50 * fwidth(field) / px, 0.036) * (1.0 - life) * ss(0.08, 0.47, b);
		float wall = ss(0.2, 0.74, b + strip * 0.26);
		float rim = pow(1.0 - side, 2.0);
		float strands = ss(0.13, 0.31, strip + 0.26 * razor);
		vec2 dn = normalize(vec2(large + mid, detail + strip) + 0.001);
		vec2 refl = dn * (3.0 + 3.0 * sat(2.0 * abs(score))) * px / VIEWPORT_SIZE;
		vec3 orig = scene_rgb(textureLod(plate, st + refl * vec2(1.0, -1.0), 0.0).rgb);
		float rake = ss(0.04, 0.44, sin(u * 17.0 - 0.093 * age) + 0.18 * mid);
		float ton = sat(0.46 + 0.22 * rim + 0.63 * turbulence + 0.38 * mid + 0.63 * strip + 0.21 * detail + 0.23 * sin(23.0 * u - 0.095 * age + 5.0 * b));
		float light = ton + 0.27 * caustic + 0.06 * fleck + 0.28 * strands + 0.088;
		vec3 pigment = mix(ICE_BASE_SRGB, ICE_INNER_SRGB, ton) + vec3(0.33, 0.34, 0.32) * light;
		pigment += vec3(0.22, 0.23, 0.24) * strands * wall * rake;
		rgb = mix(orig, pigment, (0.16 + 0.50 * light + 0.15 * rim) * (0.48 + 0.52 * bright));
		rgb += ICE_EDGE_SRGB * vec3(0.15238, 0.14494, 0.152) * (0.35 + bright * 0.65) * (1.0 - wall);
		rgb = mix(rgb, ICE_FOAM_SRGB * (0.57 + 0.43 * bright), foam * (0.61 + 0.36 * duct));
		alpha = mask * silk * edge_on * endmask * (1.0 - 0.62 * ss(0.83, 1.0, b)) * (0.69 + 0.21 * wall);
	} else if (layer_mode == 1) {
		float a = 0.006 + 0.029 * shape + 0.075 * score + 0.048 * strip;
		float across = band(cut - max(0.007, 0.59 * a), max(0.01, a * 0.72) * (0.55 + 0.45 * width), aa);
		float irregular = ss(0.05, 0.11, 0.164 + 0.86 * score - 0.16 * strip - 0.62 * nick);
		float core = across * irregular * solid;
		float groove = band(cut - 0.187 - 0.19 * large - 0.08 * mid, 0.028 * ss(-0.21, 0.14, score), aa) * tear;
		rgb = ICE_DEEP_SRGB * (0.78 + 0.22 * duct);
		alpha = sat(core + 0.44 * groove) * (0.82 + 0.16 * duct) * endmask * (0.78 + 0.22 * bright) * (1.0 - ss(0.90, 1.0, nick));
	} else {
		float amp = 0.54 + 0.37 * sin(16.0 * u - 0.13 * age) + 0.24 * duct + 0.97 * score;
		float w = (0.005 + 0.039 * width * sat(amp - 0.055)) * (0.32 + 0.68 * bright);
		float dis = ss(0.19, 0.73, amp) * tear * ss(-0.19, 0.18, 0.1 + mid + 0.6 * strip + 0.25 * razor);
		float line = band(cut + w * 0.84, w, aa);
		float lip = band(cut + 0.039 - 0.052 * strip, 0.007 + 0.015 * width, aa) * duct;
		float strand = band(cut - 0.131 - 0.08 * mid, 0.0055 + 0.011 * sat(strip * 3.0), aa) * ss(0.12, 0.63, noise + mid);
		float strand2 = band(cut - 0.196 - 0.163 * large, 0.006, aa) * ss(0.47, 0.69, noise + strip);
		float flash = sat(spike + bright * 0.84);
		float rim = sat(0.26 + flash * 0.5 + 0.6 * score + 0.21 * duct + 0.16 * dis);
		float level = 0.39 + 0.765 * bright + 0.09 * spike;
		rgb = mix(ICE_EDGE_SRGB, ICE_SPEC_SRGB, rim) * level;
		rgb += vec3(0.14 * spike + 0.039 * strand);
		alpha = sat(max(line, lip) * dis + 0.87 * strand * tear + 0.81 * strand2 * tear) * endmask;
	}
	if (alpha < 0.002) discard;
	ALBEDO = output_rgb(rgb);
	ALPHA = sat(alpha * opacity);
}
