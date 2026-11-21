shader_type canvas_item;
// Обводка сильного скелета + белая вспышка при уроне (тот же параметр percent,
// что у flash_component.gdshader, поэтому FlashComponent работает и с этим материалом)

uniform float percent : hint_range(0.0, 1.0) = 0.0;
uniform vec4 outline_color : source_color = vec4(0.92, 0.12, 0.12, 1.0);
uniform float outline_width = 1.0;   // толщина обводки в пикселях спрайта

void fragment() {
	vec4 c = COLOR;
	if (c.a < 0.1) {
		// Пустой пиксель рядом с непрозрачным — это край силуэта
		vec2 px = TEXTURE_PIXEL_SIZE * outline_width;
		float a = texture(TEXTURE, UV + vec2(px.x, 0.0)).a
			+ texture(TEXTURE, UV - vec2(px.x, 0.0)).a
			+ texture(TEXTURE, UV + vec2(0.0, px.y)).a
			+ texture(TEXTURE, UV - vec2(0.0, px.y)).a;
		if (a > 0.1) {
			c = vec4(outline_color.rgb, outline_color.a * COLOR.a + outline_color.a * (1.0 - COLOR.a));
		}
	}
	COLOR = vec4(mix(c.rgb, vec3(1.0), percent), c.a);
}
