shader_type canvas_item;

uniform bool enabled = true;
uniform float scanline_count : hint_range(100.0, 1000.0) = 360.0;
uniform float scanline_intensity : hint_range(0.0, 1.0) = 0.15;
uniform float vignette_intensity : hint_range(0.0, 1.0) = 0.4;

void fragment() {
    if (!enabled) {
        COLOR = vec4(0.0);
    } else {
        vec2 uv = UV;
        
        // Scanlines (dark horizontal bars)
        float s = sin(uv.y * scanline_count * 3.14159265);
        float scanline = 0.5 * (s + 1.0) * scanline_intensity;
        
        // Corner vignette shadow
        vec2 v_uv = uv * (1.0 - uv.yx);
        float vig = clamp(pow(v_uv.x * v_uv.y * 16.0, vignette_intensity), 0.0, 1.0);
        float vig_dark = (1.0 - vig) * 0.45;
        
        float total_alpha = clamp(scanline + vig_dark, 0.0, 0.75);
        COLOR = vec4(0.0, 0.0, 0.0, total_alpha);
    }
}
