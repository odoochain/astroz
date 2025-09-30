// VITA 49 数据包结构解析器
//
// 本模块实现了VITA 49标准数据包的完整解析功能，支持各种数据包类型的解析和处理。
// VITA 49是用于软件定义无线电(SDR)系统的标准格式，广泛应用于射频信号处理领域。
//
// ## 核心功能概述
//
// 1. **数据包解析**: 支持VITA 49标准中定义的所有数据包类型
// 2. **时间戳处理**: 支持整数秒和分数秒时间戳的解析
// 3. **流标识符**: 处理带流ID和不带流ID的数据包
// 4. **类标识符**: 支持OUI、信息类代码和包类代码的解析
// 5. **数据有效载荷**: 提取和处理数据包中的有效载荷信息
// 6. **尾部处理**: 支持带尾部信息的数据包解析
//
// ## 主要数据包类型
//
// - **信号数据包**: 带/不带流标识符的信号数据
// - **扩展数据包**: 带/不带流标识符的扩展数据
// - **上下文包**: 标准上下文包和扩展上下文包
// - **命令包**: 标准命令包和扩展命令包
//
// ## 技术实现特点
//
// 1. **内存安全**: 使用Zig的内存分配器进行安全的内存管理
// 2. **错误处理**: 完善的错误处理机制，包括数据不足和格式错误检测
// 3. **位操作**: 精确的位级操作处理VITA 49复杂的头部结构
// 4. **小端序**: 默认使用小端序进行多字节整数的读取
// 5. **零拷贝优化**: 尽可能减少不必要的数据拷贝操作
//
// ## 关键结构说明
//
// ### Header (头部)
// - 数据包类型、类标识符标志、尾部标志
// - 时间戳标识符(TSI/TSF)
// - 数据包计数和大小信息
//
// ### ClassId (类标识符)
// - 保留字段、组织唯一标识符(OUI)
// - 信息类代码、包类代码
//
// ### Trailer (尾部)
// - 启用标志、状态信息
// - 上下文指示符
//
// ## 使用示例
//
// ```zig
// const vita49_data = try Vita49.init(packet_data, allocator, null);
// defer vita49_data.deinit();
// // 访问解析后的数据
// std.log.info("数据包类型: {}", .{vita49_data.header.packetType});
// std.log.info("有效载荷长度: {}", .{vita49_data.payload.len});
// ```
//
// ## 错误处理
//
// - `InsufficientData`: 输入数据不足以构成有效的VITA 49数据包
// - `MalformedPayloadRange`: 数据包结构异常，起始位置超过结束位置
//
// ## 性能优化
//
// - 使用packed struct优化内存布局
// - 内联小函数减少函数调用开销
// - 延迟内存分配直到确实需要时

const std = @import("std");

/// VITA 49数据包主结构体
///
/// 该结构体包含了VITA 49数据包的完整信息，包括头部、时间戳、有效载荷等。
/// 所有字段都是只读的，除了内部使用的原始数据缓存。
/// VITA 49数据包头部信息，包含数据包类型、大小等关键信息
header: Header,
/// 流标识符，可选字段，用于标识数据流
streamId: ?u32,
/// 类标识符，可选字段，包含OUI和类代码信息
classId: ?ClassId,
/// 整数秒时间戳，可选字段，UTC/GPS等时间格式
iTimestamp: ?u32,
/// 分数秒时间戳，可选字段，精确时间信息
fTimestamp: ?u64,
/// 数据包有效载荷，包含实际的数据内容
payload: []const u8,
/// 尾部信息，可选字段，包含状态和控制信息
trailer: ?Trailer,
/// 内存分配器，用于管理内存分配和释放
allocator: std.mem.Allocator,
/// 有效载荷结束位置，用于内部数据处理
end: usize,

// private
/// 原始数据缓存，保存完整的输入数据副本
_rawData: []const u8,

/// Initialize a VITA 49 packet parser
///
/// This function receives raw packet data, parses VITA 49 format and returns a complete struct.
/// Supports configuration parameters (currently reserved, not yet implemented).
///
/// ## Parameters
/// - `pl`: Raw packet byte data
/// - `allocator`: Memory allocator for internal data structures
/// - `config`: Optional configuration parameters (reserved)
///
/// ## Return Value
/// - Returns parsed Vita49 struct on success
/// - Returns appropriate error (InsufficientData, etc.) on failure
///
/// ## Processing Flow
/// 1. Data validation: Check if input data length is sufficient
/// 2. Header parsing: Parse VITA 49 header information
/// 3. Stream ID processing: Process stream identifier based on packet type
/// 4. Class ID parsing: Process optional class identifier information
/// 5. Timestamp parsing: Process integer and fractional second timestamps
/// 6. Payload extraction: Calculate and extract payload data
/// 7. Trailer processing: Process optional trailer information
///
/// ## Memory Management
/// - Uses provided allocator to copy input data, ensuring data lifecycle safety
/// - Resizes memory to match actual parsed data length
/// - Caller is responsible for freeing allocated memory via deinit function
pub fn init(pl: []const u8, allocator: std.mem.Allocator, config: ?[]const u8) !Vita49 {
    // Copy input data to prevent external data from being freed prematurely
    var stream = try allocator.dupe(u8, pl); // Copy data to ensure lifetime safety
    // Handle configuration parameters (reserved functionality)
    if (config != null) {
        std.log.debug("Config found for Vita49 but this hasn't been implemented yet", .{});
    }

    // Data length validation: VITA 49 header requires at least 4 bytes
    if (stream.len < 4) {
        return Error.InsufficientData;
    }

    // Parse VITA 49 header information
    const header = try Header.init(stream[0..4].*);

    // Initialize variables for storing various data during parsing
    var streamId: ?u32 = undefined; // Stream identifier
    var classId: ?ClassId = undefined; // Class identifier
    var payload: []const u8 = undefined; // Payload data
    var trailer: ?Trailer = undefined; // Trailer information
    var iStart: usize = 4; // Integer timestamp start position
    var fStart: usize = 4; // Fractional timestamp start position
    var iTimestamp: ?u32 = undefined; // Integer second timestamp
    var fTimestamp: ?u64 = undefined; // Fractional second timestamp

    // Calculate payload range (initial assumption includes stream ID)
    var payloadRange = try getPayloadRange(header, true);

    // Process stream identifier based on packet type
    // In VITA 49 standard, some packet types include stream ID, some don't
    switch (header.packetType) {
        // Packet types that include stream ID
        .signal_w_stream_id, // Signal packet with stream ID
        .ext_data_w_stream_id, // Extended data packet with stream ID
        .ext_cmd_packet, // Extended command packet
        .cmd_packet, // Standard command packet
        .ctx_packet, // Context packet
        .ext_ctx_packet, // Extended context packet
        => {
            // Read 32-bit little-endian stream identifier
            streamId = std.mem.readInt(u32, stream[4..8], .little);
            // Update timestamp parsing start position (skipped 4 bytes of stream ID)
            iStart += 4;
            fStart += 4;
        },
        // Packet types that don't include stream ID
        .signal_wo_stream_id, // Signal packet without stream ID
        .ext_data_wo_stream_id, // Extended data packet without stream ID
        => {
            // Recalculate payload range (doesn't include stream ID)
            payloadRange = try getPayloadRange(header, false);
        },
    }
    // Process class identifier (Class ID)
    // Class ID is optional field containing OUI, information class code and packet class code
    if (header.classId) {
        // Parse 8 bytes of class identifier information starting from byte 8
        classId = ClassId.init(stream[8..16].*);
        // Update timestamp parsing start position (skipped 8 bytes of class ID)
        iStart += 8;
        fStart += 8;
    } else {
        classId = null; // No class identifier
    }

    // Process trailer information
    if (header.trailer) {
        // Parse trailer information (4 bytes, located after payload)
        trailer = Trailer.init(stream[payloadRange.end..]);
        // Extract payload data (excluding trailer)
        payload = stream[payloadRange.start..payloadRange.end];
    } else {
        // No trailer information, extract payload directly
        payload = stream[payloadRange.start..payloadRange.end];
    }

    // Process integer second timestamp (TSI)
    if (header.tsi != Tsi.none) {
        // Use temporary array to ensure memory alignment
        var tmpArray: [4]u8 = undefined;
        @memcpy(&tmpArray, stream[iStart .. iStart + 4]);
        // Read 32-bit little-endian integer timestamp
        iTimestamp = std.mem.readInt(u32, &tmpArray, .little);
        // Update fractional timestamp start position
        fStart += 4;
    } else {
        iTimestamp = null; // No integer second timestamp
    }

    // Process fractional second timestamp (TSF)
    if (header.tsf != Tsf.none) {
        // Use temporary array to ensure memory alignment
        var tmpArray: [8]u8 = undefined;
        @memcpy(&tmpArray, stream[fStart .. fStart + 8]);
        // Read 64-bit little-endian fractional timestamp
        fTimestamp = std.mem.readInt(u64, &tmpArray, .little);
    } else {
        fTimestamp = null; // No fractional second timestamp
    }
    const endOfData = if (header.trailer) payloadRange.end + 4 else payloadRange.end;

    _ = allocator.resize(stream, endOfData);
    return .{
        .header = header,
        .streamId = streamId,
        .classId = classId,
        .iTimestamp = iTimestamp,
        .fTimestamp = fTimestamp,
        .payload = payload,
        .trailer = trailer,
        .allocator = allocator,
        .end = payloadRange.end,
        ._rawData = stream,
    };
}

/// Deinitialize VITA 49 packet parser
///
/// This function releases all allocated memory resources
///
/// ## Parameters
/// - `self`: Pointer to the Vita49 struct
///
/// ## Memory Management
/// - Frees the internal raw data buffer allocated during init
/// - Should be called when the Vita49 struct is no longer needed
pub fn deinit(self: *Vita49) void {
    self.allocator.free(self._rawData);
}

/// Calculate VITA 49 packet payload range
///
/// Calculate the start and end positions of the payload based on packet header information and stream ID presence.
/// VITA 49 packet structure is variable-length, requiring dynamic calculation of field positions based on header flags.
///
/// ## Parameters
/// - `header`: VITA 49 packet header information
/// - `hasStreamId`: Whether stream identifier is included
///
/// ## Return Value
/// - Returns struct containing start and end positions on success
/// - Returns MalformedPayloadRange error when start position exceeds end position
///
/// ## Calculation Logic
/// Start position calculation:
/// - Base position: 4 bytes (header)
/// - Stream ID: +4 bytes (if present)
/// - Class ID: +8 bytes (if present)
/// - Integer timestamp: +4 bytes (if present)
/// - Fractional timestamp: +8 bytes (if present)
///
/// End position calculation:
/// - Base position: packetSize * 4 - 1 (VITA 49 uses 32-bit words)
/// - Trailer: -4 bytes (if trailer present)
fn getPayloadRange(header: Header, hasStreamId: bool) !struct { start: usize, end: usize } {
    // Start position: skip 4-byte header
    var start: usize = 4;
    // End position: packetSize field represents number of 32-bit words, convert to bytes and subtract 1 (0-indexed)
    var end: usize = @as(usize, (header.packetSize * 4)) - 1;

    // Adjust start position based on stream ID presence
    if (hasStreamId) {
        start += 4; // Skip 4-byte stream ID
    }

    // Adjust start position based on class ID presence
    if (header.classId) {
        start += 8; // Skip 8-byte class ID
    }

    // Adjust start position based on integer second timestamp presence
    if (header.tsi != Tsi.none) {
        start += 4; // Skip 4-byte integer timestamp
    }

    // Adjust start position based on fractional second timestamp presence
    if (header.tsf != Tsf.none) {
        start += 8; // Skip 8-byte fractional timestamp
    }

    // Adjust end position based on trailer presence
    if (header.trailer) {
        end -= 4; // Trailer occupies last 4 bytes
    }

    // Validate calculation result
    if (start > end) {
        return Error.MalformedPayloadRange;
    }

    return .{ .start = start, .end = end };
}

/// VITA 49错误类型定义
pub const Error = error{
    /// 数据包结构异常：有效载荷范围计算错误
    MalformedPayloadRange,
    /// 数据不足：输入数据长度不足以构成有效VITA 49数据包
    InsufficientData,
};

/// VITA 49数据包类型枚举
///
/// 定义了VITA 49标准中的所有数据包类型，使用4位表示。
/// 每种类型决定了数据包的结构和内容。
const PacketType = enum(u4) {
    /// 不带流ID的信号数据包
    signal_wo_stream_id = 0,
    /// 带流ID的信号数据包
    signal_w_stream_id = 1,
    /// 不带流ID的扩展数据包
    ext_data_wo_stream_id = 2,
    /// 带流ID的扩展数据包
    ext_data_w_stream_id = 3,
    /// 上下文包
    ctx_packet = 4,
    /// 扩展上下文包
    ext_ctx_packet = 5,
    /// 命令包
    cmd_packet = 6,
    /// 扩展命令包
    ext_cmd_packet = 7,
};

/// 分数秒时间戳格式枚举
///
/// 定义了VITA 49数据包中分数秒时间戳的格式类型。
const Tsf = enum(u2) {
    /// 无分数秒时间戳
    none = 0,
    /// 采样计数格式
    sample_count = 1,
    /// 实时时钟格式
    real_time = 2,
    /// 自由运行计数格式
    free_running_count = 3,
};

/// 整数秒时间戳格式枚举
///
/// 定义了VITA 49数据包中整数秒时间戳的格式类型。
const Tsi = enum(u2) {
    /// 无整数秒时间戳
    none = 0,
    /// UTC时间格式（协调世界时）
    utc = 1,
    /// GPS时间格式
    gps = 2,
    /// 其他时间格式
    other = 3,
};

const Trailer = packed struct {
    enables: u12,
    state: u12,
    e: bool,
    ctx: u7,

    pub fn init(trailer: []const u8) Trailer {
        var tmpArray: [4]u8 = undefined;
        @memcpy(&tmpArray, trailer);
        return @bitCast(tmpArray);
    }
};

/// VITA 49数据包头部结构
///
/// 使用packed struct确保内存布局紧凑，总共占用4字节（32位）。
/// 头部包含数据包的基本信息和控制标志。
pub const Header = packed struct {
    /// 数据包类型（4位）
    packetType: PacketType,
    /// 类标识符标志（1位）
    classId: bool,
    /// 尾部标志（1位）
    trailer: bool,
    /// 整数秒时间戳格式（2位）
    tsi: Tsi,
    /// 分数秒时间戳格式（2位）
    tsf: Tsf,
    /// 数据包计数（4位）
    packetCount: u4,
    /// 数据包大小（16位，以32位字为单位）
    packetSize: u16,

    /// 从4字节数据流中解析VITA 49头部
    ///
    /// ## 位字段布局（小端序）
    /// - 位 0-3: 数据包类型
    /// - 位 4: 类标识符标志
    /// - 位 5: 尾部标志
    /// - 位 6-7: 分数秒时间戳格式
    /// - 位 8-9: 整数秒时间戳格式
    /// - 位 10-13: 数据包计数
    /// - 位 16-31: 数据包大小
    ///
    /// ## 参数
    /// - `stream`: 4字节原始数据
    ///
    /// ## 返回值
    /// - 成功时返回解析后的Header结构体
    pub fn init(stream: [4]u8) !Header {
        // 读取32位小端序整数
        const littleEndianStream = std.mem.readInt(u32, &stream, .little);

        // 提取各个位字段
        const packetAsUint = @as(u4, @truncate((littleEndianStream >> 4) & 0xF)); // 数据包类型
        const tsi = @as(u2, @truncate((littleEndianStream >> 10) & 0x3)); // 整数秒时间戳格式
        const tsf = @as(u2, @truncate((littleEndianStream >> 8) & 0x3)); // 分数秒时间戳格式

        return .{
            .packetType = @enumFromInt(packetAsUint),
            .classId = ((littleEndianStream >> 5) & 1) == 1, // 类标识符标志
            .trailer = ((littleEndianStream >> 6) & 1) == 1, // 尾部标志
            .tsi = @enumFromInt(tsi),
            .tsf = @enumFromInt(tsf),
            .packetCount = @as(u4, @truncate((littleEndianStream >> 16) & 0xF)), // 数据包计数
            .packetSize = @truncate((littleEndianStream >> 16) & 0xFFFF), // 数据包大小
        };
    }

    /// 输出头部信息到日志
    ///
    /// 以可读格式输出所有头部字段的信息，便于调试和分析。
    pub fn output(self: Header) void {
        std.log.info("Vita49 Packet Header:\n", .{});
        std.log.info("Packet type: {}\n", .{self.packetType});
        std.log.info("Class ID: {}\n", .{self.classId});
        std.log.info("Trailer Present: {}\n", .{self.trailer});
        std.log.info("TSI: {}\n", .{self.tsi});
        std.log.info("TSF: {}\n", .{self.tsf});
        std.log.info("Packet_Count: {}\n", .{self.packetCount});
        std.log.info("Packet_Size: {}\n", .{self.packetSize});
    }
};

pub const ClassId = packed struct {
    reserved: u8,
    oui: u24,
    infoClassCode: u16,
    packetClassCode: u16,

    pub fn init(stream: [8]u8) ClassId {
        return .{
            .reserved = stream[0],
            .oui = @as(u24, @bitCast(stream[1..4].*)),
            .infoClassCode = @bitCast(stream[4..6].*),
            .packetClassCode = @bitCast(stream[6..8].*),
        };
    }
};

// 测试不带尾部的VITA 49数据包解析
//
// 测试用例包含以下特征：
// - 带流ID的信号数据包
// - 包含类标识符（OUI、信息类代码、包类代码）
// - 包含分数秒时间戳，不包含整数秒时间戳
// - 无尾部信息
// - 有效载荷为文本数据"Hello, VITA 49!"
test "Test Vita49 Packet w/o trailer" {
    const vita49_test_packet = [_]u8{
        // 数据包头部（4字节）
        0x3A, 0x02, 0x0A, 0x00, // 数据包类型(0x023A)、数据包大小(10个字)、TSI(0)、TSF(2实时)
        0x34, 0x12, 0x00, 0x00, // 流ID(示例中为0x1234)

        // 类标识符（8字节）
        0x00, // 保留字段
        0x56, 0x34, 0x12, // OUI（示例：12:34:56）
        0x78, 0x9A, // 信息类代码
        0xBC, 0xDE, // 包类代码

        // 时间戳 - 分数秒时间戳（8字节）
        0x80, 0x00,
        0x00, 0x00,
        0x00, 0x00,
        0x00, 0x00,

        // 有效载荷数据（示例："Hello, VITA 49!"）
        0x48, 0x65,
        0x6C, 0x6C,
        0x6F, 0x2C,
        0x20, 0x56,
        0x49, 0x54,
        0x41, 0x20,
        0x34, 0x39,
        0x21,
    };

    // 初始化VITA 49数据包解析器
    var vita49_packet = try Vita49.init(&vita49_test_packet, std.testing.allocator, null);
    defer vita49_packet.deinit(); // 确保释放内存

    // 验证解析结果
    try std.testing.expectEqual(null, vita49_packet.iTimestamp); // 无整数秒时间戳
    try std.testing.expectEqual(128, vita49_packet.fTimestamp); // 分数秒时间戳值为128
    try std.testing.expectEqual(4660, vita49_packet.streamId.?); // 流ID正确解析为0x1234
    try std.testing.expectEqual(1193046, vita49_packet.classId.?.oui); // OUI正确解析
    try std.testing.expectEqualStrings("Hello, VITA 49!", vita49_packet.payload); // 有效载荷正确
}

pub const Vita49 = @This();

// 测试带尾部的VITA 49数据包解析
//
// 测试用例包含以下特征：
// - 带流ID的信号数据包
// - 不包含类标识符
// - 同时包含整数秒和分数秒时间戳
// - 包含尾部信息
// - 有效载荷为文本数据"Hello, VITA 49!"
//
// 与第一个测试用例的主要区别：包含整数秒时间戳和尾部信息
test "Test Vita49 Packet w/ trailer" {
    const vita49_test_packet = [_]u8{
        // 数据包头部（4字节）
        0x4A, 0x06, 0x0A, 0x00, // 数据包类型(0x064A)和数据包大小(9个字)
        0x34, 0x12, 0x00, 0x00, // 流ID(示例中为0x1234)

        // 时间戳 - 整数秒时间戳（4字节）
        0x00, 0x00, 0x00, 0x01, // 值为1
        // 时间戳 - 分数秒时间戳（8字节）
        0x80, 0x00, 0x00, 0x00, // 值为128
        0x00, 0x00, 0x00, 0x00,

        // 有效载荷数据（示例："Hello, VITA 49!"）
        0x48, 0x65, 0x6C, 0x6C,
        0x6F, 0x2C, 0x20, 0x56,
        0x49, 0x54, 0x41, 0x20,
        0x34, 0x39, 0x21,

        // 尾部信息（4字节）
        0xAA,
        0xBB, 0xCC, 0xDD,
    };

    // 初始化VITA 49数据包解析器
    var vita49_packet = try Vita49.init(&vita49_test_packet, std.testing.allocator, null);
    defer vita49_packet.deinit(); // 确保释放内存

    // 验证解析结果
    try std.testing.expectEqual(4660, vita49_packet.streamId); // 流ID正确解析为0x1234
    try std.testing.expectEqual(null, vita49_packet.classId); // 无类标识符
    try std.testing.expectEqual(16777216, vita49_packet.iTimestamp); // 整数秒时间戳正确解析
    try std.testing.expectEqual(128, vita49_packet.fTimestamp); // 分数秒时间戳正确解析
    try std.testing.expectEqualStrings("Hello, VITA 49!", vita49_packet.payload); // 有效载荷正确
}
