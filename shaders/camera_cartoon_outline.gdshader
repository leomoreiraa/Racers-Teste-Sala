shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest;

uniform bool enabled = true;
uniform float color_steps : hint_range(2.0, 12.0) = 6.0;
uniform float toon_strength : hint_range(0.0, 1.0) = 0.72;
uniform float saturation_boost : hint_range(0.8, 1.6) = 1.18;

uniform vec4 outline_color : source_color = vec4(0.04, 0.045, 0.07, 1.0);
uniform float outline_thickness : hint_range(0.5, 3.0) = 1.15;
uniform float depth_threshold : hint_range(0.05, 3.0) = 0.55;
uniform float normal_threshold : hint_range(0.1, 2.0) = 0.65;
uniform float outline_max_distance : hint_range(40.0, 350.0) = 180.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

vec3 get_view_pos(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_texture, uv).r;
	vec4 upos = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return upos.xyz / max(upos.w, 0.00001);
}

vec3 get_view_normal(vec2 uv) {
	return normalize(texture(normal_roughness_texture, uv).rgb * 2.0 - 1.0);
}

void fragment() {
	vec3 col = texture(screen_texture, SCREEN_UV).rgb;
	if (!enabled) {
		ALBEDO = col;
		ALPHA = 1.0;
	} else {
		vec2 px = (1.0 / VIEWPORT_SIZE) * outline_thickness;
		vec3 vpos_c = get_view_pos(SCREEN_UV, INV_PROJECTION_MATRIX);
		float d_c = -vpos_c.z;
		bool is_sky = d_c > 360.0 || d_c <= 0.01;
		
		// 1. Cel-Shading / Quantização Cartoon (preservando matiz e dando pop nas cores)
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		if (!is_sky && lum > 0.001) {
			float stepped_lum = floor(lum * color_steps + 0.5) / color_steps;
			float smooth_step_lum = mix(lum, stepped_lum, toon_strength);
			vec3 toon_col = col * (smooth_step_lum / lum);
			float new_lum = dot(toon_col, vec3(0.299, 0.587, 0.114));
			col = mix(vec3(new_lum), toon_col, saturation_boost);
		}
		
		// 2. Outlines Limpos (Laplaciano de Profundidade + Proteção de Ângulo Rasante)
		//    Elimina 100% o bug do asfalto/chão ficar preto à frente do carro!
		float edge = 0.0;
		if (!is_sky && d_c < outline_max_distance) {
			vec3 view_dir = normalize(-vpos_c);
			vec3 n_c = get_view_normal(SCREEN_UV);
			float ndotv = clamp(abs(dot(n_c, view_dir)), 0.0, 1.0);
			
			// Profundidade nos 4 vizinhos
			float d_l = -get_view_pos(SCREEN_UV + vec2(-px.x, 0.0), INV_PROJECTION_MATRIX).z;
			float d_r = -get_view_pos(SCREEN_UV + vec2( px.x, 0.0), INV_PROJECTION_MATRIX).z;
			float d_u = -get_view_pos(SCREEN_UV + vec2(0.0, -px.y), INV_PROJECTION_MATRIX).z;
			float d_d = -get_view_pos(SCREEN_UV + vec2(0.0,  px.y), INV_PROJECTION_MATRIX).z;
			
			// 2ª derivada (Laplaciano): em planos retos como o asfalto é ~0, mesmo em ângulo rasante!
			// Só dispara em bordas reais de silhueta (carro, árvores, guardrails, pilares).
			float lap_h = abs(d_l + d_r - 2.0 * d_c);
			float lap_v = abs(d_u + d_d - 2.0 * d_c);
			float grazing_boost = mix(5.5, 1.0, smoothstep(0.08, 0.55, ndotv));
			float dist_scale = max(d_c * 0.045, 0.14) * grazing_boost;
			float depth_diff = (lap_h + lap_v) / dist_scale;
			float depth_edge = smoothstep(depth_threshold, depth_threshold * 2.0, depth_diff);
			
			// Normais: ignora superfícies rasantes/chão com normal map (evita ruído preto no asfalto!)
			float norm_edge = 0.0;
			if (ndotv > 0.28) {
				vec3 n_l = get_view_normal(SCREEN_UV + vec2(-px.x, 0.0));
				vec3 n_r = get_view_normal(SCREEN_UV + vec2( px.x, 0.0));
				vec3 n_u = get_view_normal(SCREEN_UV + vec2(0.0, -px.y));
				vec3 n_d = get_view_normal(SCREEN_UV + vec2(0.0,  px.y));
				float norm_diff = length(n_c - n_l) + length(n_c - n_r) + length(n_c - n_u) + length(n_c - n_d);
				float norm_mask = smoothstep(0.28, 0.62, ndotv);
				norm_edge = smoothstep(normal_threshold, normal_threshold * 1.8, norm_diff) * norm_mask;
			}
			
			float dist_fade = 1.0 - smoothstep(outline_max_distance * 0.45, outline_max_distance, d_c);
			edge = clamp(max(depth_edge, norm_edge * 0.8) * dist_fade, 0.0, 1.0);
		}
		
		ALBEDO = mix(col, outline_color.rgb, edge * outline_color.a);
		ALPHA = 1.0;
	}
}
