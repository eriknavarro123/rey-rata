shader_type canvas_item;
// Filtro de "concentración" del gato: la pantalla pierde el color y se oscurecen los bordes.
// Se dibuja sobre un ColorRect a pantalla completa. Funciona en el renderer Compatibility.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 col = mix(c, vec3(g), amount);
	float edge = smoothstep(0.35, 0.85, length(SCREEN_UV - vec2(0.5)) * 1.2);
	col *= 1.0 - edge * vignette * amount;
	COLOR = vec4(col, 1.0);
}
