# Fallback OAuth Mode 实现方案

> 在 FallbackEntry 级别添加「OAuth 模式」开关，启用后按 Anthropic OAuth 风格注入 Header。

## 1. 需求概述

### 1.1 目标

在现有的回退 (Fallback) 功能中，为每个 `FallbackEntry` 添加一个开关：

- **开启时**: 请求使用 OAuth 风格的 Header 注入
- **关闭时**: 保持现有行为（标准 API Key 模式）

### 1.2 行为定义

当 `FallbackEntry.useOAuthMode = true` 时，`ProxyBridge` 在转发请求前：

1. **读取 API Key**: 从当前条目对应的 Provider 配置中获取 API Key
2. **注入 Header**:

   ```
   Authorization: Bearer {apiKey}
   anthropic-beta: oauth-2025-04-20,interleaved-thinking-2025-05-14,claude-code-20250219
   user-agent: claude-cli/2.1.2 (external, cli)
   ```

3. **移除原有 Header**: 删除 `x-api-key` Header（如果存在）
4. **URL 修改**: 如果路径以 `/messages` 结尾，添加 `?beta=true` 查询参数

### 1.3 参考实现

源自 `/Users/Shay/.config/opencode/opencode-anthropic-auth-proxy.mjs`:

```javascript
// Header 注入 (Lines 255-259)
requestHeaders.set("authorization", `Bearer ${token}`);
requestHeaders.set("anthropic-beta", ANTHROPIC_BETAS);
requestHeaders.set("user-agent", USER_AGENT);
requestHeaders.delete("x-api-key");

// URL 修改 (Lines 273-275)
if (pathname.endsWith("/messages")) {
  url.searchParams.set("beta", "true");
}
```

**注意**: 参考实现中的 `mcp_` 工具名前缀功能 **不在本次实现范围内**。

---

## 2. 架构分析

### 2.1 现有数据流

```
Client Request
    ↓
ProxyBridge.handleConnection()
    ↓
parseRequest() → extractModel()
    ↓
routeRequest()
    ↓ (创建 FallbackContext)
forwardRequest(fallbackContext: FallbackContext)
    ↓
构建 HTTP Request → 发送到 CLIProxyAPI (18080)
    ↓
CLIProxyAPI → 目标 Provider
```

### 2.2 关键组件

| 组件 | 文件 | 职责 |
|------|------|------|
| `FallbackEntry` | `Models/FallbackModels.swift` | 数据模型，存储条目配置 |
| `FallbackContext` | `Services/Proxy/ProxyBridge.swift:22-92` | 请求上下文，包含当前条目信息 |
| `forwardRequest()` | `Services/Proxy/ProxyBridge.swift:666-760` | 请求转发，Header 构建点 |
| `FallbackSettingsManager` | `Services/FallbackSettingsManager.swift` | 持久化配置管理 |
| `FallbackScreen` | `Views/Screens/FallbackScreen.swift` | UI 界面 |

### 2.3 注入点

`ProxyBridge.forwardRequest()` 方法 (Lines 729-739) 已有 Header 处理逻辑：

```swift
// 现有代码 - Header 过滤和构建
for (name, value) in headers {
    let lowerName = name.lowercased()
    guard !excludedHeaders.contains(lowerName) else { continue }
    request += "\(name): \(value)\r\n"
}
```

**修改位置**: 在此循环前/后添加 OAuth 模式判断和 Header 注入逻辑。

---

## 3. 实现方案

### 3.1 数据模型修改

**文件**: `Quotio/Models/FallbackModels.swift`

```swift
struct FallbackEntry: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let provider: AIProvider
    let modelId: String
    var priority: Int
    var isEnabled: Bool
    var useOAuthMode: Bool  // 新增字段
    
    // 向后兼容解码
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        provider = try container.decode(AIProvider.self, forKey: .provider)
        modelId = try container.decode(String.self, forKey: .modelId)
        priority = try container.decode(Int.self, forKey: .priority)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        useOAuthMode = try container.decodeIfPresent(Bool.self, forKey: .useOAuthMode) ?? false  // 默认 false
    }
}
```

### 3.2 常量定义

**文件**: `Quotio/Services/Proxy/ProxyBridge.swift` 或新建 `OAuthConstants.swift`

```swift
enum AnthropicOAuthConstants {
    static let betas = "oauth-2025-04-20,interleaved-thinking-2025-05-14,claude-code-20250219"
    static let userAgent = "claude-cli/2.1.2 (external, cli)"
}
```

### 3.3 Header 注入逻辑

**文件**: `Quotio/Services/Proxy/ProxyBridge.swift`

在 `forwardRequest()` 方法中添加：

```swift
private nonisolated func forwardRequest(
    // ... existing parameters ...
    fallbackContext: FallbackContext
) {
    // ... existing code ...
    
    // OAuth 模式 Header 注入
    var modifiedHeaders = headers
    if let entry = fallbackContext.currentEntry, entry.useOAuthMode {
        // 1. 移除 x-api-key (如果存在)
        modifiedHeaders.removeAll { $0.0.lowercased() == "x-api-key" }
        
        // 2. 获取 API Key (从 Provider 配置)
        if let apiKey = getProviderAPIKey(for: entry.provider) {
            // 3. 注入 OAuth 风格 Headers
            modifiedHeaders.append(("Authorization", "Bearer \(apiKey)"))
            modifiedHeaders.append(("anthropic-beta", AnthropicOAuthConstants.betas))
            modifiedHeaders.append(("user-agent", AnthropicOAuthConstants.userAgent))
        }
    }
    
    // 使用 modifiedHeaders 构建请求
    for (name, value) in modifiedHeaders {
        // ... existing header building logic ...
    }
    
    // URL 修改 (/messages → ?beta=true)
    var finalPath = path
    if let entry = fallbackContext.currentEntry, 
       entry.useOAuthMode,
       path.hasSuffix("/messages") {
        finalPath = path.contains("?") ? "\(path)&beta=true" : "\(path)?beta=true"
    }
}

// 辅助方法 - 获取 Provider API Key
private nonisolated func getProviderAPIKey(for provider: AIProvider) -> String? {
    // 从 KeychainHelper 或配置中读取
    // 需要评估：这里是否能同步访问 Keychain？
    // 可能需要预加载或通过 fallbackContext 传递
}
```

### 3.4 API Key 获取策略

**问题**: `forwardRequest()` 是 `nonisolated` 方法，但 API Key 存储在 Keychain。

**方案选择**:

| 方案 | 描述 | 优缺点 |
|------|------|--------|
| A. 预加载 | 在创建 FallbackContext 时预加载 API Key | ✅ 简单 / ❌ 需修改 FallbackContext |
| B. 同步 Keychain | 直接同步读取 Keychain | ✅ 无需改结构 / ❌ 可能阻塞 |
| C. 通过 Headers 传递 | API Key 已在请求 Headers 中 | ✅ 最简单 / ❌ 可能不总是存在 |

**推荐方案 A**: 扩展 `FallbackContext` 添加 `providerAPIKey: String?` 字段，在路由时预加载。

### 3.5 UI 修改

**文件**: `Quotio/Views/Screens/FallbackScreen.swift`

在 `FallbackEntryRow` 或 `EditVirtualModelSheet` 中添加 Toggle：

```swift
struct FallbackEntryRow: View {
    let entry: FallbackEntry
    
    var body: some View {
        HStack {
            // ... existing content ...
            
            Toggle("OAuth", isOn: Binding(
                get: { entry.useOAuthMode },
                set: { newValue in
                    settingsManager.toggleOAuthMode(for: entry, enabled: newValue)
                }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
        }
    }
}
```

### 3.6 翻译

**文件**: `Quotio/Localizable.xcstrings`

```json
{
  "fallback.oauthMode": {
    "en": "OAuth Mode",
    "zh-Hans": "OAuth 模式",
    "fr": "Mode OAuth",
    "vi": "Chế độ OAuth"
  },
  "fallback.oauthMode.description": {
    "en": "Use OAuth-style headers (Authorization: Bearer) instead of x-api-key",
    "zh-Hans": "使用 OAuth 风格的请求头 (Authorization: Bearer) 替代 x-api-key",
    "fr": "Utiliser les en-têtes OAuth (Authorization: Bearer) au lieu de x-api-key",
    "vi": "Sử dụng header OAuth (Authorization: Bearer) thay vì x-api-key"
  }
}
```

---

## 4. 任务清单

### Phase 1: 核心功能

| # | 任务 | 文件 | 预估 |
|---|------|------|------|
| 1 | `FallbackEntry` 添加 `useOAuthMode` 字段 | `Models/FallbackModels.swift` | 10 min |
| 2 | `FallbackContext` 添加 `providerAPIKey` 字段 | `Services/Proxy/ProxyBridge.swift` | 15 min |
| 3 | 路由时预加载 API Key 到 FallbackContext | `Services/Proxy/ProxyBridge.swift` | 20 min |
| 4 | `forwardRequest()` 添加 Header 注入逻辑 | `Services/Proxy/ProxyBridge.swift` | 30 min |
| 5 | `FallbackSettingsManager` 添加 toggle 方法 | `Services/FallbackSettingsManager.swift` | 10 min |

### Phase 2: UI 集成

| # | 任务 | 文件 | 预估 |
|---|------|------|------|
| 6 | `FallbackEntryRow` 添加 OAuth Toggle | `Views/Screens/FallbackScreen.swift` | 15 min |
| 7 | `EditVirtualModelSheet` 添加批量 OAuth 切换 | `Views/Components/FallbackSheets.swift` | 15 min |
| 8 | 添加翻译 key | `Localizable.xcstrings` | 10 min |

### Phase 3: 验证

| # | 任务 | 方法 | 预估 |
|---|------|------|------|
| 9 | 构建验证 | `xcodebuild` | 5 min |
| 10 | 手动测试 | 开启 OAuth 模式，发送请求，检查 Header | 15 min |

**总预估**: ~2.5 小时

---

## 5. 验证标准

### 5.1 功能验证

1. **Toggle 开关**
   - [ ] UI 中 Toggle 可正常切换
   - [ ] 切换后持久化到配置文件
   - [ ] 应用重启后状态保持

2. **Header 注入**
   - [ ] `useOAuthMode = true` 时，请求包含 `Authorization: Bearer {apiKey}`
   - [ ] `useOAuthMode = true` 时，请求包含 `anthropic-beta` 和 `user-agent`
   - [ ] `useOAuthMode = true` 时，请求不包含 `x-api-key`
   - [ ] `useOAuthMode = false` 时，行为与之前一致

3. **URL 修改**
   - [ ] `/messages` 路径添加 `?beta=true`

### 5.2 回归验证

- [ ] 现有回退功能正常工作
- [ ] 其他 Provider 不受影响
- [ ] 构建无错误

---

## 6. 风险与缓解

| 风险 | 影响 | 缓解措施 |
|------|------|----------|
| API Key 读取阻塞 | 请求延迟 | 预加载到 FallbackContext |
| Header 冲突 | 请求失败 | 明确 Header 优先级规则 |
| 数据迁移 | 旧配置丢失 | 向后兼容解码 (默认 false) |

---

## 7. 不在范围内

- ❌ `mcp_` 工具名前缀功能
- ❌ OAuth 登录流程
- ❌ Token 刷新逻辑
- ❌ 费用归零/重置功能
- ❌ 响应体的 `mcp_` 前缀剥离

---

## 8. 参考资料

- 参考实现: `/Users/Shay/.config/opencode/opencode-anthropic-auth-proxy.mjs`
- FallbackModels: `Quotio/Models/FallbackModels.swift`
- ProxyBridge: `Quotio/Services/Proxy/ProxyBridge.swift`
- FallbackSettingsManager: `Quotio/Services/FallbackSettingsManager.swift`
