// Parked cars (city.gd, one MultiMesh per model and city quadrant). Per instance:
//   COLOR.rgb        the paint colour this car is repainted to (faded 70s paints)
//   COLOR.a          how much of it replaces the model's own paint (0 = as generated)
//   INSTANCE_CUSTOM  x = grime up the lower body, y = lights (0 off, >0.25 taillights, >0.75 head + tail),
//                    z = how wet the top surfaces read
// The ORM map's R channel is the paint mask (tools/build_vehicle_assets.gd): only body paint is
// recoloured; chrome, glass, tyres, rust and lenses keep their texture.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float paint_lum = 0.55; // the model's average paint brightness (the repaint keeps its shading)
uniform float half_length = 2.7; // bumper to centre (m): where the light glints sit
uniform float lamp_low = 0.5;
uniform float lamp_high = 1.0;
uniform float night = 1.0; // city.gd feeds it from the street lamps (glints only after dark)
uniform float wetness = 1.0;

varying vec4 tint;
varying vec4 custom;
varying vec3 lpos;
varying float up;

void vertex() {
	tint = COLOR;
	custom = INSTANCE_CUSTOM;
	lpos = VERTEX;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float paint = orm.r;
	float lum = dot(a, vec3(0.3, 0.59, 0.11));
	vec3 repaint = tint.rgb * clamp(lum / paint_lum, 0.0, 1.6);
	vec3 col = mix(a, repaint, paint * tint.a);
	// grime: road dirt climbing the sills and wheel arches
	float g = custom.x * (1.0 - smoothstep(0.25, 0.95, lpos.y));
	col = mix(col, col * vec3(0.5, 0.45, 0.38), g);
	float rough = orm.g;
	float metal = orm.b;
	// old lacquer still has some gloss; chrome is a mirror where it isn't pitted
	rough = mix(rough, min(rough, 0.45), paint * 0.7);
	rough = mix(rough, rough * 0.55, smoothstep(0.6, 0.9, metal));
	// rain on the hood, roof and trunk: darker and glossier, so the street lights streak across them
	float w = wetness * custom.z * smoothstep(0.35, 0.85, up);
	rough = mix(rough, rough * 0.3, w);
	col *= mix(1.0, 0.82, w);
	ALBEDO = col;
	ROUGHNESS = clamp(rough + g * 0.25, 0.04, 1.0);
	METALLIC = metal * (1.0 - g * 0.5);
	SPECULAR = 0.5 + w * 0.3;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	// headlight / taillight glints on a few cars, only after dark
	float band = smoothstep(lamp_low - 0.06, lamp_low, lpos.y) * (1.0 - smoothstep(lamp_high, lamp_high + 0.06, lpos.y));
	float side = smoothstep(0.35, 0.6, abs(lpos.x));
	float front = smoothstep(half_length - 0.3, half_length - 0.08, lpos.z) * step(0.75, custom.y);
	float rear = smoothstep(half_length - 0.3, half_length - 0.08, -lpos.z) * step(0.25, custom.y);
	float lens_w = smoothstep(0.45, 0.7, lum) * (1.0 - paint);
	float lens_r = smoothstep(0.08, 0.25, a.r - max(a.g, a.b));
	EMISSION = night * band * side * (front * lens_w * vec3(1.0, 0.82, 0.55) * 2.2 + rear * lens_r * vec3(1.0, 0.08, 0.03) * 3.0);
}
