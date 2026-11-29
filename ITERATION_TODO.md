# Dizi 迭代待办（唯一真源）

## 0.9.403 第一百四十七批「头像接口响应没有一个解析口 / 颜色归属：topCustom 只认媒体库根」
（2026-11-29 15:0x–15:5x CST）——**2 处真实缺陷收口 · 1 条同义判据** · 契约 +9（全量 **3053 全过**，上一批 3044）/ analyze 干净（lib）/
版本 0.9.403+408 / 零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（25c48bb），版本 0.9.402+407，基线 analyze 干净。
- 队列核对同上一轮：代码层剩余项已在 0.9.40x 收口；剩余（拉伸 <2% 实机判据、P3 预载 dumpsys/logcat、
  P4/P5 目视、P0 物理键盘取样）**全部卡在容器无 adb / Android SDK**，非本轮可闭环。本轮从源码里找出两处新缺陷。

### 项 1 · 头像 set / 裁切上传的**成功响应**一直读一个服务端从不返回的键

服务端 `POST /api/avatar/set` 回 `{ok, v: <文件名>, lib}`（`v` 是写进 `manual_avatars.json` 的名字）；
客户端 `setAuthorAvatarFile` / `uploadAuthorAvatarBytes` 两处都读 `j['u']` —— **u 从来没出现过**。
后果：成功分支拿到空串 → 作者页 `av = r.path` 不执行（要等下一次 `authors.json` 读回才换图），
且「写失败 / 写成功但读不回」两种情况在调用方看起来一样。

改法（单一出口）：`author_avatar_store.dart` 新增 **`serverAvatarMediaPath`**（与 `serverAvatarFileFromPath`
互逆，前缀走 `libMediaPrefix`）与 **`parseAuthorAvatarSetResponse`**（只认 `v`+`lib`）；
两个写入口都改为走它，解析不出按失败返回（「服务端未回传文件名，头像可能未生效」），不再假报成功。
`clear` 的响应本来就只有 `ok`，注释写明「不再额外解析」，行为不变。

### 项 2 · `colorValueAt` 的 `?? topColorFor(id)` 没有限定「这个 id 是媒体库根」

基础库词条 id 形如 `node:<基础库rel>`，落在 `lookupByLibId` 的等价键集合里；某个媒体库根的同名项
一旦存在，基础库词条就会**显示别的媒体库根的颜色**，并且 `hasColorAt` 据此认为「自己设过色」→ 整条继承链截断。

改法（单一判据 `mediaRootKeyOf` / `ownsTopTable`，读 `colorValueAt` / `customColorFor` 与写 `setColor` / `setTopColor` 共用）：
- `media:` 前缀 → 媒体库根（与 `isTopSelf` 同源）；结构表 `topOfUnit[root]==root` 保留给早期裸 rel 形态的库根；
- `topCustom` 那一跳**只对媒体库根生效**，其余 id 查不到就是 null；
- 写入端同步：非媒体库根的 id 不写 `topCustom`；媒体库根设色进 `topCustom`，设同一个值不再白涨 `revision`。
- 副产品：`customColorFor` 原先只查 `custom`，「设过 → 再设同值」在设置页会重复通知；现与读端同源。

既有契约按新语义微调（不是放宽）：6 个徽章测试文件里「媒体库根是裸 rel（`T1`/`top-1`）」的夹具补登记
`topOfUnit[root]==root`（真实结构表本来就这么写）；新增 `test/avatar_resp_and_top_table_style_test.dart` 9 条，覆盖
「v→路径与 serverAvatarFileFromPath 互逆」「不合法文件名→空串」「两个写入口都走同一解析」以及颜色归属的 5 个往返。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 adb / Android SDK —— 唯一硬阻塞。
2. **P4/P5 目视确认**：按红线不截图，需 owner 目视。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主。
4. **服务端头像上传响应待 NAS 侧核对**：`/api/author/avatar` 是否同样回 `v`（代码依据是同一注册表格式与挂载页的既有读法）；
   现有行为：回 `v` → 正常；不回 → 报「服务端未回传头像文件名」（此前是静默无反应）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、卡片刷新、
   顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。


## 0.9.402 第一百四十五批「颜色与 ARGB 的换算收成一处：color_codec 的 Color 入口」
（2026-11-29 14:1x–14:5x CST）——**1 处口径收口 · 6 + 8 个调用点迁移 · 1 条既有契约换钉**
契约 +10（全量 **3044 全过**，上一批 3034）/ analyze 干净（lib）/   版本 0.9.402+407 /
已提交 25c48bb 并推送 / 零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（351277d），版本 0.9.401+406，基线 analyze 干净。
- 队列核对：0.9.400/0.9.401 之后，代码层剩余只有 ITERATION_TODO 里写着的
  「`ColorCodec` 的 `Color.value` 迁移单独一轮」——本轮就是它。

### 项 1 · 「int ⇄ Color」没有唯一出口（声明在 codec，实现在调用点）

`Color.value` 已 deprecated，替代是 `.toARGB32()`。此前 codec 对外只认 `int`，
于是**6 个调用点各自写一句** `.toARGB32()`、**8 处各自写 `Color(argb)` / `Color(base)`**：

| 位置 | 现象 |
|---|---|
| `library_badge.dart` 三张写盘表 | `argbToHex(e.value)`——int 直接进存储层 |
| `library_corner_badge.dart` 写盘 | 同上 |
| `library_badge.dart` `patternColorOn` / 三处 `BoxDecoration` | `Color(argb)` / `Color(base)` |
| `library_corner_badge.dart` 画角标 | `Color(argb)` |
| `main.dart` 颜色页 ×4 | `Color(current).toARGB32()` / `hsv.toColor().toARGB32()` |
| `unit_library_view.dart` 基础库卡 | `Color(basicColorFor(...))` → `.toARGB32()` |

改法（单一出口，不叠加第二套）：
- `color_codec.dart` 增加 **`colorFromArgb` / `argbOfColor` / `colorFromJson` / `colorToHex`**；
  `.toARGB32()` 与 `Color(int)` 只在该文件内出现；
- 上述 14 处改用新入口（写盘统一 `colorToHex(colorFromArgb(e.value))`）；
- `.toARGB32()` 在 lib/ 的**出现次数从 6 变成 0**（codec 内部 1 处，唯一本体）。

### 契约

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/color_value_api_145_test.dart` | 10 | 往返含 alpha / 三位简写与八位 alpha / 非法输入 null 不截断 / Color→存储串与 ARGB→存储串同源 / 半透明不被当初不透明；源码：lib 下 `.toARGB32()` 只在 codec、codec 内恰好 1 处、词条与角标写盘都走 `colorToHex(colorFromArgb(...))`、主题页两处走 `argbOfColor`、基础库卡走 `colorFromArgb`+`argbOfColor`、lib 内无裸 `Color(argb|base|current|n)` |

既有契约按新语义更新（不是放宽）：
`dead_impl_contract_test` 的「写盘路径 ≥4 处 `argbToHex`」改为「≥4 处 `colorToHex`」——
像素级「只许出现在 color_codec.dart」那一半原样保留，换钉的只是改名后的写入口。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 adb、无 Android SDK —— 唯一硬阻塞，需 owner 指定构建机。
2. **P4/P5 目视确认**：按红线不截图，需 owner 目视（角标图案观感、左上角叉号）。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主。
4. 网络连接页「同名/同 id 的库只显示一份」与首页多卡片措辞不一致（行为不动）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、卡片刷新、
   顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。


## 0.9.401 第一百四十五批「删掉一个『声明了却不再被读』的参数：colorForUnit 的 allowCustom」
（2026-11-29 14:0x–14:xx CST）——**1 处死机制收口 + 2 条契约同口径更新**
契约 3034 全过 / analyze 干净（lib）/ 版本 0.9.401+406 / 已提交 351277d 并推送 /
零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（d88ab20），版本 0.9.400+405，基线 analyze 干净、3030 全过（本轮实测 3034）。
- 队列核对：0.9.400 之后，P0 组合键 / P4 角标 / P5 断连 / P6 作者等级服务端化 / P2 设置整合（SettingsHubPage + CustomizationHubPage）
  / P1 末级生成资格 + 向下继承 / 旧队列（中文首字母索引、跨库同名作者合并等）**代码层均已落地**；
  剩余项（拉伸 <2% 实机判据、P3 预载 dumpsys/logcat 取样、P4/P5 目视）**全部卡在容器无 adb / Android SDK**，非本轮可闭环。

### 项 1 · \`colorForUnit\` 的参数 \`allowCustom\` 是死机制

0.9.398 把「本层有值就以本层为准」收口后，\`allowCustom\` 在函数体内**再也没被读过**（只剩签名与注释），
却在 3 处调用点仍传 \`allowCustom: false\`（899 / 1220 / 1225）——调用方以为这个开关还能改变结果，实际毫无作用。
这正是 PROJECT_RULES「同一问题不允许出现第二个兜底 / 声明即失效的机制一律删」命中的形态：
留着它，下一个人改色链时会以为「传 false 能让派生路径不看本层色」，从而写出又一个分叉。

改法（单一出口，不叠加第二套）：
- 删除 \`colorForUnit\` 的 \`bool allowCustom = true\` 参数，签名收成 \`colorForUnit(String unitId, {List<String> order = const []})\`；
- 3 处调用点去掉实参；body 注释改成「该参数因此已删除（声明了却不再被读）」的历史说明；
- 文档注释里「\`allowCustom\` 为 false 时忽略本层自定义色」一句删除（它描述的是一个不存在的行为）。

### 契约（2 条按新语义更新，不是放宽）

| 文件 | 改动 | 覆盖 |
|---|---|---|
| \`test/badge_batch_142_test.dart\`（group 4） | 「allowCustom 与否同值」→「只有一个答案」；源码断言由「无第二趟 if(allowCustom)」加严为「\`bool allowCustom\` 声明已不存在」 | 本层设色只返回一个值 + 参数确实被删 |
| \`test/color_inherit_order_140_test.dart\` | 去掉两处 \`allowCustom:false\` 实参，保留「同一个库只有一个色」的正向断言 | 继承链与本层取值同源 |

两条都不是放宽判据：原断言依赖的那种「同一个库两种颜色」正是被修的缺陷，本轮把它彻底从 API 表面删掉。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 adb、无 Android SDK —— 唯一硬阻塞，需 owner 指定构建机。
2. **P4/P5 目视确认**：按红线不截图，需 owner 目视。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主。
4. 已识别未修：\`ColorCodec\` 的 \`Color.value\` 迁移单独一轮。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、卡片刷新、
   顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。


## 0.9.400 第一百四十四批「设置页每一行是它自己那一级的词条 / 断连语义收口」
（2026-11-29 13:3x–14:xx CST）——**3 处收口 + 1 条结构判定纠错（两条旧契约按新链更新）**
契约 +10（3034 全过）/ analyze 干净（lib）/ 版本 0.9.400+405 /
零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（4705a8e），版本 0.9.399+404，基线 analyze 干净、3024 全过。
- **一条真实缺陷（比表面症状更严重）**：`isTopSelf` 是「这个 id 是不是连接的库根」
  的**唯一**判定，它却用了三种永不成立的比较（表里父==自己 / `top==rel` /
  `relOf(top)==rel`）。真实结构 `topOfUnitIds` 写的是 `topOfUnit[子]=库根`，库根
  `media:<server>` **自己从来不登记**，条目 ID 是目录名也与 rel 不是一个命名空间。
  后果：设置页「媒体库」那一行设的色写进 `custom`，卡片顶级词条读 `topCustom`
  →「设了色不生效」；「恢复自动」清空的 `topCustom` →「点了没反应」。
  `entryKindOfUnit` 里还有一句「表里查不到 = 单元库」在替它做**相反**的表态，
  两处同时改：库根只有 `isMediaRootId`（前缀判定，与 `UnitLibrary.isMediaRoot` 同源）
  一个答案，「表里有没有键」这条推断整段删除，不叠加第二套。

### 项 1 · 设置页按「分组第一行」猜层级（P1 四种词条差异化没落到设置页）

`_libTile` 写死 `isTop ? top : unit`，而 `_topSection` 对每个媒体库传 `isTop: true`：
媒体库下第一级单元库也按**媒体库外观**（边框最粗、底纹最实）画，同一个库在设置页
与卡片上是两种词条；写色也跟着 `isTop` 走，第一级单元库的色写进 `topCustom`，
卡片读 `custom` 永远读不到。

改法：`LibraryBadge.settingsRowKind(id, {basic})` 单点判定（库根→媒体库、其余→
单元库、基础库行→基础库）；分发说明（向下继承 / 可分发给下级）、写哪张表
（`topCustom` / `custom`）全部跟它走；「自定义 / 非自定义」只差值是不是 null，
两组各两段 if 收成两行。

### 项 2 · P5 断连：叉号两处图形不一、重连藏两步、同址异密静默 401

- 左上角 `ConnectionStatusIcon` 与右上角连接行都用 `link_off` —— owner 原话是
  「左上角变更为叉号」。两处统一 `close_rounded` + `kStatusBad`。
- 图标 tooltip 写「点此重连」，点进去却是设置首页，还要再点一次「网络连接」。
  新增 `onTapWithCount(down)`：断了直奔网络连接页（重连输入框只在那页），
  全在线才进设置首页；两个回调不并存。
- 重连只校验「非空」：另一条在线连接同地址同账号不同密码时请求恒定 401，界面
  只写「连接失败」。现在当场提示「同一地址『X』已用另一个密码在线，请先断开那条再连」。

### 项 3 · 基础库行的层级判定上移（与项 1 同一处）

`_basicTile` 的 `kind:` 改为 `settingsRowKind(b.id, basic: true)`，弹窗预览同值；
行内词条保持 `LibEntryKind.basic`（本来就是，改动只是把判定收进唯一出口）。

### 契约（+10）

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/settings_row_kind_144_test.dart` | 10 | 结构未加载不判库根 / 库根(media:)→媒体库、一级与末级单元库→单元库 / 非行根顶级节点与卡片同答案 / 基础库行恒基础库 / secret 不是库根 / main.dart 不再有 `isTop ? top : unit`、顶级表只一处写入口 / 基础库行经唯一判定 / 两处断连档都是叉号、无 `link_off` / 断连条数进点击动作 / 重连同址异密提示 |

既有契约按新语义更新（不是放宽）：
`library_entry_tint_test` 的「TOP 这个单元库 = 媒体库档」改为「库根 media: 是媒体库、
TOP 是单元库」——旧断言依赖的正是本轮删掉的那条推断；
`corner_badge_single_kind_139_test` 的「表里 A → A」改为「库根 media: 为顶档」，
同一理由。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 Android SDK。
2. **P4/P5 目视确认**：按红线不截图，需 owner 目视（角标图案、左上角叉号）。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主。
4. 已识别未修：`ColorCodec` 的 `Color.value` 迁移单独一轮；网络连接页那句
   「同名/同 id 的库只显示一份」与首页多卡片不一致，措辞待统一（行为不动）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、卡片刷新、
   顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。


## 0.9.399 第一百四十三批「组合键最后一块：修饰键落位 / 服务端头像 set·clear 接到作者面板」
（2026-11-29 13:0x–14:xx CST）——**2 项收口 + 1 条契约按新链更新**
契约 +16（analyze 干净 lib / 全量 **3024 全过**）/ 版本 0.9.399+404 / 已提交 4705a8e 并推送 /
零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图**

- 开轮检查：flutterapp 树干净（8c8bb53），版本 0.9.398+403，基线 analyze 干净、3008 全过。
- 附带修掉 3 条被新代码触发的既有契约（都不是放宽）：读入链改成「归一 → 折算 → 准入」；
  `/api/authors.json` 在本面板与其它页面同一读取档（12s/20s 两档会给出两种结局）；
  路径归一改用 `rel_path.normalizeRelPath`，注释不再用已废除的「大库」。
- **一条真实缺陷**顺带修掉：作者键形如 `A张三`（目录分组前缀）时，旧匹配按页面名字
  精确查永远查不到 → 头像卡恒显示「自动」而注册表里明明有记录。现在按归一后的裸名
  结尾匹配，写回也用索引里的**确切键**。

### 项 1 · P0 组合键：修饰键落到「主键位」时三层各说各话

捕获（`_KeyCaptureDialog`）、比较（`actionForCombo`）、互换（`bindCombo`）前几批已做完。
剩下的缺口是**同一件事的另一半**：修饰键本身被写进主键位后（旧盘 / 手改配置
`{"k":<左Ctrl>,"m":2}`），准入层说「非法」、显示层说「Ctrl+Ctrl」、匹配层永不命中。

改法（一处判定，三处共用，**不新增第二套机制**）：
- `AppSettings.foldModifierAsKey(keyId, mods)`：主键位是修饰键 → 折回掩码位、主键位置 0；
  `_modifierMaskOf` 与 `isModifierKeyId` **同组键**（左/右/泛键），有测试钉住两侧集合一致。
- 读盘 `_applyKeysJson`：归一 → **折算** → 准入（契约 `key_combo_read_normalize_138` 按新链更新）。
- 匹配 `actionForCombo`：按下侧同样折算，`Ctrl` 本身不会命中任何动作。

### 项 2 · 批 A 客户端接线：服务端头像 set / clear 进作者挂载面板

服务端 `POST /api/avatar/set`（`{lib,author,file}` / `{lib,author,clear:true}`）与客户端的
`setAuthorAvatarFile` / `clearAuthorAvatar` 早就有，但**只挂在作者主页**；登记表是按
**基础库**存的，作者分布在 A/B 两库、主页停在 B 时，想给 A 设头像没有任何入口。

改法：`author_mount_sheet.dart` 增加「头像（服务端，跨设备）」卡——
- 读回：`/api/authors.json?lib=` 的 `av`（**只认** `<库>/.avatars/<file>`，旧
  `@manual-avatar/` 上传链属于另一层）+ `/api/folders?lib=` 的 `.avatars` 子项清单；
- 写：先选文件（页面）、多库时再选库（页面），请求体用**该库索引里的确切键**
  （`张三` / `@张三` / 带分组前缀的写法都能命中）；
- 选库/选文件用 `MaterialPageRoute`，不在 72% 屏高的 modal 上再叠一张同规格 modal；
- 写成功当场翻「已手动」，不需关面板重开；`<库>/.avatars` 为空时按钮禁用并说明。

### 契约（+16）

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/key_combo_modifier_slot_143_test.dart` | 9 | 四类修饰键折算 / 掩码并入 / 两侧集合一致 / 按下 Ctrl 不命中 / 旧盘条目被丢弃不占绑定 / 单键与组合键独立往返 |
| `test/author_avatar_server_sheet_143_test.dart` | 7 | 卡片自动态与可选文件数 / 设置请求体用库里确切键 / 写后当场翻「已手动」/ 清除走 `{clear:true}` / 空目录禁用 / 一次设置只写一次 |

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 adb、无 Android SDK。
2. **P4/P5 目视确认**：按红线不截图，需 owner 目视。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主。
4. 已识别未修：`ColorCodec` 的 `Color.value` 迁移单独一轮。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、卡片刷新、
   顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。

## 0.9.398 第一百四十二批「基础库词条没贴到页面上 / 后缀与外观的『选过』看不出来」
（2026-11-29 12:3x–13:xx CST）——**5 处收口（1 处词条没下发 + 1 处同库两个颜色 + 3 处口径）/**
契约 +17（3008 全过）/ analyze 干净（lib）/ 版本 0.9.398+403 / 已提交 8c8bb53 并推送 /
零装机（容器内无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写**

- 开轮检查：flutterapp 树干净（a0c6ce3），版本 0.9.397+402，基线 analyze 干净、2991 全过。
- 隐私：零媒体内容读取、零截图、零录屏、零 NAS 文件读写、零服务端写。新测试只用合成 id /
  合成颜色 / 源码文本扫描。
- 队列核对：P1 词条模型「四种词条差异化 + 基础库词条可自定义」的最后一块——**基础库词条
  从没贴到基础库页作者卡上**（owner：「基础库词条啊！！！」）。本轮补这一处并收同链上三处口径。

### 项 1 · 基础库词条没有贴到基础库页的作者卡（词条没下发，P1）

作者卡组件 `AuthorBadgeRow` 支持基础库档（`LibEntryKind.basic`，默认折进展开键），
作者总览、播放页作者卡、主页卡片都传了；**唯独基础库页自己没传**——那正是「这个基础库
下有哪些作者」的页面，一行只有媒体库 + 单元库两级词条。

改法：`BasicLibPage` 增加可选 `basicColor`；新增唯一取值口 `effectiveBasicColor`
（调用方给了就用、没给才 `basicColorFor(id, unitId)`），作者卡多一条 `kind: basic` 的词条。
`main.openBasic` **必须传色**：卡片走的是带 `UnitBadgeRegistry.order` 的链，页面自己算
会退到 id 散列 —— 同一个作者在两页会两个颜色（与 `author_badge_row.unitColor` 同构）。

### 项 2 · 同一个库 `allowCustom` 与否是两个颜色（真分叉）

`colorForUnit` 里「本层色」查了两遍：第一遍受 `allowCustom` 控制，第二遍 `if (allowCustom)`
又查同一张表。于是同一个库：卡片上（默认 true）显示本层色，基础库/派生路径
（`allowCustom:false`）显示上一层的色——两个值、都不报错。`hasOwnColor` 与分发链
`_upstreamOf` 早就不看 `allowCustom`。改法：删掉第二趟，本层有值就以本层为准
（`allowCustom` 只影响「来源=自定义却没有值」时是否回落自动配色）。

### 项 3 · 后缀 / 外观的「显式选过」与「从未设过」同形

owner 2026-11-22 的规则里，用户在本层选「无后缀」等于把值删掉，与「从未设过」完全一样，
`emojiFor` 又把上级后缀继承回来。外观同理：选了默认值读回来变成「默认」，
界面上「我选过」这件事消失。

改法（与角标 0.9.384/0.9.386 同构，**不新增第二套机制**）：
- `_emojiExplicit` / `_styleExplicit` 两个标记集，`isEmojiExplicit` / `isStyleExplicit` 只读；
  落盘同键（`ex` / `se` 数组），旧盘（纯值表、无标记）按「出现过的 id / 偏离默认的层级」
  视为显式，读完不丢设置；
- `setEmoji` / `setStyle`：值没变但此前没显式 → 记标记并通知一次；已显式且值没变 → 空操作；
- `resetStyle` 独立成方法（`setStyle(kind, null)` 会把「恢复」记成一次显式选择）。

### 项 4 · 末级单元库的生成资格没有单一判据

P1 的「单元库词条还是最下级的单元库有生成资格」在 lib 里没有任何判定：设置页里本层设了色的
中间层单元库与末级库完全同形。新增 `LibraryBadge.isLeafUnitFor(id)`：只读 `parentOfUnit`
（「子 → 父」，只登记有上级的节点），在**值**里出现过 = 有下级；键与值都按 `rel` 归一
（`node:x` 与 `x` 同库）；结构没加载 / 未知 id 按末级处理；`secret` 与 `media:<server>`
（rel 为空，连接的库根）都不是末级。设置页副标题据此写「非末级，无单元库词条」，
**不写「末梢 / 仅本层」**这类已推翻措辞。

### 项 5 · 设置页折叠摘要的计数与列表不是同一份

后缀按「有值」计数（选了「无后缀」永远数不到）、外观完全没计入（只调过边框的组写「未自定义」，
组内四行却写「自定义」）。改为 `isEmojiExplicit` / `isStyleExplicit`，加「 · 外观 N 档」，
只在「本组有库」（有颜色或后缀设置）时计入外观。

### 测试（+17）

| 文件 | 覆盖 |
|---|---|
| `test/badge_batch_142_test.dart`（17） | 页面用调用方给的基础库色 / 没给时自己算 / 源码断言作者卡带 `kind: basic` 且只在唯一取值口算色 / `openBasic` 传色并带注册表顺序；末级判定（根不是、中间不是、叶子是 / `node:` 与裸 `rel` 同库 / 空 id、secret、未知 id 的处理）；后缀「无后缀」可区分 / 已显式再写同值不通知 / 落盘往返 + 旧盘视为显式；外观选中默认值仍显式 / 恢复默认撤标记 / 只落显式档位；本层有值时 `allowCustom` 同色 + 源码无第二趟查色；折叠摘要用显式标记且含「外观」 |

既有契约按新语义更新（不是放宽）：`color_inherit_order_140_test` 的「`allowCustom=false` 不读本层值」
改为「本层有值时只有一个答案」（这正是本轮修的缺陷）；`library_badge_test` 的「重复写同值不递增」
补上「先让显式标记落定」这一步。

### 本轮未做（下一轮继续，队列不变）

1. **批 A 装机复验 / P3 预载判据实机取样**：容器内无 adb、`flutter build apk` 报 No Android SDK；
   **仍是唯一硬阻塞**，需 owner 指定构建机。
2. **P4/P5 目视确认**：按红线不截图，需 owner 目视（角标图案观感、左上角叉号）。
3. **P0 组合键实机键盘取样**：仍差 Windows 桌面宿主物理键盘确认。
4. 已识别未修：`ColorCodec` 用 `int` 表示 ARGB 而 `Color.value` 已 deprecated——全仓迁移单独一轮。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、卡片刷新、
   顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。

