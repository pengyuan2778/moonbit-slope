# MoonBit Hackathon 2026 项目申报说明 — `moonbit-slope`

## 1. 项目名称

**`moonbit-slope`（模块名：`moonport/slope@0.1.0`，本地预提交占位命名空间）— 纯 MoonBit 岩土边坡稳定极限平衡分析引擎（圆弧 & 非圆弧复合滑面、Fellenius / Bishop / Janbu + $f_0$ / 严格 Spencer 法与 Newmark 屈服加速度）**

---

## 2. 项目简介

`moonbit-slope` 是一个 100% Clean-Room 纯 MoonBit 1.0 实现的 **2D 岩土工程边坡稳定极限平衡法（Limit Equilibrium Method, LEM）核心计算库与命令行工具集**，同时覆盖 **圆弧滑裂面** 与 **任意非圆弧 / 复合折线滑裂面**，完整实现四大经典条分法——**瑞典圆弧条分法（Fellenius / OMS）**、**简化毕肖普法（Bishop's Simplified，含严格 $m_\alpha \ge 0.2$ 物理有效性防护）**、**简化简布法（Janbu's Simplified + 官方经验修正系数 $f_0$）** 以及同时满足力平衡与力矩平衡的**严格斯宾塞法（Spencer's Rigorous Method, 1967 / 1973，求解耦合安全系数 $F_s$ 与条间力倾角 $\theta^*$，力/力矩闭合残差与力矩原点平移不变性误差均 $< 10^{-11}$）**。

引擎原生支持任意折线地形、任意多层 Mohr-Coulomb 地层（自动处理坡面尖灭 pinch-out）、浸润线孔隙水压力（$u = \gamma_w h_w$）与孔压比（$r_u$）、坡顶条形超载、坡顶充水张拉裂缝（$z_c, z_w$）、水平/竖向拟静力地震荷载（$k_h, k_v$）、**Newmark 滑块地震屈服加速度求解器（$F_s(k_y) = 1.0$）**、**地下水位升降敏感性扫描（`sweep_water_table`）**、`SI`（`m`/`kPa`/`kN·m⁻³`）与 `IMPERIAL`（`ft`/`psf`/`pcf`）严格物理单位不变性归一化（误差 `4.441e-16`）、原始字节多编码解析（`parse_slope_bytes` 支持 UTF-8 / UTF-8 BOM / UTF-16 LE BOM / UTF-16 BE BOM + CRLF，误差 `< 1e-15`），并提供 **3D 网格搜索 + Nelder-Mead 单纯形全局最危险滑弧优化**、**独立静力平衡审计证书（`SlopeAuditCertificate`）**、**加固方案对比回归门禁（`diff`）** 以及**零外部依赖离线 SVG 边坡剖面图 / Spencer 交汇曲线图 / HTML5 工程报告生成器**。

核心库仅依赖 `moonbitlang/core`（零第三方运行时依赖、零 C FFI），支持 **JavaScript (`js`)**、**WebAssembly GC (`wasm-gc`)** 与 **Native (`native`)** 三后端编译与一致运行，满足 `moonc >= 1.0.0-rc1`（已在 **`moonc v1.0.0-rc3+59b6157b9`** 全量验证通过）。

---

## 3. 项目方向与通用性说明

### 3.1 方向定位与通用抽象

项目面向 **科学计算与土木/岩土工程数值分析（Civil & Geotechnical Engineering Computation）** 方向。岩土边坡稳定性分析是公路/铁路路堤、水利土石坝、露天矿坑与市政基坑设计中的核心强制性验算环节。传统工程计算高度依赖闭源 Windows 桌面商业软件（如 GeoStudio SLOPE/W、Rocscience Slide2）或重型 Python/C++ 后端，难以直接以轻量、可审计、确定性的方式嵌入浏览器 Wasm 端审查平台或自动化 CI 工程校核流水线。

`moonbit-slope` 不绑定单一示例边坡或单一圆弧假设，而是构建了一套通用的二维岩土截面与极限平衡求解抽象：
- 同时支持 **圆弧滑裂面（`analyze_circle` / `search_critical_circle`）** 与 **任意多段折线 / 复合滑裂面（`analyze_noncircular`）**，消除“仅限圆弧假设”的工程短板（可精确求解软弱水平夹层、岩基折线滑动面等经典复合失稳模式）；
- 任意分段线性地表折线（支持左高右低 `LeftToRight` 与右高左低 `RightToLeft` 双向滑动自动检测，圆弧与非圆弧镜像对称误差均 `< 1e-12`）；
- 任意多层 Mohr-Coulomb 岩土体（按顶界折线分层，自动处理地层在坡面出露尖灭与水位线上下干/饱和重度分段积分）；
- 统一双单位体系（`SI` / `IMPERIAL`）与多字节编码（UTF-8 / UTF-8 BOM / UTF-16 LE BOM / UTF-16 BE BOM）严格 Fail-Closed 解析器（同时支持结构化 `.slope` 文本与严格 JSON 格式，1-based 行号报错）；
- 7 个经典文献与多灾种工程算例（`examples/fk77_dry.slope`、`examples/fk77_weak_layer.slope`、`examples/fk77_phreatic.slope`、`examples/fk77_phreatic_drained.slope`、`examples/acads_ex1a.slope`、`examples/high_ru.slope`、`examples/seismic_embankment.slope`，以及英制双胞胎算例 `examples/fk77_dry_imperial.slope` 与 Fredlund & Krahn 软弱夹层复合折线滑面 `benchmark_fk77_composite_slip`）。

### 3.2 带日期生态查重与相邻包对比（2026-12-28）

**查重回执（日期：`2026-12-28`）**：基于 `.moonbit-sdk-rc3` 本地索引全量扫描 **`4,936`** 个 `mooncakes.io` 在线包，并同步执行实时 GitHub `language:MoonBit` 概念与同义词检索（检索词：`slope, geotech, bishop, janbu, fellenius, morgenstern, spencer, mohr-coulomb, soil`）。检索结果为：`mooncakes.io` 中存在 **`0`** 个岩土边坡稳定或极限平衡求解相关包，GitHub `language:MoonBit` 仓库中存在 **`0`** 个同类项目。

以下为 MoonBit 现有工程/物理/地学相邻包的显式能力对比：

| 现有相邻包 / 仓库 | 核心定位 | 与 `moonbit-slope` 的实质差异 | 生态衔接与协同落地场景 |
|---|---|---|---|
| `SalmonAI99/fea.mbt` & `Derk2006new/SpanLab` | 结构桁架 / 刚架 / 有限元静力求解器 | 面向离散杆系/结构有限元位移与内力分析；不包含多层 Mohr-Coulomb 土体条分极限平衡、非圆弧软弱夹层滑面、浸润线孔隙水压积分、Spencer 耦合力/力矩求解或最危险滑弧搜索 | **桥台与路基协同校核**：在纯 MoonBit 土木工程流水线中，由 `Derk2006new/SpanLab` / `SalmonAI99/fea.mbt` 计算桥梁/挡墙上部结构反力并转换为坡顶 `SurchargeLoad`，交由 `moonbit-slope` 校核桥台边坡抗滑安全系数并生成联合 HTML 审查报告 |
| `ggx442/moonbit-sediment-model` | 海岸地貌动力学泥沙输运模型 | 聚焦水动力冲淤与泥沙搬运通量模拟；与岩土边坡抗剪强度、滑裂面静力平衡及安全系数搜索无重叠 | **河岸/海堤冲刷边坡联合评估**：泥沙模型预测坡脚冲刷后的新地表折线 `ground`，直接传入 `moonbit-slope` 重新搜索最危险滑弧并触发 `diff` 回归门禁 |
| `moonbitstack/moonphys@0.2.3` | 2D 刚体游戏物理引擎 | 面向游戏碰撞检测与刚体冲量积分；无连续土力学 Mohr-Coulomb 强度准则、静水孔压场或安全系数审计机制 | 定位完全互补：`moonphys` 服务交互式刚体物理仿真，`moonbit-slope` 服务确定性岩土工程静力安全校核 |

同时，`moonbit-slope` 可直接编译为 Wasm-GC（单次 7 算例全套求解与审计中位耗时仅 **`42.19 ms`**）或 Node CJS 模块（`js/api.mbt` + `tools/slope.cjs`），零外部运行时依赖即可嵌入 Web 岩土审图工具、边缘监测告警节点与 Git CI 设计变更审查流水线。

---

## 4. 预期使用场景（3 个端到端真实工程案例）

### 场景 1：岩土设计院标准基准复核、软弱夹层复合滑面与最危险滑弧优化（Fredlund & Krahn 1977 & ACADS EX1(a)）
- **为谁解决什么问题**：岩土工程师在交付施工图或验收新软件时，必须对照国际公认标准题（ACADS Donald & Giam 1989、Fredlund & Krahn 1977）验证圆弧与非圆弧复合滑面安全系数、英制/公制图纸单位一致性以及最危险滑弧收敛性。
- **端到端复现命令**：
  ```bash
  node tools/slope.cjs analyze examples/fk77_dry.slope
  node tools/slope.cjs analyze examples/fk77_dry_imperial.slope
  node tools/slope.cjs noncircular --slip fk77_composite examples/fk77_weak_layer.slope
  node tools/slope.cjs search --method bishop --slices 30 examples/acads_ex1a.slope
  ```
- **实测可复现输出**：
  - `examples/fk77_dry.slope`：Fellenius `1.9162`、Bishop `2.0692`、Janbu $F_0$ `1.8674` / $f_0 F_0$ `2.0113`、Spencer `2.0655`（$\theta^* = 14.20^\circ$，$|F_f - F_m| = 8.88 \times 10^{-16}$）；与英制 `examples/fk77_dry_imperial.slope` 对比漂移仅 **`4.441e-16`**。
  - `examples/fk77_weak_layer.slope` 非圆弧复合滑面（沿软弱黏土夹层水平滑移）：Janbu $f_0 F_0 = \mathbf{1.4141}$、Spencer $F_s = \mathbf{1.3933}$（$\theta^* = 10.20^\circ$），原点平移力矩不变性误差 `< 1e-11`，与独立 SciPy 预言机最大误差 **`1.65e-13`**。
  - `examples/acads_ex1a.slope` 全局搜索（3D 网格 + Nelder-Mead 精化）：Bishop $F_s = \mathbf{0.9888}$、Spencer $F_s = \mathbf{0.9881}$，与 Donald & Giam (1989) ACADS 裁判基准值（$\approx 1.00$）一致。

### 场景 2：边坡水平排水加固方案定量对比、地下水位敏感性曲线与 CI 回归门禁（`diff` + `drawdown` + 离线 HTML5 报告）
- **为谁解决什么问题**：边坡治理与水利大坝工程师需要定量评估地下水位升降（库水位骤降 / 水平排水降浸润线）对安全系数的影响曲线，并在设计变更 CI 中自动拦截导致安全系数下降的修改。
- **端到端复现命令**：
  ```bash
  node tools/slope.cjs diff examples/fk77_phreatic.slope examples/fk77_phreatic_drained.slope
  node tools/slope.cjs drawdown --offsets -4,-2,0,1,2 examples/fk77_phreatic.slope
  moon run cmd/render_report --target js > report.html
  ```
- **实测可复现输出**：
  - 排水加固后 Spencer $F_s$ 由 `1.5832` 提升至 `1.8402`（$\Delta F_s = \mathbf{+0.2570}$，**+16.23%**），滑裂面总孔隙水压力降低超 `400 kN/m`，门禁返回退出码 `0`（`within_gate: true`）；反向退化工况确定性返回退出码 `3`。
  - `drawdown` 5 组水位偏移扫描呈现严格单调稳定性变化（`monotone_decreasing_with_rise: true`），与 SciPy 预言机最大误差 **`1.241e-13`**。

### 场景 3：多灾种高速公路路堤抗震屈服加速度 $k_y$ 与负对照严格审计认证
- **为谁解决什么问题**：交通工程抗震审图团队需计算 Newmark 滑块位移分析所需的关键屈服加速度 $k_y$（满足 $F_s(k_h = k_y) = 1.0$），并在无商业软件授权的 Linux CI 或浏览器环境中，对双层土 + 浸润线 + 坡顶交通超载（20 kPa）+ 充水张拉裂缝（$z_c = 1.5\text{ m}, z_w = 0.75\text{ m}$）+ 拟静力地震（$k_h = 0.15, k_v = 0.05$）复杂断面完成独立静力平衡认证与离线剖面出图。
- **端到端复现命令**：
  ```bash
  node tools/slope.cjs yield-accel --method spencer examples/fk77_phreatic.slope
  node tools/slope.cjs audit --strict-normal --min-fs 1.15 examples/seismic_embankment.slope
  node tools/slope.cjs render-svg --mode section --search --out section.svg --exclusive examples/seismic_embankment.slope
  ```
- **实测可复现输出**：
  - `yield-accel` 精确求解得 `fk77_dry` $k_y = \mathbf{0.422500}$、饱和 `fk77_phreatic` $k_y = \mathbf{0.227032}$（$|F_s(k_y) - 1.0| = 1.82 \times 10^{-14}$，相对 SciPy `brentq` 误差 **`1.32e-14`**）。
  - `examples/seismic_embankment.slope` 4 方法全部收敛（Spencer `1.2002`，$\theta^* = 22.99^\circ$），所有条块 $N' > 0$ 且 $|\sum F_x|, |\sum F_y|, |\sum M_c| < 10^{-11}$，退出码 `0`；而坡脚高摩擦角触发 $m_\alpha = 0.1447 < 0.2$ 的负对照算例被审计确定性拦截（`certified: false`，退出码 `3`）。

---

## 5. 拟实现的核心功能与验证边界

### 5.1 核心模块与已落地功能（In-Spec Core Scope）

- `types.mbt` & `sha256.mbt`：完整归一化 SI 岩土数据结构（圆弧、非圆弧复合滑面、屈服加速度、水位扫描、审计与对比结构体）、显式 `SlopeError`（1-based 行号诊断）、`ToJson` 序列化与纯 MoonBit FIPS PUB 180-4 SHA-256 摘要器。
- `parser.mbt`：`parse_slope`（自动识别 `.slope` 文本与严格 JSON）、`parse_slope_bytes`（支持 UTF-8 / UTF-8 BOM / UTF-16 LE BOM / UTF-16 BE BOM 原始字节流并严格拦截非法序列）、`serialize_slope`（支持 `SI` / `Imperial` 导出）与 `validate_profile`。
- `geometry.mbt` & `solver.mbt`：圆弧-地表精确二次求交、坡顶张拉裂缝截断、4 步复合梯形多层/水位线积分及质心 $y_{\text{cg}}$、内置保护型 Brent-Dekker 求根器与 4 大极限平衡求解器（`solve_fellenius`、`solve_bishop`、`solve_janbu`、`solve_spencer`、`analyze_circle`）。
- `noncircular.mbt`：任意分段线性 / 复合滑裂面切片离散（`slice_noncircular`，精确保留全部折点零削角误差）、非圆弧 Janbu Simplified + $f_0$（`solve_janbu_noncircular`）、广义非圆弧严格 Spencer 法（`solve_spencer_noncircular` / `analyze_noncircular`）以及含力矩原点平移不变性验证的 `audit_noncircular`。
- `sensitivity.mbt`：Newmark 地震屈服加速度求解器 `solve_yield_acceleration` 与地下水位升降敏感性扫描 `sweep_water_table`。
- `search.mbt` & `benchmarks.mbt`：`default_search_bounds`、`search_critical_circle`（3D 网格扫描 + 连续 Nelder-Mead 单纯形精化 + 入口/出口约束）以及 7 个内置标准算例 + Fredlund & Krahn 复合滑面 `benchmark_fk77_composite_slip`。
- `audit.mbt` & `viz.mbt`：独立 8 步求积与笛卡尔静力平衡复验 `audit_analysis`、快照门禁 `diff_analyses`，以及纯离线 `render_cross_section_svg`、`render_spencer_curve_svg`、`render_report_html`。
- `js/api.mbt`、`tools/slope.cjs`、`cmd/*`、`examples/public_consumer/`：Node CJS 导出（Schema `moonbit.slope.v1`）、10 子命令 CLI（`analyze`/`noncircular`/`search`/`yield-accel`/`drawdown`/`benchmarks`/`audit`/`diff`/`render-svg`/`render-html`）、4 个可运行 `cmd/*` 演示程序及 3 后端独立外部消费者验证。

### 5.2 实测验证指标（`moonc v1.0.0-rc3+59b6157b9`）

完整验证数据记录于 `VALIDATION.md`：
- **三后端单元测试、对抗测试与文档测试**：**`61 / 61 PASS` × 3 后端**（`js`、`wasm-gc`、`native`，`--deny-warn` 零告警），含 `README.mbt.md` 中 **6** 个 `mbt check` 可执行文档测试及 `advanced_adversarial_test.mbt` 中 19 项非圆弧、$k_y$、水位扫描、UTF-16 LE/BE BOM 与 P0-5 负对照审计测试。
- **独立 Python 3 + NumPy/SciPy (`scipy.optimize.brentq`) 对照验证（`verification/verify_oracle.py`）**：覆盖 7 个圆弧算例 × 4 法 + 非圆弧复合软弱夹层滑面（误差 **`1.65e-13`**）+ 2 组 Newmark 屈服加速度 $k_y$（误差 **`1.32e-14` / `2.03e-14`**）+ 5 偏移水位扫描（误差 **`1.241e-13`**），全局最大 $F_s$ 绝对误差 **`1.716e-13`**（远优于 `< 1e-11` 目标），最大 Spencer 倾角误差 **`2.278e-11°`**，三后端交叉漂移 **`1.030e-13`**，SI 与 Imperial 物理单位漂移 **`4.441e-16`**，UTF-16 LE/BE BOM 字节漂移 **`< 1e-15`**。
- **CLI 契约与打包门禁**：`tools/ci-consumers.py` **36 / 36** 子进程契约全过（含 `noncircular`、`yield-accel`、`drawdown`、UTF-16 LE/BE BOM  parity 及 $m_\alpha < 0.2$ 负对照退出码 `3`）；`tools/ci-package.py` 校验真实 `moon package` 归档（含 `PROPOSAL.md`、`tools/bench_perf.py`、`noncircular.mbt`、`sensitivity.mbt`）并拦截 **9 / 9** 恶意变异归档；`tools/ci-public-consumer.py` 3 后端完全一致。
- **实测 Release 性能（`tools/bench_perf.py`，`cmd/audit_suite` 7 算例全套 4 法+审计，5 次中位数）**：**JS `77.46 ms`**、**Wasm-GC `42.19 ms`**、**Native `31.06 ms`**。
- **零禁用原语与零盲忽略**：全部非测试 `.mbt` 源码中 `.unwrap()` / `panic()` / `abort()` / `todo()` / `Err(_) => ()` / `_ => ()` 出现次数均为 **`0`**。

### 5.3 规范外非目标边界（Out-of-Spec Non-Goals）

在完整覆盖 2D 圆弧与任意非圆弧/复合滑裂面极限平衡核心规范的前提下，以下**规范外独立领域扩展**明确不在本项目目标范围内：
1. 三维（3D）各向异性土体柱体边坡稳定分析；
2. 连续介质有限元强度折减法（SSR-FEM）或弹塑性大变形岩土本构（如 Cam-Clay / Hardening Soil）；
3. 瞬态非饱和 Richards 渗流偏微分方程 CFD 耦合求解器；
4. 桌面交互式 CAD 图形界面编辑器及闭源商业加密工程文件格式（如 `.gsz` / `.slmd`）逆向解码。

---

## 6. 项目原创性说明

本项目所有 MoonBit 源代码（`types.mbt`、`sha256.mbt`、`parser.mbt`、`geometry.mbt`、`solver.mbt`、`noncircular.mbt`、`sensitivity.mbt`、`search.mbt`、`benchmarks.mbt`、`audit.mbt`、`viz.mbt`、`js/api.mbt`、`cmd/*/*.mbt`、`examples/public_consumer/main.mbt`）、测试套件、Node.js CLI 与验证脚本均为作者从零编写的 **100% Clean-Room 原创纯 MoonBit 实现**，不拷贝任何商业软件或开源 C/Python/GPL 岩土代码库源码。

---

## 7. 依赖与参考项目说明

- **运行时依赖**：仅依赖官方标准库 `moonbitlang/core`（`core/json`、`core/math`、`core/string`）；零第三方 Mooncakes 依赖、零 C FFI、零运行时 Python/Node 数值依赖。
- **规范与数据三级溯源（详见 `SOURCES.md` 与 `NOTICE`）**：
  - **Tier 1（原创作品）**：全部 MoonBit 源码、多灾种地震路堤算例（`examples/seismic_embankment.slope`）、水平排水加固变体（`examples/fk77_phreatic_drained.slope`）及英制单位不变性双胞胎算例（`examples/fk77_dry_imperial.slope`）。
  - **Tier 2（公有领域规范）**：NIST FIPS PUB 180-4 SHA-256 常量与测试向量（美国联邦政府公有领域作品，17 U.S.C. § 105）。
  - **Tier 3（公开文献事实重编码与科学公式）**：Fellenius (1927)、Bishop (1955)、Janbu (1954/1956)、Newmark (1965)、Spencer (1967/1973) 经典极限平衡与抗震屈服方程，以及 Fredlund & Krahn (1977, *Can. Geotech. J.* 14(3):429-439) 与 ACADS Donald & Giam (1989) 公开几何/岩土参数表的独立 `.slope` 重编码。
- **离线验证工具隔离声明**：`verification/verify_oracle.py` 仅在本地与 CI 离线测试阶段调用外部 Python 3 + NumPy/SciPy，未链接、未拷贝、未随 Mooncakes 核心库打包分发。
- **项目许可证**：逐字节安装 OSI 官方 **Apache License, Version 2.0** 原文（`LICENSE`，11,358 B LF，`.gitattributes` 锁定 `eol=lf`，SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`），在 `tools/verify-package.py` 与 `verification/verify_oracle.py` 中强制逐字节校验。

---

## 8. GitHub 仓库、Mooncakes 包与提交记录

- **GitHub 仓库 URL（本地预提交占位）**：`https://github.com/moonport/moonbit-slope`
- **Mooncakes 包状态**：`moonport/slope@0.1.0` 当前为**本地预提交占位命名空间**，尚未发布至 `mooncakes.io`；待绑定真实提交账号并完成 `moon publish` 正式发布后，方提供对应命名空间的包安装指令与在线文档地址。
- **提交记录与 CI 门禁**：本地 `main` 分支采用分阶段清晰提交记录（12 个可追溯提交覆盖许可证脚手架、核心圆弧求解器、优化与基准、可视化、单元测试、演示与导出、工具链与 SciPy 预言机、非圆弧/屈服加速度/水位扫描/UTF-16 BOM 与 61 项对抗测试升级、基准级文档与最终预检对齐），配套 `.github/workflows/ci.yml` 12 步全自动 CI 门禁（`moonc >= 1.0.0-rc1` 版本门禁、`moon fmt --check`、`.mbti` 快照对比、`moon check --target all --deny-warn`、3 后端 61 项测试、3 后端 Release 编译、`tools/bench_perf.py` 性能基准、`moon package` + 9 变异体拦截、36 项 CLI 契约、3 后端外部消费者、`cmd/*` 可执行验证与独立 Python/NumPy/SciPy 预言机校验）。
