shader_type canvas_item;

uniform float percent: hint_range(0.0, 1.0, 0.1);

void fragment() {
	// COLOR уже содержит цвет текстуры, умноженный на modulate узла
	vec4 sprite_color = COLOR;
	COLOR = vec4(mix(sprite_color.rgb, vec3(1.0), percent), sprite_color.a);
}
