shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

uniform vec4 asphalt_color : source_color = vec4(0.14, 0.16, 0.21, 1.0);
uniform vec4 minor_grid_color : source_color = vec4(0.24, 0.28, 0.35, 1.0);
uniform vec4 major_grid_color : source_color = vec4(0.83, 1.0, 0.0, 0.65);
uniform vec4 axis_color : source_color = vec4(0.0, 0.9, 1.0, 0.85);
uniform float minor_scale = 5.0;
uniform float major_scale = 25.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid_line(vec2 coord, float scale, float thickness) {
	vec2 p = coord / scale;
	vec2 grid = abs(fract(p - 0.5) - 0.5) / fwidth(p);
	float line = min(grid.x, grid.y);
	return 1.0 - min(line / thickness, 1.0);
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec3 col = asphalt_color.rgb;
	
	// Grade menor de 5m
	float g_minor = grid_line(xz, minor_scale, 1.4);
	col = mix(col, minor_grid_color.rgb, g_minor * 0.6);
	
	// Grade maior de 25m
	float g_major = grid_line(xz, major_scale, 2.2);
	col = mix(col, major_grid_color.rgb, g_major * major_grid_color.a);
	
	// Anéis centrais de referência para drift
	float dist_center = length(xz);
	float ring1 = smoothstep(0.28, 0.0, abs(dist_center - 18.0));
	float ring2 = smoothstep(0.28, 0.0, abs(dist_center - 35.0));
	col = mix(col, axis_color.rgb, max(ring1, ring2) * 0.75);
	
	ALBEDO = col;
	ROUGHNESS = 0.9;
}

void light() {
	// Sombra Toon recortada no chão (Hard Cel-Shaded Shadow)
	float n_dot_l = max(0.0, dot(NORMAL, LIGHT));
	float shadow_step = step(0.35, n_dot_l * ATTENUATION);
	float toon_light = mix(0.28, 1.0, shadow_step);
	DIFFUSE_LIGHT += ALBEDO * toon_light * LIGHT_COLOR / PI;
}
