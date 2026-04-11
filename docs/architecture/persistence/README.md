# Persistence 模块架构设计

## 模块职责

Persistence 模块负责数据持久化，包括配置存储和对话历史管理。主要职责包括：

1. **配置持久化**: 存储 LLM 提供商配置和应用设置
2. **对话历史持久化**: 存储和检索对话轮次
3. **SQLite 操作**: 提供底层数据库操作
4. **数据迁移**: 管理数据库 schema 迁移
5. **事务管理**: 确保数据一致性

## 设计理念

### 1. SQLite 原生支持

使用 SQLite3 作为持久化存储：

**优势**：
- macOS 原生支持，无需外部依赖
- 支持 WAL 模式，并发性能好
- 事务支持，数据一致性
- 易于迁移和备份
- 轻量级，适合桌面应用

### 2. 分层设计

将持久化操作分为三层：

```
┌─────────────────────────────────┐
│   高层 API (SQLiteConfigurationStore,  │
│   ConversationStore)                   │
└──────────────┬──────────────────────┘
               │
┌──────────────▼──────────────────────┐
│   中层 API (SQLitePersistence)        │
└──────────────┬──────────────────────┘
               │
┌──────────────▼──────────────────────┐
│   底层 API (sqlite3 C API)           │
└─────────────────────────────────────┘
```

**优势**：
- 职责分离
- 易于测试
- 易于扩展

### 3. 自动迁移

支持数据库 schema 自动迁移：

**优势**：
- 向后兼容
- 无需手动升级
- 数据安全

### 4. 事务管理

使用事务确保数据一致性：

**优势**：
- 原子性操作
- 回滚支持
- 错误恢复

## 核心组件

### SQLitePersistence

**职责**: 提供底层数据库操作

**关键特性**：
- 封装 sqlite3 C API
- 提供 CRUD 操作
- 事务管理
- Schema 迁移
- 错误处理

**主要方法**:

```swift
enum SQLitePersistence {
    static func withDatabase<T>(_ operation: (OpaquePointer) throws -> T) throws -> T
    static func ensureReady() throws
    static func execute(db: OpaquePointer, sql: String) throws
    static func beginTransaction(db: OpaquePointer) throws
    static func commitTransaction(db: OpaquePointer) throws
    static func rollbackTransaction(db: OpaquePointer) throws
    static func prepare(db: OpaquePointer, sql: String) throws -> OpaquePointer
    static func stepDone(statement: OpaquePointer, db: OpaquePointer) throws
    // ... 绑定和读取方法
}
```

**数据库 Schema**:

```sql
-- 提供商表
CREATE TABLE IF NOT EXISTS providers (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    base_url TEXT NOT NULL,
    env_api_key TEXT NOT NULL,
    model_id TEXT NOT NULL,
    is_current INTEGER NOT NULL DEFAULT 0
);

-- 设置表
CREATE TABLE IF NOT EXISTS settings (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    compact_status TEXT NOT NULL,
    compact_side_width REAL NOT NULL,
    compact_show_leading_logo INTEGER NOT NULL,
    compact_show_status_icon INTEGER NOT NULL,
    keyboard_trigger_mode TEXT NOT NULL DEFAULT 'function_key',
    keyboard_trigger_timing TEXT NOT NULL DEFAULT 'default',
    agent_max_steps INTEGER NOT NULL DEFAULT 6,
    agent_step_timeout_seconds INTEGER NOT NULL DEFAULT 40,
    agent_approval_policy TEXT NOT NULL DEFAULT 'requireForAnySideEffect',
    voice_speak_enabled INTEGER NOT NULL DEFAULT 0,
    voice_speak_rate REAL NOT NULL DEFAULT 0.5,
    voice_identifier TEXT NOT NULL DEFAULT '',
    voice_pitch REAL NOT NULL DEFAULT 1.0,
    voice_volume REAL NOT NULL DEFAULT 1.0,
    session_memory_minutes INTEGER NOT NULL DEFAULT 7,
    updated_at TEXT NOT NULL
);

-- 对话轮次表
CREATE TABLE IF NOT EXISTS turns (
    id TEXT PRIMARY KEY,
    session_id TEXT NOT NULL DEFAULT '',
    goal TEXT NOT NULL,
    run_state TEXT NOT NULL DEFAULT 'idle',
    final_message TEXT,
    failure_message TEXT,
    steps_json TEXT NOT NULL DEFAULT '[]',
    started_at TEXT NOT NULL,
    completed_at TEXT
);

-- 会话表
CREATE TABLE IF NOT EXISTS sessions (
    id TEXT PRIMARY KEY,
    started_at TEXT NOT NULL,
    last_activity_at TEXT NOT NULL
);
```

### SQLiteConfigurationStore

**职责**: 管理配置持久化

**关键特性**：
- 加载和保存配置
- 管理提供商列表
- 管理应用设置
- 事务保证

**主要方法**:

```swift
class SQLiteConfigurationStore {
    func loadOrCreate() throws -> MossConfiguration
    func save(_ configuration: MossConfiguration) throws
    func addProvider(_ provider: Provider) throws
    func updateProvider(_ provider: Provider) throws
    func deleteProvider(_ provider: Provider) throws
    func setCurrentProvider(_ provider: Provider) throws
    func loadSettings() throws -> MossSettings
    func saveSettings(_ settings: MossSettings) throws
}
```

### ConversationStore

**职责**: 管理对话历史持久化

**关键特性**：
- 保存对话轮次
- 加载对话轮次
- 按会话查询
- 按时间排序

**主要方法**:

```swift
class ConversationStore {
    func saveTurn(_ turn: ConversationTurn) async throws
    func loadTurns(...) async throws -> [ConversationTurn]
    func loadTurnsBySession(sessionID: UUID) async throws -> [ConversationTurn]
    func deleteTurn(id: UUID) async throws
    func deleteSession(sessionID: UUID) async throws
}
```

## 关键设计决策

### 决策 1：SQLite 原生支持

**问题**: 选择什么持久化方案？

**选择**: SQLite3

**理由**：
- macOS 原生支持，无需外部依赖
- 支持 WAL 模式，并发性能好
- 事务支持，数据一致性
- 易于迁移和备份
- 轻量级，适合桌面应用

**影响**：
- 使用 sqlite3 C API
- 需要手动管理资源
- 需要处理 C 指针和内存

### 决策 2：分层设计

**问题**: 如何组织持久化代码？

**选择**: 三层架构

**理由**：
- 职责分离
- 易于测试
- 易于扩展

**影响**：
- SQLitePersistence: 底层操作
- SQLiteConfigurationStore/ConversationStore: 中层业务逻辑
- Model 层: 高层使用

### 决策 3：自动迁移

**问题**: 如何处理 schema 变更？

**选择**: 自动迁移

**理由**：
- 向后兼容
- 无需手动升级
- 数据安全

**影响**：
- 实现 `ensureSchema` 方法
- 支持表重命名
- 支持列添加
- 支持数据迁移

### 决策 4：WAL 模式

**问题**: 如何提高并发性能？

**选择**: 使用 WAL 模式

**理由**：
- 读写不冲突
- 更好的并发性能
- 减少锁竞争

**影响**：
- 在数据库打开时启用 WAL
- 需要处理 WAL 文件

### 决策 5：事务管理

**问题**: 如何确保数据一致性？

**选择**: 使用事务

**理由**：
- 原子性操作
- 回滚支持
- 错误恢复

**影响**：
- 写操作使用事务
- 错误时回滚
- 确保数据一致性

## 数据流

### 配置保存流程

```mermaid
sequenceDiagram
    participant ViewModel as MossSettingsViewModel
    participant Store as SQLiteConfigurationStore
    participant Persistence as SQLitePersistence
    participant DB as SQLite Database

    ViewModel->>Store: save(configuration)
    Store->>Persistence: withDatabase
    Persistence->>Persistence: 打开数据库
    Persistence->>Persistence: beginTransaction
    Persistence->>DB: DELETE providers
    Persistence->>DB: INSERT providers
    Persistence->>DB: UPDATE settings
    Persistence->>Persistence: commitTransaction
    Persistence-->>Store: 成功
    Store-->>ViewModel: 成功
```

### 对话轮次保存流程

```mermaid
sequenceDiagram
    participant Model as AgentSessionModel
    participant Journal as ConversationStore
    participant Persistence as SQLitePersistence
    participant DB as SQLite Database

    Model->>Journal: saveTurn(turn)
    Journal->>Persistence: withDatabase
    Persistence->>Persistence: 打开数据库
    Persistence->>Persistence: beginTransaction
    Persistence->>DB: INSERT OR REPLACE turns
    Persistence->>DB: INSERT OR IGNORE sessions
    Persistence->>DB: UPDATE sessions
    Persistence->>Persistence: commitTransaction
    Persistence-->>Journal: 成功
    Journal-->>Model: 成功
```

## Schema 迁移

### 迁移策略

```swift
private static func ensureSchema(db: OpaquePointer) throws {
    // 1. 运行迁移（重命名、删除等）
    try migrateSchema(db: db)
    
    // 2. 创建表
    try executeStatements(statements)
    
    // 3. 确保列存在
    try ensureColumns(db: db)
    
    // 4. 回填数据
    try backfillData(db: db)
}
```

### 迁移示例

**configuration → settings 重命名**:

```sql
ALTER TABLE configuration RENAME TO settings;
UPDATE providers SET is_current = 1
WHERE id = (SELECT current_provider_id FROM settings WHERE id = 1 LIMIT 1);
```

**删除废弃表**:

```sql
DROP TABLE IF EXISTS session_events;
DROP TABLE IF EXISTS agent_tasks;
DROP TABLE IF EXISTS agent_steps;
DROP TABLE IF EXISTS tool_invocations;
DROP TABLE IF EXISTS approvals;
```

## 扩展点

### 添加新的配置项

1. 在 MossSettings 中添加新属性
2. 在 SQLitePersistence.ensureSettingsColumns 中添加列
3. 在 SQLiteConfigurationStore 中实现读写逻辑

### 添加新的数据表

1. 在 SQLitePersistence.ensureSchema 中添加 CREATE TABLE 语句
2. 在相应的 Store/Journal 中实现 CRUD 操作
3. 添加必要的索引

### 自定义迁移逻辑

在 SQLitePersistence.migrateSchema 中添加自定义迁移逻辑。

## 依赖关系

- 无外部依赖，使用 macOS 原生 sqlite3

## 性能考虑

1. **WAL 模式**: 提高并发性能
2. **索引**: 为常用查询添加索引
3. **批量操作**: 使用事务减少磁盘 I/O
4. **连接池**: 复用数据库连接

## 安全考虑

1. **SQL 注入防护**: 使用参数化查询
2. **数据验证**: 写入前验证数据
3. **事务保护**: 确保数据一致性
4. **权限管理**: 数据库文件权限控制
