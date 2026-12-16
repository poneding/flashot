use std::fs;

fn main() {
    // FIXME: It would be nice to run this only when tests are run.
    println!("cargo:rerun-if-changed=tests/pod.c");

    let libs = system_deps::Config::new()
        .probe()
        .expect("Cannot find libspa");
    let libspa = libs.get_by_name("libspa").unwrap();

    // Ubuntu 22.04 ships PipeWire 0.3.48, whose spa_video_info_raw predates
    // the flags field. Expose that layout difference to the Rust wrapper so
    // it can stay ABI-compatible with either header version.
    let raw_header = libspa
        .include_paths
        .iter()
        .map(|path| path.join("spa/param/video/raw.h"))
        .find(|path| path.is_file())
        .expect("Cannot find spa/param/video/raw.h");
    println!("cargo:rerun-if-changed={}", raw_header.display());
    println!("cargo:rustc-check-cfg=cfg(spa_video_info_raw_without_flags)");

    let header = fs::read_to_string(&raw_header).expect("Cannot read spa/param/video/raw.h");
    let has_flags = header
        .split("struct spa_video_info_raw")
        .nth(1)
        .and_then(|body| body.split("};").next())
        .is_some_and(|body| body.contains("uint32_t flags;"));
    if !has_flags {
        println!("cargo:rustc-cfg=spa_video_info_raw_without_flags");
    }

    cc::Build::new()
        .file("tests/pod.c")
        .shared_flag(true)
        .flag("-Wno-missing-field-initializers")
        .includes(&libspa.include_paths)
        .compile("pod");
}
