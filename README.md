<div align="center">
    <img width="200" height="200" src="https://github.com/guozhigq/pilipala/blob/main/assets/images/logo/logo_android.png">
</div>

<div align="center">
    <h1>PiliPala</h1>
<div align="center">
    
![GitHub repo size](https://img.shields.io/github/repo-size/guozhigq/pilipala) 
![GitHub Repo stars](https://img.shields.io/github/stars/guozhigq/pilipala) 
![GitHub all releases](https://img.shields.io/github/downloads/guozhigq/pilipala/total) 

</div>
    <p>使用 Flutter 开发的 BiliBili 第三方客户端</p>
    
<img src="https://github.com/guozhigq/pilipala/blob/main/assets/screenshots/510shots_so.png" width="32%" alt="home" />
<img src="https://github.com/guozhigq/pilipala/blob/main/assets/screenshots/174shots_so.png" width="32%" alt="home" />
<img src="https://github.com/guozhigq/pilipala/blob/main/assets/screenshots/850shots_so.png" width="32%" alt="home" />
<br/>
<img src="https://github.com/guozhigq/pilipala/blob/main/assets/screenshots/main_screen.png" width="96%" alt="home" />
<br/>
</div>

## 本分支新增功能

- **通用播放列表**：在“我的 → 播放列表”管理在线与本地视频，支持具体分 P、搜索筛选、批量编辑、顺序/列表循环/单曲循环/随机播放，以及统一的历史进度开关。
- **离线缓存**：单个视频与列表批量缓存、进度展示、取消和重试未完成项目；Android 可用空间提示，删除共享缓存前显示受影响列表。列表与已完成缓存本机共享。
- **加载与恢复**：加载失败可重试，分页失败保留已有内容，直播断流自动重连（最多 5 次）。
- **页面状态保留**：返回列表时保留滚动位置、筛选条件和已加载内容，历史记录与稍后再看删除后同步更新。
- **错误诊断**：提供可控的诊断记录、查看、复制与清空入口，对记录内容进行脱敏和范围限制。
- **屏蔽管理**：支持仅本地屏蔽、仅 B 站拉黑或两者同时操作，提供对应解除入口；过滤被屏蔽用户的视频与动态。
- **动态与我的页**：动态统一渲染图文、视频及引用原文；最常访问与关注直播分区展示；“我的”集中展示账号资料、统计、播放列表和缓存入口。
- **账号隔离**：资料与统计自动刷新，旧请求不能覆盖新账号；本地屏蔽和具体播放进度按账号隔离，访客单独保存、不自动合并。切换账号停止旧缓存任务，保留已完成文件。

批量缓存的继续/重试限当前会话，未完成文件重新下载，暂不支持字节级断点续传或进程结束后恢复任务。非 Android 平台暂不提供可用空间读取。

## 开发环境

### macOS 桌面试用版

侧栏顶部小电视采用一体式绿色 P 形外壳，不再叠加角落图标徽章；动画按以下顺序实施：

1. 已完成：待机时轻微呼吸和间歇眨眼，动画之间休息。
2. 已完成：悬停时歪头、眼睛跟随指针，离开后恢复。
3. 待实现：接入真实播放状态，显示开心表情及轻微天线摆动。
4. 待实现：接入暂停状态，安静待机并短暂眨眼。
5. 待实现：接入加载状态，注视转动的小圆点。
6. 待实现：接入网络断开状态，显示困惑表情与断线标记。
7. 待实现：登录成功后短暂挥手或跳跃，再恢复当前状态。

当前动画使用 Flutter 原生绘制，不新增动画依赖；窗口失焦、侧栏卸载或启用减少动画时停止运动。尚未接入的业务状态不会用随机动画模拟。

桌面首页、收藏夹及其内容、观看历史、稍后再看、播放列表和离线缓存提供显式刷新入口，按钮等待请求完成并阻止重复点击。首页顶栏持续可见；刷新复用原有加载流程，不控制正在播放的视频。

桌面默认快捷键：已接入统一刷新按钮的页面支持 `⌘R`（其他桌面为 `Ctrl+R`）和 `F5`；返回支持 `Alt+←`，macOS 另支持 `⌘[`。当前视频页无需先点击播放器，即可使用 `Space` 播放/暂停、`←`/`→` 后退/前进 5 秒（不含直播）、`F` 切换全屏，视频详情全屏时 `Esc` 退出。输入框编辑或其他弹窗覆盖时不触发后台播放器快捷键；窗口本身仍需处于系统激活状态。快捷键成功执行后，窗口中央显示 2 秒深色半透明图标与文字提示，重复操作替换提示且不抢焦点。

在「设置 → 桌面快捷键」中点击操作并录入组合键，自定义绑定会替换该操作的全部默认按键，保存后立即生效并在本机持久化。支持冲突提示、常见系统保留键检查和恢复全部默认；刷新按钮提示同步更新。部分系统快捷键可能被操作系统拦截，不建议选用。配置损坏时回退默认，设置页显示修复提示。

侧栏导航默认使用 `⌘1`～`⌘4`（其他桌面为 `Ctrl+1`～`Ctrl+4`），按当前侧栏顺序跳转，默认对应首页、动态、排行榜、我的。从详情页使用时会返回主页面再切换标签。输入框编辑、弹窗及隐藏侧栏的全屏状态下不触发。设置中可修改「侧栏第 1～4 页」绑定；已有自定义数字键优先保留，冲突的新增默认侧栏键显示为未绑定。

维护侧栏时：增加第 5 个及后续页面，需要同步扩展 `DesktopCommand`、`desktopSidebarCommands`、默认数字键和操作标签，并更新导航测试。`desktop_shell_test.dart` 会检查默认页面数量是否超过快捷键槽位；跳转目标始终读取 `navigationBars`，不另行硬编码页面路由。

按住 `⌘`（其他桌面为 `Ctrl`）时，侧栏各项名称下显示当前快捷键标签；松开或窗口失焦后隐藏。提示跟随自定义绑定更新，未绑定的操作会明确显示“未绑定”；预留固定提示高度，不因按键状态改变而移动侧栏按钮。

侧栏提示采用主题适配的浅色轻描边键帽，选中页使用淡主题色，默认数字组合显示为 `⌘ 1` 等。显示和隐藏使用 120ms 淡入淡出，系统启用减少动画时取消过渡；深色模式使用对应主题配色。

视频页返回按钮复用相同键帽提示：按住 `⌘`（其他桌面为 `Ctrl`）时显示当前“返回上一页”绑定，松开或失焦后淡出。键帽与鼠标悬停提示都读取用户配置，修改后即时同步，不固定为默认按键。

返回按钮文字在提示隐藏时垂直居中，按住修饰键后以 120ms 上移，为下方键帽让出空间；松开后回到中央。按钮尺寸和点击区域保持不变，减少动画设置下直接切换位置。

统一桌面刷新按钮采用相同交互：默认图标居中，按住修饰键后上移并显示用户实际刷新绑定，松开后复原。加载指示器沿用相同布局，刷新期间仍禁止重复请求；提示与悬停文字随配置即时更新。

桌面视频悬停工具栏提供清晰度和播放设置入口，复用原有账号可用画质与切换逻辑，离线视频不提供清晰度切换。详情收起把手采用贴边细条样式，视觉宽 12 像素、鼠标触发带宽 28 像素。

桌面视频进度条支持鼠标悬停快照预览：显示目标时间及附近的 B 站快照，不改变播放位置。首次悬停才请求元数据，移动鼠标复用索引；切换视频隔离旧请求。预览需要网络和有效的来源视频标识，不支持直播或无来源标识的本地视频；接口或图片失败时显示提示。快照并非逐帧解码，无法保证与目标时刻的每一帧完全一致。

桌面播放控制随鼠标进入/移动于视频区域显示，离开视频区域隐藏；普通模式靠近视频右边缘可显示详情收起按钮，展开后保留恢复按钮。展开视频仅隐藏简介/评论，不改变窗口或侧栏；播放器全屏使用 macOS 窗口快照恢复进入前的位置、大小与边框状态。

动态页在内容区宽度达到 1000 逻辑像素时，将最常访问与关注直播放入右侧独立滚动栏；窄窗口收起为可展开入口。信息流保留原滚动状态与已加载内容，分类采用紧凑筛选按钮；用户条目可进入主页，直播提供独立“观看”入口。

桌面侧栏跨路由保留，进入视频、用户资料或设置等页面仍可切换主栏目；视频显式全屏时隐藏，退出全屏或离开播放页后恢复。动态、排行榜、我的采用统一标题与刷新入口、限宽内容区和浅色留白；“我的”在宽窗口显示账号与内容双区，窄窗口自动纵向排列。手机端保留原布局。

视频详情在宽窗口采用播放器与简介/评论双区布局，窄窗口自动上下排列；顶部提供固定返回和播放队列入口，支持 `Alt+←` / `⌘+[` 返回、`Esc` 退出全屏。登录使用可移动、可调整大小的独立窗口，关闭即取消本次登录。桌面布局复用原有播放及账号逻辑，手机布局保持不变。

复用移动端业务逻辑，宽窗口提供左侧导航，初始窗口为 1100×760；已隔离手机专用状态栏和方向控制。登录、完整播放交互与桌面快捷键仍需单独验收，不代表与 Android 功能完全等同。

macOS 登录使用系统 WKWebView 打开与 Android 相同的 B 站登录网页及移动端 User-Agent，不再使用自建二维码登录入口。网页登录写入完整凭据后自动同步，应用会验证账号后保存登录状态；未自动返回时可点击窗口底部“完成登录”检查凭据状态。手机端收到登录提示并不代表 Mac 已完成登录。取消不会导入网页凭据。网页登录使用临时会话，仅同步 B 站根域 Cookie，不记录凭据；网络失败可重新加载或重试。现有 Android 登录方式不变。

需要完整 Xcode（Command Line Tools 不足）及 CocoaPods。指定实际 Xcode 路径后，可使用已有脚本构建：

```bash
DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" ./script/build.sh --platform macos --skip-pub
```

产物位于 `build/macos/Build/Products/Release/pilipala.app`。本机构建未经过 Apple 分发公证；不应当作正式签名安装包发布。

Xcode 13.4 不支持 ```auto_orientation```，请注释相关代码

```bash
[✓] Flutter (Channel stable, 3.19.6, on macOS 14.1.2 23B92 darwin-arm64, locale
    zh-Hans-CN)
[✓] Android toolchain - develop for Android devices (Android SDK version 34.0.0)
[✓] Xcode - develop for iOS and macOS (Xcode 15.1)
[✓] Chrome - develop for the web
[✓] Android Studio (version 2022.3)
[✓] VS Code (version 1.87.2)
[✓] Connected device (3 available)
[✓] Network resources
```

## 技术交流

Telegram: [https://t.me/+1DFtqS6usUM5MDNl](https://t.me/+1DFtqS6usUM5MDNl)

Telegram Beta 版本：@PiliPala_Beta

QQ 频道: https://pd.qq.com/s/365esodk3

## 功能

目前着重移动端 (Android、iOS)，暂时没有适配桌面端、Pad 端、手表端等

现有功能及[开发计划](https://github.com/users/guozhigq/projects/5)

- [x] 推荐视频列表 (app 端)
- [x] 最热视频列表
- [x] 热门直播
- [x] 番剧列表
- [x] 屏蔽黑名单内用户视频
- [x] 排行榜

- [x] 用户相关
  - [x] 粉丝、关注用户、拉黑用户查看
  - [x] 用户主页查看
  - [x] 关注/取关用户
  - [x] 离线缓存
  - [x] 稍后再看
  - [x] 观看记录
  - [x] 我的收藏
  - [x] 黑名单管理 
  
- [x] 动态相关
  - [x] 全部、投稿、番剧分类查看
  - [x] 动态评论查看
  - [x] 动态评论回复功能
  - [x] 动态未读标记 

- [x] 视频播放相关
  - [x] 双击快进/快退
  - [x] 双击播放/暂停
  - [x] 垂直方向调节亮度/音量
  - [x] 垂直方向上滑全屏、下滑退出全屏
  - [x] 水平方向手势快进/快退
  - [x] 全屏方向设置
  - [x] 倍速选择/长按 2 倍速
  - [x] 硬件加速 (视机型而定)
  - [x] 画质选择 (高清画质未解锁)
  - [x] 音质选择 (视视频而定)
  - [x] 解码格式选择 (视视频而定)
  - [x] 弹幕
  - [x] 字幕
  - [x] 记忆播放
  - [x] 视频比例：高度/宽度适应、填充、包含等
  - [x] 视频快照
  - [x] 直播弹幕
     
- [x] 搜索相关
  - [x] 热搜
  - [x] 搜索历史
  - [x] 默认搜索词
  - [x] 投稿、番剧、直播间、用户搜索
  - [x] 视频搜索排序、按时长筛选
    
- [x] 视频详情页相关
  - [x] 视频选集 (分 p) 切换
  - [x] 点赞、投币、收藏/取消收藏
  - [x] 相关视频查看
  - [x] 评论用户身份标识
  - [x] 评论 (排序) 查看、二楼评论查看
  - [x] 主楼、二楼评论/表情回复功能
  - [x] 评论点赞
  - [x] 评论笔记图片查看、保存

- [x] 设置相关
  - [x] 画质、音质、解码方式预设      
  - [x] 图片质量设定
  - [x] 主题模式：亮色/暗色/跟随系统
  - [x] 震动反馈 (可选)
  - [x] 高帧率
  - [x] 自动全屏
- [ ] 等等

## 下载

可以通过右侧 Releases 进行下载或拉取代码到本地进行编译

### 从 F-Droid 安装

<a href="https://f-droid.org/packages/com.guozhigq.pilipala">
    <img src="https://fdroid.gitlab.io/artwork/badge/get-it-on-zh-cn.png"
    alt="Get it on F-Droid"
    height="80">
</a>

## 声明

此项目 (PiliPala) 是个人为了兴趣而开发, 仅用于学习和测试。
所用 API 皆从官方网站收集, 不提供任何破解内容。

感谢使用

## 致谢

- [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)
- [flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer)
- [media-kit](https://github.com/media-kit/media-kit)
- [dio](https://pub.dev/packages/dio)
- 等等
