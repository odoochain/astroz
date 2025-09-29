const std = @import("std");
const math = std.math;
const astroz = @import("astroz");
const zignal = @import("zignal");
const Tle = astroz.Tle;
const constants = astroz.constants;
const Spacecraft = astroz.Spacecraft;

pub fn main() !void {
    var dbga = std.heap.DebugAllocator(.{}).init;
    defer _ = dbga.deinit();
    const allocator = dbga.allocator();

    const testTle =
        \\1 55909U 23035B   24187.51050877  .00023579  00000+0  16099-2 0  9998
        \\2 55909  43.9978 311.8012 0011446 278.6226  81.3336 15.05761711 71371
    ;

    var tle = try Tle.parse(testTle, allocator);
    defer tle.deinit();

    var testSc = Spacecraft.init("dummy_sc", tle, 300.000, Spacecraft.SatelliteSize.Cube, constants.earth, allocator);
    defer testSc.deinit();

    try testSc.propagate(
        testSc.tle.firstLine.epoch,
        1, // 1 day for smoother animation
        120, // steps, i.e. repredict every 2 minutes
        null,
    );

    std.debug.print("Generated {d} orbit prediction points\n", .{testSc.orbitPredictions.items.len});

    // Animation parameters
    const num_frames = 30; // 30 frames for smooth animation
    const width = 600;
    const height = 600;
    const trail_length = 50; // Number of previous positions to show

    // Find coordinate bounds for consistent scaling across all frames
    var min_x: f64 = std.math.inf(f64);
    var max_x: f64 = -std.math.inf(f64);
    var min_y: f64 = std.math.inf(f64);
    var max_y: f64 = -std.math.inf(f64);

    for (testSc.orbitPredictions.items) |prediction| {
        const x = prediction.state[0];
        const y = prediction.state[1];
        if (x < min_x) min_x = x;
        if (x > max_x) max_x = x;
        if (y < min_y) min_y = y;
        if (y > max_y) max_y = y;
    }

    // Create square view with padding
    const max_range = @max(@abs(max_x - min_x), @abs(max_y - min_y));
    const center_x_coord = (max_x + min_x) / 2.0;
    const center_y_coord = (max_y + min_y) / 2.0;
    const half_range = max_range / 2.0 * 1.2;

    min_x = center_x_coord - half_range;
    max_x = center_x_coord + half_range;
    min_y = center_y_coord - half_range;
    max_y = center_y_coord + half_range;

    const earth_radius_km = constants.earth.mRadius.?;
    const earth_screen_radius = @as(i32, @intFromFloat(earth_radius_km / (max_x - min_x) * @as(f64, @floatFromInt(width))));

    std.debug.print("Creating {d} animation frames...\n", .{num_frames});
    std.debug.print("Earth screen radius: {d} pixels\n", .{earth_screen_radius});

    // Generate animation frames
    const total_points = testSc.orbitPredictions.items.len;
    const points_per_frame = total_points / num_frames;

    var frame_idx: usize = 0;
    while (frame_idx < num_frames) : (frame_idx += 1) {
        var image: zignal.Image(zignal.Rgb) = try .initAlloc(allocator, height, width);
        defer image.deinit(allocator);

        // Fill background with space color
        for (image.data) |*pixel| {
            pixel.* = zignal.Rgb{ .r = 8, .g = 8, .b = 20 };
        }

        // Calculate current satellite position in the orbit
        const current_point_idx = (frame_idx * points_per_frame) % total_points;

        // Draw Earth with shading
        const center_x = width / 2;
        const center_y = height / 2;

        var y: i32 = 0;
        while (y < height) : (y += 1) {
            var x: i32 = 0;
            while (x < width) : (x += 1) {
                const dx = x - @as(i32, @intCast(center_x));
                const dy = y - @as(i32, @intCast(center_y));
                const dist = @sqrt(@as(f64, @floatFromInt(dx * dx + dy * dy)));

                if (dist <= @as(f64, @floatFromInt(earth_screen_radius))) {
                    const idx = @as(usize, @intCast(y)) * width + @as(usize, @intCast(x));
                    if (idx < image.data.len) {
                        const normalized_dist = dist / @as(f64, @floatFromInt(earth_screen_radius));
                        const shading = 1.0 - normalized_dist * 0.3;

                        // Earth colors with day/night effect
                        const base_intensity = 0.7 + 0.3 * shading;
                        image.data[idx] = zignal.Rgb{ .r = @as(u8, @intFromFloat(25.0 * base_intensity)), .g = @as(u8, @intFromFloat(100.0 * base_intensity)), .b = @as(u8, @intFromFloat(200.0 * base_intensity)) };
                    }
                }
            }
        }

        // Draw orbital trail (previous positions)
        const trail_start = if (current_point_idx >= trail_length) current_point_idx - trail_length else 0;
        const trail_end = current_point_idx;

        var trail_idx = trail_start;
        while (trail_idx <= trail_end) : (trail_idx += 1) {
            if (trail_idx >= total_points) break;

            const prediction = testSc.orbitPredictions.items[trail_idx];
            const x_pos = prediction.state[0];
            const y_pos = prediction.state[1];

            const screen_x = @as(i32, @intFromFloat((x_pos - min_x) / (max_x - min_x) * @as(f64, @floatFromInt(width))));
            const screen_y = @as(i32, @intFromFloat((y_pos - min_y) / (max_y - min_y) * @as(f64, @floatFromInt(height))));

            if (screen_x >= 1 and screen_x < width - 1 and screen_y >= 1 and screen_y < height - 1) {
                // Calculate trail fade effect
                const trail_progress = @as(f64, @floatFromInt(trail_idx - trail_start)) / @as(f64, @floatFromInt(trail_end - trail_start + 1));
                const alpha = 0.2 + 0.8 * trail_progress; // Fade from 20% to 100%

                // Trail color (cyan to white)
                const red = @as(u8, @intFromFloat(100.0 * alpha));
                const green = @as(u8, @intFromFloat(200.0 * alpha));
                const blue = @as(u8, @intFromFloat(255.0 * alpha));

                // Draw trail point
                const positions = [_][2]i32{
                    [_]i32{ screen_x, screen_y },
                    [_]i32{ screen_x - 1, screen_y },
                    [_]i32{ screen_x + 1, screen_y },
                    [_]i32{ screen_x, screen_y - 1 },
                    [_]i32{ screen_x, screen_y + 1 },
                };

                for (positions) |pos| {
                    if (pos[0] >= 0 and pos[0] < width and pos[1] >= 0 and pos[1] < height) {
                        const idx = @as(usize, @intCast(pos[1])) * width + @as(usize, @intCast(pos[0]));
                        if (idx < image.data.len) {
                            image.data[idx] = zignal.Rgb{ .r = red, .g = green, .b = blue };
                        }
                    }
                }
            }
        }

        // Draw current satellite position (bright and larger)
        if (current_point_idx < total_points) {
            const current = testSc.orbitPredictions.items[current_point_idx];
            const curr_x = @as(i32, @intFromFloat((current.state[0] - min_x) / (max_x - min_x) * @as(f64, @floatFromInt(width))));
            const curr_y = @as(i32, @intFromFloat((current.state[1] - min_y) / (max_y - min_y) * @as(f64, @floatFromInt(height))));

            // Draw satellite as a bright star
            var dy: i32 = -4;
            while (dy <= 4) : (dy += 1) {
                var dx: i32 = -4;
                while (dx <= 4) : (dx += 1) {
                    const px = curr_x + dx;
                    const py = curr_y + dy;
                    if (px >= 0 and px < width and py >= 0 and py < height) {
                        const dist_sq = dx * dx + dy * dy;
                        if (dist_sq <= 16) { // 4x4 circle
                            const idx = @as(usize, @intCast(py)) * width + @as(usize, @intCast(px));
                            if (idx < image.data.len) {
                                // Bright white satellite with slight yellow tint
                                image.data[idx] = zignal.Rgb{ .r = 255, .g = 255, .b = 200 };
                            }
                        }
                    }
                }
            }

            // Add satellite "glow" effect
            var glow_dy: i32 = -6;
            while (glow_dy <= 6) : (glow_dy += 1) {
                var glow_dx: i32 = -6;
                while (glow_dx <= 6) : (glow_dx += 1) {
                    const px = curr_x + glow_dx;
                    const py = curr_y + glow_dy;
                    if (px >= 0 and px < width and py >= 0 and py < height) {
                        const dist_sq = glow_dx * glow_dx + glow_dy * glow_dy;
                        if (dist_sq > 16 and dist_sq <= 36) { // Outer glow ring
                            const idx = @as(usize, @intCast(py)) * width + @as(usize, @intCast(px));
                            if (idx < image.data.len) {
                                const current_pixel = image.data[idx];
                                // Add subtle glow
                                image.data[idx] = zignal.Rgb{ .r = @min(255, current_pixel.r + 30), .g = @min(255, current_pixel.g + 30), .b = @min(255, current_pixel.b + 20) };
                            }
                        }
                    }
                }
            }
        }

        // Add frame information text (simple pixel text simulation)
        // This is a simplified approach - in a real implementation you'd use proper text rendering

        // Save frame
        const frame_filename = try std.fmt.allocPrint(allocator, "assets/orbit_frame_{d:0>3}.png", .{frame_idx});
        defer allocator.free(frame_filename);

        try image.save(allocator, frame_filename);

        if (frame_idx % 5 == 0) {
            std.debug.print("Generated frame {d}/{d}\n", .{ frame_idx + 1, num_frames });
        }
    }

    std.debug.print("\n=== Animation Generation Complete ===\n", .{});
    std.debug.print("Generated {d} frames: assets/orbit_frame_000.png to assets/orbit_frame_{d:0>3}.png\n", .{ num_frames, num_frames - 1 });
    std.debug.print("To create GIF animation, use a tool like ImageMagick:\n", .{});
    std.debug.print("  convert -delay 10 -loop 0 assets/orbit_frame_*.png assets/orbit_animation.gif\n", .{});
    std.debug.print("\nOr use ffmpeg:\n", .{});
    std.debug.print("  ffmpeg -framerate 10 -i assets/orbit_frame_%03d.png -vf palettegen assets/palette.png\n", .{});
    std.debug.print("  ffmpeg -framerate 10 -i assets/orbit_frame_%03d.png -i assets/palette.png -lavfi paletteuse assets/orbit_animation.gif\n", .{});

    // Print orbit statistics
    if (testSc.orbitPredictions.items.len > 0) {
        const first = testSc.orbitPredictions.items[0];
        const last = testSc.orbitPredictions.items[testSc.orbitPredictions.items.len - 1];

        const r_first = math.sqrt(first.state[0] * first.state[0] + first.state[1] * first.state[1] + first.state[2] * first.state[2]);
        const r_last = math.sqrt(last.state[0] * last.state[0] + last.state[1] * last.state[1] + last.state[2] * last.state[2]);

        std.debug.print("\n=== Orbit Statistics ===\n", .{});
        std.debug.print("Satellite: {s}\n", .{testSc.name});
        std.debug.print("Time span: 1 day\n", .{});
        std.debug.print("Total prediction points: {d}\n", .{testSc.orbitPredictions.items.len});
        std.debug.print("Initial orbital radius: {d:.1} km\n", .{r_first});
        std.debug.print("Final orbital radius: {d:.1} km\n", .{r_last});
        std.debug.print("Orbital change: {d:.1} km over 1 day\n", .{r_last - r_first});
        std.debug.print("Average altitude: {d:.1} km above Earth surface\n", .{(r_first + r_last) / 2.0 - constants.earth.mRadius.?});
    }
}
