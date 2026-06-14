# AstroZ 库模块系统指南

## 概述

`lib.zig` 是 AstroZ 天文计算库的核心入口文件，负责统一管理所有功能模块的导出和依赖关系。该文件采用模块化设计思想，为整个库提供了清晰的架构基础和灵活的扩展能力。

## 文件结构

### 1. 模块导入与导出

```zig
// 轨道动力学模块
pub const Tle = @import("Tle.zig");                    // TLE（两行轨道要素）解析
pub const Ccsds = @import("Ccsds.zig");                // CCSDS 数据包处理
pub const Vita49 = @import("Vita49.zig");              // VITA 49 数据包处理

// 时间与坐标系统
pub const Datetime = @import("Datetime.zig");           // 日期时间处理
pub const EquatorialCoordinateSystem = @import("EquatorialCoordinateSystem.zig"); // 赤道坐标系
pub const WorldCoordinateSystem = @import("WorldCoordinateSystem.zig");         // 世界坐标系

// 航天器与任务
pub const Spacecraft = @import("Spacecraft.zig");       // 航天器模型
pub const Mission = @import("Mission.zig");              // 任务规划
pub const OrbitalMechanics = @import("OrbitalMechanics.zig"); // 轨道力学计算

// 数据处理与工具
pub const Parser = @import("parsers.zig").Parser;       // 通用解析器
pub const calculations = @import("calculations.zig");     // 计算工具函数
pub const constants = @import("constants.zig");         // 物理常数

// 高级功能
pub const MonteCarlo = @import("MonteCarlo.zig");       // 蒙特卡洛模拟
pub const Spice = @import("Spice.zig");                  // SPICE 工具包接口
```

### 2. 条件导入机制

```zig
// 条件性导入Fits模块，避免在直接测试时的CFITSIO依赖问题
pub const Fits = if (@import("builtin").is_test) void else @import("Fits.zig");
```

该设计解决了以下问题：
- **开发环境**：完整功能，支持FITS文件处理
- **测试环境**：跳过外部依赖，提高测试效率
- **CI/CD环境**：避免复杂的外部库安装

### 3. 测试适配器

```zig
test {
    if (@import("builtin").is_test) {
        // 测试环境：只引用不需要外部依赖的模块
        _ = Tle; _ = Ccsds; _ = Vita49; // ... 基础模块
    } else {
        // 正常构建模式下引用所有声明
        std.testing.refAllDecls(@This());
    }
}
```

## 模块功能详解

### 轨道数据处理模块

| 模块名 | 功能描述 | 主要用途 |
|--------|----------|----------|
| Tle | 两行轨道要素解析 | 卫星轨道预测、TLE格式处理 |
| Ccsds | CCSDS数据包处理 | 航天器遥测数据解析 |
| Vita49 | VITA 49数据包处理 | 射频信号数据处理 |

### 坐标与时间系统

| 模块名 | 功能描述 | 主要用途 |
|--------|----------|----------|
| Datetime | 日期时间处理 | 时间转换、历法计算 |
| EquatorialCoordinateSystem | 赤道坐标系 | 天文坐标转换 |
| WorldCoordinateSystem | 世界坐标系 | 图像坐标映射 |

### 航天器动力学

| 模块名 | 功能描述 | 主要用途 |
|--------|----------|----------|
| Spacecraft | 航天器模型 | 航天器状态建模 |
| Mission | 任务规划 | 飞行任务设计 |
| OrbitalMechanics | 轨道力学计算 | 轨道设计与分析 |

### 高级分析工具

| 模块名 | 功能描述 | 主要用途 |
|--------|----------|----------|
| MonteCarlo | 蒙特卡洛模拟 | 不确定性分析、统计模拟 |
| Spice | SPICE工具包接口 | 行星际导航、星历查询 |
| Fits | FITS文件处理 | 天文图像数据处理 |

## 使用示例

### 基础使用

```zig
const astro = @import("astroz");

// TLE数据处理
const tle = try astro.Tle.fromString(line1, line2);

// 轨道计算
const orbit = astro.OrbitalMechanics.propagate(tle, time);

// 坐标转换
const equatorial = astro.EquatorialCoordinateSystem.fromEcliptic(ecliptic_coords);
```

### 高级分析

```zig
// 蒙特卡洛分析
const mc = astro.MonteCarlo.init(allocator);
defer mc.deinit();

const results = try mc.analyze(orbit_params, 10000);

// 任务规划
const mission = astro.Mission{
    .departure_date = departure,
    .arrival_date = arrival,
    .delta_v = delta_v,
};
```

## 编译流程中的角色

### 1. 模块解析阶段
```
lib.zig → 模块导入 → 依赖分析 → 编译顺序确定
```

### 2. 条件编译阶段
```
构建模式检测 → 条件导入执行 → 外部依赖检查 → 模块可用性确认
```

### 3. 测试执行阶段
```
test块执行 → 模块引用检查 → 依赖验证 → 测试覆盖率统计
```

## 设计优势

### 1. 模块化架构
- **高内聚**：每个模块功能单一明确
- **低耦合**：模块间依赖关系清晰
- **可扩展**：新模块易于集成

### 2. 开发友好
- **统一接口**：所有模块通过lib.zig统一访问
- **条件编译**：支持不同构建环境
- **测试便利**：隔离外部依赖，加速开发

### 3. 性能优化
- **按需导入**：只编译需要的模块
- **编译时优化**：Zig编译器进行激进优化
- **零成本抽象**：高级特性不带来运行时开销

## 最佳实践

### 模块使用建议

1. **基础轨道计算**：使用 `Tle` + `OrbitalMechanics`
2. **数据处理**：使用 `Ccsds` 或 `Vita49` + `Parser`
3. **坐标转换**：使用 `EquatorialCoordinateSystem` 或 `WorldCoordinateSystem`
4. **高级分析**：使用 `MonteCarlo` + `Spice`
5. **任务设计**：使用 `Mission` + `Spacecraft`

### 性能注意事项

1. **内存管理**：合理使用分配器，及时释放资源
2. **模块选择**：只导入需要的模块，减少编译时间
3. **条件编译**：充分利用Zig的条件编译特性
4. **错误处理**：使用Zig的错误处理机制，确保代码健壮性

## 总结

`lib.zig` 作为AstroZ库的核心组织文件，体现了现代软件工程的模块化设计理念。它不仅提供了清晰的功能划分和统一的访问接口，还通过智能的条件导入机制解决了复杂依赖管理问题，为天文计算应用的开发提供了坚实的基础。