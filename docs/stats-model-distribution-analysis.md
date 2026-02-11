# 统计页面模型分布图表分析文档

**分析日期**: 2026-02-02
**分析目标**: 优化 StatsScreen 模型用量分布 UI

---

## 1. 需求分析

### 参考设计 (从用户提供的截图)

**设计要点**:

1. **标题区域**: "模型用量分布" + 副标题 "最近 7 天 · 按请求数 · Top 10"
2. **切换按钮**: 右上角 "请求" / "Token" 分段选择器 (pill style, 蓝色高亮)
3. **甜甜圈图**: 65% innerRadius, 中心显示 "请求占比" 或 "Token 占比"
4. **图例列表**: 右侧垂直排列
   - 彩色圆点 + 模型名称 + 数值 + 百分比
   - 数值格式: 请求数为整数, Token 数带单位 (K/M)
5. **颜色方案**: 蓝、绿、橙、紫、粉等区分明显的颜色

### 当前实现问题

1. **数据源不一致**:
   - `StatsScreen.kpiFromUsageStats` 使用 API 数据 (`quotaViewModel.usageStats`)
   - `ModelDistributionChart` 使用本地数据 (`StatsViewModel.modelDistribution` → `RequestTracker`)
   - 本地 `RequestTracker` 数据会被 `trimHistoryForBackground()` 清理

2. **UI 差异**:
   - 切换器样式: 当前是 `.menu` picker, 目标是 pill-style 分段控件
   - 中心文字: 当前无中心文字, 目标需要显示 "请求占比" / "Token 占比"
   - 图例布局: 需要调整数值显示格式

---

## 2. 数据结构分析

### API 响应结构 (`/v0/management/usage`)

```json
{
  "usage": {
    "total_requests": 469,
    "success_count": 450,
    "failure_count": 19,
    "total_tokens": 6100000,
    "apis": {
      "/v1/chat/completions": {
        "total_requests": 469,
        "total_tokens": 6100000,
        "models": {
          "claude-opus-4-5-thinking": {
            "total_requests": 141,
            "total_tokens": 12600000,
            "details": [...]
          },
          "claude-haiku-4-5-20251001": {
            "total_requests": 27,
            "total_tokens": 62600,
            "details": [...]
          }
        }
      }
    }
  }
}
```

### 现有数据模型

```swift
// Models/Models.swift
struct UsageStats: Codable, Sendable {
    let usage: UsageData?
    let failedRequests: Int?
}

struct UsageData: Codable, Sendable {
    let totalRequests: Int?
    let successCount: Int?
    let failureCount: Int?
    let totalTokens: Int?
    let apis: [String: APIUsage]?
}

struct APIUsage: Codable, Sendable {
    let totalRequests: Int?
    let totalTokens: Int?
    let models: [String: ModelUsage]?
}

struct ModelUsage: Codable, Sendable {
    let totalRequests: Int?
    let totalTokens: Int?
    let details: [RequestDetail]?
}
```

### 模型分布数据模型

```swift
// Models/StatsModels.swift
struct ModelDistributionItem: Identifiable, Sendable {
    let id: UUID
    let model: String
    let requestCount: Int
    let tokenCount: Int
    let percentage: Double
    let color: Color
    
    enum DistributionMetric: String, CaseIterable, Identifiable {
        case requests
        case tokens
    }
    
    static let colorPalette: [Color] = [
        .blue, .green, .yellow, .red, .purple,
        .cyan, .orange, Color(red: 0.6, green: 0.8, blue: 0.2),
        .pink, .indigo
    ]
}
```

---

## 3. 解决方案

### 3.1 数据源统一

**目标**: 使用 API 数据 (`UsageStats.usage.apis.models`) 作为唯一数据源

**新增计算属性** (在 `StatsScreen.swift` 或新建扩展):

```swift
private var modelDistributionFromAPI: [ModelDistributionItem] {
    guard let apis = quotaViewModel.usageStats?.usage?.apis else {
        return [] // 或 fallback 到 viewModel.modelDistribution
    }
    
    // 聚合所有 API 下的模型数据
    var modelStats: [String: (requests: Int, tokens: Int)] = [:]
    
    for (_, apiUsage) in apis {
        if let models = apiUsage.models {
            for (modelName, modelUsage) in models {
                let existing = modelStats[modelName] ?? (0, 0)
                modelStats[modelName] = (
                    existing.requests + (modelUsage.totalRequests ?? 0),
                    existing.tokens + (modelUsage.totalTokens ?? 0)
                )
            }
        }
    }
    
    // 转换为 ModelDistributionItem 数组
    return ModelDistributionItem.calculate(from: modelStats, by: metric)
}
```

### 3.2 UI 优化

**目标组件改动**:

| 元素 | 当前 | 目标 |
|------|------|------|
| 切换器 | `.menu` Picker | Pill-style 分段控件 (自定义 `SegmentedPicker`) |
| 中心文字 | 无 | 显示 "请求占比" / "Token 占比" |
| 图例数值 | 数值 + 百分比 | 带单位格式化 (K/M) + 百分比 |
| 颜色 | 10 色 | 保持, 确保区分度 |

### 3.3 新增辅助方法

```swift
// Token 数格式化
private func formatTokenCount(_ count: Int) -> String {
    if count >= 1_000_000 {
        return String(format: "%.1fM", Double(count) / 1_000_000)
    } else if count >= 1_000 {
        return String(format: "%.1fK", Double(count) / 1_000)
    }
    return "\(count)"
}
```

---

## 4. 文件修改清单

| 文件 | 修改类型 | 说明 |
|------|----------|------|
| `StatsScreen.swift` | 修改 | 添加 `modelDistributionFromAPI` 计算属性, 传递 API 数据 |
| `ModelDistributionChart.swift` | 重构 | 优化 UI 样式, 添加中心文字, 改用 pill picker |
| `StatsModels.swift` | 可选 | 如需新增 `calculate(from: [String: (Int, Int)])` 方法 |
| `Localizable.xcstrings` | 新增 | 添加 "stats.requestShare" / "stats.tokenShare" 等 key |

---

## 5. 验证要点

1. **数据一致性**: KPI 卡片和模型分布图显示的请求数/Token 数应一致
2. **切换响应**: 请求/Token 切换后图表和图例立即更新
3. **空状态**: 无数据时显示友好的空状态
4. **性能**: 大量模型数据时不卡顿 (限制 Top 10)
5. **深色模式**: 颜色在 Light/Dark 模式下均清晰可辨

---

## 6. 实施优先级

1. **P0**: 数据源统一 (使用 API 数据)
2. **P1**: 切换器样式优化 (pill style)
3. **P1**: 中心文字添加
4. **P2**: 图例数值格式化
5. **P2**: 动画和交互优化
