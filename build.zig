const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const root_source_file = b.path("src/lib.zig");
    const use_llvm = b.option(bool, "use-llvm", "Use Zig's llvm backend");

    // Module
    const astroz_mod = b.addModule("astroz", .{
        .target = target,
        .optimize = optimize,
        .root_source_file = root_source_file,
    });

    // Library
    const lib_step = b.step("lib", "Install library");

    const lib = b.addLibrary(.{
        .name = "astroz",
        .root_module = astroz_mod,
        .use_llvm = use_llvm,
    });

    const zignal_dependency = b.dependency("zignal", .{
        .target = target,
        .optimize = optimize,
    });

    lib.root_module.addImport("zignal", zignal_dependency.module("zignal"));
    astroz_mod.addImport("zignal", zignal_dependency.module("zignal"));

    const cfitsio_dep = b.dependency("cfitsio", .{
        .target = target,
        .optimize = optimize,
    });

    // 使用vcpkg的zlib
    const zlib_prefix = "D:/tools/scoop/apps/vcpkg/current/installed/x64-windows";
    lib.addLibraryPath(.{ .cwd_relative = zlib_prefix ++ "/lib" });
    lib.addIncludePath(.{ .cwd_relative = zlib_prefix ++ "/include" });
    lib.linkSystemLibrary("zlib");
    // 显式添加zlib库文件
    lib.addObjectFile(.{ .cwd_relative = zlib_prefix ++ "/lib/zlib.lib" });

    lib.root_module.addImport("cfitsio", cfitsio_dep.module("cfitsio"));
    astroz_mod.addImport("cfitsio", cfitsio_dep.module("cfitsio"));

    const lib_install = b.addInstallArtifact(lib, .{});
    lib_step.dependOn(&lib_install.step);
    b.default_step.dependOn(lib_step);

    // Documentation
    const doc_step = b.step("doc", "Emit documentation");

    const doc_install = b.addInstallDirectory(.{
        .install_dir = .prefix,
        .install_subdir = "doc",
        .source_dir = lib.getEmittedDocs(),
    });
    doc_step.dependOn(&doc_install.step);
    b.default_step.dependOn(doc_step);

    // Example suite
    const examples_step = b.step("example", "Run example suite");

    inline for (EXAMPLE_NAMES) |EXAMPLE_NAME| {
        const example = b.addExecutable(.{
            .name = EXAMPLE_NAME,
            .root_module = b.createModule(.{
                .target = target,
                .root_source_file = b.path("examples/" ++ EXAMPLE_NAME ++ ".zig"),
                .optimize = optimize,
            }),
        });
        example.root_module.addImport("astroz", astroz_mod);
        example.root_module.addImport("zignal", zignal_dependency.module("zignal"));

        const example_run = b.addRunArtifact(example);
        examples_step.dependOn(&example_run.step);

        // Add individual example steps
        const individual_example_step = b.step("run-" ++ EXAMPLE_NAME, "Run " ++ EXAMPLE_NAME ++ " example");
        individual_example_step.dependOn(&example_run.step);
    }

    // Add a general run step that runs orbit_prop_visual by default
    const run_step = b.step("run", "Run orbit_prop_visual example");
    const orbit_visual_example = b.addExecutable(.{
        .name = "orbit_prop_visual",
        .root_module = b.createModule(.{
            .target = target,
            .root_source_file = b.path("examples/orbit_prop_visual.zig"),
            .optimize = optimize,
        }),
    });
    orbit_visual_example.root_module.addImport("astroz", astroz_mod);
    orbit_visual_example.root_module.addImport("zignal", zignal_dependency.module("zignal"));
    const orbit_visual_run = b.addRunArtifact(orbit_visual_example);
    run_step.dependOn(&orbit_visual_run.step);

    // Test suite
    const tests_step = b.step("test", "Run test suite");

    const tests = b.addTest(.{
        .root_module = astroz_mod,
    });

    tests.root_module.addImport("zignal", zignal_dependency.module("zignal"));
    tests.root_module.addImport("cfitsio", cfitsio_dep.module("cfitsio"));

    const tests_run = b.addRunArtifact(tests);
    tests_step.dependOn(&tests_run.step);
    // b.default_step.dependOn(tests_step);

    // Formatting checks
    const fmt_step = b.step("fmt", "Run formatting checks");

    const fmt = b.addFmt(.{
        .paths = &.{
            "src/",
            "build.zig",
        },
        .check = true,
    });
    fmt_step.dependOn(&fmt.step);
    b.default_step.dependOn(fmt_step);
}

const EXAMPLE_NAMES = &.{
    "create_ccsds_packet_config",
    "create_ccsds_packet",
    "simple_monte_carlo",
    "orbit_phase_change",
    "orbit_plane_change",
    "orbit_prop_impulse",
    "orbit_prop",
    "orbit_prop_visual",
    "orbit_prop_visual_animated",
    "parse_ccsds_file_sync",
    "parse_ccsds",
    "parse_tle",
    "parse_vita49_callback",
    "parse_vita49",
    "precess_star",
    "simple_spacecraft_orientation",
    "transfer_propagation",
    "transfer_propagation_visual",
    "parse_fits_file",
};
