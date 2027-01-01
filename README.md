# BeamMobile — BeamNG.drive 安卓移植版

## 我们的要求 / 目标

把 U 盘 `E:\game` 里的 **BeamNG.drive v0.11.0.1**（2017 年 Windows 版，8.5 GB）做成可安装在安卓手机上的版本。

原版是闭源商业游戏，无引擎源码、强依赖 DirectX / FMOD / CEF / Steam，无法直接编译成 APK。因此确定的路线是：

> **用 Kotlin 从零重写一套移动端引擎，物理与几何数据直接解析 BeamNG 的 `.jbeam` 车辆资源。**

- 引擎：Kotlin + OpenGL ES 3.0 渲染 + 自研质点-弹簧软体物理（塑性变形 / 梁断裂 / 地面与凸体碰撞 / 整车驱动 / 转向 / 刹车）
- 适配：安卓触控 HUD、加速度计转向、生命周期、碰撞震动、性能分级
- 资源：直接吃 BeamNG 的 `.jbeam`（车辆节点/梁/质量/分组），不依赖 DAE/DDS 模型贴图
- 目标产物：可直接安装运行的 APK

## 当前进度

| 模块 | 状态 |
| --- | --- |
| `:engine` 纯 Kotlin JVM 核心 | **已实现**（宽松 JSON 解析、jbeam 装配、软体物理、场景障碍、JVM 验证程序） |
| `:app` 安卓应用层 | **待实现**（GLES 渲染、触控 HUD、传感器、SAF 导入 U 盘 zip） |
| 车辆资源裁剪打包 | 待实现 |
| APK 构建 | 待实现 |

引擎核心已用真实 BeamNG 车辆数据（如 `coupe.zip`，约 450 节点 / 2600+ 梁）跑通解析、装配与物理验证框架。

## 目录结构

```
BeamMobile/
├── settings.gradle.kts          # 包含 :engine 与 :app
├── build.gradle.kts             # AGP 8.13.2 + Kotlin 2.1.21
├── gradle.properties
├── engine/                      # 纯 Kotlin JVM 核心（无安卓依赖，可独立验证）
│   └── src/main/kotlin/beammobile/engine/
│       ├── Json.kt              # 宽松 JSON 解析器（注释/尾逗号/缺逗号）
│       ├── JBeam.kt             # jbeam 数据结构
│       ├── VehicleLoader.kt     # 从车辆 zip + common.zip 读取零件表
│       ├── VehicleAssembler.kt  # 按 slot 递归装配车辆，识别车轮分组
│       ├── SoftBodySim.kt       # XPBD 质点-弹簧软体物理 + 驱动/转向/碰撞
│       ├── Obstacles.kt         # 场景与凸体障碍（平地/撞墙/跳台）
│       └── Verify.kt            # JVM 验证程序（装配/静置/跌落/驾驶/转向/刹车/撞墙）
├── data/                        # 从 BeamNG 提取的引擎所需数据（约 9 MB，已随仓库提供）
│   ├── vehicles/                # 116 个只含 .jbeam 的车辆/道具 zip（保留原内部路径）
│   ├── lua/                     # 游戏 lua 脚本（319 个文件）
│   ├── config/                  # startup.ini / main.cs / integrity.json
│   └── assets-info.json
├── tools/
│   ├── trim_assets.py           # 从原版 content/vehicles 裁出 jbeam-only zip
│   └── split_game.py            # 将完整 game 目录无损分卷（供自行备份到私有存储）
└── app/                         # 安卓应用层（待实现）
```

## 环境要求与构建

- JDK 21（工程 target 17）
- Gradle 8.14.3（本机路径 `C:\Users\ASUS\WorkBuddy\.tools\gradle-8.14.3`，或用系统 Gradle）
- Android SDK platform 36 + build-tools（无 NDK 依赖）
- 首次在新环境需要在根目录新建 `local.properties` 指向本机 SDK：

  ```properties
  sdk.dir=<你的 Android SDK 路径>
  ```

- Gradle 下载镜像（如需要）：`https://mirrors.cloud.tencent.com/gradle/gradle-8.14.3-bin.zip`

### 验证引擎核心

仓库自带的 `data/vehicles` 已包含全部 116 个车辆的 `.jbeam`（含 `common.zip`），clone 下来即可直接验证：

```bash
gradle :engine:verifyVehicles --args="data/vehicles coupe"
```

如需从原版完整游戏重新提取数据：`python tools/trim_assets.py <原版 content/vehicles 路径> data`

## 重要说明

1. **本仓库含引擎源码 + 从 BeamNG 提取的 `.jbeam` / `lua` 等数据，不含原版可执行文件（`.exe` / `.dll`）、模型（`.dae`）或贴图（`.dds`）。** 引擎只依赖 jbeam/lua 即可运行；原游戏本体为 BeamNG GmbH 商业软件，请勿将完整游戏本体公开分发。如需把完整 8.5 GB 游戏搬到自己的私有云存储，可用 `tools/split_game.py` 无损分卷（每卷 < 2 GB）。
2. `local.properties`、构建产物、日志已被 `.gitignore` 忽略，换云端环境后需按上文重新配置 SDK 路径。
3. 换云端环境时，把本仓库 clone 下来即可获得全部源码、数据与说明，从 `:app` 模块继续开发。

## 关键实现备忘（接手必读）

- **车轮识别**：BeamNG 车轮节点分组为 `wheelhub_FL/FR/RL/RR`；轮胎由 `pressureWheels` 程序生成、没有显式节点，因此轮毂节点按轮胎半径参与地面碰撞。
- **`beamPrecompression`**：0.7~0.85 是预紧力设计，XPBD 中若按预压缩后的长度做刚性约束会瞬间拉塌车身 → 按原始几何距离建梁。
- **牵引力**：必须施加到整车节点；只给 4 个轮毂节点施力（约 18 kg）无法推动 1.1 吨的车。轮毂节点负责转向侧向抓地与刹车。
