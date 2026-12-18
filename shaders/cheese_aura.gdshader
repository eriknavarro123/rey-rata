shader_type spatial;
// Aura amarilla de los quesos: un haz de luz cónico (ancho en el suelo, se desvanece hacia arriba) que late suavemente.
// Es aditivo y no escribe profundidad: no tapa nada, pero los muros sí lo ocultan. Funciona en Compatibility.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 aura_color : source_color = vec4(1.0, 0.82, 0.12, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
// Altura de la malla del haz, para saber cuánto "subir" en el degradado.
uniform float beam_height = 2.0;
uniform float pulse_speed = 2.2;

varying float v_height;
varying float v_phase;

void vertex() {
	v_height = clamp((VERTEX.y + beam_height * 0.5) / beam_height, 0.0, 1.0);
	// Cada queso late con una fase distinta, calculada a partir de su posición en el mundo.
	v_phase = dot(NODE_POSITION_WORLD.xz, vec2(0.73, 1.31));
}

void fragment() {
	// Más brillo en el centro del haz que en los bordes (visto desde la cámara).
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = pow(facing, 1.4);
	float fade = pow(1.0 - v_height, 1.7);
	float pulse = 0.78 + 0.22 * sin(TIME * pulse_speed + v_phase);
	float strength = (0.12 + rim * 0.9) * fade * pulse * intensity;
	ALBEDO = aura_color.rgb;
	ALPHA = clamp(strength, 0.0, 1.0);
}
