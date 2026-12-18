# Full Navigation 功能清单与回归用例

**主页面及设置共 89 个功能点、148 条用例。** 从此页面进入的离线地图管理另有 12 个功能点、19 条用例。合计 101 个功能点、167 条用例。范围不含首页其他独立示例与原生 SDK 的全部内部能力。

## 范围与优先级

| 模块 | 功能点 | 用例 | P0 | P1 | P2 |
|---|---|---|---|---|---|
| [HOME · 页面与地图操作](#home) | 6 | 11 | 3 | 8 | 0 |
| [FIND · 搜索与位置选择](#find) | 6 | 9 | 3 | 5 | 1 |
| [STOP · 途经点与优化](#stop) | 7 | 16 | 4 | 12 | 0 |
| [MODE · 图源与路线来源](#mode) | 7 | 14 | 7 | 7 | 0 |
| [OPT · 路线参数与精度](#opt) | 14 | 18 | 4 | 14 | 0 |
| [TRK · 货车档案与限制](#trk) | 8 | 10 | 1 | 9 | 0 |
| [RES · 路线结果与收费](#res) | 8 | 14 | 5 | 9 | 0 |
| [COV · 下载区域高亮与离线配置](#cov) | 5 | 14 | 4 | 10 | 0 |
| [NAV · 预览与原生导航](#nav) | 6 | 13 | 8 | 5 | 0 |
| [STYLE · 单位、导航外观与路线样式](#style) | 12 | 14 | 0 | 12 | 2 |
| [CFG · 设置、诊断与日志](#cfg) | 10 | 15 | 3 | 10 | 2 |
| [DL · 关联页 · Offline maps management](#dl) | 12 | 19 | 5 | 13 | 1 |
| 合计 | 101 | 167 | 47 | 114 | 6 |

- 以 2026-12-17 的工作区为准，含尚未提交的代码。一个功能点对应一种独立行为，同一开关的多个入口只计一次。枚举值、正反例和边界作为用例变体，同一行多组数据逐组执行，有一组未通过就记录具体值。
- 入口为示例首页 → Full Navigation Experience Example。Options 与右上角齿轮共用设置。默认环境为 TomTom、联网、已初始化测试账号。参数调整后点 Apply，有两个点时观察重算。使用独立测试数据，结束后恢复设置，只删除本次新建的下载。
- P0 为主流程和关键失败场景，P1 为功能回归与异常处理，P2 为补充体验。双端用例在 Android、iOS 各执行一次，平台专属项仅在指定平台执行。159 条双端加两端各 4 条专属，共 326 个平台执行项，未计数据变体。
- 查看 Settings → Developer options → Last route request and result 核对请求和返回。纯离线成功须确认 source=offline，另测断网冷启动。导航进度用原生界面或原生回调判定。GPS 与偏航使用模拟器或受控位置回放。
- 本清单是待验收用例。执行时记录用例 ID、应用构建号、设备和系统、网络、图源、数据版本、实际结果、证据与缺陷号。截图、日志与备注不含真实 Key、个人地址或轨迹。

## 建议先跑的 16 条冒烟用例

按下列顺序分组执行。在线选线需要可返回备选线的路线或受控样本。测试结束恢复联网。

| 场景 | 用例顺序 |
|---|---|
| 在线规划与全屏启动 | HOME01-01 → HOME02-01 → MODE02-01 → RES03-01 → NAV01-01 → NAV02-01 → NAV05-01 |
| 途经点与收费 | STOP05-02 → RES07-01 |
| 下载、高亮与断网导航 | DL08-01 → COV01-01 → MODE03-01 → MODE03-02 → NAV02-02 |
| 图源限制与恢复 | MODE01-01 → MODE01-02 |

## 可复用数据

### L · 短途

美国 Virginia 州 Lexington。起点 37.7840,-79.4428，终点 37.7930,-79.4290。用 car，先设单位 metric。

### D · 离线包

TomTom → Offline maps management → Regions → United States，搜索 Lexington，核实 Virginia 和区域 ID 6148。联网预览边界，完成地图及路网下载，先打开 L 一带预热样式。若目录变更，注明实际区域与坐标。

### M · 四站

37.7840,-79.4428\n37.7860,-79.4390\n37.7900,-79.4340\n37.7930,-79.4290

### N · 收费候选

Newark 40.7357,-74.1724 → New Brunswick 40.4862,-74.4518。Online、truck、Flexible、2 轴、3500 kg。不避收费，勾选 toll cost、toll distance、toll info。真实价格与路线会变化，逐条对照当次返回。

### T · 货车档案

QA Truck，高 350、宽 250、长 1200 cm，重 12500 kg，覆盖 5 轴，轴载 2.5 吨。与 N 的两轴车分开使用。

### 桩 · 可控响应

在测试环境替换 MethodChannel 返回值或使用受控服务，覆盖慢响应、无数据、失败与部分字段。不可控的异常条件记为阻塞，不能当通过。

### 收费固定样本

road_info 中 toll_distance 为 31186，toll_cost 的 minimum_toll_cost 为 7.95、maximum_toll_cost 为 9.05、currency 为 USD，toll_info 含两个位置。可复用 example/test/full_navigation_test.dart 的收费测试。

### 数据源样本

{"kind":"default"}\n{"kind":"latest","latestUrl":"https://example.invalid/latest.json"}\n{"kind":"fixed","dataRootUrl":"https://example.invalid/data/","ambientVersion":"qa-1"}\n示例域名只做表单校验，实际联网测试换成可信测试源。

## 重点核查

**R1 · 自定义避让**　bbox 必须恰好包含 4 个有限数字。OPT08-02 应拦截额外的非数字分量、尾部逗号、非有限数字及无效边界，保留原始输入供修改。

**R2 · 图源与路网**　高亮只检查完整的地图包与已缓存的边界。没有蓝色不一定没有路网，有蓝色也不能证明全程可离线算路。分别查下载状态、画面和 routeSource。

**R3 · 平台差异**　iOS Convert.swift 将关闭模拟映射为 onPoorGPS，弱定位时仍可能模拟。当前 iOS 转换只给日间样式赋 navigationMapStyleUrl，且未见 Android 同样的定位标记映射。需分别记录两端结果。

**R4 · 静态和运行证据**　Flutter 发出的 approaches、geometry 与 SDK 实际采用的值要分开核查。检查原生接收、路线位置和到达方向。未取到原生证据时不将端到端项标为通过。

## 已有测试与工具

下方模块列出的代号用于定位相关测试，不能推导整个模块已自动覆盖。

| 代号 | 代码 | 证据范围 |
|---|---|---|
| F | [test/full_navigation_test.dart](test/full_navigation_test.dart) | 规划、选线、设置、高亮、收费、权限与启动调用。包含桩测试，不直接证明原生 UI。 |
| B | [integration_test/full_navigation_device_test.dart](integration_test/full_navigation_device_test.dart) | 设备桥接、编辑站点、离线未初始化错误。 |
| L | [integration_test/full_navigation_live_test.dart](integration_test/full_navigation_live_test.dart) | 联网请求、下载、纯离线路线和测试专用嵌入视图进度。全屏启动与图层可见性要另验。 |
| A | [integration_test/full_navigation_resize_test.dart](integration_test/full_navigation_resize_test.dart) | Android 地图尺寸变化后下一帧立即移除页面，连续 20 轮。每轮确认缩放前后使用同一个原生视图控制器。 |
| T | [test/truck_route_tolls_test.dart](test/truck_route_tolls_test.dart) | 复用的收费详情组件。另见 SDK 的 test/model/route_toll_test.dart。 |
| G | [test/offline_region_layer_test.dart](test/offline_region_layer_test.dart) | 样式过期、图层复用和清空。 |
| D | [test/offline_maps_page_test.dart](test/offline_maps_page_test.dart) | 区域下载、周边与沿线发现。另见 test/offline_region_list_test.dart。 |
| N | [integration_test/offline_navigation_acceptance_app.dart](integration_test/offline_navigation_acceptance_app.dart) | 独立原生偏航验收工具，需配合设备与回放环境。 |

在 example 目录运行页面和地图相关测试。带真实下载的集成测试使用隔离设备，并在运行前检查区域是否已有下载任务。

```sh
flutter test --no-pub test/full_navigation_test.dart test/offline_maps_page_test.dart test/offline_region_layer_test.dart test/offline_region_list_test.dart test/truck_route_tolls_test.dart
```

在 Android 设备上运行 A 时需传入有效的 `ACCESS_KEY`，否则会跳过测试。检查日志中是否有 20 条 `FULL_NAV resize` 记录，并确认进程正常退出。

```sh
flutter test --no-pub -d "$ANDROID_DEVICE_ID" --dart-define=ACCESS_KEY="$ACCESS_KEY" integration_test/full_navigation_resize_test.dart
```

## HOME

**页面与地图操作**　6 个功能点 · 11 条用例 · 参考 F、L、A

相关代码　[full_navigation_example.dart](lib/full_navigation_example.dart)、[full_navigation/trip_map.dart](lib/full_navigation/trip_map.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| HOME01-01 | 入口与初始状态 | P0 | 双端 | 干净安装，已初始化 SDK | 从示例首页进入 Full Navigation Experience Example，等待加载结束 | 地图可交互，默认 Auto、car、模拟导航和高亮开启。空行程只有起点输入，没有导航按钮 |
| HOME01-02 | 入口与初始状态 | P1 | 双端 | 曾保存单位、车型和模式 | 退出页面后重新进入，随后冷启动再进入 | 读取上次保存的偏好，不自动恢复上次起终点、搜索记录或路线 |
| HOME02-01 | 地图长按选点 | P0 | 双端 | 空行程，定位关闭 | 依次长按 L 的起点和终点 | 第一次显示起点标记，第二次发起一次算路，地图覆盖两端并显示摘要 |
| HOME02-02 | 地图长按选点 | P1 | 双端 | 已有 M 且终点已勾选 Curb | 长按另一位置，再查请求 | 仅替换终点，保留两个中间点与终点的 curb 标记 |
| HOME03-01 | 定位与起点 | P1 | 双端 | 已授权，空行程，有定位回调 | 点 My location，等待定位后模拟位置变化 | 镜头跟随，首次位置成为起点，后续定位不连续改写行程 |
| HOME03-02 | 定位与起点 | P1 | 双端 | 已有手动起点 | 点击 My location 后移动定位 | 地图跟随位置，原起点不被替换 |
| HOME03-03 | 定位与起点 | P1 | 双端 | 拒绝定位权限 | 点 My location，再手工输入 L | 显示授权提示，仍能手动规划路线 |
| HOME04-01 | 清空行程 | P0 | 双端 | 已选择备选路线或正在算路 | 点 Clear trip，等待在途请求完成 | 清空点、路线、费用和操作区，旧响应不重建行程 |
| HOME05-01 | 地图样式 | P1 | 双端 | 已选第二条路线，已下载 D | 分别切换 bright、night、satellite，再切回 bright | 可用样式正常加载，保留选线和区域图层，不重复算路。离线缺样式时单独记录资源情况 |
| HOME06-01 | 布局与前后台 | P1 | 双端 | 320×568 和横屏 844×390，各有多路线与费用 | 旋转屏幕，滚动摘要并操作图层、预览和启动按钮 | 窄屏可滚动访问全部控件，矮横屏左侧规划、右侧地图，路线和选中项不变 |
| HOME06-02 | 布局与前后台 | P1 | 双端 | 已显示路线及下载区域 | 进入后台再返回，重复三次 | 恢复地图，仍可点选线路，区域不叠加变深，不出现重复监听错误 |

## FIND

**搜索与位置选择**　6 个功能点 · 9 条用例 · 参考 F

相关代码　[offline_location_search.dart](lib/offline_location_search.dart)、[full_navigation/stops.dart](lib/full_navigation/stops.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| FIND01-01 | 在线地点搜索 | P0 | 双端 | Online，网络正常 | 在 Choose start 输入 Newark，选中结果，再搜索终点 | 按标题列出有效地点，选中后回填。有中心点时发现请求带 at，选满两点发起算路 |
| FIND01-02 | 在线地点搜索 | P1 | 双端 | 桩，使首个请求晚返回 | 输入 A 等 400 ms 以上，再输入 B，先回 B 再回 A | 仅显示 B 的结果。快速连续输入时只发出停顿后的查询 |
| FIND01-03 | 在线地点搜索 | P1 | 双端 | 桩，依次返回空 items、非 200 和超时 | 搜索关键字并重试，最后输入合法坐标 | 空结果显示 No places found，失败提示可用坐标或地图，坐标选择仍可用 |
| FIND02-01 | 坐标输入 | P0 | 双端 | Offline，无联网权限 | 在搜索框输入 37.7840,-79.4428，选中结果 | 本地解析并回填，纬度在前，未访问地点搜索服务 |
| FIND02-02 | 坐标输入 | P1 | 双端 | 搜索页 | 分别输入 90,180、-90,-180、91,0、0,-181、NaN,1 | 边界可选，越界和非法数值不能作为点，明确提示 Invalid coordinates |
| FIND03-01 | 纯离线搜索限制 | P0 | 双端 | Offline，已下载 D | 输入非坐标关键词，观察网络和替代入口 | 不发送 discover，请求改用坐标或地图，地图选点仍可用 |
| FIND04-01 | 地图选点 | P1 | 双端 | 搜索框已打开 | 点 Choose location on map，拖动地图后点 Use this location | 使用十字中心坐标，返回后点位与地图中心吻合 |
| FIND05-01 | 位置搜索授权 | P1 | 双端 | 搜索页，当前无定位 | 点 Your location，先拒绝，重新授权后再试 | 拒绝时停留并提示。授权后等待首个位置，按钮从 Locating… 变为可用，确认后返回 |
| FIND06-01 | 最近地点 | P2 | 双端 | 同一次页面会话 | 依次选择 11 个不同地点，再重复选择其中一个并清空输入 | 只保留最近 10 条，相同名称与坐标去重并置顶，输入非空时隐藏历史 |

## STOP

**途经点与优化**　7 个功能点 · 16 条用例 · 参考 F、B

相关代码　[full_navigation/stops.dart](lib/full_navigation/stops.dart)、[full_navigation/settings.dart](lib/full_navigation/settings.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| STOP01-01 | 增删与修改站点 | P0 | 双端 | 已填 L | Edit stops → Add stop，加两站后修改其中一站，点 Get directions | 新增点插在目的地之前，修改仅作用于指定点，waypoints 顺序与 UI 一致 |
| STOP01-02 | 增删与修改站点 | P1 | 双端 | 已有两点 | 删除一站，再删最后一站，尝试提交 | 少于两点时提交和反转禁用，空列表可重新选起点 |
| STOP01-03 | 增删与修改站点 | P1 | 双端 | 已规划 L | 编辑站点后用系统返回退出，不提交 | 主页面仍为 L，原路线未被替换 |
| STOP02-01 | 导入坐标 | P0 | 双端 | 打开 Import coordinates | 粘贴 M 后点 Replace stops，再点 Get directions | 按输入顺序替换全部点，origin/destination 及 waypoints 均以经度在前序列化 |
| STOP02-02 | 导入坐标 | P1 | 双端 | 已有行程 | 分别用换行、分号、竖线分隔 M，混入空行及首尾空格 | 三种格式均解析成四站，无额外空站 |
| STOP02-03 | 导入坐标 | P1 | 双端 | 已有行程 | 分别导入单点、第三行越界、NaN、Infinity、含多余逗号的点 | 拒绝提交并指出缺少端点或出错站序，取消后原列表完整 |
| STOP03-01 | 拖动排序 | P1 | 双端 | M，第二站有 Curb | 拖动第二站到第三位，再将末站拖至首位 | 顺序与起终点标签更新，curb 随站点移动，起点不显示到达选项 |
| STOP04-01 | 反转行程 | P1 | 双端 | M，中间站之一勾选 Curb | 连续反转两次，分别检查点位及标签 | 首尾和途经点顺序正确反转，再反转恢复，起点不参与 approaches |
| STOP05-01 | 靠边到达 approaches | P0 | 双端 | M，未选 Curb | 提交并检查 request.approaches | 未传有效 approaches 列表，允许为空值，不生成错误长度数组 |
| STOP05-02 | 靠边到达 approaches | P0 | 双端 | M，四站编号从 1 开始 | 只勾选第 2、4 站后提交，观察 Dart 请求与两端原生接收 | Flutter 发送 [curb, unrestricted, curb]，长度为中间点数加一，不含起点。两端分别记录解析结果 |
| STOP05-03 | 靠边到达 approaches | P1 | 双端 | 两点行程 | 仅勾选终点后替换终点，再取消勾选重算 | 第一次只含一个 curb，替换保留标记，取消后恢复未指定 |
| STOP06-01 | 在线优化资格 | P1 | 双端 | Online 或 Auto | 分别给 car、truck、taxi 设三站和四站，再切换 bike、motorcycle、Offline | 前三类从四站起可点 Optimize online，三站时禁用，后两车型或 Offline 隐藏 |
| STOP07-01 | 优化顺序与请求 | P1 | 双端 | M，桩返回顺序 [0,2,1,3] | 点 Optimize online，检查订单及 Curb 再提交 | 首尾不动，中间点各出现一次且标记随点移动，提交后才更新主页面 |
| STOP07-02 | 优化顺序与请求 | P1 | 双端 | 四站，测试车型 T 与 taxi | 分别执行优化并核对优化请求体 | truck 携带档案尺寸和重量，taxi 使用 car，allow 含 taxi 与 hov。仅中间点作为 jobs |
| STOP07-03 | 优化顺序与请求 | P1 | 双端 | 桩返回重复、缺失、越界或首尾变化的索引 | 逐次优化后检查列表 | 拒绝非法排列，提示顺序未改变，原站点与 Curb 保持原样 |
| STOP07-04 | 优化顺序与请求 | P1 | 双端 | 桩使优化返回非 200、轮询无结果或网络超时 | 优化过程中尝试编辑，完成后重试，再在请求中离开 | 忙时禁止编辑，最多轮询 15 次且整体有超时限制，失败后恢复操作，退出不回写 |

## MODE

**图源与路线来源**　7 个功能点 · 14 条用例 · 参考 F、B、L

相关代码　[full_navigation_example.dart](lib/full_navigation_example.dart)、[full_navigation/settings.dart](lib/full_navigation/settings.dart)、[full_navigation/settings_page.dart](lib/full_navigation/settings_page.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| MODE01-01 | 图源切换 | P0 | 双端 | TomTom 已选 Offline | Online & offline → Tile server，选择 MapTiler 后 Apply | 选项标明 online only，显示需联网与 TomTom 提示，实际为 onlineOnly，隐藏离线参数与地图高亮按钮 |
| MODE01-02 | 图源切换 | P0 | 双端 | 前一步已应用 MapTiler | 设置中直接切回 TomTom 并 Apply | 恢复之前的 Offline 和高亮偏好，重新挂载地图和离线资源 |
| MODE01-03 | 图源切换 | P1 | 双端 | MapTiler 生效 | 点地图页下载图标，先取消后确认 Switch | 取消则保持原图源。确认则切回 TomTom 并进入 Offline maps management |
| MODE01-04 | 图源切换 | P1 | 双端 | MapTiler 生效 | 在主页面快捷菜单选 Prefer offline | 图源自动切回 TomTom，模式为 offlinePreferred，重新配置后再算路 |
| MODE01-05 | 图源切换 | P1 | 双端 | 桩，切换图源返回 false | 切换并 Apply | 提示切换失败，原图源仍能使用，不保存失败的新图源 |
| MODE02-01 | 仅在线算路 | P0 | 双端 | 已有 D 且联网 | 选 Online 对 L 算路，核对摘要和诊断 | 配置 onlineOnly，实际来源 online，即使本地覆盖也走在线服务 |
| MODE02-02 | 仅在线算路 | P0 | 双端 | 已有 D，断网 | 以 Online 请求 L，恢复网络后 Retry | 不回退离线，失败可重试。恢复后获得 online 路线 |
| MODE03-01 | 仅离线算路 | P0 | 双端 | 已有 D，网络保持连接 | 选 Offline 对 L 算路 | 配置 offlineOnly，实际来源 offline，未发在线算路请求，几何位于正确街区 |
| MODE03-02 | 仅离线算路 | P0 | 双端 | 已有 D，预热底图后彻底断网 | 冷启动，重新填 L，算路并模拟导航 | 从本地恢复地图和离线路网，实际来源 offline，原生导航可启动。单独记录底图和语音资源 |
| MODE03-03 | 仅离线算路 | P0 | 双端 | 无数据或缺关键沿途区域，网络可用 | 选 Offline 请求超出覆盖范围的路线 | 不偷偷改用在线路线，失败时显示错误与 Retry，诊断保存可用的错误详情 |
| MODE04-01 | 在线优先 | P1 | 双端 | 已有 D | 选 Prefer online 对 L 联网算路，随后断网重复 | 配置 onlinePreferred，正常联网优先 online，符合 SDK 回退条件时使用 offline 并在摘要标明 |
| MODE05-01 | 离线优先 | P1 | 双端 | 联网，只有 D | 选 Prefer offline，先算 L，再算未覆盖的 N | 配置 offlinePreferred，覆盖时优先 offline，未覆盖且满足回退条件时返回 online，来源按实际结果显示 |
| MODE06-01 | 智能选择 | P1 | 双端 | TomTom，已有 D | Auto 下分别联网与断网计算 L | 配置 smart，记录原生实际选路来源，摘要与诊断一致，不能用 Auto 文案代替实际来源 |
| MODE07-01 | 恢复 SDK 策略 | P1 | 双端 | 进入前记录 SDK 模式和网络策略 | 在页面改变策略再退出到示例首页，读取 SDK 配置 | 恢复进入前的 routeMode、networkPolicy，若曾启用 MapTiler 则恢复 TomTom，页面偏好保留 |

## OPT

**路线参数与精度**　14 个功能点 · 18 条用例 · 参考 F、B

相关代码　[full_navigation/settings.dart](lib/full_navigation/settings.dart)、[full_navigation/settings_page.dart](lib/full_navigation/settings_page.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| OPT01-01 | 车型选择 | P0 | 双端 | Online，主页面和 Settings 均可操作 | 依次选择 car、truck、bike、motorcycle、taxi 并查询 L | 两处选择一致。前四项对应同名 mode，taxi 转为 car 且 allow=taxi，非卡车无卡车参数 |
| OPT02-01 | Fast 与 Flexible | P0 | 双端 | car，Online | 启用 Fast API，再选 truck，最后回到 car | car 可切 fast 或 flexible，非 car 强制 flexible，回到 car 恢复 Fast 偏好 |
| OPT03-01 | 备选数 | P1 | 双端 | 支持备选路线的请求 | 依次设置 Alternatives 为 Off、1、2、3 后检查请求 | Off 对应 alternatives=false、altCount=0，其他对应 true 和目标数量。显示数以返回为准 |
| OPT04-01 | 最快与最短 | P1 | 双端 | Flexible，已勾选避让项 | 打开 Shortest route，再关闭 | shortest 隐藏并不发送避让项，恢复 fastest 后原选择复现 |
| OPT05-01 | 跨境 | P1 | 双端 | Flexible，可使用跨境样本或桩 | 切换 Allow border crossings 后查看请求，再切换 Fast | Flexible 的 crossBorder 跟随开关，Fast 不发送有效值。禁止跨境时检查路线或无路错误 |
| OPT06-01 | 出发时间 | P1 | 双端 | Advanced routing | 输入当前 Unix 秒加 3600，Done 并 Apply，再清空 | departureTime 为秒级整数，清空后恢复 Now，不发固定时间 |
| OPT06-02 | 出发时间 | P1 | 双端 | Advanced routing | 依次填 0、负数、小数和文本 | 提示正整数时间戳，无法保存错误值 |
| OPT07-01 | 常规避让 | P1 | 双端 | Fastest | 依次组合 highway、toll、ferry，点 none，再选 toll | none 与其他项互斥，最后请求 avoid 仅含 toll |
| OPT07-02 | 常规避让 | P1 | 双端 | Online，Flexible Fastest | 勾选 uturn、sharp turn、service road、left turn、right turn、tunnel，依次切换 Offline、Auto、两种优先模式、Online、Fast | Offline 隐藏且不传 left_turn、right_turn，保留其余四项。混合模式保留六项，返回离线路线时提示在线限制。Online 恢复全部，Fast 只保留基础避让 |
| OPT08-01 | 自定义避让 | P1 | 双端 | Online，Flexible Fastest → Advanced routing | 分行输入 bbox:37.76,-79.47,37.77,-79.46 和 geofence_id:QA_1，切到 Offline，尝试新增围栏，再修改矩形并切回 Online | 在线计数为 2。纯离线只显示和发送矩形，新增围栏被拦截。切回在线后恢复原围栏和修改后的矩形，在线清空后旧条目消失 |
| OPT08-02 | 自定义避让 | P1 | 双端 | 同一表单 | 依次用颠倒经纬边界、超界、空 geofence_id 和 bbox:0,0,bad,1,1 | 非法值均应拦截并保留输入，修正后可正常提交，参见风险 R1 |
| OPT09-01 | 车辆通行权 | P1 | 双端 | car | Allowed access 分别选 Default、Taxi、HOV，再切换 bike | car 分别无有效 allow、taxi、hov，bike 不继承该选择 |
| OPT10-01 | 限制策略 | P1 | 双端 | Online Flexible | 开启 Honor restrictions 后切换 Fast 与 Offline | 支持时 honorRestrictions=true，其他两种组合隐藏且不传，恢复后仍选中 |
| OPT11-01 | 排放级别 | P1 | 双端 | Online Flexible | 选 euro0、euro5、euro9 并分别取消，切换 Offline | 请求的 emissionClasses 与所选集合一致，空集合或纯离线不传有效值 |
| OPT12-01 | 道路信息选择 | P1 | 双端 | 干净偏好，Online Flexible | 核对默认值，选中全部可用项，再从 truck 切 car 和 Offline | 默认 max_speed，truck_route 仅在线可用的 Flexible 货车请求可选，纯离线与 Fast 过滤收费和卡车道路字段 |
| OPT13-01 | 路线概览 | P1 | 双端 | L，完整几何响应和无几何响应各一份 | Overview 分别选 full、simplified、none 并查询 | 请求对应完整、简化和关闭概览。无 geometry 时保留摘要和详情，提示开启概览且不能启动或预览 |
| OPT14-01 | 几何精度 | P0 | 双端 | Online + car + Fast | 分别选 polyline 和 polyline6，查询同一路段 | 前者按 5 位、后者按 6 位解码，地图两端位置一致，不出现十倍偏移 |
| OPT14-02 | 几何精度 | P0 | 双端 | 上一步已选 polyline | 切换 Auto、两个 Prefer、Offline 或 Flexible 重新请求 | 固定 polyline6，不能再选择低精度，离线路线起点和终点落在 L 附近 |

## TRK

**货车档案与限制**　8 个功能点 · 10 条用例 · 参考 F

相关代码　[full_navigation/vehicle_editor.dart](lib/full_navigation/vehicle_editor.dart)、[full_navigation/settings_page.dart](lib/full_navigation/settings_page.dart)、[full_navigation/settings.dart](lib/full_navigation/settings.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| TRK01-01 | 货车默认参数 | P1 | 双端 | Vehicle dimensions → Default truck routing | 配置轴数 4，选择 Default truck 后计算 N | vehicle 切为 truck，请求轴数 4，没有之前档案的尺寸、重量 |
| TRK02-01 | 新增档案 | P0 | 双端 | Vehicle dimensions | Add truck，录入 T，Save 后 Apply 并重启页面 | 新增档案自动选中，摘要展示名称，truckSize=[350,250,1200]，truckWeight=12500，重启仍可选择 |
| TRK02-02 | 新增档案 | P1 | 双端 | 新增档案 | 名称全空格保存，再输入带首尾空格的名称 | 空白名被拒，合法名称去除首尾空格后保存 |
| TRK03-01 | 尺寸与重量校验 | P1 | 双端 | 新增档案 | 分别提交全空尺寸、只填高宽、完整三项 | 允许全空或全填，缺一项时提示补全，单位为 cm |
| TRK03-02 | 尺寸与重量校验 | P1 | 双端 | 新增档案 | 高测 1、1000、1001，宽长测 1、5000、5001，重量测 1、100000、100001，各字段另测 0 和小数 | 上下限均可保存，越界、非整数被拦截，重量单位为 kg |
| TRK04-01 | 编辑与删除档案 | P1 | 双端 | 已有 A、B 两车，选 B | 编辑 B 保存，删 A 后核对 B，再尝试删除 B 并取消、确认 | 编辑生效，删除前项不改变有效选中车，取消无改动，确认删除当前项回退 Default truck |
| TRK05-01 | 覆盖与继承 | P1 | 双端 | 默认轴数 4，档案 T 开启覆盖并设 5 | 保存后算路，关闭 Override default truck routing 再算 | 先取档案 5，关闭后取默认 4，尺寸和重量不变 |
| TRK06-01 | 车轴参数 | P1 | 双端 | 编辑默认或覆盖参数 | Axle count 测 1、2、20、21，Load per axle 测 0、负数、NaN、2.5 和空值 | 轴数只接受 2 至 20，轴载接受有限正数或留空，2.5 以吨传入 truckAxleLoad |
| TRK07-01 | 货车路线偏好 | P1 | 双端 | truck | 启用 Prefer truck routes，选择 rigidTruck 和 semiTrailer，再关闭 | 开启时 prefer=truck_route，truckType 包含 rigid_truck、semi_trailer。关闭后两参数均无有效值 |
| TRK08-01 | 危险品 | P1 | 双端 | 档案覆盖已开启 | 多选 flammable liquid、gas、harmful to water，再切换 taxi | truck 下 hazmatType 为相应下划线值，taxi 不携带危险品、轴载或重量 |

## RES

**路线结果与收费**　8 个功能点 · 14 条用例 · 参考 F、T、L

相关代码　[full_navigation_example.dart](lib/full_navigation_example.dart)、[full_navigation/guidance.dart](lib/full_navigation/guidance.dart)、[truck_route_tolls.dart](lib/truck_route_tolls.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| RES01-01 | 加载与异常重试 | P0 | 双端 | 桩，首个请求返回错误，第二次回成功 | 选两点，等待错误，点 Retry | 显示加载进度，失败后提供重试，成功后错误消失，摘要只显示最新结果 |
| RES01-02 | 加载与异常重试 | P0 | 双端 | 桩，先发慢请求 A，再发快请求 B | 替换目的地使 B 先成功，再返回 A 的成功或失败 | 地图、来源、金额与启动参数均属于 B，不被旧结果覆盖 |
| RES02-01 | 路线摘要 | P1 | 双端 | 桩，两站，duration=61、distance=999、来源 online | 查看摘要，再改为 3600 秒、1000 米、公制 | 显示 2 min、999 m，切换后 1 h 0 min、1.0 km，摘要含来源、站点数和模拟或 GPS |
| RES03-01 | 备选路线选择 | P0 | 双端 | 桩或真实两条几何不同的路线 | 点第二条时间标签后 Preview，返回再点地图第一条线 | 地图主线、选中标签、摘要、详情与启动参数始终指向同一条路线 |
| RES03-02 | 备选路线选择 | P1 | 双端 | 选中第二条路线 | 切换高亮和路线颜色，再改变确实影响请求的参数 | 只改样式保留选中项，改变算路参数后重算并从首条开始 |
| RES04-01 | 逐段指引 | P1 | 双端 | M 有多段和 step 数据 | 进入 Details & steps，展开各 Leg，包含缺失指令的样本 | 显示段数和车型，默认展开第一段，优先显示 instruction，缺失回退道路名或 Continue，距离按所选单位 |
| RES05-01 | 限制违规 | P1 | 双端 | 桩，返回含 type、names、limit、vehicleValue 的违规和缺字段样本 | 查看 Details & steps 警告 | 逐条显示类型、路名和可用限值，缺失字段不导致页面异常 |
| RES06-01 | 道路及货车路段详情 | P1 | 双端 | Online Flexible 卡车并勾选 truck route | 展开 Truck route segments 及 Road information | 展示路段类型、偏移、长度和脱敏的原始 road_info，货车路段不混入收费点 |
| RES07-01 | 收费摘要 | P0 | 双端 | N，truck，Online Flexible，勾选三个 toll 字段 | 算路后直接看地图下方，与 route.toll 对照 | 费用区间、币种、收费里程、点数取当前路线。固定样本为 7.95 – 9.05 USD、31.2 km、2 locations |
| RES07-02 | 收费摘要 | P0 | 双端 | 桩，备选 A 含收费，B 为 0 米及空列表，C 无收费字段 | 依次选 A、B、C，再清空行程 | A 显示完整值，B 保留零距离和 0 locations 且无虚构费用，C 与清空后没有旧收费行 |
| RES07-03 | 收费摘要 | P1 | 双端 | 桩，仅最小费用、仅最大费用、两者相等、缺币种四种 | 逐一查看底部摘要与详情 | 按样本显示 From、Up to、单一值或无币种金额，不补 0 或假定 USD |
| RES07-04 | 收费摘要 | P1 | 双端 | 桩，toll_distance=31186，单位切为 imperial | 检查摘要并改回 metric | 约 19.4 mi 与 31.2 km 相互切换，费用币种和地点数不变 |
| RES08-01 | 收费点明细 | P1 | 双端 | 桩，两个收费点，首点 North Gate、40.5,-74.3，次点缺名称 | 点击收费摘要并滚动弹层，然后关闭 | 按响应顺序显示名称和坐标，缺名称用 Unnamed location，关闭后保持当前选线 |
| RES08-02 | 收费点明细 | P1 | 双端 | 桩，仅费用或空点列表 | 点击收费行 | 无展开箭头，不弹出空列表，费用值仍保留 |

## COV

**下载区域高亮与离线配置**　5 个功能点 · 14 条用例 · 参考 F、G、L

相关代码　[full_navigation/trip_map.dart](lib/full_navigation/trip_map.dart)、[offline_region_map.dart](lib/offline_region_map.dart)、[offline_source_dialog.dart](lib/offline_source_dialog.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| COV01-01 | 高亮开关与偏好 | P0 | 双端 | TomTom 全新偏好，已下载 D 并将地图移至 L | 找到图层与定位之间的地图按钮，点击两次 | 默认选中，蓝色半透明填充及边界可见。依次隐藏、恢复，镜头与已选路线不变 |
| COV01-02 | 高亮开关与偏好 | P0 | 双端 | 已有下载区域 | 关闭高亮后重进，打开设置检查 Show downloaded regions，再在设置开启并 Apply | 关闭状态可恢复，双向同步，主页面按钮与地图一致，无额外算路请求 |
| COV01-03 | 高亮开关与偏好 | P1 | 双端 | 正在计算路线 | 连续切换开关五次，待响应后重启页面 | 最后一次选择生效，未丢失在途响应，无保存报错，重启后与最后状态一致 |
| COV02-01 | 高亮资格与刷新 | P0 | 双端 | 桩或隔离设备，区域 A 完整、B 部分下载、C 只有路网 | 移至覆盖范围并打开高亮 | 仅完整地图包且有本地边界的 A 显示，不将高亮等同可导航路网 |
| COV02-02 | 高亮资格与刷新 | P1 | 双端 | 本地边界缺失，另一区域正常 | 断网打开高亮并切换样式 | 使用 fetchIfMissing=false，缺失区域跳过，其余区域仍可见，不发边界网络请求 |
| COV02-03 | 高亮资格与刷新 | P0 | 双端 | 高亮开启，已有一条路线 | 从地图管理下载 D 后返回，再删除本次 D 并返回 | 完成后 L 可见蓝色区域，删除后消失，其他已装区域不受影响 |
| COV02-04 | 高亮资格与刷新 | P1 | 双端 | 有 D，桩连续发相同完成集合 | 观察刷新次数，再切换底图、前后台、快速关闭显示 | 重复完成集合不持续重建图层，样式重载后仅一份填充和轮廓，过期异步结果不重新点亮 |
| COV03-01 | 下载网络策略 | P1 | 双端 | TomTom 已配置 Offline | 设置 Downloads 为 Wi-Fi only 和 Any network，去下载页再切回 | 策略与下载页一致，实际 routeMode 仍为 offlineOnly，返回后记住上次策略 |
| COV03-02 | 下载网络策略 | P1 | Android | Android | 选择 Unmetered，查看离线诊断及下载页选项 | networkPolicy 为 unmetered，下载页识别当前值 |
| COV03-03 | 下载网络策略 | P1 | iOS | iOS | 打开设置与下载策略，检查可选项 | 不提供 Unmetered，只可选择 Wi-Fi 或任意网络 |
| COV04-01 | 离线源配置 | P1 | 双端 | 可信测试源，隔离安装 | Offline data source 分别录入 default、latest、fixed 三份 JSON，Save | 解析通过，待 Apply 时显示重启提示，配置值与输入一致 |
| COV04-02 | 离线源配置 | P1 | 双端 | 编辑源 | 尝试错误 JSON、未知 kind、带凭据或查询参数的 URL、版本 ../v | 显示校验错误，不退出表单，不覆盖现用配置 |
| COV05-01 | 引擎重启 | P1 | 双端 | 已准备新源，当前无用户下载任务 | Apply 后先 Cancel，再确认 Restart engine | 取消不重启，确认后旧订阅结束、引擎关闭并按所选源重新初始化。已安装文件保留，记录受影响的测试任务 |
| COV05-02 | 引擎重启 | P1 | 双端 | 桩，初始化延迟或首次失败 | 进入地图等待样式，尝试 Offline，恢复引擎再重试 | 初始化成功前不请求地图资源或边界，离线失败可见，重试成功后正常绘制 |

## NAV

**预览与原生导航**　6 个功能点 · 13 条用例 · 参考 F、L、N

相关代码　[full_navigation_example.dart](lib/full_navigation_example.dart)、[full_navigation/settings.dart](lib/full_navigation/settings.dart)、原生 NavigationLauncherHandler

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| NAV01-01 | 路线预览 | P0 | 双端 | 手动选线，未授权定位 | 点 Preview 后关闭 | 打开原生预览，使用选中线路，无启动导航的权限拦截和 CSV 录制，返回保留选择 |
| NAV02-01 | 全屏模拟导航 | P0 | 双端 | Online，已授予所需权限，选择非首条线路 | 在摘要点 Simulate，观察原生页面和进度 | 只有 Preview 与 Simulate 两个入口，无 Embedded，原生全屏打开所选线，shouldSimulateRoute=true，剩余距离随模拟行驶减少 |
| NAV02-02 | 全屏模拟导航 | P0 | 双端 | D，Offline，已预热底图 | 断网后查询 L 并启动 Simulate | 实际来源 offline，全屏启动且进度更新，过程中无在线算路依赖 |
| NAV02-03 | 全屏模拟导航 | P0 | Android | Android，全新权限状态 | 模拟导航先拒绝定位，随后授权再点 Simulate | 首次留在规划页并提示授权，未切入导航。授权后只启动一次，前台服务可推进进度 |
| NAV02-04 | 全屏模拟导航 | P1 | iOS | iOS，无 GPS 授权 | 处理系统地图弹窗，保持模拟开启并启动 | Flutter 模拟启动分支不额外请求 GPS，原生使用 always 模拟，系统地图权限弹窗单独记录 |
| NAV03-01 | 全屏 GPS 导航 | P0 | 双端 | 已选路线，有可控 GPS 轨迹 | 关闭 Simulate navigation，Apply，点 Start 并授权 | 摘要变 GPS，shouldSimulateRoute=false，进入原生全屏，正常定位下随轨迹更新。iOS 弱 GPS 行为见 R3 |
| NAV03-02 | 全屏 GPS 导航 | P0 | 双端 | 模拟关闭，定位权限拒绝 | 点击 Start 并拒绝授权 | 留在路线页并提示定位，未启动原生导航，原路线可继续浏览 |
| NAV04-01 | 偏航重算 | P0 | 双端 | 隔离设备，离线数据覆盖主路及平行支路，GPS 回放 | Offline 下走离原路线，等待触发偏航 | 原生确认重算成功，几何变化且来源 offline，继续引导。只看箭头移动不足以判定 |
| NAV04-02 | 偏航重算 | P1 | 双端 | Online，有可控偏航轨迹 | 断网后偏航，恢复网络再触发 | 记录首轮重算错误与恢复后新路线，onlineOnly 不回退本地，页面可退出 |
| NAV05-01 | 退出与剩余站点 | P0 | 双端 | 模拟导航，已选备选线 | 原生退出，再次点 Simulate | 回到原规划与选线，可再次启动，没有第二层 Flutter 导航页 |
| NAV05-02 | 退出与剩余站点 | P1 | 双端 | GPS 行程 M，已取得定位，原生或桩可控退出 | 分别回调 refresh=false 及 refresh=true、remaining=2 | 前者清空行程，后者以当前位置为新起点保留末两站并重算 |
| NAV05-03 | 退出与剩余站点 | P1 | 双端 | GPS 行程 M，桩 | 回调 refresh=true 且 remaining 为 0 或大于等于总站数，另测无定位 | 不越界、不误删、不发起错误的新路线 |
| NAV06-01 | 启动防重与错误 | P1 | 双端 | 桩，权限或启动回执延迟 | 快速双击启动，模拟原生启动异常，恢复后再试 | 启动中阻止重复操作，失败提示脱敏，录制收尾，仍能重新启动 |

## STYLE

**单位、导航外观与路线样式**　12 个功能点 · 14 条用例 · 参考 F、N

相关代码　[full_navigation/settings_page.dart](lib/full_navigation/settings_page.dart)、[full_navigation/settings.dart](lib/full_navigation/settings.dart)、原生 Convert

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| STYLE01-01 | 计量单位 | P1 | 双端 | Auto 单位，语言地区可控 | 分别设 US、LR、MM、CN，另手动覆盖 metric 和 imperial | 前三个地区自动英制，其余公制，手动选择覆盖自动值，摘要与分段单位一致 |
| STYLE02-01 | 指令语言 | P1 | 双端 | 联网，有语音包 | 逐个选择 auto、en、fr、de、id、zh-Hans，检查请求并启动 | language 使用对应值，自动模式取语言码，旧印尼语码 in 转 id。单独记录设备 TTS 支持 |
| STYLE03-01 | 导航主题 | P1 | 双端 | 有同一路线 | 分别选择 system、light、dark 并启动，切换系统外观 | 传入正确 themeMode，固定明暗不随系统误切换，系统模式按原生策略切换 |
| STYLE04-01 | 定位标记 | P1 | Android | Android | 依次选 normal、compass、gps 启动 | locationLayerRenderMode 依次为 0、1、2，标记渲染与原生模式一致 |
| STYLE04-02 | 定位标记 | P1 | iOS | iOS | 切换 normal、compass、gps，比较启动参数及原生效果 | 记录发送值与实际标记差异，当前转换未见同名映射，不按 Android 效果直接判定通过 |
| STYLE05-01 | 自定义原生样式 | P1 | 双端 | 两套样式可区分 | 切换 Use native custom style 启动 | useCustomNavigationStyle 与开关一致，原生采用对应默认或自定义样式 |
| STYLE06-01 | 已走路线消隐 | P1 | 双端 | 模拟导航 | 开关 Dissolve traveled route，各走同段路线 | 启用后已走部分随进度消隐，关闭后保留，后续路线仍可见 |
| STYLE07-01 | 速度表 | P1 | 双端 | 有速度回调 | 打开与关闭 Speedometer 后启动 | showSpeedometer 与选择一致，有可用速度时速度表按配置显示 |
| STYLE08-01 | 到达提示 | P1 | 双端 | 短路线，模拟到达 | 分别启用与禁用 Arrival dialog | showArriveDialog 传递正确，终点到达弹层按配置出现或关闭 |
| STYLE09-01 | 隧道夜间模式 | P1 | 双端 | 可复现隧道路段，iOS 选择 system | 开关 Dark mode in tunnels 后模拟驶入及驶离 | 开启时按原生能力进出夜间效果，关闭时不因该选项强制变暗，固定主题另记 |
| STYLE10-01 | 规划页线色 | P2 | 双端 | 已展示路线 | 依次选 Blue、Teal、Purple、Orange 并 Apply | 地图主线颜色对应选择，已选路线保留，不因换色增加算路请求 |
| STYLE11-01 | 规划页线宽 | P2 | 双端 | 已展示路线 | Line width 设 0.4、0.7、1.6，核对主线与备选线 | 滑块间隔 0.1，显示一位小数，主备线宽同步变化，无额外算路 |
| STYLE12-01 | Android 原生设置入口 | P1 | Android | Android | 分别点 Native navigation style、Native route line style、Native developer options 并返回 | 对应页面分别打开且可返回，原生异常有提示 |
| STYLE12-02 | Android 原生设置入口 | P1 | iOS | iOS | 展开导航样式、路线样式、开发选项 | 三个 Android 专用入口均隐藏，Flutter 侧通用设置可用 |

## CFG

**设置、诊断与日志**　10 个功能点 · 15 条用例 · 参考 F

相关代码　[full_navigation/settings_page.dart](lib/full_navigation/settings_page.dart)、[offline_diagnostics.dart](lib/offline_diagnostics.dart)、[offline_test_store.dart](lib/offline_test_store.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| CFG01-01 | 保存和放弃 | P0 | 双端 | 已有路线 | 分别通过 Options 和齿轮进入，改参数后直接返回，再试 Apply | 两入口同一设置页，直接返回放弃草稿，Apply 保存且只在需要时重算 |
| CFG01-02 | 保存和放弃 | P1 | 双端 | 桩，设置文件写入失败 | 修改设置后 Apply | 提示当前会话仍生效，UI 不锁死，重启后不假定已持久化 |
| CFG02-01 | 会话密钥 | P0 | 双端 | 隔离账号与可信测试服务 | API settings 中输入测试密钥，Done、Apply，查看设置文件、请求和诊断 | 输入被遮挡，仅本次会话更新 SDK，不把新密钥明文写入导航偏好或诊断 |
| CFG02-02 | 会话密钥 | P1 | 双端 | 当前密钥有效 | New key 留空，调整其他设置并重新请求 | 现有密钥仍有效，取消弹窗不提交草稿 |
| CFG03-01 | 服务地址 | P1 | 双端 | 受控 HTTPS 服务 | Global 与 Routing 填不同受信任地址，应用后地点搜索、算路 | 搜索使用全局地址，算路使用 Routing 地址，诊断仅展示允许字段 |
| CFG03-02 | 服务地址 | P1 | 双端 | API settings | 依次输入 HTTP、相对地址、用户信息、查询串、片段、非根路径 | 全局与算路地址拒绝以上输入，保留编辑现场，未向错误域名发请求 |
| CFG04-01 | 导航样式 URL | P1 | 双端 | 准备可访问的可信 HTTPS 样式 | 输入带资源路径的样式 URL 后分别 Preview、明暗主题启动，最后留空 | 允许样式路径，预览和启动参数带指定值，清空恢复默认，iOS 夜间效果需单独记录 |
| CFG05-01 | 路线诊断 | P1 | 双端 | 先成功再返回一个空路线错误 | 逐次打开 Last route request and result | 分别展示 request、source、routes、message、code、details，可复制，错误不沿用旧路线 |
| CFG06-01 | 调用历史 | P1 | 双端 | 打开 Enable logging 后 Apply | 完成算路、预览和全屏启动，查看 Call history | 按时间倒序见 fetchRoute、previewNavigation、startNavigation 及状态和耗时，不暴露密钥 |
| CFG06-02 | 调用历史 | P2 | 双端 | 已有日志，桩可批量发起请求 | 累计超过 80 条，再关闭日志 Apply 并重开 | 仅保留最近 80 条，关闭后历史清空，无旧记录回流 |
| CFG07-01 | 脱敏 | P0 | 双端 | 桩，在异常、嵌套字段及 URL 中放置专用假 key 和 token | 触发错误后查看提示、历史、路线诊断 | 假密钥不可见，敏感内容替换成 [REDACTED]，非敏感错误码可用于定位 |
| CFG08-01 | 离线诊断 | P1 | 双端 | TomTom 且已初始化 | 打开 Offline diagnostics，再模拟其中一个子调用出错 | 正常显示配置、预览状态、已安装清单及健康数据，错误时展示可读的脱敏信息 |
| CFG09-01 | CSV 录制 | P1 | 双端 | 专用测试轨迹，开启 Record navigation CSV | 先预览再启动模拟后退出，检查原生日志会话 | 预览不启动录制，导航启动时打开，收到退出回调或销毁时结束，只检查本次测试文件 |
| CFG09-02 | CSV 录制 | P1 | 双端 | 桩，录制已被其他会话占用或导航启动抛错 | 分别模拟 startLog=false 和成功后导航失败 | 前者不关闭他人日志，后者调用 stopLog 释放本次录制，页面可重试 |
| CFG10-01 | 关于与许可 | P2 | 双端 | 设置页底部 | 打开 About，再查看许可证并返回 | 显示 NBNavigation examples 及当前页面声明版本，许可证页面可返回，草稿仍保留 |

## DL

**关联页 · Offline maps management**　12 个功能点 · 19 条用例 · 参考 D、G、L

相关代码　[offline_maps_page.dart](lib/offline_maps_page.dart)、[offline_maps_controller.dart](lib/offline_maps_controller.dart)、[offline_region_list.dart](lib/offline_region_list.dart)、[offline_discovery_view.dart](lib/offline_discovery_view.dart)

| ID | 功能点 | 优先级 | 平台 | 前置条件与数据 | 操作步骤 | 预期结果与检查点 |
|---|---|---|---|---|---|---|
| DL01-01 | 下载页入口与生命周期 | P0 | 双端 | TomTom，全程有测试账号 | 从主页面下载图标和 Online & offline 中的入口各进入一次，退出 | 可访问四个标签。每次打开与关闭配对使用同一 pageId，不因退出而取消后台下载 |
| DL01-02 | 下载页入口与生命周期 | P1 | 双端 | 桩，首次初始化失败后恢复 | 进入管理页并点 Retry | 失败显示错误，可重试初始化，恢复后能加载目录和本地记录 |
| DL02-01 | 国家与目录 | P1 | 双端 | 至少两国有数据 | Regions 勾选一个区域后切换国家，再重新进入 | 旧选择清空，列表换为新国家，重进恢复上次有效国家 |
| DL02-02 | 国家与目录 | P1 | 双端 | 网络目录失败但本地已有 D | 打开管理页并切 Downloads，再恢复联网点 Retry | 本地记录仍可见，目录失败可重试，已下载数据不丢失 |
| DL03-01 | 层级展开与搜索 | P1 | 双端 | 目录含三级行政区、同名父子和缺级样本 | 逐层展开收起，搜索名称、上级名、目录名和区域 ID | 层级及叶子正确，分组无下载 ID，同名节点不误合并，搜索不区分大小写 |
| DL03-02 | 层级展开与搜索 | P2 | 双端 | 窄屏且软键盘展开 | 搜索不存在名称，清空并重新选择一条 | 空结果反馈可见，搜索域和可下载条目仍能操作，无布局溢出 |
| DL04-01 | 区域边界预览 | P1 | 双端 | Regions 有有效区域 | 点名称预览并返回，再测试无边界样本 | 地图缩放到多边形或多多边形，显示蓝色边界。缺失时提示不可用，列表仍可操作 |
| DL04-02 | 区域边界预览 | P1 | 双端 | 断网且 D 有缓存边界 | 从 Downloads 点已安装条目 | 只查本地边界，预览成功，不触发详情网络拉取 |
| DL05-01 | 批量下载 | P0 | 双端 | Wi-Fi，两个可下载的测试区域 | 勾选两个叶子，点 Download selected (2)，快速重复操作 | 每个 ID 只启动一次，进度按区域独立展示，完成且无更新的区域不再可下载 |
| DL06-01 | 周边查找 | P1 | 双端 | 选定国家，Around Area | 移动地图中心，半径分别设 5、25、100 km，点 Find regions in this area | 请求使用当前中心和国家，半径为 5000、25000、100000 米，滑块步长 5 km |
| DL06-02 | 周边查找 | P1 | 双端 | 桩，返回重复 ID、已下载及空结果 | 查找并选择可用区域，点 Download selected | 按 ID 去重，已完整且无更新的条目不可选，无结果显示当前国家没有匹配项 |
| DL07-01 | 沿线查找 | P1 | 双端 | 选定美国，打开 Along Route | 只填起点再填写终点，点 Get route and find regions | 少一点时按钮禁用，完整后请求在线 car、fast、full、polyline6，坐标经度在前，显示路线与候选区域 |
| DL07-02 | 沿线查找 | P1 | 双端 | 主页面为 Offline | 联网与断网分别执行沿线查找，再替换终点 | 沿线发现使用独立在线请求，断网错误可见，换点清旧线，不改变主页面的 routeMode |
| DL08-01 | 下载进度与更新 | P0 | 双端 | 下载测试区域 D | 观察 Downloads 两行状态及本地安装结果 | Routing 与 Map 分开显示。路网完成且地图 packagesComplete 才作为双数据集就绪，不仅看百分比 |
| DL08-02 | 下载进度与更新 | P1 | 双端 | 桩，已安装区域存在路网或地图新版 | 打开菜单并点 Update，再刷新 | 可选 Update，更新对应区域，不重复创建相同 ID，无更新后隐藏该操作 |
| DL09-01 | 暂停与续传 | P1 | 双端 | 隔离大区域处于 Running | Pause 后查看操作，再 Resume | 已暂停可恢复，恢复后进度继续。实际状态按 SDK 回报展示，忙时防重复触发 |
| DL10-01 | 取消下载 | P1 | 双端 | 测试区域处于排队、下载或暂停 | 逐一执行 Cancel download 并重新打开下载页 | 任务停止，不误删其他已装区域，不残留错误的运行状态 |
| DL11-01 | 部分失败恢复 | P0 | 双端 | 桩，分别模拟路网失败、地图失败 | 打开 Downloads 核对两个子状态，恢复后 Resume | 已成功部分保留，失败部分可识别且能恢复，未双完成前不误报完整覆盖 |
| DL12-01 | 删除与清理 | P0 | 双端 | 只使用本轮新建的 D | Delete 先取消，再确认删除，返回主地图 | 取消后数据完整，确认后移除本次路网和地图，列表与高亮同步更新，其他下载不变 |
