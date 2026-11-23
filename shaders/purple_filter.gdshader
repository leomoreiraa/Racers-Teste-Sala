shader_type canvas_item;

// Filtro desativado para manter cores e iluminação 100% naturais e realistas (sem tint roxo/vaporwave).
void fragment() {
	COLOR = vec4(0.0, 0.0, 0.0, 0.0);
}
