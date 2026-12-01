# 简单博客 iOS 客户端

简单博客是一个安静、自在的写作小天地。这个原生 iOS 客户端连接你自己的简单博客后端：填域名，用账号密码 + 两步验证码或通行密钥登录，然后在手机上管理文章与全部内容模块。

<img src="Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="120" alt="App icon">

## 能做什么

- 首次打开填写后端地址（`https://blog.example.com`，内网可用 `http://192.168.1.10:33001`），支持最近使用记录
- 账号密码登录，自动识别两步验证（TOTP 或备份码）
- 通行密钥登录：打开后端的安全中转页，在系统浏览器里用 Face ID / Touch ID 确认，再通过一次性授权码回到 App
- 工作台首页：毛玻璃悬浮顶栏、指标概览条（文章 / 草稿 / 待审评论 / 置顶）、筛选 Tab 双弹簧下划线、标签滚动两端渐变遮罩、大标题随滚动收缩并在下拉时轻微回弹放大
- 搜索图标形变展开为圆角输入框，按标题 / 标签 / 正文实时过滤
- 文章卡片：状态胶囊、标签、日期与字数；左滑置顶、隐藏、删除
- 文章编辑：对齐 Web 后台——标题、链接 ID、日期、标签、隐藏、整篇加密与访问口令、加密文章解锁、加密片段插入 / 解除、Markdown 工具栏（H1–H3、加粗、斜体、删除线、大写、引用、行内代码、链接、图片、列表、分隔线）、内容 / 预览 / 对照三种模式；站点没有封面功能，编辑器也不使用封面
- 从相册选图，上传到后端后自动插入 Markdown 图片语法
- 首页模块切换条：文章、瞬间、友链、工具、状态、奇奇怪怪、探针按站点启用的模块动态出现，切换即加载对应数据
- 模块页面：文章工作台、评论审核（通过 / 拒绝 / 回复）、友链（全部 / 待审 / 已上线 / 已驳回，可通过 / 驳回 / 编辑 / 删除）、探针（统计、服务器列表、立即探测）、其余模块的卡片列表；每个模块页都有「+」可直接新建
- 模块化管理：列表与表单字段由后端 `GET /api/admin/modules` 下发；设置页「首页模块」的数量随发布、删除、审核实时刷新
- 站点设置：名称、标题、副标题、头像文字、页脚备案、社交链接
- 安全中心：改密码、改用户名、两步验证、备份码、通行密钥、登录设备（下线 / 重命名 / 封禁）
- 深色模式与 iOS 18 深色 / 着色图标；App 内头像优先使用站点真实头像，没有时按昵称哈希生成低饱和渐变
- 会话保存在钥匙串，退出登录时清除；服务器地址与账号留在本机设置里

## 环境要求

| 项目 | 要求 |
| --- | --- |
| iOS | 17.0+ |
| Xcode | 16.0+（含 iOS 17 SDK） |
| 工程生成 | [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.4x |
| 后端 | v3.4+（文章置顶、模块元数据与品牌默认值）；仅用账号密码时 v3.1 也可以 |

## 安装包与打包

已构建好的未签名 IPA（arm64，iOS 17+）在 [Release](https://github.com/usxs/simple-blog/releases/tag/ios-unsigned)：

- `SimpleBlog-unsigned.ipa` 与同名 `.sha256` 校验文件
- 未签名包不能直接双击安装，任选一种方式：
  - **Sideloadly / AltStore / SideStore**：导入 IPA，用自己的 Apple ID 重签后安装（免费账号 7 天有效，付费开发者 1 年）
  - **TrollStore**：支持的系统上可直接安装未签名 IPA
  - **自有开发者证书**：用 Xcode 打开工程直接 Run，或用 `xcodebuild -exportArchive` 导出签名包

本机有 Xcode 时也可以一条命令重新构建：

```bash
cd ios
./scripts/build-ipa.sh          # 产物：ios/SimpleBlog-unsigned.ipa
```

需要 Xcode 16+ 和 `xcodegen`。CI 里由 `.github/workflows/ios-ipa.yml` 在 macOS runner 上自动构建，push 改动到 `ios/**` 后会覆盖更新 Release 资源。

## 生成工程并运行

```bash
# 安装 XcodeGen（任选其一）
brew install xcodegen
# 或从 https://github.com/yonaskolb/XcodeGen/releases 下载后把 xcodegen 放进 PATH

cd ios
xcodegen generate
open SimpleBlog.xcodeproj
```

在 Xcode 里选择自己的 Team（`Signing & Capabilities`），连真机或模拟器后 Run。

> 模拟器访问本机后端用 `http://127.0.0.1:33001`；真机访问电脑上的后端要用局域网地址，例如 `http://192.168.1.10:33001`。

## 首次使用

1. 打开 App，填写后端域名（可以不带 `https://`，默认补 https）。
2. 用管理员账号密码登录；开启了两步验证会多出验证码输入框。
3. 登录后进入工作台：顶部是站点名、指标条与筛选 Tab，下面是文章卡片；右上角「+」新建，卡片左滑可置顶 / 隐藏 / 删除。
4. 点文章进入编辑页：填写标题、链接 ID、日期、标签，按需开启「在前端隐藏」或「整篇加密」并设置访问口令；正文可用工具栏插入格式、加密片段，右上角切换内容 / 预览 / 对照。
5. 设置页可管理内容模块（瞬间、评论、工具、状态、奇奇怪怪）、站点信息与账号安全。
6. 如果后端支持且已注册通行密钥，登录页会多出「使用通行密钥登录」：

   App → `ASWebAuthenticationSession` 打开 `https://你的域名/app-login?redirect=simpleblog://auth&state=…`
   → 页面里确认通行密钥（或账密）→ 回跳 `simpleblog://auth?code=…&state=…`
   → App 调 `POST /api/auth/app/exchange` 换会话 token。

   整个过程 App 不接触 WebAuthn 私钥，也不共享 Safari 的 Cookie。

## 后端要求与配置

- 账号密码登录不需要改后端。
- 文章置顶（`pinned`）需要后端 v3.4+，否则保存时该字段会被忽略。
- 通行密钥中转需要后端 v3.2+（`backend/backend/app-auth.js`，路由 `/app-login`、`/api/auth/app/*`）。
- 反向代理后请确认 `WEBAUTHN_RP_ID` 与 `WEBAUTHN_ORIGIN` 是你的真实域名（HTTPS），否则通行密钥注册 / 登录会校验失败。
- 回调白名单默认只允许 `simpleblog://`；如需自定义 scheme，设置 `APP_AUTH_REDIRECTS=myapp://auth`（逗号分隔）。
- 后端必须部署在域名根路径，不能挂在 `/blog` 之类子路径下（App 和 Web 一样依赖根路径的 `/api/*`）。

## 目录结构

```
ios/
├── project.yml                 # XcodeGen 工程描述
├── Config/Info.plist           # 由 xcodegen 生成，含 simpleblog:// URL scheme
├── Resources/Assets.xcassets   # AppIcon（含深色 / 着色）与主题色
├── App/                        # SwiftUI 界面层
│   ├── SimpleBlogApp.swift     # @main
│   ├── AppModel.swift          # 登录状态、文章 / 模块 / 安全数据与操作
│   ├── PasskeyLogin.swift      # ASWebAuthenticationSession 中转登录（仅 iOS）
│   ├── Theme.swift             # 语义色、按钮、输入框、状态胶囊、动效曲线
│   ├── AvatarView.swift        # 哈希渐变头像 / 站点真实头像
│   ├── CoverColorExtractor.swift # 颜色采样与对比度计算
│   └── Views/
│       ├── HomeView.swift      # 工作台首页与 6 套顶栏交互
│       ├── AdminHeaderView.swift # 顶栏、指标条、筛选 Tab
│       ├── PostListView.swift  # 文章卡片与左滑操作
│       ├── PostDetailManageView.swift # 文章编辑 / 预览 / 加密
│       ├── ModuleCenterView.swift # 内容模块中心
│       ├── LinksView.swift     # 友链管理与审核
│       ├── ProbeView.swift     # 探针统计与服务器
│       ├── ModuleFeedView.swift # 通用模块卡片列表
│       ├── ModuleItemEditorView.swift # 模块动态表单
│       ├── CommentsView.swift  # 评论审核与回复
│       ├── SettingsView.swift  # 站点设置与安全中心
│       └── SecurityViews.swift # 密码 / 用户名 / TOTP / 通行密钥 / 会话
└── SimpleBlogKit/              # SwiftPM 网络层（可独立测试）
    ├── Sources/SimpleBlogKit/
    │   ├── ServerAddress.swift
    │   ├── APIClient.swift
    │   ├── AuthAPI.swift
    │   ├── AdminAPI.swift      # 模块元数据、评论、会话、安全设置
    │   ├── Models.swift
    │   ├── JSONValue.swift
    │   ├── APIError.swift
    │   └── KeychainSessionStore.swift
    ├── Sources/SimpleBlogCheck/ # 命令行冒烟测试
    └── Tests/                  # XCTest（需要 Xcode）
```

## 网络层要点

- 不使用 `URLSession` 自带的 Cookie 存储：App 手动把 token 放进 `Cookie: console_session=…`，登录态更可控。
- 非 GET 请求会带 `Origin: https://你的域名`，满足后端 CSRF 的 `assertSameOrigin` 校验；不带 Origin 的原生请求后端也会放行。
- 会话来源有两处：登录响应的 `Set-Cookie`，或 `/api/auth/app/exchange` 返回的 `token`。
- 上传图片后会对返回的绝对地址做 scheme 归一化：后端用 `x-forwarded-proto`（无则按连接是否加密）拼地址，Kit 会按服务器真实 scheme 纠正。

## 测试

```bash
cd ios/SimpleBlogKit
swift build

# 对一个运行中的后端做冒烟测试（会创建并删除一篇 iOS-冒烟-* 文章）
SIMPLEBLOG_TEST_SERVER=http://127.0.0.1:33001 \
SIMPLEBLOG_TEST_USERNAME=admin \
SIMPLEBLOG_TEST_PASSWORD=你的密码 \
swift run simpleblog-check
```

有 Xcode 的环境还可以跑 XCTest：

```bash
cd ios/SimpleBlogKit
SIMPLEBLOG_TEST_SERVER=http://127.0.0.1:33001 SIMPLEBLOG_TEST_PASSWORD=… swift test
```

## 已知限制

- 暂未包含：IndexNow / Telegram 推送、友链审核、备份与迁移、探针节点等后台高级项；这些仍在网页后台完成。
- Markdown 渲染是轻量自研实现，不是完整 CommonMark；表格、脚注等语法会按段落显示。
- 通行密钥登录依赖系统浏览器；如果设备上没有可用通行密钥，继续用账号密码即可。
- 为了支持内网 HTTP 后端，`Info.plist` 打开了 `NSAllowsArbitraryLoads`。如果只部署 HTTPS，上架前可以删掉这一项收紧传输安全。

## 安全说明

- 会话 token 存在钥匙串（`AfterFirstUnlockThisDeviceOnly`），App 不保存明文密码。
- 授权码一次性使用、60 秒过期；建码每分钟最多 20 次、兑换每分钟 40 次。
- 退出登录会调用 `/api/auth/logout` 使服务端会话失效，并删除本机钥匙串条目。
