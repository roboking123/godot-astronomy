shader_type sky;
render_mode use_half_res_pass;

#include "noise.gdshaderinc"
#include "starfield.gdshaderinc"

uniform float star_brightness = 1.0;
uniform float milky_way_brightness = 0.10;

void sky() {
	if (AT_HALF_RES_PASS) {
		COLOR = milky_way(EYEDIR);
		ALPHA = 1.0;
	} else {
		float pixel_angle = length(fwidth(EYEDIR)) * 0.7;
		COLOR = stars(EYEDIR, pixel_angle) * star_brightness + HALF_RES_COLOR.rgb * milky_way_brightness;
	}
}
