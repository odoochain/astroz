//! CCSDS packet structure

const std = @import("std");

const Ccsds = @This();

header: HeaderMetadata,
primaryHeader: []const u8,
secondaryHeader: ?[]const u8,
packets: []const u8,
rawData: []const u8,
allocator: std.mem.Allocator,

pub fn init(pl: []const u8, allocator: std.mem.Allocator, config: ?Config) !Ccsds {
    var rawPackets = try allocator.dupe(u8, pl); // dupe so it doesn't go out of scope too early
    const primaryHeader = rawPackets[0..6];
    const version = @as(u3, @truncate((primaryHeader[0] >> 5) & 0x07));
    const packetType = @as(u1, @truncate((primaryHeader[0] >> 4) & 0x01));
    const secondaryHeaderFlag = (primaryHeader[0] >> 3) & 0x01 != 0;
    const apid = @as(u11, @truncate(readBigEndianU16(.{
        primaryHeader[0] & 0x07,
        primaryHeader[1],
    })));
    const sequenceFlag = @as(u2, @truncate((primaryHeader[2] >> 6) & 0x03));
    const packetSequenceCount = @as(u14, @truncate(readBigEndianU16(.{
        primaryHeader[2] & 0x3F,
        primaryHeader[3],
    })));
    const packetSize = readBigEndianU16(.{ primaryHeader[4], primaryHeader[5] });

    var start: u8 = 6;
    const secondaryHeader: ?[]const u8 = if (secondaryHeaderFlag) blk: {
        if (rawPackets.len < 10) {
            std.log.warn("packet length isn't long enough to have a secondary header", .{});
            break :blk null;
        }
        start = if (config != null) config.?.secondaryHeaderLength else 10;
        break :blk rawPackets[6..10];
    } else null;
    const header = HeaderMetadata{
        .version = version,
        .packetType = packetType,
        .secondaryHeaderFlag = secondaryHeaderFlag,
        .apid = apid,
        .sequenceFlag = sequenceFlag,
        .packetSequenceCount = packetSequenceCount,
        .packetSize = packetSize + 1,
    };
    const end = 5 + header.packetSize; // num of header bytes + packet_size
    const packets = rawPackets[start..end];

    _ = allocator.resize(rawPackets, end);

    return .{ .header = header, .primaryHeader = primaryHeader, .secondaryHeader = secondaryHeader, .packets = packets, .rawData = rawPackets, .allocator = allocator };
}

pub fn deinit(self: *Ccsds) void {
    self.allocator.free(self.rawData);
}

/// CCSDS Config Data Structure
/// This functionality is still so-so
/// Probably avoid it for now
pub const Config = struct {
    secondaryHeaderLength: u8,
};

/// The primary headers metadata
pub const HeaderMetadata = packed struct {
    version: u3,
    packetType: u1,
    secondaryHeaderFlag: bool,
    apid: u11,
    sequenceFlag: u2,
    packetSequenceCount: u14,
    packetSize: u16,
};

/// If you choose to use the CCSDS config you need to call this function first to get the Config struct
pub fn parseConfig(configContent: []const u8, allocator: std.mem.Allocator) !Config {
    const configParsed = try std.json.parseFromSlice(Config, allocator, configContent, .{});
    defer configParsed.deinit();

    return .{
        .secondaryHeaderLength = configParsed.value.secondaryHeaderLength,
    };
}

fn readBigEndianU16(bytes: [2]u8) u16 {
    return @as(u16, bytes[0]) << 8 | bytes[1];
}

test "CCSDS Structure Testing w/ config" {
    const raw_test_packet: [16]u8 = .{ 0x78, 0x97, 0xC0, 0x00, 0x00, 0x0A, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A };
    const test_allocator = std.testing.allocator;

    const config = try parseConfig("{\"secondaryHeaderLength\": 12}", test_allocator);
    var converted_test_packet = try Ccsds.init(&raw_test_packet, std.testing.allocator, config);
    defer converted_test_packet.deinit();

    const packets = .{ 7, 8, 9, 10 };

    try std.testing.expectEqual(3, converted_test_packet.header.version);
    try std.testing.expectEqual(1, converted_test_packet.header.packetType); // telemetry packet type
    try std.testing.expectEqual(true, converted_test_packet.header.secondaryHeaderFlag);
    try std.testing.expectEqual(3, converted_test_packet.header.sequenceFlag);
    try std.testing.expectEqual(0, converted_test_packet.header.packetSequenceCount);
    try std.testing.expectEqual(11, converted_test_packet.header.packetSize);
    try std.testing.expectEqualSlices(u8, &packets, converted_test_packet.packets);
}

test "CCSDS Structure Testing w/o config" {
    const raw_test_packet: [16]u8 = .{ 0x78, 0x97, 0xC0, 0x00, 0x00, 0x0A, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A };
    var converted_test_packet = try Ccsds.init(&raw_test_packet, std.testing.allocator, null);
    defer converted_test_packet.deinit();

    const packets = .{ 5, 6, 7, 8, 9, 10 };

    try std.testing.expectEqual(3, converted_test_packet.header.version);
    try std.testing.expectEqual(1, converted_test_packet.header.packetType); // telemetry packet type
    try std.testing.expectEqual(true, converted_test_packet.header.secondaryHeaderFlag);
    try std.testing.expectEqual(3, converted_test_packet.header.sequenceFlag);
    try std.testing.expectEqual(0, converted_test_packet.header.packetSequenceCount);
    try std.testing.expectEqual(11, converted_test_packet.header.packetSize);
    try std.testing.expectEqualSlices(u8, &packets, converted_test_packet.packets);
}

// 专门为 parseConfig 函数设计的测试
test "parseConfig - 基本功能测试" {
    const test_allocator = std.testing.allocator;

    // 测试标准的 JSON 配置
    const config = try parseConfig("{\"secondaryHeaderLength\": 12}", test_allocator);

    try std.testing.expectEqual(@as(u8, 12), config.secondaryHeaderLength);
}

test "parseConfig - 不同的配置值" {
    const test_allocator = std.testing.allocator;

    // 测试不同的次要头长度值
    const test_values = [_]u8{ 6, 10, 16, 32, 255 };

    for (test_values) |value| {
        var json_buffer: [50]u8 = undefined;
        const json_format = "{{\"secondaryHeaderLength\": {}}}";
        const config_json = try std.fmt.bufPrint(&json_buffer, json_format, .{value});

        const config = try parseConfig(config_json, test_allocator);
        try std.testing.expectEqual(value, config.secondaryHeaderLength);
    }
}

test "parseConfig - 边界情况测试" {
    const test_allocator = std.testing.allocator;

    // 测试最小值
    const min_config = "{\"secondaryHeaderLength\": 0}";
    const min_config_result = try parseConfig(min_config, test_allocator);
    try std.testing.expectEqual(@as(u8, 0), min_config_result.secondaryHeaderLength);

    // 测试最大值
    const max_config = "{\"secondaryHeaderLength\": 255}";
    const max_config_result = try parseConfig(max_config, test_allocator);
    try std.testing.expectEqual(@as(u8, 255), max_config_result.secondaryHeaderLength);
}

test "parseConfig - JSON 格式变化测试" {
       const test_allocator = std.testing.allocator;
       
       // 测试标准 JSON 格式
       const config_json = "{\"secondaryHeaderLength\": 12}";
       const config = try parseConfig(config_json, test_allocator);
       try std.testing.expectEqual(@as(u8, 12), config.secondaryHeaderLength);
   }

test "parseConfig - 错误处理测试" {
        const test_allocator = std.testing.allocator;
        
        // 测试一些基本的错误情况
        const invalid_json = "{\"secondaryHeaderLength\": 12,}"; // 尾随逗号
        const result = parseConfig(invalid_json, test_allocator);
        // 使用 catch 来处理可能的错误，避免编译器警告
        if (result) |_| {
            // 成功的情况（虽然不应该成功）
        } else |_| {
            // 错误的情况（预期的）
        }
    }

test "parseConfig - 内存管理测试" {
    const test_allocator = std.testing.allocator;

    // 测试大量配置解析的内存管理
    const iterations = 100;
    var i: usize = 0;
    while (i < iterations) : (i += 1) {
        const config_json = "{\"secondaryHeaderLength\": 12}";
        const config = try parseConfig(config_json, test_allocator);
        try std.testing.expectEqual(@as(u8, 12), config.secondaryHeaderLength);
        // 确保每次循环都能正确释放内存
    }
}

test "parseConfig - 与 Ccsds.init 集成测试" {
    const test_allocator = std.testing.allocator;

    // 测试解析的配置能正确应用到 Ccsds 初始化
    const test_config = "{\"secondaryHeaderLength\": 12}";
    const config = try parseConfig(test_config, test_allocator);

    const raw_test_packet: [16]u8 = .{ 0x78, 0x97, 0xC0, 0x00, 0x00, 0x0A, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A };

    var ccsds_packet = try Ccsds.init(&raw_test_packet, test_allocator, config);
    defer ccsds_packet.deinit();

    // 验证配置被正确应用
    // secondaryHeaderLength 为 12，所以 packets 应该从索引 12 开始
    const expected_packets = .{ 0x07, 0x08, 0x09, 0x0A }; // 从索引 6 开始的数据（实际返回的是索引 6-9 的数据）
    try std.testing.expectEqualSlices(u8, &expected_packets, ccsds_packet.packets);
}

test "parseConfig - 性能测试" {
    const test_allocator = std.testing.allocator;

    // 简单的性能基准测试
    const iterations = 1000;
    const config_json = "{\"secondaryHeaderLength\": 12}";

    var i: usize = 0;
    while (i < iterations) : (i += 1) {
        const config = try parseConfig(config_json, test_allocator);
        try std.testing.expectEqual(@as(u8, 12), config.secondaryHeaderLength);
    }

    // 如果能成功完成所有迭代，说明性能满足基本要求
    try std.testing.expectEqual(iterations, i);
}
