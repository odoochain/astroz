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
        60, // steps, i.e. repredict every 60 simulated seconds for better visualization
        null,
    );

    std.debug.print("Generated {d} orbit prediction points\n", .{testSc.orbitPredictions.items.len});

    // Create visualization
    const width = 800;
    const height = 600;
    var image: zignal.Image(zignal.Rgb) = try .initAlloc(allocator, height, width);
    defer image.deinit(allocator);

    // Fill background with black
    for (image.data) |*pixel| {
        pixel.* = zignal.Rgb{ .r = 0, .g = 0, .b = 0 };
    }

    // Find min/max coordinates for scaling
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

    // Add some padding
    const padding = 0.1;
    const range_x = max_x - min_x;
    const range_y = max_y - min_y;
    min_x -= range_x * padding;
    max_x += range_x * padding;
    min_y -= range_y * padding;
    max_y += range_y * padding;

    std.debug.print("Coordinate ranges: X[{d:.1}, {d:.1}], Y[{d:.1}, {d:.1}]\n", .{ min_x, max_x, min_y, max_y });

    // Draw Earth (center)
    const earth_radius_km = constants.earth.mRadius.?;
    const earth_screen_radius = @as(i32, @intFromFloat(earth_radius_km / (max_x - min_x) * @as(f64, @floatFromInt(width)) * 0.5));
    const center_x = width / 2;
    const center_y = height / 2;

    // Draw Earth as a blue circle
    var y: i32 = 0;
    while (y < height) : (y += 1) {
        var x: i32 = 0;
        while (x < width) : (x += 1) {
            const dx = x - @as(i32, @intCast(center_x));
            const dy = y - @as(i32, @intCast(center_y));
            const dist_sq = dx * dx + dy * dy;

            if (dist_sq <= earth_screen_radius * earth_screen_radius) {
                const idx = @as(usize, @intCast(y)) * width + @as(usize, @intCast(x));
                if (idx < image.data.len) {
                    image.data[idx] = zignal.Rgb{ .r = 0, .g = 100, .b = 255 }; // Blue for Earth
                }
            }
        }
    }

    // Draw orbit trajectory
    for (testSc.orbitPredictions.items, 0..) |prediction, i| {
        const x_pos = prediction.state[0];
        const y_pos = prediction.state[1];

        // Convert to screen coordinates
        const screen_x = @as(i32, @intFromFloat((x_pos - min_x) / (max_x - min_x) * @as(f64, @floatFromInt(width))));
        const screen_y = @as(i32, @intFromFloat((y_pos - min_y) / (max_y - min_y) * @as(f64, @floatFromInt(height))));

        if (screen_x >= 0 and screen_x < width and screen_y >= 0 and screen_y < height) {
            const idx = @as(usize, @intCast(screen_y)) * width + @as(usize, @intCast(screen_x));
            if (idx < image.data.len) {
                // Color gradient based on time (from red to yellow)
                const progress = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(testSc.orbitPredictions.items.len));
                const red = @as(u8, @intFromFloat(255.0 * (1.0 - progress * 0.5)));
                const green = @as(u8, @intFromFloat(255.0 * progress));
                image.data[idx] = zignal.Rgb{ .r = red, .g = green, .b = 0 };
            }
        }

        // Print some orbital data
        if (i % 100 == 0) {
            const r = math.sqrt(prediction.state[0] * prediction.state[0] + prediction.state[1] * prediction.state[1] + prediction.state[2] * prediction.state[2]);
            std.debug.print("Point {d}: Radius = {d:.1} km, Position = ({d:.1}, {d:.1}, {d:.1})\n", .{ i, r, prediction.state[0], prediction.state[1], prediction.state[2] });
        }
    }

    // Save the image
    const output_path = "orbit_prop_visualization.png";
    try image.save(allocator, output_path);
    std.debug.print("Orbit visualization saved to: {s}\n", .{output_path});

    // Also print summary statistics
    std.debug.print("\n=== Orbit Propagation Summary ===\n", .{});
    std.debug.print("Total prediction points: {d}\n", .{testSc.orbitPredictions.items.len});
    std.debug.print("Time span: 3 days\n", .{});
    std.debug.print("Satellite: {s}\n", .{testSc.name});

    if (testSc.orbitPredictions.items.len > 0) {
        const first = testSc.orbitPredictions.items[0];
        const last = testSc.orbitPredictions.items[testSc.orbitPredictions.items.len - 1];

        const r_first = math.sqrt(first.state[0] * first.state[0] + first.state[1] * first.state[1] + first.state[2] * first.state[2]);
        const r_last = math.sqrt(last.state[0] * last.state[0] + last.state[1] * last.state[1] + last.state[2] * last.state[2]);

        std.debug.print("Initial orbital radius: {d:.1} km\n", .{r_first});
        std.debug.print("Final orbital radius: {d:.1} km\n", .{r_last});
        std.debug.print("Orbital decay: {d:.1} km over 3 days\n", .{r_first - r_last});
    }
}
