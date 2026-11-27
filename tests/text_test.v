import rasmara.text

fn test_text_measure_no_font() {
	tr := text.TextRenderer{}
	w, h := tr.measure('hello')
	assert w == 0 && h == 0
}

fn test_text_load_font() {
	font_path := 'C:/Users/MR/Projects/harfara/testdata/fonts/CascadiaCode-Variable.ttf'
	tr := text.new_text_renderer(font_path, 16) or {
		// font not available in CI; skip
		return
	}
	w, h := tr.measure('hello')
	assert w > 0
	assert h > 0
	_ = tr.shape_paragraph('hello world', 100)
}
