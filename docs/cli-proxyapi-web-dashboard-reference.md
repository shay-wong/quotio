# CLIProxyAPI-Web-Dashboard 参考实现文档

**来源仓库**: `/Users/Shay/Desktop/Work/GitHub/CLIProxyAPI-Web-Dashboard`
**用途**: 作为 Quotio 统计面板 UI 与取值逻辑的参考基线
**更新时间**: 2026-02-06

---

## 1. 项目结构与入口

- **单页结构**: `index.html` (包含布局与全部 CSS)
- **业务逻辑**: `js/monitor.js` (API 调用、数据处理、Chart.js 配置)
- **图表库**: `lib/chart.min.js` (Chart.js)

---

## 2. 布局与响应式

### 2.1 KPI 区域

- 网格布局：`.stats-grid`
  - `grid-template-columns: repeat(auto-fit, minmax(220px, 1fr))`
  - `gap: 18px`
- KPI 卡片：`.kpi-card`
  - `border-radius: 18px`
  - `padding: 18px`
  - `background: var(--layer-strong)`
  - `box-shadow: 0 10px 30px rgba(0,0,0,0.32)`
  - 细节：
    - 标题：`.kpi-title`（font-size: 14px, color: var(--dim)）
    - 数值：`.kpi-value`（font-size: 34px, heading font）
    - 副标题：`.kpi-sub`（font-size: 12px, color: var(--muted)）
    - 标签：`.tag`（圆角 pill，淡色背景）
    - 边缘高光：`.kpi-card::after` 使用渐变 mask

### 2.2 趋势与分布区

- 图表网格：`.charts-grid`
  - `grid-template-columns: 1.2fr 2.2fr`（约 35% : 65%）
  - `gap: 20px`
- 响应式断点：`@media (max-width: 1100px)`
  - 切换为单列 `1fr`
- 图表卡片：`.chart-card`
  - `border-radius: 22px`
  - `padding: 20px 22px`
  - `background: var(--layer)`
  - `box-shadow: 0 16px 40px rgba(0,0,0,0.35)`
  - 标题行：`.chart-card-header`
    - 左侧标题：`h3`（font-size: 18px）
    - 副标题：`p`（font-size: 13px, color: var(--muted)）
  - 图表容器：`.chart-surface`
    - `height: 280px`
    - `padding: 12px`
    - `background: radial-gradient(..., transparent 60%)`
    - 内部 canvas 填满容器
  - 空状态：`.chart-empty`（absolute inset, 居中提示）
  - 图例：`.chart-legend`（flex + wrap, font-size: 12px）

### 2.3 等高机制

- 依赖 **CSS Grid** 统一行高
- `.charts-grid` 中两列自动等高

---

## 3. 主题与配色

### 3.1 深色主题变量（默认）

```css
--bg: radial-gradient(circle at 20% 20%, #111d3a, #090f1f 55%, #050911 100%);
--layer: rgba(12, 19, 39, 0.86);
--layer-strong: rgba(18, 27, 55, 0.92);
--border: rgba(94, 125, 170, 0.35);
--text: #e7f2ff;
--muted: #91a5c9;
--dim: #6c7ca0;
--accent-blue: #3b82f6;
--accent-cyan: #4ef0c3;
--accent-green: #22c55e;
--accent-orange: #f97316;
```

### 3.2 模型调色板

```js
const MODEL_COLOR_PALETTE = [
  "#facc15",
  "#22c55e",
  "#f97316",
  "#2dd4bf",
  "#c084fc",
  "#ef4444",
  "#14b8a6",
];
```

### 3.3 日间模式覆盖

- 通过 `[data-theme="light"]` 覆盖色值
- 关键点：
  - 卡片阴影减弱（`box-shadow: 0 2px 8px rgba(59,130,246,0.1)`）
  - 表头背景更亮（`#f0f7ff`）
  - 轴/网格颜色更浅（`rgba(59,130,246,0.1)`）

---

## 4. API 取值与数据流

### 4.1 API 端点

- `GET /v0/management/usage`
  - Bearer Token 鉴权
  - 获取所有统计数据
- `GET /v0/management/openai-compatibility`
  - 获取 provider / model 列表（管理操作使用）

### 4.2 数据流

1. `fetchUsage()` 拉取 usage
2. `normalizeDetails()` 标准化数据
3. `renderDashboard()` 更新 KPI / 图表

**状态与筛选（monitor.js state）**

- 时间范围：`timeframeDays`
- 分布模式：`distributionMode`（request/token）
- 小时范围：`loadHourRange` / `modelHourRange`
- 日志筛选：`logFilterApi` / `logFilterModel` / `logFilterSource` / `logFilterStatus`
- 渠道筛选：`channelFilterChannel` / `channelFilterModel` / `channelFilterStatus`
- 失败筛选：`failureFilterChannel` / `failureFilterModel`
- 分页：`logPage` / `logPageSize`

### 4.3 关键缩放规则

```js
const TOKEN_SCALE = 1000;
const TOKEN_TREND_SCALE = 1000; // 趋势图 Token 以 K 为单位
```

---

## 5. 图表实现（Chart.js）

### 5.1 每日用量趋势（Daily Trend）

- 混合图表：**堆叠柱状图 + 折线图**
- 双 Y 轴：
  - `y`（左）：请求数（折线）
  - `y1`（右）：Token（堆叠柱状）
- 折线平滑：`tension: 0.35`
- Token 以 `TOKEN_TREND_SCALE` 缩放为 K
- 轴颜色：
  - Requests 轴（左）使用 cyan 系
  - Tokens 轴（右）使用 muted 系
- 图例：自定义 `.chart-legend`，按请求/输入/输出/思考/缓存排列

### 5.2 模型用量分布（Model Distribution）

- 环形图：`doughnut`
- 切割比例：`cutout: '60%'`
- 图例：自定义 HTML 组件（非默认 legend）
- Top 模型高亮色：蓝/粉优先
- 紧凑布局：`.distribution-compact` + `.donut-canvas-small` (160px)

### 5.3 每小时分析

- 模型请求：堆叠柱状图 + 成功率折线
- Token 用量：堆叠柱状图
- 支持 12h / 24h / 全部数据切换
- 图例：`.hour-legend`（wrap, font-size: 12px）

---

## 6. 对 Quotio 的直接参考点

1. **布局比例**：1.2fr : 2.2fr（约 35% : 65%）
2. **断点策略**：1100px 以下单列
3. **Daily Trend 双轴**：左 Requests，右 Tokens（K 缩放）
4. **曲线平滑度**：tension 0.35
5. **图表卡片内边距**：20~22px
6. **等高机制**：依赖容器（CSS Grid），需要在 SwiftUI 用等高策略模拟

---

## 7. 渠道来源 / 失败来源分析 / 请求日志（补充）

本节补充说明参考项目中三块模块的 **UI 结构、筛选交互与数据映射逻辑**，用于对照 Quotio 的 `ChannelStatsView`、`FailureAnalysisView` 与 `StatsRequestLogs`。

### 7.1 渠道来源（Channel Statistics）

**位置与结构**

- 容器：`#nav-stats` 下第一个 `.chart-card`
- 标题：`t("channelStats")`
- 副标题：`t("channelStatsCaption")`
- 列表容器：`#provider-status-list`（类名 `provider-status-list`）

**筛选与交互**

- 时间范围按钮：`.channel-time-btn`（1/7/14/30/custom）
- 过滤器：
  - 渠道：`#channel-filter-channel`
  - 模型：`#channel-filter-model`
  - 状态：`#channel-filter-status`
- 行展开：点击 `.provider-status-row.expandable` 展开详情（同列表内互斥）

**列结构与样式**

- 表头：`.provider-status-header`
  - 渠道、请求数、成功率、最近状态、最近请求时间
- 行：`.provider-status-row`
  - 请求状态条：`.provider-bars` 内 12 个 `.status-bar`（success/failed）
  - 成功率颜色分级：`.provider-rate.high/medium/low`
- 展开详情：`.provider-expand-detail`
  - 模型标签：`.failure-model-tag-full`（可点击禁用）

**数据映射逻辑（monitor.js）**

- 聚合函数：`updateApiStatusChart(details)`
- 核心字段：`detail.source` 作为渠道来源键，`detail.failed` 判定成功/失败
- 显示字段：`formatProviderDisplay(source)` 生成展示名
- 视觉表达：最近请求状态条（success/failed 颜色条） + 成功率 + 最近请求时间

### 7.2 失败来源分析（Failure Source Analysis）

**位置与结构**

- 容器：`#nav-stats` 下最后一个 `.chart-card`
- 标题：`t("failureAnalysis")`
- 副标题：`t("failureAnalysisCaption")`
- 列表容器：`#failure-source-list`

**筛选与交互**

- 时间范围按钮：`.failure-time-btn`（1/7/14/30/custom）
- 过滤器：
  - 渠道：`#failure-filter-channel`
  - 模型：`#failure-filter-model`
- 行展开：点击行展开失败模型详情（同列表内互斥）

**列结构与样式**

- 表头：渠道、失败数、最近失败时间、主要失败模型
- 失败模型标签：`.failure-model-tag`
  - `em` 显示失败次数

**数据映射逻辑（monitor.js）**

- 聚合函数：`updateFailureSources(details)`
- 逻辑流程：
  1) 过滤 `detail.failed === true`
  2) 按 `detail.source` 聚合失败次数
  3) 统计失败模型 Top 列表（`mainFailureModels`）

### 7.3 请求日志（Request Logs）

**位置与结构**

- 容器：`#nav-logs`
- 标题：`t("requestLogs")`
- 副标题：`t("logCaption")`
- 表格：`.log-table`（`#log-table-body`）

**筛选与交互**

- 时间范围按钮：`.log-time-btn`（1/7/14/30/custom）
- 过滤器：
  - API：`#log-filter-api`
  - 模型：`#log-filter-model`
  - 来源：`#log-filter-source`
  - 状态：`#log-filter-status`
- 自动刷新：`#log-auto-refresh`（0/5/10/15/30/60）
- 分页：`renderPagination()` 控制 `state.logPage` + `state.logPageSize`

**表格结构与样式**

- 表头：认证索引 / API / 模型 / 请求渠道 / 状态 / 请求数 / Token / 时间 / 操作
- 表体：`.log-table` + `.table-wrapper`
  - `max-height: calc(100vh - 280px)`
  - sticky header（`th { position: sticky; top: 0 }`）
- 状态胶囊：`.status-pill.success/failed`
- 空状态：`.log-empty`

**数据映射逻辑（monitor.js）**

- 渲染函数：`updateLogsTable(details)`
- 状态条：`generateStatusBars(source, model, currentTimestamp)` 生成最近请求状态快照
- 主要字段：`detail.api`、`detail.model`、`detail.source`、`detail.failed`、`detail.tokens`、`detail.time`

---

## 8. 对 Quotio 的落地提示（补充）

1. **渠道来源与失败来源**：以 `source` 作为核心聚合维度，行展开交互可直接借鉴“同列表互斥展开”逻辑。
2. **请求日志**：需要支持多维筛选 + 分页 + 自动刷新选项，并保留“最近请求状态条”作为视觉反馈。
3. **副标题文案**：参考 `channelStatsCaption` / `failureAnalysisCaption` / `logCaption` 的层级与信息密度。

---

## 9. 细节补充清单（一次性补全）

以下为参考实现中可直接对照的**细节级实现**：

### 9.1 KPI 卡片（DOM + 文案）

- KPI DOM（`index.html`）
  - 请求数：`#stat-requests` + `#stat-request-tag`
  - Token 总量：`#stat-total-tokens`
  - 平均 TPM/RPM/RPD：`#stat-tpm` / `#stat-rpm` / `#stat-rpd`
  - 副标题：`#stat-request-meta` / `#stat-token-note` / `#stat-tpm-note` / `#stat-rpm-note` / `#stat-rpd-note`
- KPI 文案（`monitor.js` i18n）
  - `requests` / `tokens` / `avgTpm` / `avgRpm` / `avgRpd`
  - `tokenNote` / `tpmNote` / `rpmNote` / `rpdNote`

### 9.2 Daily Trend（趋势图）细节

- DOM：`#trend-chart`（位于 `.chart-surface`）
- 标题/副标题：`#trend-caption`，文案由 `updateTrendCaption()` 拼接
- 轴与线条：
  - 左轴 Requests，右轴 Tokens
  - 折线平滑：`tension: 0.35`
  - Token 按 `TOKEN_TREND_SCALE` 缩放为 K
- 图例：`.chart-legend`（flex + wrap）

### 9.3 Model Distribution（模型分布）细节

- DOM：`#distribution-chart` + `#distribution-center-label`
- 切换按钮：`.dist-toggle`（request/token）
- 紧凑布局：`distribution-compact` + `donut-canvas-small`（160px）
- 图例列表：`.legend-list-compact`（展示 Top 10）

### 9.4 Hourly Charts（小时级分析）细节

- 两个卡片：`#nav-model-hourly`、`#nav-hourly`
- 时间切换：`.hour-range-btn`（12h/24h/all）
- 空状态：`#hourly-model-empty` / `#hourly-empty`
- 副标题更新：`updateHourRangeCaptions()`

### 9.5 渠道来源（Channel Stats）细节

- DOM：`#api-status-list`（列表容器）
- 表头字段：渠道/请求数/成功率/最近状态/最近时间
- 行内状态条：`status-bar success|failure`（最近 12 次）
- 行展开详情：`provider-expand-detail`
  - 模型行字段：模型名、请求数、成功率、成功/失败数、状态条、最近请求时间、禁用按钮
- 排序逻辑：按总请求数降序，取 Top 10
- 成功率分档：`provider-rate high|medium|low`

### 9.6 失败来源分析（Failure Analysis）细节

- DOM：`#failure-source-list`
- 表头字段：渠道/失败数/最近失败/主要失败模型
- Top 模型：最多展示 2 个，剩余用 `+N` 提示
- 展开详情：与渠道统计一致（模型行 + 禁用按钮）

### 9.7 请求日志（Request Logs）细节

- DOM：`#log-table-body`
- 表头字段顺序：认证索引、API、模型、请求渠道、状态、最近请求状态、成功率、请求数、输入、输出、总 Token、时间、操作
- 时间范围按钮：`.log-time-btn`（1/7/14/30/custom）
- 过滤器：API/模型/来源/状态
- 自动刷新：`#log-auto-refresh`（0/5/10/15/30/60）
- 分页：`logPage` + `logPageSize`，副标题显示“总数 + 页码”
- 状态条：按 source+model 聚合，取最近 10 次

### 9.8 数据标准化（normalizeDetails）细节

标准化字段：

- `api`, `model`, `failed`, `timestamp`, `dateKey`, `source`, `authIndex`
- `tokens.input` / `tokens.output` / `tokens.reasoning` / `tokens.cached` / `tokens.total`

### 9.9 交互细节

- 行展开互斥：同列表内只允许展开一行
- 复制动作：`.copy-auth` / `.copy-model`
- 禁用模型：`.disable-model-btn`（有 source 才显示）
