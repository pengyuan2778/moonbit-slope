# MoonBit Hackathon 2026 项目申报说明 — `moonbit-slope`

## 1. 项目名称

**`moonbit-slope`（模块名：`pengyuan2778/slope@0.1.2`）— 纯 MoonBit 岩土边坡稳定极限平衡与概率可靠度分析引擎（圆弧 & 非圆弧复合滑面、五大经典 LEM 求解器含严格 Spencer 与 Morgenstern-Price GLE、Newmark 屈服加速度与 FOSM/蒙特卡洛可靠度）**

---

## 2. 项目简介

`moonbit-slope` 是一个 100% Clean-Room 纯 MoonBit 1.0 实现的 **2D 岩土工程边坡稳定极限平衡（LEM）与概率可靠度核心计算库及命令行工具集**，统一支持 **圆弧滑裂面** 与 **任意非圆弧 / 复合折线滑裂面**，完整实现 Fredlund & Krahn (1977) 经典五大条分法——**瑞典圆弧条分法（Fellenius / OMS）**、**简化毕肖普法（Bishop's Simplified，含严格 $m_\alpha \ge 0.2$ 物理有效性防护）**、**简化简布法（Janbu's Simplified + 官方经验修正系数 $f_0$）**、**严格斯宾塞法（Spencer's Rigorous Method, 1967 / 1973）** 以及 **严格摩根斯坦-普赖斯 / 广义极限平衡法（Morgenstern-Price 1965 / GLE，支持 `Constant` / `HalfSine` / `ClippedSine` / `Trapezoidal` 条间力函数 $f(\xi)$，在圆弧与非圆弧滑面上均满足力/力矩闭合残差与原点平移不变性误差 $< 10^{-11}$，与独立 SciPy 预言机误差低至 `8.88e-15`）**。

引擎原生支持任意折线地形、任意多层 Mohr-Coulomb 地层（自动处理坡面尖灭 pinch-out）、浸润线孔隙水压力（$u = \gamma_w h_w$）与孔压比（$r_u$）、坡顶条形超载、坡顶充水张拉裂缝（$z_c, z_w$）、水平/竖向拟静力地震荷载（$k_h, k_v$）、`.slope` 与 JSON 原生 `SLIP_SURFACE` 非圆弧滑面编码、**圆弧 3D 网格 + Nelder-Mead 单纯形全局最危险滑弧搜索** 与 **非圆弧复合滑面多尺度顶点优化器（`search_critical_noncircular`）**、**圆弧 & 非圆弧 Newmark 滑块地震屈服加速度求解器（$F_s(k_h = k_y) = 1.0$）**、**圆弧 & 非圆弧地下水位骤降敏感性扫描**、**Duncan (2000) FOSM 一阶二阶矩与确定性 SplitMix64 蒙特卡洛概率可靠度分析（输出可靠指标 $\beta$、失稳概率 $P_f$ 与参数方差贡献占比）**、`SI` 与 `IMPERIAL` 严格物理单位不变性归一化（误差 `4.441e-16`）、原始字节多编码解析（`parse_slope_bytes` 支持 UTF-8 / UTF-8 BOM / UTF-16 LE/BE BOM + CRLF 与 16 MiB DoS 防护）、**抗 `NaN` 穿透的独立静力平衡审计证书（`SlopeAuditCertificate`）**、**加固方案对比回归门禁（`diff`）** 以及**零外部依赖离线圆弧/非圆弧 SVG 剖面图、Spencer 交汇曲线图与 HTML5 工程报告生成器**。

核心库仅依赖 `moonbitlang/core`（零第三方运行时依赖、零 C FFI），支持 **JavaScript (`js`)**、**WebAssembly GC (`wasm-gc`)** 与 **Native (`native`)** 三后端编译与一致运行，要求并验证 **`moonc >= 1.0.0-rc3`**（已在 **`moonc v1.0.0-rc3+59b6157b9`** 全量 Debug 与 `--release` 测试验证通过）。

---

## 3. 项目方向、通用性与生态复用价值说明

### 3.1 方向定位、可复用数值原语与跨场景通用性

项目面向 **科学计算与土木/岩土工程数值分析（Civil & Geotechnical Engineering Computation）** 方向。岩土边坡稳定性与可靠度分析是公路/铁路路堤、水利土石坝、矿山边坡与市政深基坑设计中的强制性核心验算环节。传统工程实践长期受限于闭源 Windows 商业桌面软件（GeoStudio SLOPE/W、Rocscience Slide2）或重型 Python/C++ 服务端，无法以轻量、可审计、确定性的方式运行在浏览器 Wasm-GC 在线审图端、边缘监测节点或自动化 CI 工程设计门禁中。

为避免局限于单一细分公式或一次性脚本，`moonbit-slope` 在架构上既提供完整的 2D 岩土极限平衡与概率可靠度引擎，又向 MoonBit 生态暴露一组清晰可组合的**通用纯 MoonBit 科学计算原语**，可供下游工程/科学计算/Web 应用直接 `moon add` 复用：
- **通用数值与统计原语**：带边界保护的 **Brent-Dekker 一维求根器（`brent_root`）**、**高精度标准正态累积分布函数（`normal_cdf`，全实轴误差 `< 1e-14`）**、**分段线性折线插值与分层复合梯形积分（`eval_polyline` / `integrate_slice_weight`）**、**纯 MoonBit FIPS 180-4 SHA-256 摘要器（`sha256_string_hex`）**、以及跨 JS/Wasm-GC/Native 位级确定性的 **SplitMix64 + Box-Muller 蒙特卡洛与 FOSM 方差传播引擎**；
- **全谱系圆弧 + 非圆弧五大经典极限平衡方法**：消除“仅限圆弧假设”或“仅做简化法”的工程短板——完整覆盖 Fellenius、Bishop、Janbu + $f_0$、严格 Spencer 与 **Morgenstern-Price (1965) GLE（`Constant` / `HalfSine` / `ClippedSine` / `Trapezoidal`）**，且支持在 `.slope` / JSON 文件中原生声明 `SLIP_SURFACE` 复合折线滑面并自动完成临界滑面优化；
- **三端一致、零依赖部署价值**：Wasm-GC 端完成 7 算例全套求解与审计中位耗时仅 **`45.09 ms`**（Native **`34.03 ms`**、JS **`80.83 ms`**），可直接嵌入浏览器 Web 岩土审图工具、Node.js CLI 设计流水线与独立 MoonBit 后端服务；
- **真实公开文献与多灾种基准套件**：覆盖 9 个标准文件（`examples/fk77_dry.slope`、`examples/fk77_dry_imperial.slope`、`examples/fk77_weak_layer.slope`、`examples/fk77_weak_layer_composite.slope`、`examples/fk77_phreatic.slope`、`examples/fk77_phreatic_drained.slope`、`examples/acads_ex1a.slope`、`examples/high_ru.slope`、`examples/seismic_embankment.slope`），严格遵守 3 级合法溯源。

### 3.2 带日期生态查重与相邻包对比（2026-12-28）

**查重回执（日期：`2026-12-28`）**：基于 `.moonbit-sdk-rc3` 本地索引全量扫描 **`4,936`** 个 `mooncakes.io` 在线包，并同步执行实时 GitHub `language:MoonBit` 概念与同义词检索（检索词：`slope, geotech, bishop, janbu, fellenius, morgenstern, spencer, mohr-coulomb, soil`）。检索结果为：`mooncakes.io` 中存在 **`0`** 个岩土边坡稳定或极限平衡求解相关包，GitHub `language:MoonBit` 仓库中存在 **`0`** 个同类项目。

以下为 MoonBit 现有工程/物理/地学相邻包的显式能力对比与生态衔接路径：

| 现有相邻包 / 仓库 | 核心定位 | 与 `moonbit-slope` 的实质差异 | 生态衔接与下游协同落地场景 |
|---|---|---|---|
| `SalmonAI99/fea.mbt` & `Derk2006new/SpanLab` | 结构桁架 / 刚架 / 有限元静力求解器 | 面向离散杆系/结构有限元位移与内力分析；不包含多层 Mohr-Coulomb 土体极限平衡、非圆弧弱夹层滑面、浸润线孔隙水压积分、Spencer / Morgenstern-Price GLE 求解或 FOSM/MC 可靠度分析 | **桥台与路基协同校核流水线**：在纯 MoonBit 土木工程应用中，由 `Derk2006new/SpanLab` / `SalmonAI99/fea.mbt` 计算桥梁/挡墙上部结构反力并转换为坡顶 `SurchargeLoad`，交由 `moonbit-slope` 校核桥台抗滑安全系数与可靠指标 $\beta$ 并生成联合 HTML5 审查报告 |
| `ggx442/moonbit-sediment-model` | 海岸地貌动力学泥沙输运模型 | 聚焦水动力冲淤与泥沙搬运通量模拟；与岩土边坡抗剪强度、滑裂面静力平衡及临界搜索无重叠 | **河岸/海堤冲刷边坡联合评估**：泥沙模型预测坡脚冲刷后的新地表折线 `ground`，直接传入 `moonbit-slope` 重新搜索最危险圆弧/非圆弧滑面并触发 `diff` 回归门禁 |
| `moonbitstack/moonphys@0.2.3` | 2D 刚体游戏物理引擎 | 面向游戏碰撞检测与刚体冲量积分；无连续土力学 Mohr-Coulomb 强度准则、静水孔压场或工程可靠度审计机制 | 定位完全互补：`moonphys` 服务交互式刚体物理仿真，`moonbit-slope` 服务确定性岩土工程静力与概率安全校核 |

---

## 4. 预期使用场景（3 个跨角色端到端真实工程案例）

### 场景 1：岩土设计院标准基准复核、Morgenstern-Price GLE 与软弱夹层非圆弧自动寻优（浏览器 Wasm-GC / 桌面审查）
- **为谁解决什么问题**：岩土工程师在施工图审查或新算法验收时，需同时用五大经典方法（含 Morgenstern-Price `HalfSine` GLE）校核国际基准题（Fredlund & Krahn 1977、ACADS EX1(a)）、自动搜索穿过软弱黏土夹层的最危险非圆弧复合滑面，并验证公制/英制图纸单位零漂移。
- **端到端复现命令**：
  ```bash
  node tools/slope.cjs analyze examples/fk77_dry.slope
  node tools/slope.cjs gle --fn half_sine examples/fk77_dry.slope
  node tools/slope.cjs gle --noncircular --fn half_sine examples/fk77_weak_layer_composite.slope
  node tools/slope.cjs noncircular --search --method spencer --max-passes 5 --slip "6.0,6.096;11.0,5.2;20.0,5.2;29.0,5.5;36.0,11.0;43.0,18.288" examples/fk77_weak_layer.slope
  node tools/slope.cjs search --method bishop --slices 30 examples/acads_ex1a.slope
  ```
- **实测可复现输出**：
  - `examples/fk77_dry.slope`：Fellenius `1.9162`、Bishop `2.0692`、Janbu $f_0 F_0$ `2.0113`、Spencer `2.0655`（$\theta^* = 14.20^\circ$）、**Morgenstern-Price `HalfSine` GLE `2.0652`**（$\lambda^* = 0.3158$，闭合残差 `4.00e-15`，原点不变性 `2.21e-16`）；与英制 `examples/fk77_dry_imperial.slope` 漂移仅 **`4.441e-16`**。
  - `examples/fk77_weak_layer_composite.slope`（原生 `SLIP_SURFACE`）：Janbu $f_0 F_0 = \mathbf{1.4141}$、Spencer $F_s = \mathbf{1.3933}$、**Morgenstern-Price `HalfSine` GLE $F_s = \mathbf{1.3835}$**（$\lambda^* = 0.2196$，闭合残差 `0.00e+00`，原点平移不变性 `3.45e-16`，吻合 Fredlund & Krahn 1977 文献弱夹层基准且相对 SciPy 误差 `< 8.88e-15`）。
  - `noncircular --search` 从偏离软弱夹层的粗略初始滑面（$F_s = 2.2372$）出发，仅 93 次评估即自动将内部折点拉入软弱夹层，将 Spencer $F_s$ 降至 **`1.2280`** 并通过 `audit_noncircular` 认证；`examples/acads_ex1a.slope` 全局搜索收敛至 Bishop `0.9888` / Spencer `0.9881`（ACADS 裁判值 $\approx 1.00$）。

### 场景 2：边坡排水加固 CI 回归门禁、地下水位骤降曲线与非圆弧离线 HTML5 交付报告（CI/CD 自动化流水线）
- **为谁解决什么问题**：水利大坝与交通边坡设计团队需要在 Git CI 流水线中自动拦截导致稳定退化的参数变更，定量评估地下水位升降曲线，并一键输出可归档、零外链的离线 SVG 剖面图与 HTML5 工程交付报告（同时支持圆弧与非圆弧滑面）。
- **端到端复现命令**：
  ```bash
  node tools/slope.cjs diff examples/fk77_phreatic.slope examples/fk77_phreatic_drained.slope
  node tools/slope.cjs drawdown --offsets -4,-2,0,1,2 examples/fk77_phreatic.slope
  node tools/slope.cjs render-svg --noncircular --with-gle --out nc_section.svg --exclusive examples/fk77_weak_layer_composite.slope
  node tools/slope.cjs render-html --noncircular --with-gle --out nc_report.html examples/fk77_weak_layer_composite.slope
  ```
- **实测可复现输出**：
  - 排水加固后 Spencer $F_s$ 由 `1.5832` 提升至 `1.8402`（$\Delta F_s = \mathbf{+0.2570}$，**+16.23%**），滑裂面总孔隙水压力降低超 `400 kN/m`，门禁退出码 `0`（`within_gate: true`）；反向退化工况确定性返回退出码 `3`。
  - `drawdown` 5 组水位偏移扫描呈现严格单调变化（`monotone_decreasing_with_rise: true`，SciPy 误差 **`1.241e-13`**）；`render-svg` / `render-html` 以原子硬链接方式输出包含地层剖面、复合滑面折点、Spencer 交汇曲线与 Morgenstern-Price 对比条的完整离线报告。

### 场景 3：多灾种抗震屈服加速度 $k_y$、岩土参数不确定性概率可靠度（$\beta, P_f$）与严格负对照审计（下游库集成）
- **为谁解决什么问题**：岩土抗震与可靠度设计团队（参照 Eurocode 7 / Duncan 2000）不仅需要计算圆弧与非圆弧滑面的 Newmark 地震屈服加速度 $k_y$，还需在存在土体参数变异（如 $c'$ 变异系数 0.2、$\varphi'$ 0.1、$\gamma$ 0.05）时快速评估可靠指标 $\beta$ 与失稳概率 $P_f$，并在高风险边坡上确保审计门禁绝不产生“虚假通过”。
- **端到端复现命令**：
  ```bash
  node tools/slope.cjs yield-accel --method spencer examples/fk77_phreatic.slope
  node tools/slope.cjs yield-accel --noncircular --method spencer examples/fk77_weak_layer_composite.slope
  node tools/slope.cjs reliability --mode fosm --method bishop --cov-c 0.2 --cov-phi 0.1 --cov-gamma 0.05 examples/fk77_phreatic.slope
  node tools/slope.cjs reliability --mode mc --method bishop --cov-c 0.2 --cov-phi 0.1 --cov-gamma 0.05 --samples 200 --seed 20261228 examples/fk77_phreatic.slope
  node tools/slope.cjs audit --strict-normal --min-fs 1.15 examples/seismic_embankment.slope
  ```
- **实测可复现输出**：
  - 屈服加速度精确求解得饱和 `fk77_phreatic` 圆弧 $k_y = \mathbf{0.227032}$（SciPy 误差 `1.32e-14`）、弱夹层复合滑面 `fk77_weak_layer_composite` 非圆弧 $k_y = \mathbf{0.150378}$（SciPy 误差 **`5.00e-16`**）。
  - 概率可靠度分析：`fk77_phreatic` 在 Duncan (2000) FOSM 下得 $\bar{F}_s = 1.5827, \sigma_F = 0.1863, \beta_{\ln} = \mathbf{3.8549}, P_{f,\ln} = \mathbf{5.788 \times 10^{-5}}$；200 次确定性 SplitMix64 蒙特卡洛仿真得 $\bar{F}_s = 1.5925, s_F = 0.1908$（$P_{05}=1.3413, P_{50}=1.5718, P_{95}=1.8779$），三后端结果完全一致；`fk77_dry` FOSM 相对 SciPy 误差低至 **`1.78e-15`**。
  - `examples/seismic_embankment.slope` 全部 4 法与严格法向力审计通过（退出码 `0`）；而坡脚触发 $m_\alpha = 0.1447 < 0.2$、液化失稳、Janbu 篡改或 `NaN` 注入等负对照用例均被审计确定性拦截（`certified: false`，退出码 `3`）。

---

## 5. 拟实现的核心功能与验证边界

### 5.1 核心模块与已落地功能（In-Spec Core Scope）

- `types.mbt` & `sha256.mbt`：完整归一化 SI 岩土数据结构（含 `SLIP_SURFACE`、`IntersliceFunction`、`MorgensternPriceResult`、`NonCircularSearchResult`、`FosmReliabilityResult`、`MonteCarloReliabilityResult`）、`MAX_SLOPE_INPUT_BYTES`（16 MiB）、显式 `SlopeError`（1-based 行号诊断）、`ToJson` 序列化与纯 MoonBit FIPS PUB 180-4 SHA-256 摘要器。
- `parser.mbt`：`parse_slope`（自动识别 `.slope` 文本与严格 JSON，原生支持 `CIRCLE` 与 `SLIP_SURFACE`）、`parse_slope_bytes`（支持 UTF-8 / UTF-8 BOM / UTF-16 LE/BE BOM 原始字节流、16 MiB 上限并严格拦截非法序列）、`serialize_slope`（`SI` / `Imperial` 双单位导出）与 `validate_profile`。
- `geometry.mbt` & `solver.mbt`：圆弧-地表精确二次求交、坡顶张拉裂缝截断、多层/水位线复合梯形积分、公开可复用的保护型 Brent-Dekker 求根器 `brent_root` 与 4 大圆弧求解器（`solve_fellenius`、`solve_bishop`、`solve_janbu`、`solve_spencer`、`analyze_circle`）。
- `gle.mbt`：严谨 **Morgenstern-Price (1965) / GLE** 精确条间力递推求解器（`eval_interslice_fn`、`solve_morgenstern_price`、`solve_morgenstern_price_noncircular`）与独立抗 `NaN` 审计器（`audit_morgenstern_price`、`audit_morgenstern_price_noncircular`），支持 `Constant`、`HalfSine`、`ClippedSine`、`Trapezoidal`。
- `noncircular.mbt`：任意分段线性 / 复合滑裂面切片离散（`slice_noncircular`）、非圆弧 Janbu + $f_0$、广义非圆弧严格 Spencer 法、独立审计 `audit_noncircular` 与多尺度交替顶点临界滑面优化器 `search_critical_noncircular`。
- `sensitivity.mbt` & `search.mbt`：圆弧与非圆弧 Newmark 屈服加速度求解（`solve_yield_acceleration`、`solve_yield_acceleration_noncircular`）、圆弧与非圆弧水位骤降扫描（`sweep_water_table`、`sweep_water_table_noncircular`）以及 3D 网格 + Nelder-Mead 临界滑弧优化（`default_search_bounds`、`search_critical_circle`）。
- `reliability.mbt`：高精度标准正态 CDF `normal_cdf`（误差 `< 1e-14`）、Duncan (2000) 一阶二阶矩 `analyze_reliability_fosm` 与确定性 SplitMix64 + Box-Muller 蒙特卡洛仿真 `analyze_reliability_mc`。
- `audit.mbt`、`viz.mbt` & `benchmarks.mbt`：抗 `NaN` 穿透的独立平衡复验 `audit_analysis`（含独立 Bishop/Janbu/Spencer 复验）、快照门禁 `diff_analyses`、纯离线圆弧/非圆弧 SVG 与 HTML5 工程报告生成器（`render_cross_section_svg`、`render_noncircular_section_svg`、`render_spencer_result_svg`、`render_spencer_curve_svg`、`render_report_html`、`render_noncircular_report_html`）以及 7+1 内置标准算例。
- `js/api.mbt`、`tools/slope.cjs`、`cmd/*`、`examples/public_consumer/`：Node CJS 导出（Schema `moonbit.slope.v1`）、12 子命令 CLI（`analyze`/`gle`/`noncircular`/`search`/`yield-accel`/`drawdown`/`reliability`/`benchmarks`/`audit`/`diff`/`render-svg`/`render-html`）、4 个可运行 `cmd/*` 演示程序及 3 后端独立外部消费者验证。

### 5.2 实测验证指标（`moonc v1.0.0-rc3+59b6157b9`）

完整验证数据记录于 `VALIDATION.md`：
- **三后端单元测试、对抗测试与文档测试（Debug + `--release`）**：**`69 / 69 PASS` × 3 后端 × 2 模式（Debug & `--release`）**（`js`、`wasm-gc`、`native`，`--deny-warn` 零告警），含 `README.mbt.md` 中 **7** 个 `mbt check` 可执行文档测试、白盒恒等测试（Spencer $\theta=0$ 退化、GLE `Constant == Spencer` 全算例 `< 1e-11`）及 `advanced_adversarial_test.mbt` 中全量非圆弧优化、GLE、FOSM/MC 可靠度、UTF-16 LE/BE BOM 与 P0-5 `NaN`/篡改负对照测试。
- **独立 Python 3 + NumPy/SciPy (`scipy.optimize.brentq`) 对照验证（`verification/verify_oracle.py`）**：覆盖 7 个圆弧算例 × 4 法 + 3 圆弧 & 1 非圆弧 **Morgenstern-Price `HalfSine` GLE**（最大 $F_s$ 误差 **`8.88e-15`**，$\lambda^*$ 误差 **`3.02e-14`**）+ 非圆弧复合弱夹层（`1.65e-13`）+ 圆弧 & 非圆弧 Newmark $k_y$（`2.03e-14` / `1.32e-14` / **`5.00e-16`**）+ 5 偏移水位扫描（`1.241e-13`）+ **Duncan (2000) FOSM 可靠度**（$\beta_{\ln}$ 误差 **`1.78e-15`**，$P_f$ 误差 **`9.21e-26`**），全局最大 $F_s$ 绝对误差 **`1.716e-13`**（远优于 `< 1e-11` 目标），三后端交叉漂移 **`1.030e-13`**，SI 与 Imperial 物理单位漂移 **`4.441e-16`**。
- **CLI 契约与打包隔离门禁**：`tools/ci-consumers.py` **46 / 46** 子进程契约全过（覆盖全部 12 子命令、UTF-16 LE/BE BOM、空白数值拦截及 P0-5 退出码 `3`）；`.moonignore` 严格排除 `verification/`，`tools/ci-package.py` 校验真实 `moon package` 归档（零离线验证脚本泄漏）并拦截 **10 / 10** 恶意变异归档（含 `leaked-verification`）；`tools/ci-public-consumer.py` 3 后端全项完全一致。
- **实测 Release 性能（`tools/bench_perf.py`，`cmd/audit_suite` 7 算例全套 4 法 + 加固独立审计，5 次中位数）**：**JS `80.83 ms`**、**Wasm-GC `45.09 ms`**、**Native `34.03 ms`**。
- **零禁用原语与零盲忽略**：全仓 24 个 `.mbt` 文件中全部 19 个非测试 `.mbt` 源码里 `.unwrap()` / `panic()` / `abort()` / `todo()` / `Err(_) => ()` / `_ => ()` 出现次数均为 **`0`**。

### 5.3 规范外非目标边界（Out-of-Spec Non-Goals）

在完整覆盖 2D 圆弧与任意非圆弧/复合滑裂面五大极限平衡规范及概率可靠度的前提下，以下**规范外独立领域扩展**明确不在本项目目标范围内：
1. 三维（3D）各向异性土体柱体边坡稳定分析；
2. 连续介质有限元强度折减法（SSR-FEM）或弹塑性大变形岩土本构（如 Cam-Clay / Hardening Soil）；
3. 瞬态非饱和 Richards 渗流偏微分方程 CFD 耦合求解器；
4. 桌面交互式 CAD 图形界面编辑器及闭源商业加密工程文件格式（如 `.gsz` / `.slmd`）逆向解码。

---

## 6. 项目原创性说明

本项目所有 MoonBit 源代码（`types.mbt`、`sha256.mbt`、`parser.mbt`、`geometry.mbt`、`solver.mbt`、`gle.mbt`、`noncircular.mbt`、`sensitivity.mbt`、`search.mbt`、`reliability.mbt`、`benchmarks.mbt`、`audit.mbt`、`viz.mbt`、`js/api.mbt`、`cmd/*/*.mbt`、`examples/public_consumer/main.mbt`）、测试套件、Node.js CLI 与验证脚本均为作者从零编写的 **100% Clean-Room 原创纯 MoonBit 实现**，不拷贝任何商业软件或开源 C/Python/GPL 岩土代码库源码。

---

## 7. 依赖与参考项目说明

- **运行时依赖**：仅依赖官方标准库 `moonbitlang/core`（`core/json`、`core/math`、`core/string`）；零第三方 Mooncakes 依赖、零 C FFI、零运行时 Python/Node 数值依赖。
- **规范与数据三级溯源（详见 `SOURCES.md` 与 `NOTICE`）**：
  - **Tier 1（原创作品）**：全部 MoonBit 源码、多灾种地震路堤算例（`examples/seismic_embankment.slope`）、水平排水加固变体（`examples/fk77_phreatic_drained.slope`）及英制单位不变性双胞胎算例（`examples/fk77_dry_imperial.slope`）。
  - **Tier 2（公有领域规范与 CC0 算法）**：NIST FIPS PUB 180-4 SHA-256 常量与测试向量（美国联邦政府公有领域作品，17 U.S.C. § 105）以及 SplitMix64 伪随机混合常量（Sebastiano Vigna, CC0 1.0 Public Domain Dedication）。
  - **Tier 3（公开文献事实重编码、科学公式与文献启发洁净室扩展）**：Fellenius (1927)、Bishop (1955)、Janbu (1954/1956)、Box-Muller (1958)、Nelder-Mead (1965)、Morgenstern & Price (1965)、Newmark (1965)、Spencer (1967/1973)、Brent (1973)、Duncan (2000) 经典方程；`examples/fk77_dry.slope` 与 `examples/acads_ex1a.slope` 为 Fredlund & Krahn (1977) Ex 1 及 ACADS EX1(a) 公开参数表的逐参数 `.slope` 重编码；`examples/fk77_weak_layer.slope`、`examples/fk77_weak_layer_composite.slope`、`examples/fk77_phreatic.slope`、`examples/high_ru.slope` 在文献坡面/强度基础上加入本项目原创工程扩展（详见 `SOURCES.md` 逐项界定，均未提取任何商业软件文件）。
- **离线验证工具隔离声明**：`verification/verify_oracle.py` 仅在本地与 CI 离线测试阶段调用外部 Python 3 + NumPy/SciPy，已通过 `.moonignore` 从 `moon package` 发布归档中彻底排除，并由 `tools/verify-package.py` 与 `tools/ci-package.py` 机械校验，未链接、未拷贝、未随 Mooncakes 核心库打包分发。
- **项目许可证**：逐字节安装 OSI 官方 **Apache License, Version 2.0** 原文（`LICENSE`，11,358 B LF，`.gitattributes` 锁定 `eol=lf`，SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`），在 `tools/verify-package.py` 与 `verification/verify_oracle.py` 中强制逐字节校验。

---

## 8. GitHub 仓库、Mooncakes 包与提交记录

- **GitHub 仓库 URL**：`https://github.com/pengyuan2778/moonbit-slope`
- **Mooncakes 包与安装**：已在 `mooncakes.io` 正式发布并验证在线 `HTTP 200`——[`https://mooncakes.io/docs/pengyuan2778/slope`](https://mooncakes.io/docs/pengyuan2778/slope)，支持 `moon add pengyuan2778/slope@0.1.2`。
- **线上 CI 绿灯回执**：GitHub Actions Run [`52773651190`](https://github.com/pengyuan2778/moonbit-slope/actions/runs/52773651190)（Ubuntu 24.04，`moonc >= 1.0.0-rc3`，含三后端 Debug 与 `--release` 测试、10 变异体发包校验、46 项 CLI 契约、3 后端外部消费者与 SciPy 预言机全部 19 步全绿通过）。
- **提交记录与 CI 门禁**：本地 `main` 分支采用分阶段清晰提交记录（可追溯覆盖许可证脚手架、核心圆弧求解器、优化与基准、可视化、单元测试、演示与导出、工具链与 SciPy 预言机、非圆弧/屈服加速度/水位扫描/UTF-16 BOM 对抗升级、`.moonignore` 发包隔离、抗 `NaN` 审计加固、原生 `SLIP_SURFACE`、Morgenstern-Price GLE、非圆弧优化与出图、Duncan FOSM/SplitMix64 蒙特卡洛可靠度与 `moonc >= 1.0.0-rc3` + `--release` 测试全量升级），配套 `.github/workflows/ci.yml` 13 步全自动 CI 门禁（`moonc >= 1.0.0-rc3` 版本门禁、`moon fmt --check`、`.mbti` 快照对比、`moon check --target all --deny-warn`、3 后端 69 项 Debug 测试、3 后端 69 项 `--release` 测试、3 后端 Release 编译、`tools/bench_perf.py` 性能基准、`moon package` + 10 变异体拦截、46 项 CLI 契约、3 后端外部消费者、`cmd/*` 可执行验证与独立 Python/NumPy/SciPy 预言机校验）。
