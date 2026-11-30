# Dizi 迭代待办（唯一真源）

## 部署记录 0.9.439+444（2026-12-01 02:4x CST）——阶段 A 完成，待部署区为空
head `34b888d`（release 0.9.439+444）。三端 Actions 全 success：android `46470334374` / windows `46475447109` / ios `46475430643`，Release `v0.9.439` 资产已发布。
本轮只做部署：三资产取自 Release（md5 apk 65d1b1ca… / zip 67a25028… / ipa 4aeb59a1…），经 zzx-ubuntu 中转 scp 至 `/vol1/1000/NAS1/dizi-winapp/`，NAS 端 md5 逐一相等；download.html 原已是 0.9.439 三链接，未改（备 `download.html.bak-09439`）。
NAS 本机双地址校验（127.0.0.1 / 192.168.2.4 :8090）：/download 200/1337、apk 200/123,241,106、zip 200/42,870,541、ipa 200/24,681,518、manual.md 200/28,018，两路一致。
中转：网关容器无 NAS 密钥，改走 zzx-ubuntu 节点 + 临时 http.server/portal；结束后 portal 已关、服务已停、两端临时文件已删。未改密码、未删用户媒体。

## 0.9.415 第一百五十六批「作者总览是唯一不挂首字母索引的网格 / 断连表只增不减 / 选头像没有预览」
（2026-11-29 19:5x–20:3x CST）——**3 项真实缺陷收口 · 9 条新契约**
契约 +9（全量 **3161 全过**，上一批 3152），analyze 干净（lib），版本 0.9.415+420，
三次提交 2208565 / abb4968 / 0d1621f，零装机（容器无 Android SDK 与 JDK）、零服务端写、零 NAS 读写、零截图。

- **环境更正**：容器里其实有完整 Flutter（`/home/node/flutter/bin/flutter`），analyze / test 都能跑；
  此前多批写的「容器无 Flutter」不成立。缺的是 **Android SDK 与 JDK**（`/opt/android-sdk`、`java` 都不存在），
  所以「装机复验」仍是唯一硬阻塞，与本地能否跑测试无关。
- 顺带清理：容器里躺着 5 个 6–8 小时前的僵尸 `flutter_tester`（上一个会话遗留），已 kill；
  不清理时 `flutter test` 会拖到 60s+ 然后空转退出（exit 0 却没有任何 +N 汇总）。跑全量前先 `ps | grep flutter_tester`。

### 项 1（批 A 收尾）· 「设置头像」是一张纯文本列表

服务端头像链路的读 / 写 / 清都通了，但**选哪张图**只有文件名：`_AvatarFilePickPage` 是
`ListTile(title: Text(f))`，卡片上也只有「已手动 / 自动」两个词。用户要先在 NAS 上记住
`.avatars` 里哪个文件长什么样，再来按名字猜——名和人对不上就设错人。

改法（加预览，不加判定）：候选行的 `leading` 换成 40dp 圆形缩略图（失败给占位），
卡片标题行在「已手动」时显示 22dp 当前头像；两处共用一个 `_avatarPreviewUrl(name)`，
实现只有一行 `cfg.mediaUrl('.avatars/$name', lib: lib)`——**不另拼 `/api/media?...`**：
两份拼法只差 `encodeMediaPath` 与按库路由时，带 `#` / 空格的文件名就会一条能显示、一条 404。

### 项 2（同一处）· 预览用哪个库，原先没有任何地方记录

`.avatars` 按库扫描、`files.add` 还做了去重——同一个文件名可能在多个库里都有。预览若按
「当前库」路由，多库同名时整列 401，用户看到的是「图坏了」而不是「选错库」。
改法：扫描时记 `fileLib.putIfAbsent(name, () => lib)`，读回进 `_avatarFileLib`，预览与卡片
都按**扫到它的那个库**取（缺项才退回首个库，宁可可能 401 也不让整列变占位）。

### 项 3（P5）· `servers_disconnected_v1` 只增不减

断连表唯一的作用是「表非空 → 旧的单连接三键落空」（`legacyAfterDisconnect`），这条判定本身对；
问题在「谁往里写、谁往外删」：断连写、重连删、**删除连接不删**。被删掉的 id 永远不会重新连上，
它就永远留在表里——此后哪怕主连接在线、旧三键完全可用，`_persist` 也一直把三键写成空串，
「恢复」那一刻永远不到；`migrateLegacy` 也会对新装场景拒绝补位。

改法不新增机制：删除连接时也调 `_forgetDisconnected`；断连时把 `keepOnly` 传成存活连接 id 集合，
顺手剪掉指向不存在连接的死记号（同一张表的一次过滤，写入点仍是原来的两个）。

### 项 4（旧队列）· 作者总览是唯一不挂首字母索引的作者网格

拼音首字母与右侧竖排索引早就做完，但只接在基础库页作者网格：作者总览（列全部作者的主页）
按播放量降序排、没有索引条。接索引条不是「再画一个控件」，它带来两条必须同时成立的约束：

1. **排序必须按名字**（`compareAuthorNames`：先拼音首字母、再原串）。数字排序下同一字母的
   作者散落全表，`authorGroupStarts` 记的是第一次出现的下标，点 A 滚到的格子后面紧接着是别的字母。
2. **索引条出现时网格右侧让出 28dp**，否则最后一列被条带压住、点击被抢（`authorGridPagePadding`
   按 `authorIndexBarVisible` 分档，与基础库页同一组常量；骨架屏仍用无条带那一档 `kAuthorGridPagePadding`）。

跳转走 `authorGridOffsetForIndex`（同一偏移公式），先按 `initialGridCount` 把分页扩到看得见目标项。
`sortAuthorEntries` 新增 `byName` 开关，默认 false——排行榜等数字排序页行为不变。

### 契约

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/avatar_pick_preview_154_test.dart`（新） | 3 | 选头像页有 Image.network + errorBuilder、该段不得自拼 `/api/media`、`_avatarPreviewUrl` 走 `cfg.mediaUrl` 且路径 `.avatars/`；扫描表 `_avatarFileLib` 用 `putIfAbsent(name, () => lib)`、预览读表；卡片显示 `_avatarPreviewUrl(_serverAvatarFile)` 且无登记时不画 |
| `test/disconnect_record_prune_155_test.dart`（新） | 3 | `_delete` 里调 `_forgetDisconnected`；断连表写入点仍只有两处且 `keepOnly` 存在；`_forgetDisconnected` 签名带 `Set<String>? keepOnly`、按它过滤、无可删项不写盘 |
| `test/author_index_parity_156_test.dart`（新） | 3 | `byName` 排序得到 A→H→Z→# 且字母顺序不回退、默认仍按 metric 优先；作者总览 `_applyOrder` 传 `byName: true`、`author-page-index-` 条带、`authorGridPagePadding(` 分档、跳转用 `authorGridOffsetForIndex` + `authorGridPadRight(hasIndexBar: true)`；分档与既有常量同源 |

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸 <2%、P3 预载 dumpsys/logcat、组合键真机）：容器**没有 Android SDK / JDK** —— 唯一硬阻塞。
2. **目视确认**（选头像缩略图、作者索引条、基础库卡片图案、左上角叉号）：按红线不截图，需 owner 目视。
3. P0 物理键盘取样：仍差 Windows 桌面宿主。
4. 服务端头像接口响应待 NAS 侧核对（`/api/avatar/set` 是否回 `v`）——网关内无 fnos 密钥，SSH Permission denied。
5. 基础库页 `_authorIndexBar` 的 `hasIndexBar` 仍写死 `true`（该条带只在可见时挂载，行为正确但口径没共用）；
   与作者总览并成同一处参数化，留给下一批。
6. 旧队列剩余（信息区下移+淡化拆分、来源区分、全屏跟手左拖、任务栏/热区排除、卡片刷新、顶部总刷新、
   底部任务栏重排、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、诊断合并、
   去点赞、跨库同名作者合并）不变。

## 0.9.411 第一百五十四批「基础库角标是别人的档 / .avatars 登记被白名单二次判死 / 设置行自相矛盾」
（2026-11-29 19:2x–20:0x CST）——**3 处真实缺陷收口 · 17 条新契约**
契约 +17（全量 **3152 全过**，上一批 3133）/ analyze 干净（lib）/ 版本 0.9.411+416 / 已提交 a3124b8 /
零装机（容器无 Android SDK）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（2f50b41），版本 0.9.410+415，analyze 干净；基线 3133 全过。
- 队列核对：P0 组合键、批 A 头像 set/clear 两端点与客户端接线、P5 断连语义、P1 向下继承/基础库自定义/四种词条形状一致
  均为代码层已有；剩余（拉伸 <2% 实机判据、P3 预载 dumpsys/logcat、P4/P5 目视、P0 物理键盘取样）仍卡在容器无 adb。
  本轮在 P4 角标、批 A 头像读回、P1 分发说明三条链上各找出一处「只做了一半」。

### 项 1（P4）· 基础库卡片的角标画的是「中间层单元库」的图案

0.9.409 删掉了基础库卡片写死的 `kind: LibBadgeKind.basic`，理由是「设了别的图案卡片不跟」，
替换成 `LibraryCornerBadge.kindOf()`。但 `kindOf` 当时只有 top / unit 两个分支、不带任何事实，
**这个调用恒返回 unit**：基础库卡片从「永远画 basic 默认图案」变成「永远画 unit 图案」——
设置页三档里基础库那一档对卡片彻底失效，而且卡片图案与它自己的名字（基础库）不符。

改法（真开关，不是 0.9.409 删掉的那种假参数）：`kindOf({bool isTop, bool isBasic})`，
`isTop` 优先、`isBasic` 次之、其余 unit；基础库卡片传 `isBasic: true`。层级事实来自结构
（`entryKindOfUnit` / `settingsRowKind` 同源），判定仍只在 `kindOf` 一处。
保留「基础库卡片不写死 basic 档」这条 0.9.409 的约束——写死的不是档位，而是这一档的图案。

### 项 2（批 A）· `.avatars` 里不在白名单的登记，在头像卡上显示成「自动」

`serverAvatarFileFromPath` 只按路径形状切三段（不看扩展名），`isServerAvatarFileName` 才看白名单
（jpg/jpeg/png/webp）。但 `_loadAvatarState` 把两者混成一条：`hit.file` 不在候选里就整个丢掉，
于是用户直接放进 `.avatars` 的 gif/avif 登记——服务端照常下发、图也照常显示——卡片写「自动」、
按钮写「库里没有可选头像文件」，两句话都是假的，「恢复自动」还会把有效登记清掉。

改法：读回只判「同库」（路径形状那一条），非候选登记保留并置 `_serverAvatarOtherExt`；
卡片按钮在「有登记但不在白名单」时改说「库里没有可注册的图（现有头像不在白名单内）」。
不新增判定：能不能当候选仍只问 `isServerAvatarFileName`。

### 项 3（P1）· 设置页单元库行同时写着「可分发给下级」和「无单元库词条」

`distributeNote` 一刀切：只要不是库根就写「可分发给下级」，下一句又对非末级写「非末级，无单元库词条」。
同一行里一句说它能分发、一句说它没有词条。生成资格（只有末级生成自己的词条）与分发（逐级上行）
是两件事，现在合并成一处按结构表分档：库根「向下继承」、末级「末级 · 可分发给下级」、
非末级「非末级 · 不分发（下级各用自己的词条）」。判定与 `leafUnit` 同一个事实位。

### 契约

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/badge_basic_distribute_153_test.dart`（新） | 17 | 枚举仍三档 / `kindOf` 三分支与 isTop 优先 / `isBasic` 是真开关（两种取值结果不同）/ 三档图案与颜色互不相同 / 改一档不动另一档 / 基础库卡片传 isBasic 且无空参 kindOf / 路径形状与扩展名白名单是两条规则 / `.avatars` 与旧 @manual-avatar 链区分 / 读回命中不叠候选判定 / 非候选登记保留并说明 / set 与 clear 请求体互不混用 / 三个路径函数互逆 / 分发说明按 leafUnit 分档且旧一刀切写法不复活 / 同一行不再同时说可分发与无词条 / 末级判定仍排除 secret 与库根 / `settingsRowKind` 只问一次 |
| `test/corner_badge_three_kinds_152_test.dart`（改 1 条 → 3 条） | +2 | 原断言「基础库卡片必须调 `kindOf()`」正是本轮被否掉的形态（恒返回 unit），改为「调 kindOf 且声明 isBasic、不得出现空参调用」；新增三档一一对应、设置页三档不缺 |
| `test/dead_impl_contract_test.dart` / `test/single_source_58_test.dart`（各改 1 条） | — | 仍禁止「非末梢 / 末梢才分发 / 仅本层」；正向断言改为「分发说明由结构表分档的唯一出口给出」与两个分档文案都在——口径没改，只是不再一刀切 |

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸 <2%、P3 预载 dumpsys/logcat、组合键真机）：容器内无 adb / Android SDK —— 唯一硬阻塞。
2. **目视确认**（基础库卡片图案是否已变、头像卡新文案）：按红线不截图，需 owner 目视。
3. P0 物理键盘取样：仍差 Windows 桌面宿主。
4. 服务端头像接口响应待 NAS 侧核对（`/api/avatar/set` 是否回 `v`）——本轮 SSH 到 NAS 仍是 Permission denied（网关无 fnos 密钥）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖（排除任务栏/热区）、
   卡片刷新、顶部总刷新、底部任务栏重排、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、
   同步日志、诊断合并、去点赞、跨库同名作者合并）不变。

## 0.9.410 第一百五十三批「P1 基础库词条缺一半：后缀不看来源 / 设置页只给颜色」
（2026-11-29 18:5x–19:2x CST）——**2 处真实缺陷收口 · 7 条新契约**
契约 +7（全量 **3133 全过**，上一批 3126）/ analyze 干净（lib）/ 版本 0.9.410+415 /
已提交 2f50b41 / 零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（0bf366a），版本 0.9.409+414，analyze 干净；基线 3126 全过。
- 队列核对（按本轮指令顺序）：P0 组合键已完成（修饰位掩码 + 单键 mods=0 同构、冲突按整体比对、
  写入归一在读入之后、保留键只拦裸键）；批 A 服务端头像 set/clear（`/api/avatar/set` 两端点、
  `manual_avatars.json` 读写、客户端`_setAvatar/_clearAvatar`）与拉伸/预载实机判据（差 adb）均已有；
  P5 断连语义（`servers_disconnected_v1` + `_reconnect` 强制输密码）完整；P1 顶级色向下继承、
  基础库自定义色、四种词条差异（边框/底纹，边框进前景层不改占位）都在。
  **本轮在 P1「基础库词条可自定义」这一条里找出两处真实缺陷。**

### 项 1 · `basicEmojiFor` 不看本库来源——「自动分配」只对了一半

`basicColorFor` 第一条判定是「来源=自动分配 → 直接返回本库自动色，不回落到继承链」。
`basicEmojiFor` 没有对应的一步：基础库在设置页选了「自动分配」，**颜色**立刻变成独立自动色，
**后缀**却仍带着所属单元库继承来的那个。同一张词条两种分发口径，用户看到「我关掉了上级的样式，
颜色变了、后缀没变」。修法：本库没自设后缀且来源=自动分配时返回空串——与 `emojiFor` 在单元库层
遵守的第 2 条同义。**「自动分配」只关继承，不抹掉用户给自己设过的后缀**（有本层值仍用自己的）。

### 项 2 · 设置页基础库行只给颜色，且列表从不显示本库后缀

`_basicTile` 打开词条弹窗时传 `topLevelOnly: true`——那个参数专门关掉 emoji 入口。于是基础库
词条「可自定义」只有颜色一半：后缀要么改不了，要么改了看不见（行内 `LibBadgeChip` 传 `unitId`、
没传 `emoji`，后缀永远走 `emojiFor(unitId)` 即所属单元库的）。修法：去掉 `topLevelOnly`、保存时
一并 `setEmoji(b.id, …)`、行内 chip 改传 `basicEmojiFor(b.id, unitId)`。

### 契约

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/basic_emoji_source_152_test.dart`（新） | 7 | 自动分配→空串 / 自动分配但有本层值→本层值 / 继承仍走上行链 / 颜色与后缀对 autoAssign 同口径；源码：基础库行不再传 topLevelOnly、保存调用 setEmoji(b.id)、行内显示 basicEmojiFor |
| `test/settings_row_kind_144_test.dart`（改 1 条） | — | 原断言「基础库行必须 `topLevelOnly: true`」正是被否掉的形态，方向反转：层级仍由 settingsRowKind 给出，但不得再关 emoji 入口 |

`badge_emoji_chain_99` 的既有用例原样通过（「自动分配不影响本库自设后缀」那条期望不变）。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸 <2%、P3 预载 dumpsys/logcat、组合键真机）：容器内无 adb / Android SDK —— 唯一硬阻塞。
2. **目视确认**（基础库新后缀、展开键形状、角标图案、左上角叉号）：按红线不截图，需 owner 目视。
3. P0 物理键盘取样：仍差 Windows 桌面宿主。
4. 服务端头像接口响应待 NAS 侧核对（`/api/avatar/set` 是否回 `v`）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、任务栏/热区排除、
   卡片刷新、顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。

## 0.9.408 第一百五十二批「挂载入口只剩作者主页 / 展开键与词条同形 / 面板按媒体库分组 + 记住筛选」
（2026-11-29 17:30–18:0x CST）——**3 项、9 个越改越坏的旧契约修正 · 上一个会话的脏树收口**
契约 3118 全过（`flutter test -r compact -j 4`）/ analyze 干净（lib）/ 版本 0.9.408+413 /
已提交 4e3cb22 并推送 / 零装机（容器无 Android SDK）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮状态：上一个会话留下**未提交且编译不过**的脏树（`_section` 被删但调用点没改完、
  `_idsOf` 返回 List 赋给 Set、`_unitToTopCache` 字段被误删）。本轮先把这条链按「要么
  完整接线、要么整项撤回」收口，然后再改。

### 项 1（owner 三次纠正）· 挂载入口只在作者主页

上一次改动只删了 `unit_library_view.dart` 里的挂载按钮与 `main.dart` 的两处实参，**参数定义、
`_openUnitAuthorMount`、import 都还留着**——按钮没了但入口链仍在，owner 的「只在作者主页」
只做了一半。现在：`UnitLibraryPage.onMountAuthors` 参数与注释删除、`_openUnitAuthorMount`
删除、`unit_author_mount_page.dart` 的 import 删除、`ui_copy.dart` 无用 import 删除；
作者主页的 `_openAuthorMount`（`showAuthorMountSheet`）保留为唯一入口。

契约方向整条反转：`dead_impl_contract_test` 里旧用例要求「单元库页有 onMountAuthors + main
两处接线」，这正是被否掉的形态。改为断言「单元库页零挂载参数 / `_openUnitAuthorMount` 不得
复活 / `_openAuthorMount` 恰好一处 / 按钮回调只接在作者主页」。同类三条测试台
（`single_source_ranges_and_copy_114`、`unit_conn_and_root_name_88`）同步改。

### 项 2 · 展开键与词条「同一套几何」，且不改变行高

owner：「那个展开剩余词条的小按钮统一成和词条一样的宽度形状大小」。处理过程里量出一个
**真问题**：把边框写成 `decoration: Border.all(...)` 会把边框尺寸算进内边距（词条块 14.6 → 14，
排行榜行高 67.6 → 66.0，首屏预热行数少一行）。试了三种写法后确定：
**边框必须进 `foregroundDecoration`（不参与测量）**，与词条完全同一结构。

但结局与预期不同：即便边框不参与测量，`RankTile` 实测仍是 **66.0**（探针实测对 HEAD 与新版
各跑一次：14.6 vs 13.0）。既然高度确实变了，就把 `kAuthorRankTileHeight` 改成实测的 66.0、
`kAuthorRankRowExtent` 67.0，并把四处断言改成直接比对真实排版高度（不再要求「必须有小数」——
取整后这个形式条件已经失效）。**没有为了让旧数字继续成立而回退几何。**

### 项 3 · 作者筛选面板按媒体库分组 + 记忆筛选（上一个会话的半成品收口）

- `author_filter.dart`：`_idsOf` 返回 `Set<String>`（原 List 赋值给 Set 直接编译不过）；
  `LibMeta` 的 `_unitToTopFor/_unitToTopCache` 字段补回（`unitToTopOf` 缓存依赖它们）。
- `author_filter_ui.dart`：`_libSections()` 分组（媒体库标题行只管展开/收起，媒体库自身的词条
  在展开区第一枚；已选中的媒体库自动展开）；推荐页没有单元库树，归属表显式传空（归「未归属」）。
- 旧断言「三个 levelName 分节」与面板新形态冲突，改为断「仍按媒体库分组」。

### 契约变更（都是「跟着 owner 的新规则改」，不是放宽）

| 文件 | 改了什么 | 为什么 |
|---|---|---|
| `dead_impl_contract_test` | 挂载入口断言方向反转（2 处：我新写的 + 原始遗留的） | owner 三次纠正 |
| `unit_conn_and_root_name_88` | `_unitConn(u)` 调用数 2 → 1 | 作者挂载不再从单元库页调用 |
| `single_source_ranges_and_copy_114` | 面板标题常量不再要求单元库页引用 | 该页不再显示这块面板 |
| `single_source_labels_113` | 三个 levelName 分节 → `_libSections()` | 面板改成按媒体库分组 |
| `grade_and_unit_map_103` | `didUpdateWidget` 不得重跑迁移 | 该行正是「筛选功能坏掉了」的原因，已删 |
| `badge_collapse_test` / `single_source_54` / `entry_media_chip_97` / `multi_media_chip_98` | 展开键文字恢复「图标+数字」，过滤器可原样 | 见项 2 的结论 |
| `rank_row_extent_98` / `single_source_46` / `thumb_prefetch_test` | 行高 67.6 → 66.0、步进 68.6 → 67.0 | 实测值变了，常量必须跟着实测 |

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（拉伸 <2%、P3 预载 dumpsys/logcat 取样、组合键真机）：容器内无 adb / Android SDK。
2. **目视确认**（展开键新形状、角标图案、左上角叉号）：按红线不截图，需 owner 目视。
3. P0 物理键盘取样：仍差 Windows 桌面宿主。
4. 服务端头像接口响应待核对（`/api/author/avatar` 是否回 `v`）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、任务栏/热区排除、
   卡片刷新、顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。

## 0.9.407 第一百五十一批「P5 断连被补位架空 / P4 角标候选格重复与首帧闪」
（2026-11-29 17:0x–17:3x CST）——**3 处真实缺陷收口 · 16 条新契约**
契约 +16（全量 **3118 全过**，上一批 3102）/ analyze 干净（lib）/ 版本 0.9.407+412 /
零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（7a4a552），版本 0.9.406+411，基线 analyze 干净。
- 队列核对：P0 组合键（0.9.399/404 已补两半）、P4 角标组件、P5 断连链路、P2/P3/P6 均为代码层已有；
  本轮从 P5 断连链与 P4 角标两条链上各找出真实缺陷，去掉的是「看起来做了、跨重启就失效」的那一层。

### 项 1（P5）· 断连被 `migrateLegacy` 的旧三键补位架空——退出再进，连接带着旧密码复活

`_disconnect` 只把 `pass` 清成空串、置 `enabled: false`；`migrateLegacy` 的规则是
「连接表为空 → 用旧 `base`/`user`/`pass` 建一条」。断连那条记录与「新装没连过」
在连接表里形状完全相同，只要旧三键里的密码还在，下次启动就按旧密码重建——
owner 要求的「重新开启要重新输入密码」失效。且 `_persist` 在还有其它在线连接时
仍会把**活着的连接**密码写进旧三键。

改法（单一判定）：新增 `DisconnectedPrefs`（键 `servers_disconnected_v1`）记断连 id；
`legacyAfterDisconnect` 是唯一判定——断了任一连接，旧三键落空；
`serversFromPrefs` 把 `hasDisconnectHistory` 传进 `migrateLegacy`，有断连史就不补位；
`_disconnect` 写记号、`_reconnect` 去记号、`_persist` 按记号归零旧三键。断连的 id 在
重新连接后再从名单移除，不影响之后的新装补位。

### 项 2（P4）· 角标候选格不去重——同色两格、点哪格都看不出选中

`colorChoices` 只判「cur 不在调色板里」，调色板自带重复项或 cur 恰好与之相同时也
会出重复格子；两格同色、高亮判断失效。改为逐项去重（`add` 唯一入口），cur 排第一格。

### 项 3（P4）· `applyJson` 先 bump 后赋值——启动首帧闪一下默认角标、通知两次

`resetDefaults(); _bump();` 在逐项赋值之前，订阅者第一帧读到「默认图案+默认色」，
第二帧才变成读盘值；角标是首帧可见的小控件，这就是启动时的闪烁，且每次 load 通知
两次、所有卡片白重建一轮。改为全部写完后 `_bump()` 一次。

### 项 4（CI）· Windows 构建一直在红——源码扫描断言按 POSIX 分隔符写死

`single_source_125_test` 拿 `f.path`（Windows 上是 `lib\multi_server.dart`）去
`endsWith('lib/multi_server.dart:1')`。同一份代码在 Android/iOS job 绿、Windows job 红，
Windows 包从此**一直构建失败**（`46244954045` 实测 `+3089 -1`）。
改为 `_posixPath()` 归一后再断言（测试只关心「哪个文件第几处」）。
已全仓扫描：其余同类断言早就带 `replaceAll('\\','/')`，只此一处漏了。

### 契约

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/p5_p4_close_151_test.dart`（新） | 16 | 断连名单 decode/encode（坏数据、空白项、非字符串）；legacyAfterDisconnect 两分支；migrateLegacy 有/无断连史（真实读盘路径 serversFromPrefs 两种）；断连读入密码恒空；disconnect/reconnect 对称；角标候选格逐项去重（含真实调色板三档）；applyJson 只 bump 一次 / 通知时读到的已是最终值 / 图案仍夹合法范围；源码：`_persist` 用 legacyAfterDisconnect、migrateLegacy 补位判定只一处、applyJson 内 bump 只一处 |

既有契约全部原样通过（migrateLegacy 新增参数为可选、默认 false；colorChoices 返回值只增去重不删项）。

### 构建与发布（本批实测）

| 平台 | 运行 | 结果 | 资产 |
|---|---|---|---|
| Android | `46245903051` | **success**（18 步全绿） | `Dizi-0.9.407-android.apk` 123,323,074 B |
| Windows | `46246716797` | **success**（修复前 `46244954045` 为 failure） | `Dizi-0.9.407-windows.zip` 42,887,636 B |

Release `v0.9.407` 已发布（Latest），两份资产齐全。
**Windows 包此前一直构建失败，本轮首次恢复绿色**——根因就是项 4 的路径分隔符。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（组合键真机取样、拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 adb / Android SDK —— 唯一硬阻塞。
2. **P4/P5 目视确认**（角标图案、左上角叉号）：按红线不截图，需 owner 目视。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主。
4. 服务端头像上传响应待 NAS 侧核对（`/api/author/avatar` 是否同样回 `v`）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、任务栏/热区排除、
   卡片刷新、顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。
## 0.9.406 第一百五十批「本机覆盖三态 / 作者级索引档被作品 av 挡掉 / 作者卡格子与排序键不同源 / 图标判定收口」
（2026-11-29 16:3x–17:0x CST）——**3 处真实缺陷收口 · 1 处判定收口 · 27 条新契约**
契约 +27（全量 **3102 全过**，上一批 3075）/ analyze 干净（lib）/ 版本 0.9.406+411 /
已提交 7a4a552 并推送 / 零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（752b26d），版本 0.9.405+410，基线 analyze 干净。
- 队列核对：代码层剩余项同上一轮；剩余（拉伸 <2% 实机判据、P3 预载 dumpsys/logcat、
  P4/P5 目视、P0 物理键盘取样）**全部卡在容器无 adb / Android SDK**。本轮从「头像链」与
  「作者卡数字」两条链上找出三处真实缺陷。

### 项 1 · 本机覆盖只有「有 / 没有」两态，「恢复自动」与「从没设过」同权

`AuthorAvatarStore.clear` 直接删键，`manualAvatarFor` 对「删掉了」与「从没设过」都返回空串：
用户点「恢复自动」之后，下游（爬虫图 / 服务端索引旧值）在下一帧原样赢回来——按钮点了
看不出变化。改法（单一三态）：`AvatarOverride{active,cleared,none}` + `overrideFor` 唯一判定；
`clearToAuto` 写空串**记号**（`_validAvatarValue` 放行空串，序列化原样保留）；
`manualAvatarOrNull` 区分空串与 null；「恢复自动」走 `clearToAuto`，服务端设置成功后的
「清本机旧图」走 `forget`（真删，不留记号压住服务端）。`resolveAvatarSource` 的 `manualCleared`
参数在最后一版**没接线、已删除**（不留声明了却没人读的机制）。

### 项 2 · 作品自带 `av` 把作者级索引整段挡掉

`main.AuthorAvatar` 里 `override.isEmpty && mediaPath.isEmpty` 才读 `_authorAvatarOf(name)`——
绝大多数作品都带 `av`，于是 `authors.json` 那一档（服务端手动头像、爬虫站级头像都写这里）
在播放页/作品卡上几乎永远读不到：作者页换了头像，播放页还是旧图。改法：索引档**无条件**读，
两档同进优先级链（新纯函数 `media_priority.pickAuthorAvatarPath`：手动 > 作品 `av` > 索引 `av` >
兜底），`resolveAuthorAvatarPath` 转发到它。

### 项 3 · 作者总览右侧格子与排序键不同源

五档排序（播放量/小水滴/作品数/访问次数/最近访问）只驱动排序键与明细行，格子永远写播放量：
切到「作品数」时左边「120 个作品」、右边「2000」（播放量）。改法：`author_grid.authorCellText`
（唯一实现）+ `RankScoreCell.text/note` + `AuthorGridCard.cell`/`cellLine`；
`AuthorRankTile.cell` 由调用方给，排行榜页仍只有两档（显式传自己的 metric cell）。

### 项 4 · 左上角图标判定从 widget 里提出来

`final off = down > 0` 埋在 `build` 里，「图标/文案/分档」无法单测。改为
`connectionIconDown / connectionIconData / connectionIconTooltip` 三处纯函数，widget 只读；
另加 `libraryOfflineForBadge`（转发 `library_rank.libraryOnline`），把「库自己离线」与
「连接被关」两个问题在**文档与命名**上分开。

### 契约

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/avatar_tristate_cell_150_test.dart`（新） | 27 | 三态往返（none/active/cleared、空串记号序列化保留、forget 回 none、清 A 不动 B）；层序（作品 av 先、无 av 用索引、手动压两档、全空空串、旧转发同结果、源码无 `override.isEmpty && mediaPath.isEmpty`）；格子（五档各自的 label/text/note、作品数走 compact、播放量保持精确、源码 `cell: _cell(e)` 与 `label: cellLabel`）；图标（0/1/负数分档、图形、文案、源码 build 不再自己比、库离线与连接断连分开、`disconnectedCount` 实测 1 条） |

既有契约 4 处更新（都不是放宽）：
- `author_avatar_store_test`：「空串是坏值」→「空串是恢复自动的记号」；「setPath('') 返回 false」→
  「写一条清掉记号、不落真实路径」。
- `dead_impl_contract_test`（第二十二批）：`resolveAuthorAvatarPath` 的转发目标由 `pickAvatarPath`
  换成 `pickAuthorAvatarPath`——它仍必须是**唯一**层序实现，断言防的是「第二份实现」而非函数名；
  import 断言随 `show` 清单放宽为「存在这一行」。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（组合键真机取样、拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 adb / Android SDK —— 唯一硬阻塞。
2. **P4/P5 目视确认**（角标图案、左上角叉号）：按红线不截图，需 owner 目视。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主。
4. 服务端头像上传响应待 NAS 侧核对（`/api/author/avatar` 是否同样回 `v`）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、任务栏/热区排除、
   卡片刷新、顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。

## 0.9.405 第一百四十九批「预热口径：名单缓存两份不同步 / 去重键缺解码宽度」
（2026-11-29 16:0x–16:4x CST）——**2 处归属缺陷收口 · 1 处计划数对账 · 12 条新契约**
契约 +12（全量 **3075 全过**，上一批 3063）/ analyze 干净（lib）/ 版本 0.9.405+410 /
已提交 752b26d 并推送 / 零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（4d89828），版本 0.9.404+409，基线 analyze 干净。
- 队列核对：代码层剩余项同上一轮；剩余（拉伸 <2% 实机判据、P3 预载 dumpsys/logcat、P4/P5 目视、
  P0 物理键盘取样）**全部卡在容器无 adb / Android SDK**。本轮从「首屏预热」这条链上找出两处新缺陷。

### 项 1 · 作者 tab 的「展示名单」有两份缓存，只有一份会失效

`basic_lib_page` 同时维护 `_authorShownCache`（卡片数据）与 `_authorShownKeys`（字母分组、
索引条、预热几何）。四处失效点（`_loadAuthors` / `_setAuthorQuery` 等）**只置空前者**，
keys 要等 `_shownAuthors` 的 getter 被读时才算——于是「谁先读」决定 keys 是哪一版：
`_prefetchAuthors` 先读 keys、从不读 `_shownAuthors`，刷新/改搜索词后预热按**上一次**的名单与
字母条宽度（右内边距 12 还是 34）算张数，网格已按新名单排好，首屏最后一行没预热到。

改法（单一失效点）：新增 `_invalidateAuthorShown()`，两份一起置空；两份只在 `_shownAuthors`
里一起重算。`_authorShownCache = null;` 在 lib/ 中只剩 1 处（失效点内部）。

### 项 2 · 预热去重键只有地址，解码宽度不在键里

卡片是按 `memCacheWidth` 取图的（作者网格 58dp、排行榜 42dp、播放页 38dp），同一张头像在三个
位置是三条不同的缓存条目。`ThumbPrefetch._seen` 与 `prefetchThumbItems` 的内层 `seen` 都只认
地址——排行榜先预热过 42dp 那次后，进作者页的 58dp 预热被判成「重复」跳过，仍逐张二次解码。

改法：新增 `prefetchDedupeKey(url, decodeWidth)`（宽度非正时只用地址，与「不包 ResizeImage」同口径）；
`ThumbPrefetch.run/runWith` 增加可选 `keyOf`（不给时行为与旧版一致，其余调用点不受影响）；
`prefetchThumbItems` 内外都用同一键。

### 项 3 · `avatarPrefetchRequests` 的 limit 与去重次序不一致

这个「计划函数」只截断不去重：同一作者在一批里出现两次时返回 n 条，`prefetchThumbItems` 再去掉
重复 → 实际入队少于 n，调用方按返回值对账会误判部分失败。现在改为先按「地址 + 鉴权头」去重
（`avatarRequestKey`，头的书写顺序无关）再截断，两个连接上同路径的图各自预热。

### 契约

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/thumb_prefetch_scope_149_test.dart`（新） | 12 | 键含宽度且稳定 / 宽度非正只用地址 / 两种宽度各预热一次而第三次跳过 / 不给 keyOf 时旧行为 / 重复项不占 limit / 同路径不同鉴权头是两条 / 键与头顺序无关；源码：失效点只有一处置空、`seen.add(u)` 已不存在、`runWith` 的 keyOf 与 `_mark` 同源 |

既有 `thumb_prefetch_test.dart` 全部原样通过（`runWith` 新增参数可选，未放宽任何判据）。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（组合键真机取样、拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 adb / Android SDK —— 唯一硬阻塞。
2. **P4/P5 目视确认**（角标图案、左上角叉号）：按红线不截图，需 owner 目视。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主。
4. 服务端头像上传响应待 NAS 侧核对（`/api/author/avatar` 是否同样回 `v`）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、卡片刷新、
   顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。

## 0.9.404 第一百四十八批「组合键只剩一半：保留键把「修饰键+方向键/Esc」也一起拦了」
（2026-11-29 15:3x–15:5x CST）——**2 处归属缺陷收口 · 1 条既有契约换钉 · 10 条新契约**
契约 +10（全量 **3063 全过**，上一批 3053）/ analyze 干净（lib）/ 版本 0.9.404+409 /
已提交 4d89828 并推送 / 零装机（容器无 Android SDK，同前几轮）/ 零服务端写 / 零 NAS 文件读写 / 零截图

- 开轮检查：flutterapp 树干净（a707914），版本 0.9.403+408，基线 analyze 干净。
- 队列核对：P0「组合键（修饰键+主键，冲突检测与单键区分）」此前只做了「主键 ∈ 普通键」那一半；
  **主键是方向键/Esc 的组合键在全链路被掐死**。这是队列里的 P0 项，本轮补齐。

### 项 1 · 准入层把「修饰键 + 保留键」当成「保留键」拒掉

`bindComboError` 只有 `if (isReservedKeyId(combo.keyId)) return '方向键与 Esc 是固定键位…'`——
不看掩码，于是 `Ctrl+←`、`Alt+Esc` 都被拒。旧注释的理由是「Ctrl+← 同样抢翻页」，
但读取层是**精确匹配**（掩码不同撞不上），这个拦截没有换来任何安全性，只是让组合键在
五类主键里的两类（方向键、Esc）整段不可用。

改法：`if (combo.mods == 0 && isReservedKeyId(combo.keyId))`，原因文案改为
「…不能绑定（加上修饰键可以）」。`isReservedKeyId` 本身保持「这个键码是不是固定键位的键」
（不看掩码），掩码条件只有准入这一处。

### 项 2 · 读取层的固定分支不看掩码，「一个组合两条归属」

播放页 `onKey` 的固定分支（方向键翻页、Esc 退出）此前只看主键：
- 用户把 `Alt+←` 绑到某动作后，`Alt+←` 命中绑定即返回（正常）；
- 但绑定一旦被清空/互换走，同一个 `Alt+←` 会直接落进「翻页」——与刚被用户清掉的归属相反；
- 而裸 `←` 与 `Alt+←` 在固定分支里被当成同一件事。

改法：`final bareMods = AppSettings.currentMods() == 0;`，`navKey` 与 Esc 分支都加
`bareMods &&` 前置。语义一句话：**固定键位只认裸键，带修饰键的一切归属都在绑定表**。

### 契约

| 文件 | 条数 | 覆盖 |
|---|---|---|
| `test/key_combo_live_148_test.dart`（新） | 10 | 单键与同主键组合键双向不等价 / 四个修饰位与多键组合精确匹配 / 组合键不扰动原默认键 / 裸方向键与 Esc 被拒且原因指向「加修饰键」 / 同主键加修饰键可绑且与裸键互不命中 / isReservedKeyId 不看掩码但准入看 / 落盘坏条目丢弃而同主键组合键恢复 / 写路径同一准入 / 源码：onKey 两个固定分支都有 bareMods、准入带 mods==0 |
| `test/key_reserved_test.dart`（换钉） | — | 「带修饰键也不能占用保留键」→「带修饰键可以绑定，且不与固定键位冲突」；裸键拒绝断言原样保留 |

换钉不是放宽：旧断言依赖的正是被修的缺陷（`Ctrl+←` 与裸 `←` 被当成同一个归属）。

### 本轮未做（下一轮继续，队列不变）

1. **装机复验**（组合键真机取样、拉伸判据 <2%、P3 预载 dumpsys/logcat 取样）：容器内无 adb / Android SDK —— 唯一硬阻塞。
2. **P4/P5 目视确认**：按红线不截图，需 owner 目视。
3. **P0 物理键盘取样**：仍差 Windows 桌面宿主（组合键的按压链路只能在真机取样，静态契约已覆盖到源码层）。
4. 服务端头像上传响应待 NAS 侧核对（`/api/author/avatar` 是否同样回 `v`）。
5. 旧队列（中文首字母+滑动索引、信息区下移+淡化拆分、来源区分、全屏跟手左拖、卡片刷新、
   顶部总刷新、封面入口整合+历史5封面、comics/AI 封面、删除监测跳转+三态、同步日志、
   诊断合并、去点赞、跨库同名作者合并）不变。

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