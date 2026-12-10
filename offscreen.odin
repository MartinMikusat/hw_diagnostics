package hw_diagnostics

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"
import NS "core:sys/darwin/Foundation"
import MTL "vendor:darwin/Metal"
import devlog "devlog:."
import diag "diagnostics:."
import hw_interface "hw_interface:."

write_ppm :: proc(path: string, pixels: []u8, width, height: int) -> bool {
	file, create_error := os.create(path)
	if create_error != nil {return false}
	defer os.close(file)
	if _, write_error := os.write_string(file, fmt.tprintf("P6\n%d %d\n255\n", width, height)); write_error != nil {return false}
	row := make([]u8, width*3, context.temp_allocator)
	defer delete(row, context.temp_allocator)
	for y in 0 ..< height {
		for x in 0 ..< width {
			pixel := (y*width+x)*4
			row[x*3+0] = pixels[pixel+2]
			row[x*3+1] = pixels[pixel+1]
			row[x*3+2] = pixels[pixel+0]
		}
		if _, row_error := os.write(file, row); row_error != nil {return false}
	}
	return true
}

// run_offscreen renders the list (or the settings modal) to a PPM so the layout
// is checkable without a window.
run_offscreen :: proc(arguments: []string) -> bool {
	if len(arguments) < 1 {return false}
	path := arguments[0]
	width := 720
	height := 480
	scale := f32(2)
	settings_open := false
	font_size := 0
	for argument in arguments[1:] {
		switch {
		case strings.has_prefix(argument, "--width="):
			parsed, ok := strconv.parse_int(strings.trim_prefix(argument, "--width="))
			if !ok || parsed <= 0 {return false}
			width = parsed
		case strings.has_prefix(argument, "--height="):
			parsed, ok := strconv.parse_int(strings.trim_prefix(argument, "--height="))
			if !ok || parsed <= 0 {return false}
			height = parsed
		case strings.has_prefix(argument, "--scale="):
			parsed, ok := strconv.parse_f32(strings.trim_prefix(argument, "--scale="))
			if !ok || parsed <= 0 {return false}
			scale = parsed
		case strings.has_prefix(argument, "--font-size="):
			parsed, ok := strconv.parse_int(strings.trim_prefix(argument, "--font-size="))
			if !ok || parsed <= 0 {return false}
			font_size = parsed
		case argument == "--settings":
			settings_open = true
		case:
			return false
		}
	}

	started := time.tick_now()
	pool := NS.scoped_autoreleasepool()
	_ = pool
	device := MTL.CreateSystemDefaultDevice()
	if device == nil {return false}
	queue := device->newCommandQueue()
	if queue == nil {return false}

	register_mono_font()

	renderer := new(hw_interface.Renderer, context.allocator)
	defer free(renderer)
	if !hw_interface.renderer_init(renderer, device, .BGRA8Unorm, UI_METALLIB) {return false}
	defer hw_interface.renderer_destroy(renderer)

	scene := new(hw_interface.Scene, context.allocator)
	defer free(scene)
	scene.theme = diagnostics_theme()

	settings := settings_defaults()
	_ = settings_load(settings_path(context.temp_allocator), &settings)
	if font_size != 0 {settings.font_size = settings_font_size_clamped(font_size)}
	size := f32(settings.font_size)
	row_height := row_height_for(size, ROW_HEIGHT_RATIO)

	apps := diag.app_scan(APP_PREFIX)
	defer diag.app_info_destroy(apps)

	pixel_width := int(f32(width)*scale)
	pixel_height := int(f32(height)*scale)
	desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(.BGRA8Unorm, NS.UInteger(pixel_width), NS.UInteger(pixel_height), false)
	desc->setUsage({.RenderTarget})
	desc->setStorageMode(.Shared)
	target := device->newTextureWithDescriptor(desc)
	if target == nil {return false}
	defer target->release()

	state := View_State{settings = settings, settings_open = settings_open, apps = apps, selected = len(apps) > 0 ? 0 : -1, hot = {control = -1, row = -1}}
	metrics := View_Metrics{width = f32(width), height = f32(height), row_height = row_height}
	for _ in 0 ..< 2 {
		hw_interface.begin_frame(scene, {f32(width), f32(height)}, COLOR_BACKGROUND)
		metrics.char_advance = measure_char_advance(scene, size)
		view_draw(scene, metrics, state, size)
		_ = hw_interface.end_frame(scene)
		command_buffer := queue->commandBuffer()
		if command_buffer == nil {return false}
		pass := MTL.RenderPassDescriptor.renderPassDescriptor()
		color_attachment := pass->colorAttachments()->object(0)
		color_attachment->setTexture(target)
		color_attachment->setLoadAction(.Clear)
		color_attachment->setStoreAction(.Store)
		color_attachment->setClearColor({f64(COLOR_BACKGROUND.r), f64(COLOR_BACKGROUND.g), f64(COLOR_BACKGROUND.b), f64(COLOR_BACKGROUND.a)})
		encoder := command_buffer->renderCommandEncoderWithDescriptor(pass)
		if encoder == nil {return false}
		ok := hw_interface.encode(renderer, scene, encoder, scale, target_pixels = {uint(pixel_width), uint(pixel_height)})
		encoder->endEncoding()
		command_buffer->commit()
		command_buffer->waitUntilCompleted()
		if !ok {return false}
		free_all(context.temp_allocator)
	}

	pixels := make([]u8, pixel_width*pixel_height*4, context.allocator)
	defer delete(pixels)
	region := MTL.Region{origin = {0, 0, 0}, size = {NS.UInteger(pixel_width), NS.UInteger(pixel_height), 1}}
	target->getBytes(raw_data(pixels), NS.UInteger(pixel_width*4), region, 0)
	if !write_ppm(path, pixels, pixel_width, pixel_height) {return false}
	devlog.sample_since(devlog.global(), {feature = "app", operation = "render_offscreen"}, started)
	fmt.printf("wrote %s (%dx%d, scale %.1f)\n", path, width, height, scale)
	return true
}
