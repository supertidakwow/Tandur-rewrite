shader_type canvas_item;

// Pencahayaan ambient + hingga 24 point light elips isometrik terkuantisasi 6 pita (gaya pixel art).
uniform vec4 u_tint = vec4(1.0, 1.0, 1.0, 1.0);
uniform int u_light_count = 0;
uniform vec4 u_lights[24];          // x, y (world px), radius (px), intensity
uniform vec3 u_light_colors[24];
uniform float u_pixel = 1.0;

varying vec2 v_world;

void vertex() {
	v_world = VERTEX;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	if (tex.a < 0.004) {
		discard;
	}
	vec3 light = u_tint.rgb;
	if (u_light_count > 0) {
		vec2 p = floor(v_world / u_pixel) * u_pixel;
		vec3 add_light = vec3(0.0);
		for (int i = 0; i < 24; i++) {
			if (i >= u_light_count) {
				break;
			}
			vec4 L = u_lights[i];
			vec2 d = (p - L.xy) * vec2(1.0, 2.0);
			float f = clamp(1.0 - length(d) / max(L.z, 1.0), 0.0, 1.0);
			f = f * f;
			f = floor(f * 6.0 + 0.5) / 6.0;
			add_light += u_light_colors[i] * L.w * f;
		}
		light = min(light + add_light, vec3(1.35));
	}
	COLOR = vec4(tex.rgb * light, tex.a * u_tint.a);
}
