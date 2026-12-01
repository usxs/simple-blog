# 简单博客 iOS 客户端

原生 iOS 客户端：填自己的后端域名，用账号密码 + 两步验证码，或通行密钥登录，然后在手机上浏览、写文章、传图，并管理后端的全部内容模块与账号安全。

<img src="Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="120" alt="App icon">

## 能做什么

- 首次打开填写后端地址（`https://blog.example.com`，内网可用 `http://192.168.1.10:33001`），支持最近使用记录
- 账号密码登录，自动识别两步验证（TOTP 或备份码）
- 通行密钥登录：打开后端的安全中转页，在系统浏览器里用 Face ID / Touch ID 确认，再通过一次性授权码回到 App
- 首页顶部导航：玻璃悬浮顶栏、Tab 双弹簧下划线、两端渐变遮罩、滚动时大标题收缩回弹、搜索图标形变展开、顶栏按封面主色适配文字明暗
- 文章列表与搜索（标题 / 标签 / 正文）、下拉刷新、Markdown 详情
- 写文章 / 编辑 / 删除 / 隐藏，标签用逗号分隔，支持 Markdown 预览
- 从相册选图，上传到后端后自动插入 Markdown 图片语法
- 模块化管理：瞬间、评论（通过 / 拒绝 / 回复）、工具、状态、奇奇怪怪；列表与表单字段由后端 `GET /api/admin/modules` 下发
- 站点设置：名称、标题、副标题、头像文字、页脚备案、社交链接
- 安全中心：改密码、改用户名、两步验证、备份码、通行密钥、登录设备（下线 / 重命名 / 封禁）
- 深色模式与 iOS 18 深色 / 着色图标；App 内头像始终跟随站点「头像文字」
- 会话保存在钥匙串，退出登录时清除；服务器地址与账号留在本机设置里

## 环境要求

| 项目 | 要求 |
| --- | --- |
| iOS | 17.0+ |
| Xcode | 16.0+（含 iOS 17 SDK） |
| 工程生成 | [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.4x |
| 后端 | v3.2+；仅用账号密码时 v3.1 也可以 |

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
3. 登录成功后进入文章列表，右上角笔形按钮写文章，列表左滑删除，详情页右上角菜单可编辑 / 删除。
4. 如果后端支持且已注册通行密钥，登录页会多出「使用通行密钥登录」：

   App → `ASWebAuthenticationSession` 打开 `https://你的域名/app-login?redirect=simpleblog://auth&state=…`
   → 页面里确认通行密钥（或账密）→ 回跳 `simpleblog://auth?code=…&state=…`
   → App 调 `POST /api/auth/app/exchange` 换会话 token。

   整个过程 App 不接触 WebAuthn 私钥，也不共享 Safari 的 Cookie。

## 后端要求与配置

- 账号密码登录不需要改后端。
- 通行密钥中转需要后端 v3.3+（`backend/backend/app-auth.js`，路由 `/app-login`、`/api/auth/app/*`）。
- 反向代理后请确认 `WEBAUTHN_RP_ID` 与 `WEBAUTHN_ORIGIN` 是你的真实域名（HTTPS），否则通行密钥注册 / 登录会校验失败。
- 回调白名单默认只允许 `simpleblog://`；如需自定义 scheme，设置 `APP_AUTH_REDIRECTS=myapp://auth`（逗号分隔）。
- 后端必须部署在域名根路径，不能挂在 `/blog` 之类子路径下（App 和 Web 一样依赖根路径的 `/api/*`）。

## 目录结构

```
ios/
├── project.yml                 # XcodeGen 工程描述
├── Config/Info.plist           # 由 xcodegen 生成，含 simpleblog:// URL scheme
├── Resources/Assets.xcassets   # AppIcon 与主题色
├── App/                        # SwiftUI 界面层
│   ├── SimpleBlogApp.swift     # @main
│   ├── AppModel.swift          # 登录状态、文章列表、保存 / 上传 / 删除
│   ├── PasskeyLogin.swift      # ASWebAuthenticationSession 中转登录（仅 iOS）
│   ├── Design.swift            # 颜色、头像、输入框、按钮
│   └── Views/                  # 设置、登录、列表、详情、编辑、Markdown 渲染
└── SimpleBlogKit/              # SwiftPM 网络层（可独立测试）
    ├── Sources/SimpleBlogKit/
    │   ├── ServerAddress.swift
    │   ├── APIClient.swift
    │   ├── AuthAPI.swift
    │   ├── Models.swift
    │   ├── APIError.swift
    │   └── KeychainSessionStore.swift
    ├── Sources/SimpleBlogCheck/ # 命令行冒烟测试
    └── Tests/                  # XCTest（需要 Xcode）
```

## 网络层要点

- 不使用 `URLSession` 自带的 Cookie 存储：App 手动把 token 放进 `Cookie: console_session=…`，登录态更可控。
- 非 GET 请求会带 `Origin: https://你的域名`，满足后端 CSRF 的 `assertSameOrigin` 校验；不带 Origin 的原生请求后端也会放行。
- 会话来源有两处：登录响应的 `Set-Cookie`，或 `/api/auth/app/exchange` 返回的 `token`。
- 上传图片后会对返回的绝对地址做 scheme 归一化：后端用 `x-forwarded-proto || 'https'` 拼地址，纯 HTTP 部署时会返回 https 链接，Kit 会按服务器真实 scheme 纠正。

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
