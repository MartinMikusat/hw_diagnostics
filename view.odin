package hw_diagnostics

import "core:fmt"
import diag "diagnostics:."
import hw_interface "hw_interface:."

SETTINGS_LABEL :: "[Settings]"
COLLECT_LABEL :: "[Collect report]"
MINUS_LABEL :: "[-]"
PLUS_LABEL :: "[+]"
SETTINGS_TITLE :: "Settings"
SETTINGS_HINT :: "the report is written to your Desktop · esc closes"

View_Metrics :: struct {
	width:        f32,
	height:       f32,
	char_advance: f32,
	row_height:   f32,
}

Settings_Hot :: enum {
	None,
	Minus,
	Plus,
}

Hot_State :: struct {
	control:         int,
	settings_button: bool,
	settings_hot:    Settings_Hot,
	collect:         bool,
	row:             int,
}

View_State :: struct {
	settings:      Settings,
	settings_open: bool,
	hot:           Hot_State,
	apps:          []diag.App_Info,
	selected:      int,
	message:       string,
	message_error: bool,
}

Settings_Layout :: struct {
	panel: hw_interface.Rect,
	minus: hw_interface.Rect,
	plus:  hw_interface.Rect,
}

// The semaphore strip sits flush with the top-right corner, three cells each.
view_control_rect :: proc(index: int, metrics: View_Metrics) -> hw_interface.Rect {
	height := min(metrics.row_height, CHROME_HEIGHT)
	cell := CONTROL_CELLS*metrics.char_advance
	x := metrics.width-(CONTROL_INSET_CELLS+f32(3-index)*CONTROL_CELLS)*metrics.char_advance
	return {x, (CHROME_HEIGHT-height)/2, cell, height}
}

view_control_at :: proc(point: hw_interface.Point, metrics: View_Metrics) -> int {
	if point.y >= CHROME_HEIGHT {return -1}
	for index in 0 ..< 3 {
		rect := view_control_rect(index, metrics)
		if point.x >= rect.x && point.x < rect.x+rect.w && point.y >= rect.y && point.y < rect.y+rect.h {return index}
	}
	return -1
}

view_settings_rect :: proc(metrics: View_Metrics) -> hw_interface.Rect {
	height := min(metrics.row_height, CHROME_HEIGHT)
	width := f32(len(SETTINGS_LABEL))*metrics.char_advance
	strip := (CONTROL_INSET_CELLS+3*CONTROL_CELLS)*metrics.char_advance
	x := metrics.width-strip-metrics.char_advance-width
	return {x, (CHROME_HEIGHT-height)/2, width, height}
}

view_settings_at :: proc(point: hw_interface.Point, metrics: View_Metrics) -> bool {
	if point.y >= CHROME_HEIGHT {return false}
	rect := view_settings_rect(metrics)
	return point.x >= rect.x && point.x < rect.x+rect.w && point.y >= rect.y && point.y < rect.y+rect.h
}

view_list_top :: proc() -> f32 {
	return CHROME_HEIGHT+CHROME_HEIGHT/2
}

view_row_rect :: proc(index: int, metrics: View_Metrics) -> hw_interface.Rect {
	return {0, view_list_top()+f32(index)*metrics.row_height, metrics.width, metrics.row_height}
}

view_row_at :: proc(point: hw_interface.Point, metrics: View_Metrics, count: int) -> int {
	index := int((point.y-view_list_top())/metrics.row_height)
	if point.y < view_list_top() || index < 0 || index >= count {return -1}
	return index
}

view_collect_rect :: proc(metrics: View_Metrics) -> hw_interface.Rect {
	width := f32(len(COLLECT_LABEL))*metrics.char_advance
	return {metrics.width-2*metrics.char_advance-width, metrics.height-2*metrics.row_height, width, metrics.row_height}
}

view_collect_at :: proc(point: hw_interface.Point, metrics: View_Metrics) -> bool {
	rect := view_collect_rect(metrics)
	return point.x >= rect.x && point.x < rect.x+rect.w && point.y >= rect.y && point.y < rect.y+rect.h
}

view_settings_layout :: proc(metrics: View_Metrics, row_height: f32) -> Settings_Layout {
	ch := metrics.char_advance
	row := row_height
	pad := 2*ch
	width := min(f32(44)*ch, max(metrics.width-4*ch, 0))
	height := 5*row+2*pad
	panel := hw_interface.Rect{(metrics.width-width)/2, (metrics.height-height)/2, width, height}
	right := panel.x+panel.w-pad
	button := 3*ch
	return {
		panel = panel,
		plus = {right-button, panel.y+2*pad+row, button, row},
		minus = {right-2*button-ch, panel.y+2*pad+row, button, row},
	}
}

view_rect_contains :: proc(rect: hw_interface.Rect, point: hw_interface.Point) -> bool {
	return point.x >= rect.x && point.x < rect.x+rect.w && point.y >= rect.y && point.y < rect.y+rect.h
}

view_settings_hot :: proc(layout: Settings_Layout, point: hw_interface.Point) -> (Settings_Hot, bool) {
	if view_rect_contains(layout.minus, point) {return .Minus, true}
	if view_rect_contains(layout.plus, point) {return .Plus, true}
	if view_rect_contains(layout.panel, point) {return .None, true}
	return .None, false
}

view_label :: proc(scene: ^hw_interface.Scene, rect: hw_interface.Rect, value: string, size: f32, color: hw_interface.Color) {
	hw_interface.label(scene, rect, value, size, color, .Mono)
}

view_draw_chrome :: proc(scene: ^hw_interface.Scene, metrics: View_Metrics, state: View_State, font_size: f32) {
	settings := view_settings_rect(metrics)
	if state.hot.settings_button {hw_interface.rounded_rect(scene, settings, COLOR_TEXT)}
	view_label(scene, settings, SETTINGS_LABEL, font_size, state.hot.settings_button ? COLOR_BACKGROUND : COLOR_TEXT)

	labels := [3]string{"_", "+", "x"}
	for index in 0 ..< 3 {
		rect := view_control_rect(index, metrics)
		inverted := index == state.hot.control
		if inverted {hw_interface.rounded_rect(scene, rect, COLOR_TEXT)}
		color := inverted ? COLOR_BACKGROUND : COLOR_TEXT
		cell := rect.w/3
		view_label(scene, {rect.x, rect.y, cell, rect.h}, "[", font_size, color)
		view_label(scene, {rect.x+cell, rect.y, cell, rect.h}, labels[index], font_size, color)
		view_label(scene, {rect.x+2*cell, rect.y, cell, rect.h}, "]", font_size, color)
	}

	title := "hw_diagnostics " + APP_VERSION
	title_x := CONTROL_INSET_CELLS*metrics.char_advance
	view_label(scene, {title_x, 0, max(1, metrics.width-title_x), CHROME_HEIGHT}, title, font_size, COLOR_DIM)
}

view_draw_rows :: proc(scene: ^hw_interface.Scene, metrics: View_Metrics, state: View_State, font_size: f32) {
	for app, index in state.apps {
		rect := view_row_rect(index, metrics)
		if rect.y > metrics.height-metrics.row_height*2 {break}
		selected := index == state.selected
		if selected || index == state.hot.row {
			hw_interface.rounded_rect(scene, rect, COLOR_SELECTED_ROW)
		}
		name := app.display
		label := app.version
		status := app.has_journal ? "logs" : "no logs"
		if len(name) == 0 {name = app.name}
		name_w := max(1, metrics.width-metrics.char_advance)
		view_label(scene, {metrics.char_advance, rect.y, name_w, rect.h}, name, font_size, selected ? COLOR_SELECTED : COLOR_TEXT)
		status_x := metrics.width-metrics.char_advance-f32(len(status))*metrics.char_advance
		view_label(scene, {status_x, rect.y, max(1, metrics.width-status_x), rect.h}, status, font_size, app.has_journal ? COLOR_DIM : COLOR_RED)
		version_x := status_x-2*metrics.char_advance-f32(len(label))*metrics.char_advance
		view_label(scene, {version_x, rect.y, max(1, metrics.width-version_x), rect.h}, label, font_size, COLOR_DIM)
	}
	if len(state.apps) == 0 {
		view_label(scene, {metrics.char_advance, view_list_top(), max(1, metrics.width-metrics.char_advance), metrics.row_height}, "no hw applications found in /Applications", font_size, COLOR_DIM)
	}
}

view_draw_bar :: proc(scene: ^hw_interface.Scene, metrics: View_Metrics, state: View_State, font_size: f32) {
	collect := view_collect_rect(metrics)
	if state.hot.collect {hw_interface.rounded_rect(scene, collect, COLOR_TEXT)}
	view_label(scene, collect, COLLECT_LABEL, font_size, state.hot.collect ? COLOR_BACKGROUND : COLOR_TEXT)
	if len(state.message) > 0 {
		view_label(scene, {metrics.char_advance, metrics.height-metrics.row_height, max(1, metrics.width-metrics.char_advance), metrics.row_height}, state.message, font_size, state.message_error ? COLOR_RED : COLOR_DIM)
	}
}

view_draw_settings :: proc(scene: ^hw_interface.Scene, metrics: View_Metrics, state: View_State, font_size: f32) {
	if !state.settings_open {return}
	layout := view_settings_layout(metrics, metrics.row_height)
	hw_interface.rounded_rect(scene, {0, 0, metrics.width, metrics.height}, COLOR_MODAL_BACKDROP)
	hw_interface.rounded_rect(scene, layout.panel, COLOR_BACKGROUND)
	pad := 2*metrics.char_advance
	text_w := max(1, layout.panel.w-2*pad)
	view_label(scene, {layout.panel.x+pad, layout.panel.y+pad, text_w, metrics.row_height}, SETTINGS_TITLE, font_size, COLOR_TEXT)
	view_label(scene, {layout.panel.x+pad, layout.panel.y+pad+metrics.row_height, text_w, metrics.row_height}, fmt.tprintf("Font size: %d", state.settings.font_size), font_size, COLOR_TEXT)
	view_label(scene, {layout.panel.x+pad, layout.panel.y+pad+3*metrics.row_height, text_w, metrics.row_height}, SETTINGS_HINT, font_size, COLOR_DIM)
	for rect, index in ([2]hw_interface.Rect{layout.minus, layout.plus}) {
		hot := state.hot.settings_hot == (index == 0 ? Settings_Hot.Minus : Settings_Hot.Plus)
		if hot {hw_interface.rounded_rect(scene, rect, COLOR_TEXT)}
		label := index == 0 ? MINUS_LABEL : PLUS_LABEL
		view_label(scene, rect, label, font_size, hot ? COLOR_BACKGROUND : COLOR_TEXT)
	}
}

view_draw :: proc(
	scene: ^hw_interface.Scene,
	metrics: View_Metrics,
	state: View_State,
	font_size: f32,
) {
	hw_interface.rounded_rect(scene, {0, 0, metrics.width, metrics.height}, COLOR_BACKGROUND)
	view_draw_chrome(scene, metrics, state, font_size)
	view_draw_rows(scene, metrics, state, font_size)
	view_draw_bar(scene, metrics, state, font_size)
	view_draw_settings(scene, metrics, state, font_size)
}
