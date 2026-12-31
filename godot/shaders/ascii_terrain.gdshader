// Ardenia drawn as a living character grid.
//
// `cells` holds one texel per map tile: R terrain kind, G per-tile variant,
// B overlay (growth, routes, fire, smoke), A 255 at home / 0 abroad. Each tile
// is covered by `sub` glyph cells per axis; every cell picks a character and an ink
// for its terrain, then animates continuously on TIME (scaled by `motion`), so the sea rolls, the
// grass leans with the wind and fires flicker at frame rate rather than at a
// sprite timer's tick. Glyph indices follow `AsciiGlyphs.ROWS`.
shader_type canvas_item;

uniform sampler2D cells : filter_nearest;
uniform sampler2D glyphs : filter_nearest;
uniform vec2 grid = vec2(168.0, 100.0);
uniform float glyph_count = 34.0;
// Glyph cells per tile on each axis: screen px per tile / glyph px. Below 1
// one glyph spans several tiles, which is what keeps characters legible.
uniform vec2 sub = vec2(1.0);
uniform float dusk = 0.0;
uniform bool domestic_relief = false;
uniform bool world_relief = false;
uniform sampler2D elevation : filter_linear;
// Home ground at sub-tile resolution across the grid proper (MapLines.home_mask),
// so foreign land dims along the traced frontier; `pad` tiles of the
// real surroundings lie outside it and keep the per-tile flag.
uniform sampler2D home_mask : filter_linear;
uniform bool has_mask = false;
uniform vec2 pad = vec2(0.0);
// Which real country owns each foreign sample (nations.png over the padded
// grid, index into world_countries.json + 1) and each country's colour, so
// the ground round Ardenia reads as Veldoria, Krasova, Merova and Ozmara.
uniform sampler2D nations : filter_nearest;
uniform bool has_nations = false;
uniform vec4 nation_tint[40];
// A second colour striped over a contested country on the world map (alpha 0 = none).
uniform vec4 nation_stripe[40];
const float STRIPE_PX = 10.0;
// The world map draws every country as home ground in its own colour
// (`world_tint`), with the hovered country lifted and the selected one edged.
uniform float world_tint = 0.0;
uniform int hovered = 0;
uniform int selected = 0;
// The player's own country, edged in gold on the world map (0 = none).
uniform int home_nation = 0;
uniform float lift = 0.12;
// Texels over which country edges are softened (0: off). Each pixel takes the
// country with most weight under a tent kernel this wide, and a frontier is
// drawn where two countries' shares meet, so edges follow a smooth curve
// instead of the baked texel steps.
uniform float frontier_soft = 0.0;
const float FRONTIER_BAND = 0.14;
// The home country's gold rim reaches this far into its own side of the frontier.
const float HOME_RIM = 0.4;

const float SP = 0.0, DOT = 1.0, COMMA = 2.0, COLON = 3.0, TICK = 4.0, QUOTE = 5.0;
const float TILDE = 6.0, WAVES = 7.0, DASH = 8.0, CARET = 9.0, TRI = 10.0, STAR = 11.0;
const float HASH = 12.0, PLUS = 14.0, EQ = 15.0, S1 = 16.0, S2 = 17.0, S3 = 18.0;
const float O = 20.0, CLUB = 22.0, PINE = 23.0, PIPE = 24.0, HOUSE = 25.0, TOWER = 26.0;
const float DOME = 27.0, SEMI = 28.0, BTICK = 29.0, TREE = 30.0, SLASH = 31.0, BSLASH = 32.0, HUMP = 33.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Continuous cartographic texture in map coordinates, stable while panning.
float land_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float ridge_field(vec2 p) {
	p += vec2(land_noise(p * 0.37), land_noise(p * 0.37 + 19.0)) * 2.5;
	return 1.0 - abs(2.0 * (land_noise(p) * 0.65 + land_noise(p * 2.1) * 0.35) - 1.0);
}

float ink_at(float g, vec2 f) {
	vec2 px = clamp(floor(f * vec2(6.0, 8.0)), vec2(0.0), vec2(5.0, 7.0));
	return texture(glyphs, (vec2(g * 6.0, 0.0) + px + 0.5) / vec2(glyph_count * 6.0, 8.0)).r;
}

// 2x2 supersample across the screen pixel: at small cells a glyph resolves to
// a soft texture instead of dropping strokes at random.
float coverage(float g, vec2 f, vec2 dx, vec2 dy) {
	return 0.25 * (ink_at(g, f + 0.25 * (dx + dy)) + ink_at(g, f + 0.25 * (dx - dy))
		+ ink_at(g, f - 0.25 * (dx - dy)) + ink_at(g, f - 0.25 * (dx + dy)));
}

// Pixel art first: land is drawn from `sprites`
// (MapSprites, four tones per pixel) in each terrain's own ramp; water is a
// flat colour with the glyph waves left on it as a light accent. `physical`
// drops the neighbours' tints so only the ground shows.
uniform bool pixel_look = false;
uniform bool physical = false;
// The political mode: home ground in `home_tint`, neighbours boldly in theirs.
uniform bool political = false;
uniform vec4 home_tint = vec4(0.0);
uniform sampler2D sprites : filter_nearest;
// 0 under the reduced-motion setting: the sea, fires and lamps hold still.
uniform float motion = 1.0;
uniform float sprite_count = 14.0;
const float PIXEL_STEP = 1.0;

// Night lights. `night_light` is one
// texel per tile of the grid proper, brighter where there are more and bigger
// buildings (AsciiTerrain.light_image); read at three mip levels, a town's
// glow is as wide and as warm as the place is big. `beams` are the harbour
// lights: xy the lamp in grid-proper UV, zw the way out to sea.
uniform sampler2D night_light : filter_linear_mipmap;
uniform bool has_light = false;
uniform vec4 beams[4];
uniform int beam_count = 0;

float town_light(vec2 inner) {
	if (!has_light) {
		return 0.0;
	}
	float near = textureLod(night_light, inner, 1.0).r;
	float mid = textureLod(night_light, inner, 2.5).r;
	float wide = textureLod(night_light, inner, 4.0).r;
	return clamp(near * 1.2 + mid * 3.5 + wide * 6.0, 0.0, 0.9);
}

// Each harbour light: a bright lamp and a beam turning over the sea (pointing
// straight out to sea under reduced motion), fading with distance.
float beam_light(vec2 inner, bool wet) {
	float total = 0.0;
	vec2 tiles = grid - 2.0 * pad;
	for (int i = 0; i < 4; i++) {
		if (i >= beam_count) {
			break;
		}
		vec4 b = beams[i];
		vec2 d = (inner - b.xy) * tiles;
		float r = length(d);
		float sweep = TIME * motion * 0.6 + float(i) * 2.1;
		vec2 towards = motion > 0.0 ? vec2(cos(sweep), sin(sweep)) : normalize(b.zw + vec2(0.0001));
		float cone = smoothstep(0.93, 0.995, dot(d / max(r, 0.0001), towards));
		float reach = 1.0 - smoothstep(1.5, 16.0, r);
		float lamp = 1.0 - smoothstep(0.2, 0.8, r);
		total += cone * reach * (wet ? 0.35 : 0.12) + lamp * 0.9;
	}
	return total;
}

float tone_at(float s, vec2 f) {
	vec2 px = clamp(floor(f * vec2(6.0, 8.0)), vec2(0.0), vec2(5.0, 7.0));
	return floor(texture(sprites, (vec2(s * 6.0, 0.0) + px + 0.5) / vec2(sprite_count * 6.0, 8.0)).r * 3.0 + 0.5);
}

vec3 ramp(float t, vec3 ground, vec3 dk, vec3 md, vec3 lt) {
	return t < 0.5 ? ground : (t < 1.5 ? dk : (t < 2.5 ? md : lt));
}

vec3 pixel_colour(int kind, int ov, float v, float h, float swell, float wind, float ink, vec2 f, inout float glow) {
	if (kind <= 2 || kind == 11) {
		vec3 water = kind == 0 ? vec3(0.07, 0.15, 0.31) : (kind == 1 ? vec3(0.10, 0.23, 0.43)
			: (kind == 2 ? vec3(0.19, 0.39, 0.56) : vec3(0.17, 0.36, 0.58)));
		water *= 0.94 + 0.06 * swell;
		return mix(water, min(water * 1.6 + 0.08, vec3(1.0)), ink * 0.5);
	}
	float s = 0.0;
	vec3 gr = vec3(0.30, 0.46, 0.20), dk = vec3(0.20, 0.34, 0.13), md = vec3(0.40, 0.58, 0.25), lt = vec3(0.55, 0.70, 0.32);
	if (kind == 3) { // sand
		s = 7.0; gr = vec3(0.72, 0.64, 0.44); dk = vec3(0.60, 0.52, 0.34); md = vec3(0.80, 0.72, 0.50); lt = vec3(0.90, 0.84, 0.62);
	} else if (kind == 4) { // grass
		s = h < 0.5 ? 0.0 : 1.0;
		gr *= 0.92 + 0.12 * v;
	} else if (kind == 5 || ov == 1) { // farm
		s = 6.0; gr = vec3(0.50, 0.44, 0.22); dk = vec3(0.40, 0.34, 0.16);
		md = mix(vec3(0.72, 0.62, 0.30), vec3(0.52, 0.62, 0.24), v); lt = md * 1.18;
		if (domestic_relief) {
			// Muted crop rows avoid turning the whole lowland into bright stripes.
			dk = mix(gr, dk, 0.35); md = mix(gr, md, 0.45); lt = mix(gr, lt, 0.35);
		}
	} else if (kind == 6 || ov == 2) { // fallow
		s = 7.0; gr = vec3(0.44, 0.34, 0.22); dk = vec3(0.32, 0.24, 0.15); md = vec3(0.52, 0.42, 0.28); lt = vec3(0.62, 0.52, 0.34);
	} else if (kind == 7) { // forest
		s = h < 0.55 ? 2.0 : 3.0; gr = vec3(0.18, 0.33, 0.13); dk = vec3(0.07, 0.18, 0.07);
		md = vec3(0.15, 0.35, 0.13) * (0.95 + 0.08 * wind); lt = vec3(0.30, 0.52, 0.21);
	} else if (kind == 8) { // hills
		s = h < 0.6 ? 4.0 : 1.0; gr = vec3(0.40, 0.44, 0.24); dk = vec3(0.30, 0.30, 0.18); md = vec3(0.52, 0.50, 0.30); lt = vec3(0.66, 0.62, 0.40);
	} else if (kind == 9) { // mountain
		s = 5.0; gr = vec3(0.38, 0.36, 0.32); dk = vec3(0.24, 0.22, 0.22); md = vec3(0.48, 0.45, 0.42); lt = vec3(0.68, 0.65, 0.60);
	} else if (kind == 10) { // snow
		s = 5.0; gr = vec3(0.60, 0.62, 0.67); dk = vec3(0.40, 0.42, 0.48); md = vec3(0.80, 0.82, 0.87); lt = vec3(0.97, 0.98, 1.0);
	}
	if (ov == 3 || ov == 4) { // houses; lit windows glow at dusk
		s = 8.0; dk = vec3(0.55, 0.24, 0.16); lt = vec3(0.86, 0.80, 0.66); md = vec3(0.20, 0.18, 0.16);
		if (ov == 4 || dusk > 0.3 + 0.4 * h) { // windows light one by one as dusk falls
			float flick = 0.75 + 0.25 * sin((TIME * motion) * (1.0 + h * 2.0) + h * 40.0);
			md = mix(md, vec3(1.0, 0.76, 0.34), step(0.35, h) * flick);
			glow = step(0.35, h) * flick * step(1.5, tone_at(s, f)) * (1.0 - step(2.5, tone_at(s, f)));
		}
	} else if (ov == 5) { // blocks
		s = 9.0; dk = vec3(0.30, 0.30, 0.33); lt = vec3(0.70, 0.70, 0.72); md = vec3(0.22, 0.24, 0.30);
		if (dusk > 0.3 + 0.4 * h) {
			md = vec3(1.0, 0.80, 0.40);
			glow = (0.6 + 0.4 * sin((TIME * motion) * 0.5 + h * 30.0)) * step(1.5, tone_at(s, f)) * (1.0 - step(2.5, tone_at(s, f)));
		}
	} else if (ov == 6) { // the capital
		s = 10.0; lt = vec3(1.0, 0.80, 0.36) * (0.85 + 0.15 * sin((TIME * motion) * 1.6)); md = vec3(0.50, 0.32, 0.10); dk = vec3(0.36, 0.22, 0.08);
		glow = 0.8;
	} else if (ov == 7) { // barricades
		s = 11.0; lt = vec3(0.92, 0.84, 0.70); md = vec3(0.90, 0.30, 0.22); dk = vec3(0.30, 0.10, 0.08);
	} else if (ov == 23) { // scaffolding round a building going up
		s = 14.0; lt = vec3(0.84, 0.70, 0.46); md = vec3(0.56, 0.43, 0.27); dk = vec3(0.32, 0.24, 0.16);
	} else if (ov == 24) { // rubble where a building came down
		s = 15.0; lt = vec3(0.80, 0.76, 0.70); md = vec3(0.50, 0.46, 0.42); dk = vec3(0.16, 0.14, 0.13);
	} else if (ov == 25 || ov == 26) { // a programme's factory: brick, dark outline, windows lit at dusk
		s = 16.0; dk = vec3(0.14, 0.09, 0.08); md = vec3(0.72, 0.30, 0.20); lt = vec3(0.98, 0.80, 0.42);
		if (ov == 25 && dusk > 0.3 + 0.4 * h) {
			lt = vec3(1.0, 0.86, 0.46);
			glow = step(2.5, tone_at(s, f));
		}
		if (ov == 26) { md = mix(md, vec3(0.42), 0.6); lt = vec3(0.30, 0.30, 0.32); }
	} else if (ov == 27) { // office hall: pale stone columns under a slate roof
		s = 17.0; lt = vec3(0.94, 0.92, 0.84); md = vec3(0.30, 0.38, 0.58); dk = vec3(0.12, 0.12, 0.16);
	} else if (ov == 28) { // customs booth and its red-and-white barrier
		s = 18.0; lt = vec3(0.96, 0.94, 0.88); md = vec3(0.90, 0.20, 0.16); dk = vec3(0.14, 0.13, 0.13);
	} else if (ov == 29) { // barracks: olive hut under a red flag
		s = 19.0; lt = vec3(0.62, 0.66, 0.38); md = vec3(0.86, 0.18, 0.14); dk = vec3(0.12, 0.14, 0.08);
	} else if (ov == 30) { // public works: yellow crane over a new block, windows lit at dusk
		s = 20.0; md = vec3(0.98, 0.76, 0.16); lt = vec3(0.90, 0.88, 0.84); dk = vec3(0.14, 0.14, 0.17);
		if (dusk > 0.3 + 0.4 * h) {
			lt = vec3(1.0, 0.84, 0.44);
			glow = step(2.5, tone_at(s, f));
		}
	} else if (ov >= 31 && ov <= 40) { // the other ten programmes, each its own building (sprites 21..30)
		s = float(ov - 10); dk = vec3(0.13, 0.12, 0.12);
		if (ov == 31) { lt = vec3(0.96, 0.95, 0.92); md = vec3(0.86, 0.16, 0.14); } // clinic: white, red cross
		else if (ov == 32) { lt = vec3(0.90, 0.80, 0.58); md = vec3(0.92, 0.70, 0.22); } // school: cream walls, brass bell
		else if (ov == 33) { lt = vec3(0.70, 0.62, 0.40); md = vec3(0.94, 0.42, 0.14); } // survey: bare earth, orange pole
		else if (ov == 34) { lt = vec3(0.92, 0.90, 0.82); md = vec3(0.36, 0.56, 0.52); } // university: stone, green-copper dome band
		else if (ov == 35) { lt = vec3(0.66, 0.62, 0.56); md = vec3(0.24, 0.42, 0.66); } // port: concrete quay, harbour water
		else if (ov == 36) { lt = vec3(0.82, 0.70, 0.50); md = vec3(0.50, 0.32, 0.22); } // rail depot: timber, rust
		else if (ov == 37) { lt = vec3(0.86, 0.88, 0.92); md = vec3(0.98, 0.86, 0.30); } // pylon: steel, lamp
		else if (ov == 38) { lt = vec3(0.62, 0.58, 0.46); md = vec3(0.98, 0.80, 0.30); } // watchtower: cleared strip, lamp
		else if (ov == 39) { lt = vec3(0.82, 0.84, 0.88); md = vec3(0.20, 0.32, 0.70); } // police academy: pale hall, blue
		else { lt = vec3(0.84, 0.82, 0.78); md = vec3(0.30, 0.36, 0.48); } // housing: new blocks, dark windows
		if (dusk > 0.3 + 0.4 * h && (ov == 32 || ov == 34 || ov == 39 || ov == 40)) {
			glow = step(2.5, tone_at(s, f));
		}
	} else if (ov == 20) { // fire
		float n = hash(vec2(h * 91.0, floor((TIME * motion) * 9.0)));
		s = 12.0; lt = vec3(1.0, 0.86, 0.32); md = mix(vec3(0.95, 0.42, 0.10), lt, n * 0.4); dk = vec3(0.70, 0.14, 0.06);
		gr = vec3(0.24, 0.08, 0.04);
		glow = 1.0;
	} else if (ov == 21 || ov == 22) { // smoke
		s = 13.0; md = vec3(0.42, 0.40, 0.40); lt = vec3(0.58, 0.56, 0.55); dk = vec3(0.28, 0.27, 0.27);
		gr = mix(gr, vec3(0.20), 0.4);
	}
	return ramp(tone_at(s, f), gr, dk, md, lt);
}

bool wet(vec4 d) {
	int k = int(d.r * 255.0 + 0.5);
	return k <= 2 || k == 11;
}

// Smoother coasts and ground: at each sprite pixel the
// water line is the half-way contour of the four nearest tiles, roughened a
// little, and the ground takes the nearest tile on its own side of it. So
// coasts and woods curve at sprite-pixel steps instead of whole tiles.
// Buildings and fires stay on their own tile.
vec4 smooth_cell(vec2 tp, vec2 sub_cells, vec4 own, vec2 own_tile) {
	vec2 res = sub_cells * vec2(6.0, 8.0) / PIXEL_STEP;
	vec2 q = (floor(tp * res) + 0.5) / res;
	vec2 base = floor(q - 0.5);
	vec2 fr = q - 0.5 - base;
	vec4 c00 = texture(cells, (base + 0.5) / grid);
	vec4 c10 = texture(cells, (base + vec2(1.5, 0.5)) / grid);
	vec4 c01 = texture(cells, (base + vec2(0.5, 1.5)) / grid);
	vec4 c11 = texture(cells, (base + 1.5) / grid);
	float w00 = (1.0 - fr.x) * (1.0 - fr.y), w10 = fr.x * (1.0 - fr.y), w01 = (1.0 - fr.x) * fr.y, w11 = fr.x * fr.y;
	float water = (wet(c00) ? w00 : 0.0) + (wet(c10) ? w10 : 0.0) + (wet(c01) ? w01 : 0.0) + (wet(c11) ? w11 : 0.0);
	vec2 px = floor(tp * res);
	water += (hash(px * 0.37) - 0.5) * 0.18;
	bool is_wet = water > 0.5;
	float jit = 0.22;
	float b = -1.0;
	vec4 pick = own;
	vec2 pick_tile = own_tile;
	if (wet(c00) == is_wet && w00 + jit * hash(px + 1.0) > b) { b = w00 + jit * hash(px + 1.0); pick = c00; pick_tile = base; }
	if (wet(c10) == is_wet && w10 + jit * hash(px + 2.0) > b) { b = w10 + jit * hash(px + 2.0); pick = c10; pick_tile = base + vec2(1.0, 0.0); }
	if (wet(c01) == is_wet && w01 + jit * hash(px + 3.0) > b) { b = w01 + jit * hash(px + 3.0); pick = c01; pick_tile = base + vec2(0.0, 1.0); }
	if (wet(c11) == is_wet && w11 + jit * hash(px + 4.0) > b) { b = w11 + jit * hash(px + 4.0); pick = c11; pick_tile = base + 1.0; }
	int own_ov = int(own.b * 255.0 + 0.5);
	if (own_ov >= 3 && own_ov != 21 && own_ov != 22) {
		return own; // a building keeps its whole tile
	}
	if (pick_tile != own_tile && int(pick.b * 255.0 + 0.5) >= 3) {
		pick.b = 0.0;
	}
	return pick;
}

// A country's political colour over ground of luminance `l`: the colour at near
// full strength, with only enough of the relief left to read the land.
vec3 flag(vec3 tint, float l) {
	return tint * (0.72 + 0.45 * l);
}

// A country's colour on the world map: the same hue at full strength, with a
// wider range of light and shade, so ridges and lowlands read through a strong
// fill instead of a paler one (visual polish item 8).
vec3 world_flag(vec3 tint, float l) {
	return tint * (0.55 + 0.85 * l);
}

// The country with most samples in a 5x5 grid `frontier_soft` texels wide
// round `uv`, its share (0.5..1), and the runner-up. The grid is turned by
// atan(1/5) so no two samples cross a texel edge at once, which keeps the
// share changing in small steps and the frontier line unbroken.
void soft_nation(vec2 uv, out int best, out float best_share, out int second) {
	vec2 step_uv = 0.5 * frontier_soft / vec2(textureSize(nations, 0));
	int ids[25];
	float w[25];
	float total = 0.0;
	for (int y = 0; y < 5; y++) {
		for (int x = 0; x < 5; x++) {
			int k = y * 5 + x;
			vec2 o = vec2(float(x - 2), float(y - 2));
			o = vec2(5.0 * o.x - o.y, o.x + 5.0 * o.y) / 5.0990195;
			ids[k] = int(texture(nations, uv + o * step_uv).r * 255.0 + 0.5);
			w[k] = 1.0;
			total += w[k];
		}
	}
	int cands[9] = int[](ids[12], ids[2], ids[10], ids[14], ids[22], ids[0], ids[4], ids[20], ids[24]);
	best = ids[12];
	best_share = 0.0;
	second = 0;
	float second_share = 0.0;
	for (int c = 0; c < 9; c++) {
		int id = cands[c];
		if (id == best && best_share > 0.0 || id == second && second_share > 0.0) {
			continue;
		}
		float s = 0.0;
		for (int k = 0; k < 25; k++) {
			s += ids[k] == id ? w[k] : 0.0;
		}
		s /= total;
		if (s > best_share) {
			second = best; second_share = best_share;
			best = id; best_share = s;
		} else if (s > second_share) {
			second = id; second_share = s;
		}
	}
}

void fragment() {
	vec2 gp = UV * grid * sub;
	vec2 cell = floor(gp);
	vec2 f = fract(gp);
	vec2 dx = dFdx(gp);
	vec2 dy = dFdy(gp);
	vec2 tile = floor((cell + 0.5) / sub);
	vec4 d = texture(cells, (tile + 0.5) / grid);
	// Zoomed out, one character covers several tiles and samples only one;
	// a lone building (programme sites, barricades, rubble) on another tile
	// of the block would vanish, so it wins the block.
	if (sub.x < 0.999) {
		vec2 first = floor(cell / sub);
		vec2 last = floor((cell + 1.0) / sub - 0.001);
		for (int j = 0; j < 3; j++) {
			for (int i = 0; i < 3; i++) {
				vec2 at = first + vec2(float(i), float(j));
				// Each tile belongs to the one character over its centre.
				if (at.x > last.x || at.y > last.y || floor((at + 0.5) * sub) != cell) { continue; }
				vec4 e = texture(cells, (at + 0.5) / grid);
				int eo = int(e.b * 255.0 + 0.5);
				if ((eo >= 25 && eo <= 40) || eo == 7 || eo == 24) { d = e; tile = at; }
			}
		}
	}
	if (pixel_look) {
		d = smooth_cell(UV * grid, sub, d, tile);
	}
	int kind = int(d.r * 255.0 + 0.5);
	int ov = int(d.b * 255.0 + 0.5);
	float v = d.g;
	bool home = d.a > 0.5;
	float h = hash(cell);
	float t = (TIME * motion);

	float g = SP;
	vec3 bg = vec3(0.04);
	vec3 fg = vec3(0.5);
	float glow = 0.0; // ink that ignores dusk (lit windows, fire)

	// A slow travelling band of wind and swell, shared by everything so the
	// whole country moves together.
	float swell = sin(t * 1.1 + cell.x * 0.33 + cell.y * 0.85 + h * 1.4);
	float wind = sin(t * 0.7 + cell.x * 0.21 - cell.y * 0.12);

	if (kind == 0) { // deep sea
		bg = vec3(0.035, 0.08, 0.16);
		fg = vec3(0.12, 0.25, 0.45) * (0.8 + 0.3 * swell);
		g = swell > 0.75 ? TILDE : (h > 0.93 ? DOT : SP);
	} else if (kind == 1) { // sea
		bg = vec3(0.05, 0.12, 0.24);
		fg = vec3(0.18, 0.36, 0.60) * (0.75 + 0.35 * swell);
		g = swell > 0.6 ? WAVES : (swell > 0.1 ? TILDE : (h > 0.8 ? DASH : SP));
	} else if (kind == 2) { // shallows
		bg = vec3(0.08, 0.20, 0.32);
		fg = vec3(0.35, 0.58, 0.76) * (0.8 + 0.25 * swell);
		g = swell > 0.35 ? TILDE : (h > 0.5 ? DASH : DOT);
	} else if (kind == 3) { // sand
		bg = vec3(0.24, 0.21, 0.14);
		fg = vec3(0.78, 0.70, 0.48);
		g = h < 0.45 ? DOT : (h < 0.7 ? COLON : SP);
	} else if (kind == 4) { // grass
		bg = vec3(0.09, 0.15, 0.07) * (0.9 + 0.2 * v);
		fg = vec3(0.36, 0.55, 0.22) * (0.85 + 0.2 * wind);
		g = h < 0.3 ? COMMA : (h < 0.55 ? (wind > 0.0 ? TICK : BTICK) : (h < 0.75 ? QUOTE : DOT));
	} else if (kind == 5) { // farm
		bg = vec3(0.20, 0.18, 0.08);
		fg = mix(vec3(0.66, 0.58, 0.28), vec3(0.50, 0.58, 0.22), v) * (0.9 + 0.1 * wind);
		g = mod(cell.y, 2.0) < 1.0 ? EQ : DASH;
	} else if (kind == 6) { // fallow
		bg = vec3(0.16, 0.12, 0.07);
		fg = vec3(0.48, 0.38, 0.24);
		g = h < 0.4 ? DOT : (h < 0.7 ? COMMA : SP);
	} else if (kind == 7) { // forest
		bg = vec3(0.04, 0.10, 0.04);
		fg = vec3(0.24, 0.48, 0.20) * (0.8 + 0.25 * h + 0.12 * wind);
		g = h < 0.45 ? PINE : (h < 0.8 ? CLUB : TREE);
	} else if (kind == 8) { // hills
		bg = vec3(0.14, 0.14, 0.08);
		fg = vec3(0.55, 0.52, 0.32) * (0.85 + 0.25 * h);
		g = h < 0.55 ? HUMP : (h < 0.8 ? CARET : DOT);
	} else if (kind == 9) { // mountain
		bg = vec3(0.13, 0.12, 0.11);
		fg = vec3(0.60, 0.56, 0.52) * (0.7 + 0.45 * h);
		g = h < 0.6 ? TRI : CARET;
	} else if (kind == 10) { // snow
		bg = vec3(0.36, 0.38, 0.42);
		fg = vec3(0.93, 0.95, 0.98);
		g = h < 0.5 ? TRI : (h < 0.8 ? CARET : DOT);
	} else { // river: flows faster than the sea, along the cell diagonal
		float flow = sin(t * 2.4 - cell.x * 0.7 - cell.y * 0.7 + h);
		bg = vec3(0.06, 0.16, 0.28);
		fg = vec3(0.36, 0.62, 0.86) * (0.8 + 0.3 * flow);
		g = flow > 0.0 ? WAVES : TILDE;
	}

	// Overlays: what the country has built on the land, and what is burning.
	if (ov == 1) {
		bg = vec3(0.20, 0.18, 0.08);
		fg = vec3(0.70, 0.62, 0.30) * (0.9 + 0.1 * wind);
		g = mod(cell.y, 2.0) < 1.0 ? EQ : DASH;
	} else if (ov == 2) {
		bg = vec3(0.16, 0.12, 0.07);
		fg = vec3(0.50, 0.40, 0.25);
		g = h < 0.5 ? DOT : COMMA;
	} else if (ov == 3 || ov == 4) { // houses; lit ones carry a window glow
		bg = vec3(0.14, 0.11, 0.08);
		fg = vec3(0.86, 0.80, 0.66);
		g = h < 0.8 ? HOUSE : O;
		if (ov == 4 || dusk > 0.3 + 0.4 * h) { // windows light one by one as dusk falls
			float flick = 0.75 + 0.25 * sin(t * (1.0 + h * 2.0) + h * 40.0);
			glow = step(0.35, h) * flick;
			fg = mix(fg, vec3(1.0, 0.74, 0.32), glow);
		}
	} else if (ov == 5) { // blocks
		bg = vec3(0.12, 0.12, 0.13);
		fg = vec3(0.72, 0.72, 0.74);
		if (dusk > 0.3 + 0.4 * h) {
			glow = 0.6 + 0.4 * sin(t * 0.5 + h * 30.0);
			fg = mix(fg, vec3(1.0, 0.80, 0.40), glow * 0.8);
		}
		g = TOWER;
	} else if (ov == 6) { // the capital pulses gently
		bg = vec3(0.18, 0.12, 0.04);
		glow = 0.7 + 0.3 * sin(t * 1.6);
		fg = vec3(1.0, 0.72, 0.28) * glow;
		g = DOME;
	} else if (ov == 7) { // barricades
		bg = vec3(0.16, 0.05, 0.04);
		fg = vec3(0.90, 0.30, 0.22);
		g = HASH;
	} else if (ov == 23) { // scaffolding
		bg = vec3(0.14, 0.11, 0.08);
		fg = vec3(0.84, 0.70, 0.46);
		g = HASH;
	} else if (ov == 24) { // rubble
		bg = vec3(0.12, 0.11, 0.10);
		fg = vec3(0.55, 0.51, 0.46);
		g = h < 0.5 ? COMMA : DOT;
	} else if (ov >= 25 && ov <= 40) { // programme buildings
		bg = vec3(0.14, 0.12, 0.10);
		fg = ov == 28 ? vec3(0.86, 0.30, 0.24) : (ov == 29 ? vec3(0.58, 0.60, 0.42) : (ov == 30 ? vec3(0.98, 0.76, 0.16) : vec3(0.80, 0.70, 0.60)));
		g = ov <= 26 ? HASH : TOWER;
	} else if (ov >= 8 && ov <= 19) { // roads, paved highways, rail
		int lane = (ov - 8) % 4;
		int sort = (ov - 8) / 4;
		g = lane == 0 ? DASH : (lane == 1 ? PIPE : (lane == 2 ? BSLASH : SLASH));
		if (sort == 1 && lane == 0) { g = EQ; }
		if (sort == 2) { g = lane == 0 ? PLUS : g; }
		fg = sort == 2 ? vec3(0.62, 0.56, 0.50) : vec3(0.72, 0.66, 0.54);
		// Traffic: a light runs along every road.
		float run = fract(t * 0.35 + (cell.x + cell.y) * 0.08 + v);
		fg = mix(fg, vec3(1.0, 0.86, 0.55), smoothstep(0.92, 1.0, run) * 0.8);
	} else if (ov == 20) { // fire
		float n = hash(cell + floor(t * 9.0));
		g = n < 0.4 ? STAR : (n < 0.7 ? PLUS : (n < 0.85 ? S2 : DOT));
		bg = vec3(0.22, 0.05, 0.02) * (0.7 + 0.5 * n);
		fg = mix(vec3(0.95, 0.25, 0.08), vec3(1.0, 0.85, 0.30), n);
		glow = 1.0;
	} else if (ov == 21 || ov == 22) { // smoke rising off the fires
		float rise = fract(t * 0.25 + h - cell.y * 0.12);
		g = rise < 0.35 ? S2 : (rise < 0.7 ? S1 : (ov == 22 ? DOT : S1));
		fg = vec3(0.45, 0.43, 0.42) * (ov == 22 ? 0.8 : 1.0);
		bg = mix(bg, vec3(0.10, 0.10, 0.10), 0.6);
	}

	float ink = coverage(g, f, dx, dy);
	vec3 c = mix(bg * 1.25, min(fg * 1.35, vec3(1.0)), ink);
	if (pixel_look) {
		c = pixel_colour(kind, ov, v, h, swell, wind, ink, f, glow);
	}
	if (world_relief && kind > 2 && kind != 11 && ov == 0) {
		vec2 p = UV * grid;
		float broad = land_noise(p * 0.055);
		float detail = land_noise(p * 0.8);
		float mountain_mass = 0.0;
		for (int ry = -1; ry <= 1; ry++) {
			for (int rx = -1; rx <= 1; rx++) {
				float near_kind = texture(cells, UV + vec2(float(rx), float(ry)) * 2.0 / grid).r * 255.0;
				mountain_mass += (near_kind > 8.5 && near_kind < 10.5) ? 1.0 / 9.0 : 0.0;
			}
		}
		// Forest is a continuous canopy at this distance, not individual trees.
		if (kind == 7) {
			c = mix(vec3(0.10, 0.23, 0.13), vec3(0.25, 0.40, 0.20), broad);
			c *= 0.87 + detail * 0.24;
		} else if (kind == 9 || kind == 10) {
			vec2 r = p * 0.16;
			float crest = ridge_field(r);
			float slope = ridge_field(r + vec2(0.16, -0.12)) - ridge_field(r - vec2(0.16, -0.12));
			float snow = smoothstep(0.83, 0.99, crest) * (kind == 10 ? 0.85 : 0.35);
			c = mix(vec3(0.39, 0.41, 0.36), vec3(0.86, 0.87, 0.81), snow);
			c *= clamp(0.83 + slope * 2.3, 0.45, 1.30);
		} else if (kind == 4 || kind == 8) {
			c = mix(vec3(0.31, 0.43, 0.22), vec3(0.48, 0.53, 0.29), broad);
			c *= 0.95 + detail * 0.10;
		} else if (kind == 3) {
			c = mix(vec3(0.61, 0.54, 0.35), vec3(0.77, 0.70, 0.47), broad);
		}
		if ((kind == 4 || kind == 8) && mountain_mass > 0.1) {
			vec2 r = p * 0.16;
			float slope = ridge_field(r + vec2(0.16, -0.12)) - ridge_field(r - vec2(0.16, -0.12));
			vec3 upland = vec3(0.38, 0.41, 0.31) * clamp(0.9 + slope * 1.4, 0.65, 1.20);
			c = mix(c, upland, smoothstep(0.1, 0.55, mountain_mass));
		}
	}
	if (domestic_relief && kind > 2 && kind != 11) {
		vec2 uv_land = (UV * grid - pad) / (grid - 2.0 * pad);
		vec2 texel = vec2(0.004, 0.006);
		float west = texture(elevation, uv_land - vec2(texel.x, 0.0)).r;
		float east = texture(elevation, uv_land + vec2(texel.x, 0.0)).r;
		float north = texture(elevation, uv_land - vec2(0.0, texel.y)).r;
		float south = texture(elevation, uv_land + vec2(0.0, texel.y)).r;
		float shade = clamp(0.96 + (west - east + north - south) / 340.0, 0.52, 1.30);
		// Heights stop at the grid: past it the shading eases to flat within
		// four tiles, or the last row of heights would smear outwards.
		vec2 past = max(max(-uv_land, uv_land - 1.0), 0.0) * (grid - 2.0 * pad);
		shade = mix(shade, 0.96, min(max(past.x, past.y) / 4.0, 1.0));
		if ((kind == 9 || kind == 10) && ov == 0) {
			// Continuous ridges, with snow only on the highest faces. Keep a
			// little sprite texture, but let the elevation define the mountains.
			float altitude = texture(elevation, uv_land).r;
			float snow = smoothstep(1510.0, 1740.0, altitude + (north - south) * 0.35);
			vec3 rock = mix(vec3(0.40, 0.43, 0.40), vec3(0.86, 0.88, 0.85), snow);
			float grain = hash(floor(uv_land * vec2(672.0, 400.0)));
			c = mix(rock * (0.9 + 0.16 * grain), c, 0.18);
		}
		c *= shade;
	}

	vec2 inner = (UV * grid - pad) / (grid - 2.0 * pad);
	bool on_grid = all(greaterThanEqual(inner, vec2(0.0))) && all(lessThan(inner, vec2(1.0)));
	bool wet = kind <= 2 || kind == 11;
	// Night falls by degrees: the countryside darkens with `dusk`, the ground
	// round a town stays lamplit (warmer and wider the bigger the place), lit
	// windows keep their ink and the harbour lights sweep the sea.
	float lamplit = on_grid ? town_light(inner) * (wet ? 0.6 : 1.0) : 0.0;
	vec3 dark = mix(c * vec3(0.30, 0.34, 0.50), c * vec3(1.05, 0.82, 0.52) + vec3(0.10, 0.06, 0.01), lamplit);
	c = mix(c, mix(dark, c, glow * (pixel_look ? 1.0 : ink)), dusk);
	c += vec3(1.0, 0.92, 0.70) * beam_light(inner, wet) * dusk;
	float at_home = home ? 1.0 : 0.0;
	if (has_mask && on_grid) {
		at_home = smoothstep(0.3, 0.7, texture(home_mask, inner).r);
	}
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 abroad = pixel_look ? mix(c, vec3(l), 0.35) * 0.72 : mix(c, vec3(l), 0.65) * 0.42;
	if (physical) {
		abroad = c * 0.86;
	}
	bool water = kind <= 2 || kind == 11;
	if (has_nations && !water) {
		vec2 nt = 1.0 / vec2(textureSize(nations, 0));
		int n = int(texture(nations, UV).r * 255.0 + 0.5);
		int n2 = 0;
		float n_share = 1.0;
		if (frontier_soft > 0.0) {
			int raw = n;
			soft_nation(UV, n, n_share, n2);
			n = n == 0 ? raw : n; // the coast keeps its land's country
		}
		vec3 tint = nation_tint[n].rgb;
		if (nation_stripe[n].a > 0.0 && mod(floor((FRAGCOORD.x + FRAGCOORD.y) / STRIPE_PX), 2.0) > 0.5) {
			tint = nation_stripe[n].rgb;
		}
		float tinted = physical ? 0.0 : 1.0;
		abroad = political ? mix(c, flag(tint, l), domestic_relief ? 0.38 : 0.85) : mix(abroad, tint * (0.25 + 0.8 * l), 0.3 * tinted);
		c = mix(c, world_flag(tint, l), world_tint * nation_tint[n].a * tinted);
		if (n > 0 && n == hovered) {
			c = mix(c, vec3(1.0), lift);
		}
		// Frontier between two countries: a dashed line of their own.
		int e = int(texture(nations, UV + vec2(nt.x, 0.0)).r * 255.0 + 0.5);
		int s = int(texture(nations, UV + vec2(0.0, nt.y)).r * 255.0 + 0.5);
		bool dash = fract((gp.x + gp.y) * 0.25) < 0.6;
		if (pixel_look && frontier_soft <= 0.0) {
			// A solid line one sprite pixel wide, read on the sprite-pixel
			// grid so it steps like the art around it, not like the data.
			vec2 res = grid * sub * vec2(6.0, 8.0);
			vec2 q = (floor(UV * res) + 0.5) / res;
			n = int(texture(nations, q).r * 255.0 + 0.5);
			e = int(texture(nations, q + vec2(1.0 / res.x, 0.0)).r * 255.0 + 0.5);
			s = int(texture(nations, q + vec2(0.0, 1.0 / res.y)).r * 255.0 + 0.5);
			dash = true;
		}
		vec3 gold = vec3(0.78, 0.64, 0.34) * mix(1.0, 0.55, dusk);
		bool edge = n > 0 && ((e > 0 && e != n) || (s > 0 && s != n)) && dash;
		if (frontier_soft > 0.0) {
			edge = n > 0 && n2 > 0 && n2 != n && n_share < 0.5 + FRONTIER_BAND;
		}
		if (edge) {
			abroad = gold;
			c = mix(c, gold, step(0.001, world_tint));
		}
		// The player's own country keeps a bright gold edge on the world map
		// (visual polish item 8); the selection's white edge draws over it.
		if (home_nation > 0 && n == home_nation) {
			bool rim = frontier_soft > 0.0 ? n_share < 0.5 + HOME_RIM : (e != n || s != n);
			if (rim) {
				c = vec3(1.0, 0.82, 0.30) * mix(1.0, 0.75, dusk);
			}
		}
		if (selected > 0 && n == selected) {
			if (frontier_soft > 0.0) {
				if (n_share < 0.5 + FRONTIER_BAND) {
					c = vec3(1.0);
				}
			} else {
				int w = int(texture(nations, UV - vec2(nt.x, 0.0)).r * 255.0 + 0.5);
				int up = int(texture(nations, UV - vec2(0.0, nt.y)).r * 255.0 + 0.5);
				if (e != n || s != n || w != n || up != n) {
					c = vec3(1.0);
				}
			}
		}
	}
	if (political && !water) {
		c = mix(c, flag(home_tint.rgb, l), domestic_relief ? 0.24 : 0.65);
	}
	c = mix(abroad, c, at_home);
	COLOR = vec4(c, 1.0);
}
