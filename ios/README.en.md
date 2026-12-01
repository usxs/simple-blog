# Simple Blog for iOS

Simple Blog is a quiet corner for writing. This native iOS client connects to your own Simple Blog backend: enter the domain, sign in with username + password (and a TOTP code) or a passkey, then manage posts and every content module from your phone.

<img src="Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="120" alt="App icon">

## What it does

- First launch asks for the backend URL (`https://blog.example.com`, or `http://192.168.1.10:33001` on a LAN), with recent-server history
- Username / password sign-in with automatic two-factor handling (TOTP or backup code)
- Passkey sign-in: the backend's handoff page opens in the system browser, you confirm with Face ID / Touch ID, and a one-time code returns you to the app
- Workbench home: floating glass top bar, stats strip (posts / drafts / pending comments / pinned), filter tabs with a double-spring underline, gradient masks at both ends of the tag strip, and a title that shrinks while scrolling and rebounds slightly when pulled down
- The search icon morphs into a rounded field and filters by title / tags / body as you type
- Post cards show a status pill, tags, date and word count; swipe left to pin, hide or delete
- Post editor mirrors the web admin: title, link ID, date, tags, hidden, whole-post encryption with a passphrase, unlocking encrypted posts, locked fragments, a Markdown toolbar (H1–H3, bold, italic, strikethrough, uppercase, quote, inline code, link, image, lists, divider) and content / preview / compare modes. The site has no cover images, so the editor does not use one
- Pick photos from the library; they upload and are inserted as Markdown images
- A module switcher on the home screen: posts, moments, links, tools, status, quirks and the probe appear as the site enables them
- Dedicated module pages: the post workbench, comment moderation (approve / reject / reply), links (all / pending / live / rejected, with approve / reject / edit / delete), the probe (stats, server list, run now) and card lists for the rest
- Module management driven by `GET /api/admin/modules`: lists and form fields come from the backend; counts under Settings → Home modules refresh after publishing, deleting or moderating
- Site settings: name, title, subtitle, avatar text, footer filings, social links
- Security centre: password, username, two-factor, backup codes, passkeys, sessions (revoke / rename / block)
- Dark mode plus iOS 18 dark and tinted app icons; the in-app avatar uses the site's real avatar image when present, otherwise a low-saturation gradient derived from the name
- The session lives in the Keychain and is cleared on sign-out; server address and username stay in local settings

## Requirements

| Item | Requirement |
| --- | --- |
| iOS | 17.0+ |
| Xcode | 16.0+ (with the iOS 17 SDK) |
| Project generation | [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.4x |
| Backend | v3.4+ (pinned posts, module metadata, brand defaults); v3.1 is enough for password-only use |

## Downloads and building

Prebuilt unsigned IPAs (arm64, iOS 17+) are on the [Release page](https://github.com/usxs/simple-blog/releases/tag/ios-unsigned):

- `SimpleBlog-unsigned.ipa` plus a matching `.sha256`
- An unsigned IPA cannot be installed by double-clicking. Pick one:
  - **Sideloadly / AltStore / SideStore**: import the IPA and re-sign with your Apple ID (free accounts last 7 days, paid developer accounts 1 year)
  - **TrollStore**: installs unsigned IPAs directly on supported iOS versions
  - **Your own certificate**: open the project in Xcode and Run, or export a signed build with `xcodebuild -exportArchive`

With Xcode installed you can also rebuild in one command:

```bash
cd ios
./scripts/build-ipa.sh          # output: ios/SimpleBlog-unsigned.ipa
```

This needs Xcode 16+ and `xcodegen`. CI builds it automatically on a macOS runner via `.github/workflows/ios-ipa.yml`; pushing to `ios/**` refreshes the Release assets.

## Generate the project and run

```bash
# install XcodeGen (either way)
brew install xcodegen
# or download it from https://github.com/yonaskolb/XcodeGen/releases and put it on PATH

cd ios
xcodegen generate
open SimpleBlog.xcodeproj
```

Pick your Team under `Signing & Capabilities`, then Run on a device or simulator.

> On the simulator use `http://127.0.0.1:33001` for a backend on the same Mac; on a real device use the Mac's LAN address, e.g. `http://192.168.1.10:33001`.

## First run

1. Open the app and enter the backend URL (`https://` is added automatically if omitted).
2. Sign in with the admin username and password; if two-factor is enabled a code field appears.
3. You land on the workbench: site name, stats strip and filter tabs on top, post cards below. The `+` button creates a post; swipe a card left to pin, hide or delete.
4. Tap a post to open the editor: fill in the title, link ID, date and tags, optionally hide it or encrypt the whole post with a passphrase, and use the toolbar for formatting and locked fragments. The top-right control switches between content, preview and compare.
5. Settings manage content modules (moments, comments, tools, status, quirks), site info and account security.
6. If the backend supports it and a passkey is registered, the sign-in screen also offers "Sign in with a passkey":

   App → `ASWebAuthenticationSession` opens `https://your-domain/app-login?redirect=simpleblog://auth&state=…`
   → confirm the passkey (or password) on that page → redirect to `simpleblog://auth?code=…&state=…`
   → the app calls `POST /api/auth/app/exchange` to get a session token.

   The app never touches the WebAuthn private key and never shares Safari's cookies.

## Backend requirements

- Password sign-in needs no backend changes.
- Pinned posts (`pinned`) need backend v3.4+; older backends ignore the field on save.
- The passkey handoff needs backend v3.2+ (`backend/backend/app-auth.js`, routes `/app-login` and `/api/auth/app/*`).
- Behind a reverse proxy, make sure `WEBAUTHN_RP_ID` and `WEBAUTHN_ORIGIN` are your real HTTPS domain, or passkey registration / sign-in will fail verification.
- The redirect allowlist only permits `simpleblog://` by default; set `APP_AUTH_REDIRECTS=myapp://auth` (comma separated) to customise the scheme.
- The backend must be served at the domain root; it cannot live under a sub-path like `/blog` (the app, like the web UI, relies on root-level `/api/*`).

## Project layout

```
ios/
├── project.yml                 # XcodeGen project description
├── Config/Info.plist           # generated by xcodegen, includes the simpleblog:// URL scheme
├── Resources/Assets.xcassets   # app icons (including dark / tinted) and accent colour
├── App/                        # SwiftUI layer
│   ├── SimpleBlogApp.swift     # @main
│   ├── AppModel.swift          # auth state, posts / modules / security data and actions
│   ├── PasskeyLogin.swift      # ASWebAuthenticationSession handoff (iOS only)
│   ├── Theme.swift             # semantic colours, buttons, fields, status pills, motion curves
│   ├── AvatarView.swift        # hashed gradient avatar / real site avatar
│   ├── CoverColorExtractor.swift # colour sampling and contrast
│   └── Views/
│       ├── HomeView.swift      # workbench and the six top-bar interactions
│       ├── AdminHeaderView.swift # top bar, stats strip, filter tabs
│       ├── PostListView.swift  # post cards and swipe actions
│       ├── PostDetailManageView.swift # editor / preview / encryption
│       ├── ModuleCenterView.swift # content module centre
│       ├── LinksView.swift     # link management and moderation
│       ├── ProbeView.swift     # probe stats and servers
│       ├── ModuleFeedView.swift # generic module card list
│       ├── ModuleItemEditorView.swift # dynamic module form
│       ├── CommentsView.swift  # comment moderation and replies
│       ├── SettingsView.swift  # site settings and security centre
│       └── SecurityViews.swift # password / username / TOTP / passkeys / sessions
└── SimpleBlogKit/              # SwiftPM networking layer (independently testable)
    ├── Sources/SimpleBlogKit/
    │   ├── ServerAddress.swift
    │   ├── APIClient.swift
    │   ├── AuthAPI.swift
    │   ├── AdminAPI.swift      # module metadata, comments, sessions, security settings
    │   ├── Models.swift
    │   ├── JSONValue.swift
    │   ├── APIError.swift
    │   └── KeychainSessionStore.swift
    ├── Sources/SimpleBlogCheck/ # command-line smoke tests
    └── Tests/                  # XCTest (requires Xcode)
```

## Networking notes

- The app does not use `URLSession`'s cookie store: it puts the token into `Cookie: console_session=…` manually, keeping session control explicit.
- Non-GET requests carry `Origin: https://your-domain` to satisfy the backend's `assertSameOrigin` CSRF check; native requests without an Origin are also accepted.
- Sessions come from two places: the `Set-Cookie` on sign-in, or the `token` returned by `/api/auth/app/exchange`.
- After an image upload the returned absolute URL is scheme-normalised: the backend derives it from `x-forwarded-proto` (or whether the connection is encrypted), and the kit corrects it to the server's real scheme.

## Testing

```bash
cd ios/SimpleBlogKit
swift build

# smoke test against a running backend (creates and deletes an iOS-冒烟-* post)
SIMPLEBLOG_TEST_SERVER=http://127.0.0.1:33001 \
SIMPLEBLOG_TEST_USERNAME=admin \
SIMPLEBLOG_TEST_PASSWORD=your-password \
swift run simpleblog-check
```

With Xcode you can also run the XCTest suite:

```bash
cd ios/SimpleBlogKit
SIMPLEBLOG_TEST_SERVER=http://127.0.0.1:33001 SIMPLEBLOG_TEST_PASSWORD=… swift test
```

## Known limitations

- Not included yet: IndexNow / Telegram push, link moderation, backup and migration, probe nodes — these still live in the web admin.
- Markdown rendering is a lightweight in-house implementation, not full CommonMark; tables and footnotes render as plain paragraphs.
- Passkey sign-in relies on the system browser; if no passkey is available, username + password still works.
- To support LAN HTTP backends, `Info.plist` enables `NSAllowsArbitraryLoads`. If you only serve HTTPS, remove that key before shipping.

## Security notes

- The session token lives in the Keychain (`AfterFirstUnlockThisDeviceOnly`); the app never stores the plaintext password.
- One-time codes are single-use and expire after 60 seconds; creating codes is limited to 20/min and exchanging to 40/min.
- Signing out calls `/api/auth/logout` to invalidate the server session and removes the local Keychain entry.
