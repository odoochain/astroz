# AstroZ 构建说明

## 项目简介
AstroZ是一个用Zig编写的航天动力学库，提供轨道力学、坐标转换、FITS文件处理等功能。

## 构建环境要求
- Zig编译器（主分支版本）
- Windows操作系统
- vcpkg包管理器（用于zlib依赖）
- 网络代理（用于下载依赖包）

## 依赖项
本项目依赖以下外部库：
- **cfitsio**: FITS文件处理库
- **zlib**: 压缩库（通过vcpkg提供）
- **zignal**: Zig信号处理库

## 构建步骤

### 1. 环境准备
确保已安装vcpkg并配置zlib库：
```powershell
# vcpkg安装路径（示例）
D:\tools\scoop\apps\vcpkg\current\installed\x64-windows
```

### 2. 网络依赖问题解决
由于网络连接问题，需要手动处理cfitsio依赖：

#### 2.1 下载依赖包
```powershell
# 设置代理（如果需要）
$env:HTTPS_PROXY="http://127.0.0.1:10808"
$env:HTTP_PROXY="http://127.0.0.1:10808"

# 下载arrufat/cfitsio
 curl -L -o cfitsio.tar.gz https://github.com/arrufat/cfitsio/archive/9a7161ff41600aaa28fd040989294fb60a58df38.tar.gz -x http://127.0.0.1:10808

# 下载HEASARC/cfitsio
curl -L -o cfitsio-4.6.2.tar.gz https://github.com/HEASARC/cfitsio/archive/refs/tags/cfitsio-4.6.2.tar.gz -x http://127.0.0.1:10808
```

#### 2.2 解压到本地目录
```powershell
# 创建依赖目录
mkdir -p deps/cfitsio
mkdir -p deps/heasarc-cfitsio

# 解压源码
tar -xf cfitsio.tar.gz -C deps/cfitsio --strip-components=1
tar -xf cfitsio-4.6.2.tar.gz -C deps/heasarc-cfitsio --strip-components=1
```

#### 2.3 修改构建配置
需要修改以下文件以使用本地依赖：

**build.zig.zon**:
```json
{
    "dependencies": {
        "cfitsio": {
            "path": "deps/cfitsio"
        }
    }
}
```

**deps/cfitsio/build.zig.zon**:
```json
{
    "dependencies": {
        "cfitsio": {
            "path": "../heasarc-cfitsio"
        }
    }
}
```

**deps/cfitsio/build.zig**:
在构建配置中添加vcpkg的zlib路径：
```zig
// 使用vcpkg的zlib
const zlib_prefix = "D:/tools/scoop/apps/vcpkg/current/installed/x64-windows";
lib.addLibraryPath(.{ .cwd_relative = zlib_prefix ++ "/lib" });
lib.addIncludePath(.{ .cwd_relative = zlib_prefix ++ "/include" });
lib.linkSystemLibrary("zlib");
```

### 3. 执行构建
```powershell
zig build
```

### 4. 运行测试
```powershell
zig build test
```

## 构建输出
- 库文件：`zig-out/lib/astroz.lib`
- 文档：`zig-out/doc/`

## 故障排除

### 常见问题
1. **zlib找不到**: 确保vcpkg路径正确，zlib.lib文件存在
2. **网络超时**: 使用代理或手动下载依赖包
3. **测试失败**: 部分测试可能需要网络连接，不影响核心库功能

### 文件结构
```
deps/
├── cfitsio/          # arrufat的cfitsio Zig包装
└── heasarc-cfitsio/  # 原始的HEASARC cfitsio C库
```

## 清理
构建完成后可清理临时文件：
```powershell
rm cfitsio.tar.gz
rm cfitsio-4.6.2.tar.gz
```

## 注意事项
- 本项目使用本地依赖解决网络问题，不适用于CI/CD环境
- 定期更新依赖包以确保安全性
- 在团队开发中建议使用私有包仓库