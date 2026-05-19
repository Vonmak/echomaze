// Applied to a Sprite2D / ColorRect briefly when a wall shifts.
// Drives a glitch-dissolve that fades out over `duration` seconds.
shader_type canvas_item;

uniform float progress  : hint_range(0.0, 1.0) = 0.0;   // 0 = solid, 1 = gone
uniform vec3  shift_color = vec3(0.0, 1.0, 0.88);

// Simple hash for per-pixel noise
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 base  = texture(TEXTURE, UV);
	float noise = hash(UV * 20.0 + vec2(progress * 3.0));

	// Dissolve outward
	if (noise < progress) {
		discard;
	}

	// Glitch scan-line tint near the dissolve front
	float edge  = abs(noise - progress);
	float glow  = smoothstep(0.1, 0.0, edge);
	vec3  color = mix(base.rgb, shift_color, glow * 0.9);

	COLOR = vec4(color, base.a * (1.0 - progress * 0.3));
}
