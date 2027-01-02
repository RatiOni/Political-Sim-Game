// Turns whatever is drawn beneath into a picture made of characters.
//
// The source underneath is an ordinary smooth picture. This pass reads it
// back and, for every cell of the shared picture grid (`cell_px`, the same
// 7x15 physical-pixel cell the painted glyph pictures use), samples its four
// quarters. Where the quarters differ (an edge: a roofline, a window, a
// figure against a wall) the cell prints the quadrant block that splits it
// (AsciiRamp: ▘▝▀▖▌▞▛▗▚▐▜▄▙▟█) in the two colours either side, so shapes stay
// crisp. Where the cell is flat, it keeps its colour as a fill with sparse
// light grain (. : -), the same language as the natively painted scenes
// (RegionGlyphs): colour fills, block characters on edges, a little grain. Colours are the
// scene's own, pulled a little toward its palette so each scene keeps one
// restrained print (colour and detail are preferred).
//
// Water (below `water_from` in local UV) prints streaks in flat cells.
// `flash` burns every cell to cream and fades back; the ring lights the
// cells it passes through.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform sampler2D ramp : filter_nearest;
uniform float ramp_count = 31.0;
uniform vec2 cell_px = vec2(7.0, 15.0);
// Physical pixel where the cell grid starts (AsciiConvert.grid_origin): the
// control's snapped origin, as painted glyph views use, not the screen's.
uniform vec2 grid_origin = vec2(0.0);
uniform vec3 ground = vec3(0.043, 0.055, 0.035);   // #0b0e09
uniform vec3 palette[16];
uniform int palette_size = 12;
uniform float gain = 1.25;
uniform float water_from = 2.0;
uniform float flash = 0.0;
uniform float painterly = 0.6;   // kept for callers; the fill is always the scene's colour
uniform vec2 size_px = vec2(800.0, 300.0);
uniform vec2 ring_at = vec2(0.5, 0.5);
uniform float ring_radius = -1.0;
uniform float ring_width = 18.0;
// How different two quarters must be (in luma) for the cell to split.
uniform float edge = 0.1;
// 0 freezes the water's sparkle (reduced motion); the picture beneath moves
// only as its own painter allows.
uniform float motion = 1.0;
// Masked: the picture keeps every pixel of its own colour and detail; each
// cell prints one character, chosen by the cell's tone (. : - = + * #), whose
// ink is that pixel's colour brightened over the same colour dimmed. At a
// glance it reads as the picture, up close as characters.
uniform bool masked = false;
// Accent (with masked; pixel art, with a light glyph
// accent): the picture is left untouched except in the sky (and the smoke
// drifting through it) and the water, where a light character is laid over it.
// sky_mask holds, per scene column, the sky's bottom as a share of the height;
// scene_rect is the scene inside this rect, in UV.
uniform bool accent = false;
uniform sampler2D sky_mask : filter_nearest, hint_default_black;
uniform vec4 scene_rect = vec4(0.0, 0.0, 1.0, 1.0);
// Further accent places, as rects in local UV (x, y, w, h): a room's window
// onto the sky, a chimney's smoke.
uniform vec4 accent_rects[16];
uniform int accent_count = 0;
// Physical pixels per picture pixel. A smooth source (a room, the menu) is
// sampled in blocks this big, so it reads as pixel art; 1 leaves it as drawn.
uniform float pixel = 1.0;
// Night in a room (DeskView.dusk and light): the picture sinks toward the dark
// by `night`, and each lamp gives back the colours near it. Light falls on
// whole picture pixels, in a few steps with a dithered edge, never as a blur.
uniform float night = 0.0;
uniform vec2 full_from = vec2(0.0);      // this control on screen, in physical pixels
uniform vec2 full_size = vec2(1.0);
uniform int light_count = 0;
uniform vec4 lights[48];                 // centre and radii, in local UV
uniform vec4 light_tones[48];            // colour, already times its strength

const vec3 CREAM = vec3(0.93, 0.90, 0.80);
const float QUAD = 15.0;

vec3 source(vec2 px, vec2 texel) {
	return texture(screen, px * texel).rgb;
}

// Ink coverage of character g at position f (0..1) inside its cell.
float ink(float g, vec2 f) {
	vec2 p = clamp(floor(f * cell_px), vec2(0.0), cell_px - 1.0);
	return texture(ramp, (vec2(g * cell_px.x, 0.0) + p + 0.5) / vec2(ramp_count * cell_px.x, cell_px.y)).r;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// Nearest palette colour by hue first, brightness second.
vec3 nearest(vec3 c) {
	float want = luma(c);
	vec3 cn = c * (0.45 / max(want, 0.004));
	vec3 best = palette[0];
	float bd = 1e9;
	for (int i = 0; i < 16; i++) {
		if (i >= palette_size) { break; }
		vec3 p = palette[i];
		float lp = luma(p);
		vec3 d = p * (0.45 / max(lp, 0.004)) - cn;
		float dd = dot(d, d) + 0.6 * (lp - want) * (lp - want);
		if (dd < bd) { bd = dd; best = p; }
	}
	return best;
}

// The scene's colour, lifted for legibility and pulled toward its palette.
vec3 print_tone(vec3 c) {
	vec3 lifted = min(c * gain, vec3(1.0));
	vec3 hue = nearest(lifted) * (luma(lifted) / max(luma(nearest(lifted)), 0.02));
	return mix(lifted, min(hue, vec3(1.0)), 0.3);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Average of a quarter cell: two taps along its height.
vec3 quarter(vec2 o, vec2 q, vec2 tx) {
	vec2 a = o + cell_px * (q * 0.5 + vec2(0.25, 0.125));
	vec2 b = o + cell_px * (q * 0.5 + vec2(0.25, 0.375));
	return 0.5 * (source(a, tx) + source(b, tx));
}

// Ordered 4x4 threshold, 0..1.
float bayer(vec2 p) {
	vec2 i = mod(p, 2.0);
	vec2 j = mod(floor(p * 0.5), 2.0);
	float low = abs(i.x - i.y) * 2.0 + i.y;
	float high = abs(j.x - j.y) * 2.0 + j.y;
	return (low * 4.0 + high + 0.5) / 16.0;
}

const vec3 DARK = vec3(0.20, 0.23, 0.40);
const float LIGHT_STEPS = 10.0;

// The picture pixel `c` at `uv` as the lamps leave it.
vec3 lamplit(vec3 c, vec2 uv, vec2 index) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < light_count; i++) {
		vec2 d = (uv - lights[i].xy) / lights[i].zw;
		float a = max(1.0 - dot(d, d), 0.0);
		sum += light_tones[i].rgb * a * a;
	}
	float most = max(sum.r, max(sum.g, sum.b));
	if (most > 0.0) {
		float held = min(most, 1.0);
		sum *= floor(held * LIGHT_STEPS + bayer(index)) / LIGHT_STEPS / most;
	}
	return mix(c, min(c * (DARK + sum), vec3(1.0)), night);
}

void fragment() {
	vec2 gp = (FRAGCOORD.xy - grid_origin) / cell_px;
	vec2 cell = floor(gp);
	vec2 f = fract(gp);
	vec2 o = grid_origin + cell * cell_px;
	vec2 tx = SCREEN_PIXEL_SIZE;
	vec3 q0 = quarter(o, vec2(0.0, 0.0), tx);
	vec3 q1 = quarter(o, vec2(1.0, 0.0), tx);
	vec3 q2 = quarter(o, vec2(0.0, 1.0), tx);
	vec3 q3 = quarter(o, vec2(1.0, 1.0), tx);
	vec3 avg = 0.25 * (q0 + q1 + q2 + q3);
	vec4 l = vec4(luma(q0), luma(q1), luma(q2), luma(q3));
	float mean = 0.25 * (l.x + l.y + l.z + l.w);
	float spread = max(max(l.x, l.y), max(l.z, l.w)) - min(min(l.x, l.y), min(l.z, l.w));

	// Light events: the ring brightens the cells it crosses, the flash every cell.
	vec2 here = UV * size_px;
	float lit = flash;
	if (ring_radius > 0.0) {
		float d = abs(distance(here, ring_at * size_px) - ring_radius);
		lit = max(lit, clamp(1.0 - d / ring_width, 0.0, 1.0) * 0.85);
	}

	vec3 col;
	if (masked) {
		// On a screen pixel, never between two: the middle of an even block is the corner
		// of four, which blended them and smeared every edge.
		vec2 block = floor((FRAGCOORD.xy - grid_origin) / pixel) * pixel + floor(pixel * 0.5) + 0.5 + grid_origin;
		vec3 px = texture(screen, block * tx).rgb;
		float lum = luma(avg) * gain;
		float g;
		if (UV.y > water_from) {
			g = lum < 0.04 ? 1.0 : (lum < 0.2 ? 11.0 : (lum < 0.45 ? 12.0 : 13.0));
			if (hash(cell + vec2(floor(TIME * 1.5 * motion), 0.0)) > 0.985) { g = 14.0; }
		} else {
			// sqrt: night tones are low, and still want strokes heavier than a dot.
			g = min(1.0 + floor(sqrt(lum) * 6.0), 6.0);
			// A flat field (a day sky) would print one glyph down a whole row
			// and read as ruled lines; a neighbouring tone breaks the rows up.
			if (g > 1.0 && hash(cell * 1.7 + 3.1) > 0.55) { g -= 1.0; }
		}
		float k = ink(g, f);
		vec2 sp = (UV - scene_rect.xy) / scene_rect.zw;
		bool sky = sp.y < texture(sky_mask, vec2(sp.x, 0.5)).r - 0.004;
		for (int i = 0; i < accent_count; i++) {
			vec4 a = accent_rects[i];
			sky = sky || (UV.x >= a.x && UV.y >= a.y && UV.x < a.x + a.z && UV.y < a.y + a.w);
		}
		// A lamp's own yellow shines, and the sky or a screen in a window; its frame does not.
		bool shines = px.r - px.b > 0.35 && px.g > px.r * 0.7 && px.r > (sky ? 0.6 : 0.97);
		if (night > 0.0 && !shines && (!sky || px.r > px.b)) {
			px = lamplit(px, (block - full_from) / full_size, floor((block - grid_origin) / pixel));
		}
		if (accent && !sky && UV.y <= water_from) {
			col = px;
		} else if (accent) {
			// A light stroke: a touch brighter on dark ground, a touch darker
			// on light ground, so the picture stays the picture.
			// The turn from one to the other is gradual: at a hard step the darkest
			// row of a day sky stood out as a bright dotted line.
			vec3 up = min(px * 1.6 + 0.05, vec3(1.0));
			col = mix(px, mix(up, px * 0.82, smoothstep(0.12, 0.42, lum)), k * 0.55);
		} else {
			// Dim cells: the ground sinks under the picture and the ink rises over
			// it (brightened without passing white, so it keeps the pixel's hue).
			// Bright cells keep their own colour as ground and print in its shade,
			// so a day sky stays as light as the picture.
			vec3 lifted = px * 1.75 + 0.06;
			vec3 ink_col = lifted / max(1.0, max(lifted.r, max(lifted.g, lifted.b)));
			col = lum > 0.5 ? mix(px * 1.05, px * 0.55, k) : mix(px * 0.62, ink_col, k);
		}
	} else if (spread > edge && lit < 0.5) {
		// An edge: split the cell into its bright and dark quarters.
		vec4 on = step(vec4(mean), l);
		float mask = on.x + 2.0 * on.y + 4.0 * on.z + 8.0 * on.w;
		float n_on = max(dot(on, vec4(1.0)), 1.0);
		float n_off = max(4.0 - dot(on, vec4(1.0)), 1.0);
		vec3 fg = (q0 * on.x + q1 * on.y + q2 * on.z + q3 * on.w) / n_on;
		vec3 bg = (q0 * (1.0 - on.x) + q1 * (1.0 - on.y) + q2 * (1.0 - on.z) + q3 * (1.0 - on.w)) / n_off;
		float k = ink(QUAD + mask, f);
		col = mix(print_tone(bg), print_tone(fg), k);
	} else {
		// Flat: the cell's colour as a fill, a light character for texture.
		float lum = luma(avg) * gain;
		float g;
		if (UV.y > water_from) {
			g = lum < 0.05 ? 0.0 : (lum < 0.2 ? 11.0 : (lum < 0.45 ? 12.0 : 13.0));
			if (hash(cell + vec2(floor(TIME * 1.5 * motion), 0.0)) > 0.985 && lum > 0.05) { g = 14.0; }
		} else {
			// Sparse grain, as the painted scenes have: a light character in
			// some cells only, denser where the picture is brighter.
			float h = hash(cell);
			g = (lum < 0.03 || h > 0.18 + 0.3 * clamp(lum, 0.0, 1.0)) ? 0.0 : (h < 0.12 ? 1.0 : (h < 0.3 ? 2.0 : 3.0));
		}
		// The fill is the scene's own colour, the grain a step brighter.
		vec3 base = print_tone(avg);
		float k = ink(g, f);
		col = mix(mix(ground, base, 0.85), min(base * 1.5 + 0.06, vec3(1.0)), k);
	}
	// The flash: in characters on a printed picture; a plain wash of light on
	// pixel art with an accent.
	col = mix(col, accent ? CREAM : CREAM * (0.75 + 0.25 * ink(10.0 - floor(lit * 6.0), f)), lit);
	COLOR = vec4(col, 1.0);
}
