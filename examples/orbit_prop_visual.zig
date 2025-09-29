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
        3, // 3 days worth of orbit predictions
        300, // steps, i.e. repredict every 5 minutes for smoother visualization
        null,
    );

    std.debug.print("Generated {d} orbit prediction points\n", .{testSc.orbitPredictions.items.len});

    // Create improved visualization
    const width = 800;
    const height = 800; // Square format like the example
    var image: zignal.Image(zignal.Rgb) = try .initAlloc(allocator, height, width);
    defer image.deinit(allocator);

    // Fill background with dark space color
    for (image.data) |*pixel| {
        pixel.* = zignal.Rgb{ .r = 5, .g = 5, .b = 15 }; // Dark blue space background
    }

    // Find coordinate bounds and center the view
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

    // Create a square view centered on the orbit
    const max_range = @max(@abs(max_x - min_x), @abs(max_y - min_y));
    const center_x_coord = (max_x + min_x) / 2.0;
    const center_y_coord = (max_y + min_y) / 2.0;
    const half_range = max_range / 2.0 * 1.15; // Add 15% padding

    min_x = center_x_coord - half_range;
    max_x = center_x_coord + half_range;
    min_y = center_y_coord - half_range;
    max_y = center_y_coord + half_range;

    std.debug.print("Coordinate ranges: X[{d:.1}, {d:.1}], Y[{d:.1}, {d:.1}]\n", .{ min_x, max_x, min_y, max_y });

    // Draw Earth with realistic appearance
    const earth_radius_km = constants.earth.mRadius.?;
    const earth_screen_radius = @as(i32, @intFromFloat(earth_radius_km / (max_x - min_x) * @as(f64, @floatFromInt(width))));
    const center_x = width / 2;
    const center_y = height / 2;

    std.debug.print("Earth screen radius: {d} pixels\n", .{earth_screen_radius});

    // Draw Earth with gradient shading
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
                    // Create a realistic Earth appearance with shading
                    const normalized_dist = dist / @as(f64, @floatFromInt(earth_screen_radius));
                    const shading = 1.0 - normalized_dist * 0.4; // Darker at edges

                    image.data[idx] = zignal.Rgb{ .r = @as(u8, @intFromFloat(20.0 * shading)), .g = @as(u8, @intFromFloat(80.0 * shading)), .b = @as(u8, @intFromFloat(200.0 * shading)) };
                }
            }
        }
    }

    // Draw orbit trajectory with improved visualization
    const total_points = testSc.orbitPredictions.items.len;

    for (testSc.orbitPredictions.items, 0..) |prediction, i| {
        const x_pos = prediction.state[0];
        const y_pos = prediction.state[1];

        // Convert to screen coordinates
        const screen_x = @as(i32, @intFromFloat((x_pos - min_x) / (max_x - min_x) * @as(f64, @floatFromInt(width))));
        const screen_y = @as(i32, @intFromFloat((y_pos - min_y) / (max_y - min_y) * @as(f64, @floatFromInt(height))));

        if (screen_x >= 2 and screen_x < width - 2 and screen_y >= 2 and screen_y < height - 2) {
            // Calculate color based on time progression
            const progress = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(total_points));

            // Create a trail effect - older points are dimmer
            const age_factor: f64 = if (i < total_points / 4) 0.3 else if (i < total_points / 2) 0.6 else 1.0;

            // Color scheme: green to yellow to red progression
            var red: u8 = 0;
            var green: u8 = 0;
            var blue: u8 = 0;

            if (progress < 0.5) {
                // Green to yellow
                red = @as(u8, @intFromFloat(255.0 * progress * 2.0 * age_factor));
                green = @as(u8, @intFromFloat(255.0 * age_factor));
                blue = 0;
            } else {
                // Yellow to red
                red = @as(u8, @intFromFloat(255.0 * age_factor));
                green = @as(u8, @intFromFloat(255.0 * (2.0 - progress * 2.0) * age_factor));
                blue = 0;
            }

            // Draw a small cross pattern for better visibility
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

        // Print orbital data for key points
        if (i % (total_points / 10) == 0) {
            const r = math.sqrt(prediction.state[0] * prediction.state[0] + prediction.state[1] * prediction.state[1] + prediction.state[2] * prediction.state[2]);
            std.debug.print("Point {d}: Radius = {d:.1} km, Position = ({d:.1}, {d:.1}, {d:.1})\n", .{ i, r, prediction.state[0], prediction.state[1], prediction.state[2] });
        }
    }

    // Highlight the current satellite position (last point)
    if (testSc.orbitPredictions.items.len > 0) {
        const current = testSc.orbitPredictions.items[testSc.orbitPredictions.items.len - 1];
        const curr_x = @as(i32, @intFromFloat((current.state[0] - min_x) / (max_x - min_x) * @as(f64, @floatFromInt(width))));
        const curr_y = @as(i32, @intFromFloat((current.state[1] - min_y) / (max_y - min_y) * @as(f64, @floatFromInt(height))));

        // Draw a bright satellite marker
        var dy: i32 = -3;
        while (dy <= 3) : (dy += 1) {
            var dx: i32 = -3;
            while (dx <= 3) : (dx += 1) {
                const px = curr_x + dx;
                const py = curr_y + dy;
                if (px >= 0 and px < width and py >= 0 and py < height) {
                    const dist_sq = dx * dx + dy * dy;
                    if (dist_sq <= 9) { // 3x3 circle
                        const idx = @as(usize, @intCast(py)) * width + @as(usize, @intCast(px));
                        if (idx < image.data.len) {
                            image.data[idx] = zignal.Rgb{ .r = 255, .g = 255, .b = 255 }; // Bright white satellite
                        }
                    }
                }
            }
        }
    }

    // Save the improved visualization
    const output_path = "assets/orbit_prop_visualization_improved.png";
    try image.save(allocator, output_path);
    std.debug.print("Improved orbit visualization saved to: {s}\n", .{output_path});

    // Print comprehensive summary
    std.debug.print("\n=== Enhanced Orbit Propagation Summary ===\n", .{});
    std.debug.print("Total prediction points: {d}\n", .{testSc.orbitPredictions.items.len});
    std.debug.print("Time span: 3 days\n", .{});
    std.debug.print("Satellite: {s}\n", .{testSc.name});
    std.debug.print("Image size: {d}x{d} pixels\n", .{ width, height });

    if (testSc.orbitPredictions.items.len > 0) {
        const first = testSc.orbitPredictions.items[0];
        const last = testSc.orbitPredictions.items[testSc.orbitPredictions.items.len - 1];

        const r_first = math.sqrt(first.state[0] * first.state[0] + first.state[1] * first.state[1] + first.state[2] * first.state[2]);
        const r_last = math.sqrt(last.state[0] * last.state[0] + last.state[1] * last.state[1] + last.state[2] * last.state[2]);

        std.debug.print("Initial orbital radius: {d:.1} km\n", .{r_first});
        std.debug.print("Final orbital radius: {d:.1} km\n", .{r_last});
        std.debug.print("Orbital change: {d:.1} km over 3 days\n", .{r_last - r_first});
        std.debug.print("Average altitude: {d:.1} km above Earth surface\n", .{(r_first + r_last) / 2.0 - constants.earth.mRadius.?});
    }
}
