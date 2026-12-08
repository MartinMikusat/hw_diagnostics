package hw_diagnostics

// build.sh and test.sh compile hw_interface's ui.metal into this library before
// compiling the app; the renderer never compiles shader source at runtime.
UI_METALLIB :: #load("build/ui.metallib")
