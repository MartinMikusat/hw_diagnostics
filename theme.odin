package hw_diagnostics

import hw_interface "hw_interface:."

DEFAULT_FONT_SIZE :: 14
FONT_SIZE_MIN :: 12
FONT_SIZE_MAX :: 24
ROW_HEIGHT_RATIO :: f32(22.0/14.0)
CHROME_HEIGHT :: f32(28)
CONTROL_INSET_CELLS :: f32(1)
CONTROL_CELLS :: f32(3)

COLOR_BACKGROUND     :: hw_interface.Color{0.043, 0.043, 0.051, 1.0}
COLOR_TEXT           :: hw_interface.Color{0.855, 0.855, 0.871, 1.0}
COLOR_DIM            :: hw_interface.Color{0.510, 0.510, 0.541, 1.0}
COLOR_SELECTED       :: hw_interface.Color{1.0, 1.0, 1.0, 1.0}
COLOR_SELECTED_ROW   :: hw_interface.Color{0.102, 0.125, 0.180, 1.0}
COLOR_MODAL_BACKDROP :: hw_interface.Color{0.0, 0.0, 0.0, 0.35}
COLOR_RED            :: hw_interface.Color{1.0, 0.230, 0.230, 1.0}

row_height_for :: proc(font_size, ratio: f32) -> f32 {
	return font_size*ratio
}

// diagnostics_theme is the dark theme behind the mono list: Quiet keeps label
// sizes exact, so the Settings font size is the size that is drawn.
diagnostics_theme :: proc() -> hw_interface.Theme {
	theme := hw_interface.dark_theme()
	theme.style = .Quiet
	return theme
}
