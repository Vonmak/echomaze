// Neon glow post-process shader — attach to a CanvasLayer > ColorRect
// covering the full viewport with shader material.
shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform float glow_strength : hint_range(0.0, 2.0) = 0.6;
uniform float glow_radius   : hint_range(1.0, 8.0) = 3.0;
uniform vec3  glow_color    = vec3(0.0, 1.0, 0.87);

void fragment() {
	vec2 uv   = SCREEN_UV;
	vec4 base = texture(SCREEN_TEXTURE, uv);

	// Sample surrounding pixels for glow
	vec4 bloom = vec4(0.0);
	float total = 0.0;
	vec2 pixel  = SCREEN_PIXEL_SIZE * glow_radius;

	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			float w   = 1.0 / (1.0 + float(x * x + y * y));
			bloom    += texture(SCREEN_TEXTURE, uv + vec2(float(x), float(y)) * pixel) * w;
			total    += w;
		}
	}
	bloom /= total;

	// Only bright pixels contribute to glow
	float lum   = dot(bloom.rgb, vec3(0.299, 0.587, 0.114));
	vec3  color = base.rgb + glow_color * lum * glow_strength;

	// Slight vignette
	float dist = length(uv - 0.5) * 1.6;
	float vignette = 1.0 - smoothstep(0.5, 1.0, dist);

	COLOR = vec4(color * vignette, base.a);
}
