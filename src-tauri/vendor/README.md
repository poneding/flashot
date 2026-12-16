# Vendored dependencies

## libspa 0.9.2

This copy adjusts `VideoInfoRaw` to the `spa_video_info_raw` layout exposed by
the installed PipeWire headers. PipeWire 0.3.48, available in Ubuntu 22.04,
uses an `i64` modifier and has no `flags` field. Newer headers use `u64` and
include `flags`, so the build script detects the layout and enables a matching
Rust cfg.

The patch keeps Linux AppImage builds on Ubuntu 22.04 for its older glibc
baseline. Remove the copy when a released `libspa` version supports both
layouts directly.