shader_type canvas_item;

uniform vec4 bg_color : source_color = vec4(0.04, 0.05, 0.07, 1.0);
uniform vec4 line_color : source_color = vec4(0.0, 0.9, 1.0, 0.18);
uniform vec4 road_color : source_color = vec4(0.02, 0.025, 0.035, 1.0);
uniform vec4 grid_accent : source_color = vec4(0.83, 1.0, 0.0, 0.25);
uniform float speed : hint_range(0.0, 5.0) = 1.2;
uniform float line_density : hint_range(5.0, 50.0) = 24.0;

void fragment() {
    vec2 uv = UV;
    
    // Gradient dark background
    vec4 final_color = mix(bg_color * 1.4, bg_color * 0.7, uv.y);
    
    // Perspective road / tunnel floor in bottom half
    float horizon = 0.38;
    if (uv.y > horizon) {
        float depth = (uv.y - horizon) / (1.0 - horizon);
        depth = clamp(depth, 0.001, 1.0);
        
        // Perspective mapping
        float inv_d = 1.0 / depth;
        float x_center = uv.x - 0.5;
        float persp_x = x_center * inv_d;
        
        // Moving lines along Z (time)
        float z_move = fract(inv_d * 0.8 - TIME * speed);
        
        // Longitudinal perspective lines (road lanes)
        float lane = abs(fract(persp_x * 4.0) - 0.5) * 2.0;
        float lane_mask = smoothstep(0.85, 0.98, lane);
        
        // Lateral stripes
        float lateral = smoothstep(0.8, 0.95, z_move);
        
        // Road surface tint
        final_color = mix(final_color, road_color, 0.85);
        
        // Grid glow
        vec4 glow = mix(line_color, grid_accent, clamp(abs(persp_x) * 0.4, 0.0, 1.0));
        final_color += glow * (lane_mask * 0.75 + lateral * 0.4) * depth;
        
        // Center hazard lines (double yellow / neon line)
        float center_dist = abs(persp_x);
        if (center_dist < 0.15) {
            float dash = step(0.4, fract(inv_d * 1.5 - TIME * speed * 1.8));
            final_color += grid_accent * dash * 0.6 * depth;
        }
    }
    
    // Carbon fiber / scan diagonal texture overlay
    vec2 pixel_coord = uv * vec2(1920.0, 1080.0);
    float diagonal = mod(pixel_coord.x - pixel_coord.y, 6.0);
    if (diagonal < 1.2) {
        final_color.rgb *= 0.92;
    }
    
    // Vignette
    vec2 v_uv = uv * (1.0 - uv.yx);
    float vig = v_uv.x * v_uv.y * 15.0;
    vig = clamp(pow(vig, 0.35), 0.0, 1.0);
    final_color.rgb *= vig;
    
    COLOR = final_color;
}
