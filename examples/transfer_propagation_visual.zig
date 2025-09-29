const std = @import("std");
const math = std.math;
const astroz = @import("astroz");
const zignal = @import("zignal");
const Mission = astroz.Mission;
const OrbitalMechanics = astroz.OrbitalMechanics;
const constants = astroz.constants;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    std.debug.print("=== 行星际转移轨道可视化系统 ===\n", .{});

    // 初始化轨道力学计算器
    const orbitalMechanics = OrbitalMechanics.init(constants.sun.mu, constants.sun);

    // 地球到火星转移
    std.debug.print("计算地球-火星转移轨道...\n", .{});
    const earthMarsParams = try Mission.MissionParameters.init(constants.earth, constants.mars, 0.0, null, "hohmann");
    var earthMarsMission = Mission.init(allocator, earthMarsParams, orbitalMechanics);
    defer earthMarsMission.deinit();

    try earthMarsMission.propagateTransfer(520.0, 5.0); // 520天，每5天一个点
    std.debug.print("生成了 {d} 个轨道点\n", .{earthMarsMission.trajectoryPredictions.items.len});

    // 创建静态可视化
    const width = 1000;
    const height = 1000;
    try generateStaticTransferImage(allocator, earthMarsMission.trajectoryPredictions.items, width, height);

    // 创建动画
    const num_frames = 30;
    try generateTransferAnimation(allocator, earthMarsMission.trajectoryPredictions.items, width, height, num_frames);

    // 输出统计信息
    try printTransferStatistics(earthMarsMission.trajectoryPredictions.items);

    std.debug.print("\n=== 可视化文件生成完成 ===\n", .{});
    std.debug.print("静态轨道图: assets/earth_mars_transfer_static.png\n", .{});
    std.debug.print("动画帧: assets/transfer_frame_000.png 到 assets/transfer_frame_{d:0>3}.png\n", .{num_frames - 1});
    std.debug.print("\n创建 GIF 动画命令:\n", .{});
    std.debug.print("ffmpeg -y -framerate 8 -i assets/transfer_frame_%03d.png -vf palettegen assets/transfer_palette.png\n", .{});
    std.debug.print("ffmpeg -y -framerate 8 -i assets/transfer_frame_%03d.png -i assets/transfer_palette.png -lavfi paletteuse assets/earth_mars_transfer.gif\n", .{});
}

fn generateStaticTransferImage(allocator: std.mem.Allocator, trajectory: []const Mission.TrajectoryPoint, width: usize, height: usize) !void {
    var image: zignal.Image(zignal.Rgb) = try .initAlloc(allocator, height, width);
    defer image.deinit(allocator);

    // 深空背景
    for (image.data) |*pixel| {
        pixel.* = zignal.Rgb{ .r = 2, .g = 2, .b = 8 };
    }

    // 计算坐标范围（以AU为单位）
    const au = constants.au / 1000.0; // 转换为km
    const view_range = 2.5 * au; // 显示范围：±2.5 AU
    const center_x = @as(i32, @intCast(width / 2));
    const center_y = @as(i32, @intCast(height / 2));

    // 绘制太阳
    drawCelestialBody(&image, center_x, center_y, 15, zignal.Rgb{ .r = 255, .g = 200, .b = 50 }, width, height);

    // 绘制行星轨道
    drawPlanetOrbit(&image, constants.earth.semiMajorAxis / 1000.0, view_range, width, height, zignal.Rgb{ .r = 100, .g = 150, .b = 255 });
    drawPlanetOrbit(&image, constants.mars.semiMajorAxis / 1000.0, view_range, width, height, zignal.Rgb{ .r = 255, .g = 100, .b = 100 });

    // 绘制行星位置
    const earth_angle = 0.0;
    const mars_angle = math.pi;

    const earth_x = center_x + @as(i32, @intFromFloat((constants.earth.semiMajorAxis / 1000.0) / view_range * @as(f64, @floatFromInt(width)) / 2.0 * @cos(earth_angle)));
    const earth_y = center_y + @as(i32, @intFromFloat((constants.earth.semiMajorAxis / 1000.0) / view_range * @as(f64, @floatFromInt(height)) / 2.0 * @sin(earth_angle)));
    drawCelestialBody(&image, earth_x, earth_y, 8, zignal.Rgb{ .r = 100, .g = 150, .b = 255 }, width, height);

    const mars_x = center_x + @as(i32, @intFromFloat((constants.mars.semiMajorAxis / 1000.0) / view_range * @as(f64, @floatFromInt(width)) / 2.0 * @cos(mars_angle)));
    const mars_y = center_y + @as(i32, @intFromFloat((constants.mars.semiMajorAxis / 1000.0) / view_range * @as(f64, @floatFromInt(height)) / 2.0 * @sin(mars_angle)));
    drawCelestialBody(&image, mars_x, mars_y, 6, zignal.Rgb{ .r = 255, .g = 100, .b = 100 }, width, height);

    // 绘制转移轨道
    var prev_x: ?i32 = null;
    var prev_y: ?i32 = null;

    for (trajectory, 0..) |point, i| {
        if (std.mem.eql(u8, point.body, "Transfer")) {
            const x_km = point.position.x();
            const y_km = point.position.y();

            const screen_x = center_x + @as(i32, @intFromFloat(x_km / view_range * @as(f64, @floatFromInt(width)) / 2.0));
            const screen_y = center_y + @as(i32, @intFromFloat(y_km / view_range * @as(f64, @floatFromInt(height)) / 2.0));

            if (screen_x >= 0 and screen_x < @as(i32, @intCast(width)) and screen_y >= 0 and screen_y < @as(i32, @intCast(height))) {
                // 颜色渐变：从绿色到红色
                const progress = @as(f64, @floatFromInt(i)) / @as(f64, @floatFromInt(trajectory.len));
                const red = @as(u8, @intFromFloat(100.0 + 155.0 * progress));
                const green = @as(u8, @intFromFloat(255.0 * (1.0 - progress)));

                // 绘制轨道点
                drawTrajectoryPoint(&image, screen_x, screen_y, zignal.Rgb{ .r = red, .g = green, .b = 50 }, width, height);

                // 连接线
                if (prev_x != null and prev_y != null) {
                    drawLine(&image, prev_x.?, prev_y.?, screen_x, screen_y, zignal.Rgb{ .r = red, .g = green, .b = 50 }, width, height);
                }

                prev_x = screen_x;
                prev_y = screen_y;
            }
        }
    }

    // 添加星星背景
    addSpaceBackground(&image, width, height);

    try image.save(allocator, "assets/earth_mars_transfer_static.png");
    std.debug.print("静态轨道图已保存: assets/earth_mars_transfer_static.png\n", .{});
}

fn generateTransferAnimation(allocator: std.mem.Allocator, trajectory: []const Mission.TrajectoryPoint, width: usize, height: usize, num_frames: usize) !void {
    const au = constants.au / 1000.0;
    const view_range = 2.5 * au;
    const center_x = @as(i32, @intCast(width / 2));
    const center_y = @as(i32, @intCast(height / 2));

    // 计算转移轨道点数量
    var transfer_count: usize = 0;
    for (trajectory) |point| {
        if (std.mem.eql(u8, point.body, "Transfer")) {
            transfer_count += 1;
        }
    }

    std.debug.print("生成 {d} 帧动画，转移轨道点数: {d}...\n", .{ num_frames, transfer_count });

    for (0..num_frames) |frame_idx| {
        var image: zignal.Image(zignal.Rgb) = try .initAlloc(allocator, height, width);
        defer image.deinit(allocator);

        // 深空背景
        for (image.data) |*pixel| {
            pixel.* = zignal.Rgb{ .r = 2, .g = 2, .b = 8 };
        }
        addSpaceBackground(&image, width, height);

        // 绘制太阳
        drawCelestialBody(&image, center_x, center_y, 15, zignal.Rgb{ .r = 255, .g = 200, .b = 50 }, width, height);

        // 绘制行星轨道
        drawPlanetOrbit(&image, constants.earth.semiMajorAxis / 1000.0, view_range, width, height, zignal.Rgb{ .r = 50, .g = 75, .b = 128 });
        drawPlanetOrbit(&image, constants.mars.semiMajorAxis / 1000.0, view_range, width, height, zignal.Rgb{ .r = 128, .g = 50, .b = 50 });

        // 计算当前时间进度
        const time_progress = @as(f64, @floatFromInt(frame_idx)) / @as(f64, @floatFromInt(num_frames - 1));

        // 绘制行星位置（随时间移动）
        const earth_angle = time_progress * 2.0 * math.pi * 0.3;
        const mars_angle = math.pi + time_progress * 2.0 * math.pi * 0.15;

        const earth_x = center_x + @as(i32, @intFromFloat((constants.earth.semiMajorAxis / 1000.0) / view_range * @as(f64, @floatFromInt(width)) / 2.0 * @cos(earth_angle)));
        const earth_y = center_y + @as(i32, @intFromFloat((constants.earth.semiMajorAxis / 1000.0) / view_range * @as(f64, @floatFromInt(height)) / 2.0 * @sin(earth_angle)));
        drawCelestialBody(&image, earth_x, earth_y, 8, zignal.Rgb{ .r = 100, .g = 150, .b = 255 }, width, height);

        const mars_x = center_x + @as(i32, @intFromFloat((constants.mars.semiMajorAxis / 1000.0) / view_range * @as(f64, @floatFromInt(width)) / 2.0 * @cos(mars_angle)));
        const mars_y = center_y + @as(i32, @intFromFloat((constants.mars.semiMajorAxis / 1000.0) / view_range * @as(f64, @floatFromInt(height)) / 2.0 * @sin(mars_angle)));
        drawCelestialBody(&image, mars_x, mars_y, 6, zignal.Rgb{ .r = 255, .g = 100, .b = 100 }, width, height);

        // 绘制转移轨道（到当前时间点）
        const current_point_idx = @as(usize, @intFromFloat(time_progress * @as(f64, @floatFromInt(transfer_count - 1))));

        var prev_x: ?i32 = null;
        var prev_y: ?i32 = null;
        var transfer_idx: usize = 0;

        for (trajectory) |point| {
            if (std.mem.eql(u8, point.body, "Transfer")) {
                if (transfer_idx <= current_point_idx) {
                    const x_km = point.position.x();
                    const y_km = point.position.y();

                    const screen_x = center_x + @as(i32, @intFromFloat(x_km / view_range * @as(f64, @floatFromInt(width)) / 2.0));
                    const screen_y = center_y + @as(i32, @intFromFloat(y_km / view_range * @as(f64, @floatFromInt(height)) / 2.0));

                    if (screen_x >= 0 and screen_x < @as(i32, @intCast(width)) and screen_y >= 0 and screen_y < @as(i32, @intCast(height))) {
                        const age = @as(f64, @floatFromInt(current_point_idx - transfer_idx)) / @as(f64, @floatFromInt(current_point_idx + 1));
                        const alpha = 0.3 + 0.7 * (1.0 - age);

                        const red = @as(u8, @intFromFloat(255.0 * alpha));
                        const green = @as(u8, @intFromFloat(200.0 * alpha));
                        const blue = @as(u8, @intFromFloat(100.0 * alpha));

                        drawTrajectoryPoint(&image, screen_x, screen_y, zignal.Rgb{ .r = red, .g = green, .b = blue }, width, height);

                        if (prev_x != null and prev_y != null) {
                            drawLine(&image, prev_x.?, prev_y.?, screen_x, screen_y, zignal.Rgb{ .r = red, .g = green, .b = blue }, width, height);
                        }

                        prev_x = screen_x;
                        prev_y = screen_y;

                        // 绘制当前航天器位置（最新点）
                        if (transfer_idx == current_point_idx) {
                            drawCelestialBody(&image, screen_x, screen_y, 4, zignal.Rgb{ .r = 255, .g = 255, .b = 255 }, width, height);
                            // 添加发光效果
                            drawCelestialBody(&image, screen_x, screen_y, 8, zignal.Rgb{ .r = 100, .g = 100, .b = 100 }, width, height);
                        }
                    }
                }
                transfer_idx += 1;
            }
        }

        // 保存帧
        const frame_filename = try std.fmt.allocPrint(allocator, "assets/transfer_frame_{d:0>3}.png", .{frame_idx});
        defer allocator.free(frame_filename);
        try image.save(allocator, frame_filename);

        if (frame_idx % 8 == 0) {
            std.debug.print("生成帧 {d}/{d}\n", .{ frame_idx + 1, num_frames });
        }
    }
}

// 辅助绘图函数
fn drawCelestialBody(image: *zignal.Image(zignal.Rgb), center_x: i32, center_y: i32, radius: i32, color: zignal.Rgb, width: usize, height: usize) void {
    var dy: i32 = -radius;
    while (dy <= radius) : (dy += 1) {
        var dx: i32 = -radius;
        while (dx <= radius) : (dx += 1) {
            const dist_sq = dx * dx + dy * dy;
            if (dist_sq <= radius * radius) {
                const px = center_x + dx;
                const py = center_y + dy;

                if (px >= 0 and px < @as(i32, @intCast(width)) and py >= 0 and py < @as(i32, @intCast(height))) {
                    const idx = @as(usize, @intCast(py)) * width + @as(usize, @intCast(px));
                    if (idx < image.data.len) {
                        // 添加渐变效果
                        const intensity = 1.0 - @sqrt(@as(f64, @floatFromInt(dist_sq))) / @as(f64, @floatFromInt(radius));
                        image.data[idx] = zignal.Rgb{
                            .r = @as(u8, @intFromFloat(@as(f64, @floatFromInt(color.r)) * intensity)),
                            .g = @as(u8, @intFromFloat(@as(f64, @floatFromInt(color.g)) * intensity)),
                            .b = @as(u8, @intFromFloat(@as(f64, @floatFromInt(color.b)) * intensity)),
                        };
                    }
                }
            }
        }
    }
}

fn drawPlanetOrbit(image: *zignal.Image(zignal.Rgb), radius_km: f64, view_range: f64, width: usize, height: usize, color: zignal.Rgb) void {
    const center_x = @as(i32, @intCast(width / 2));
    const center_y = @as(i32, @intCast(height / 2));
    const screen_radius = @as(i32, @intFromFloat(radius_km / view_range * @as(f64, @floatFromInt(width)) / 2.0));

    // 绘制圆形轨道
    var angle: f64 = 0.0;
    while (angle < 2.0 * math.pi) : (angle += 0.05) {
        const x = center_x + @as(i32, @intFromFloat(@as(f64, @floatFromInt(screen_radius)) * @cos(angle)));
        const y = center_y + @as(i32, @intFromFloat(@as(f64, @floatFromInt(screen_radius)) * @sin(angle)));

        if (x >= 0 and x < @as(i32, @intCast(width)) and y >= 0 and y < @as(i32, @intCast(height))) {
            const idx = @as(usize, @intCast(y)) * width + @as(usize, @intCast(x));
            if (idx < image.data.len) {
                image.data[idx] = color;
            }
        }
    }
}

fn drawTrajectoryPoint(image: *zignal.Image(zignal.Rgb), x: i32, y: i32, color: zignal.Rgb, width: usize, height: usize) void {
    const positions = [_][2]i32{
        [_]i32{ x, y },
        [_]i32{ x - 1, y },
        [_]i32{ x + 1, y },
        [_]i32{ x, y - 1 },
        [_]i32{ x, y + 1 },
    };

    for (positions) |pos| {
        if (pos[0] >= 0 and pos[0] < @as(i32, @intCast(width)) and pos[1] >= 0 and pos[1] < @as(i32, @intCast(height))) {
            const idx = @as(usize, @intCast(pos[1])) * width + @as(usize, @intCast(pos[0]));
            if (idx < image.data.len) {
                image.data[idx] = color;
            }
        }
    }
}

fn drawLine(image: *zignal.Image(zignal.Rgb), x1: i32, y1: i32, x2: i32, y2: i32, color: zignal.Rgb, width: usize, height: usize) void {
    const dx = @abs(x2 - x1);
    const dy = @abs(y2 - y1);
    const sx: i32 = if (x1 < x2) 1 else -1;
    const sy: i32 = if (y1 < y2) 1 else -1;
    var err = @as(i32, @intCast(dx)) - @as(i32, @intCast(dy));

    var x = x1;
    var y = y1;

    while (true) {
        if (x >= 0 and x < @as(i32, @intCast(width)) and y >= 0 and y < @as(i32, @intCast(height))) {
            const idx = @as(usize, @intCast(y)) * width + @as(usize, @intCast(x));
            if (idx < image.data.len) {
                image.data[idx] = color;
            }
        }

        if (x == x2 and y == y2) break;

        const e2 = 2 * err;
        if (e2 > -@as(i32, @intCast(dy))) {
            err -= @as(i32, @intCast(dy));
            x += sx;
        }
        if (e2 < @as(i32, @intCast(dx))) {
            err += @as(i32, @intCast(dx));
            y += sy;
        }
    }
}

fn addSpaceBackground(image: *zignal.Image(zignal.Rgb), width: usize, height: usize) void {
    // 添加一些"星星"
    var i: usize = 0;
    while (i < 200) : (i += 1) {
        const x = @as(usize, @intCast(@mod(@as(i32, @intCast(i * 1234567)), @as(i32, @intCast(width)))));
        const y = @as(usize, @intCast(@mod(@as(i32, @intCast(i * 7654321)), @as(i32, @intCast(height)))));
        const idx = y * width + x;
        if (idx < image.data.len) {
            image.data[idx] = zignal.Rgb{ .r = 200, .g = 200, .b = 255 };
        }
    }
}

fn printTransferStatistics(trajectory: []const Mission.TrajectoryPoint) !void {
    var transfer_points: usize = 0;
    var total_distance: f64 = 0.0;
    var max_distance: f64 = 0.0;
    var min_distance: f64 = std.math.inf(f64);

    for (trajectory) |point| {
        if (std.mem.eql(u8, point.body, "Transfer")) {
            transfer_points += 1;
            const distance = @sqrt(point.position.x() * point.position.x() + point.position.y() * point.position.y());
            total_distance += distance;
            max_distance = @max(max_distance, distance);
            min_distance = @min(min_distance, distance);
        }
    }

    if (transfer_points > 0) {
        const avg_distance = total_distance / @as(f64, @floatFromInt(transfer_points));

        std.debug.print("\n=== 转移轨道统计 ===\n", .{});
        std.debug.print("转移轨道点数: {d}\n", .{transfer_points});
        std.debug.print("平均距离太阳: {d:.1} km ({d:.3} AU)\n", .{ avg_distance, avg_distance / constants.au * 1000.0 });
        std.debug.print("最大距离太阳: {d:.1} km ({d:.3} AU)\n", .{ max_distance, max_distance / constants.au * 1000.0 });
        std.debug.print("最小距离太阳: {d:.1} km ({d:.3} AU)\n", .{ min_distance, min_distance / constants.au * 1000.0 });

        // 计算转移时间
        var first_time: f64 = 0.0;
        var last_time: f64 = 0.0;
        var found_first = false;

        for (trajectory) |point| {
            if (std.mem.eql(u8, point.body, "Transfer")) {
                if (!found_first) {
                    first_time = point.time;
                    found_first = true;
                }
                last_time = point.time;
            }
        }

        const transfer_duration = last_time - first_time;
        std.debug.print("转移时间: {d:.1} 天 ({d:.1} 个月)\n", .{ transfer_duration, transfer_duration / 30.0 });
    }
}
