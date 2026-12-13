// Grades the night-painted city into day, over the finished frame (it reads
// the screen, so lamps and overlays are graded together). The scene is
// authored at night; by day it must read as strong, clear daylight: a clear
// saturated blue sky, walls lifted to their own distinct colours (saturation
// boosted, never a grey veil), dark glass where lamplight was, and shadows
// kept dark (the lift is a gain, not an offset, so blacks stay black).
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float daylight = 0.0;
uniform sampler2D sky_mask : filter_nearest;   // per scene column: sky bottom / height
uniform float horizon_v = 0.5;   // scene-relative y of the horizon
uniform float water_v = 2.0;   // scene-relative y where water begins
uniform vec4 scene_rect = vec4(0.0, 0.0, 1.0, 1.0);   // the scene inside this rect, in UV
// A town in revolt (RegionScene.gloom): smoke hazes its sky and dims its day.
uniform float gloom = 0.0;
const vec3 SMOKE = vec3(0.47, 0.42, 0.38);

vec3 saturate_by(vec3 c, float k) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return clamp(mix(vec3(l), c, k), 0.0, 1.0);
}

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	// Gain with a gentle curve: midtones open up, darks stay dark.
	vec3 day = saturate_by(pow(clamp(c * 1.9, 0.0, 1.0), vec3(0.92)), 1.45);
	vec2 sp = (UV - scene_rect.xy) / scene_rect.zw;
	float bottom = texture(sky_mask, vec2(sp.x, 0.5)).r;
	float sky = step(sp.y, bottom - 0.004);
	// Clear day sky: deep blue at the top, lighter but still blue at the horizon.
	vec3 sky_col = mix(vec3(0.20, 0.45, 0.82), vec3(0.52, 0.72, 0.92), clamp(sp.y / horizon_v, 0.0, 1.0));
	// Cloud and moon keep a little shape; stars vanish into the blue.
	float shape = smoothstep(0.12, 0.35, l);
	sky_col = mix(sky_col, SMOKE * (0.85 + 0.25 * clamp(sp.y / horizon_v, 0.0, 1.0)), gloom);
	day = mix(day, mix(sky_col, vec3(0.93, 0.95, 0.98), shape * 0.6), sky);
	if (sp.y > water_v) {
		day = mix(day, vec3(0.10, 0.33, 0.55) + (c - vec3(0.03, 0.06, 0.10)) * 1.3, 0.85);
	}
	// Lamplit panes become dark daytime glass reflecting a little sky.
	float glow = step(0.55, l) * step(c.b + 0.25, c.r) * (1.0 - sky);
	day = mix(day, vec3(0.09, 0.13, 0.20), glow * 0.85);
	// The haze greys and dims everything under it too.
	day = mix(day, vec3(dot(day, vec3(0.299, 0.587, 0.114))) * 0.8 + SMOKE * 0.08, gloom * 0.55);
	COLOR = vec4(mix(c, day, daylight), 1.0);
}
