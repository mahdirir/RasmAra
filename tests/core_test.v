import rasmara.core

fn test_color_defaults() {
	c := core.Color{}
	assert c.r == 0 && c.g == 0 && c.b == 0 && c.a == 255
}

fn test_color_white() {
	assert core.white.r == 255 && core.white.g == 255 && core.white.b == 255 && core.white.a == 255
}

fn test_rect_default() {
	r := core.Rect{}
	assert r.x == 0 && r.y == 0 && r.w == 0 && r.h == 0
}
