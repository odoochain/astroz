const std = @import("std");

pub const Tle = @import("Tle.zig");
pub const Ccsds = @import("Ccsds.zig");
pub const Vita49 = @import("Vita49.zig");
pub const Datetime = @import("Datetime.zig");
pub const constants = @import("constants.zig");
pub const Parser = @import("parsers.zig").Parser;
pub const Spacecraft = @import("Spacecraft.zig");
pub const calculations = @import("calculations.zig");
pub const EquatorialCoordinateSystem = @import("EquatorialCoordinateSystem.zig");
pub const WorldCoordinateSystem = @import("WorldCoordinateSystem.zig");
pub const OrbitalMechanics = @import("OrbitalMechanics.zig");
pub const Mission = @import("Mission.zig");
pub const MonteCarlo = @import("MonteCarlo.zig");
pub const Spice = @import("Spice.zig");

// 条件性导入Fits模块，避免在直接测试时的CFITSIO依赖问题
pub const Fits = if (@import("builtin").is_test) void else @import("Fits.zig");

test {
    // 在测试环境中，只引用不需要外部依赖的模块
    if (@import("builtin").is_test) {
        _ = Tle;
        _ = Ccsds;
        _ = Vita49;
        _ = Datetime;
        _ = constants;
        _ = Parser;
        _ = Spacecraft;
        _ = calculations;
        _ = EquatorialCoordinateSystem;
        _ = WorldCoordinateSystem;
        _ = OrbitalMechanics;
        _ = Mission;
        _ = MonteCarlo;
        _ = Spice;
        // 跳过Fits模块，因为它需要CFITSIO依赖
    } else {
        // 正常构建模式下引用所有声明
        std.testing.refAllDecls(@This());
    }
}
