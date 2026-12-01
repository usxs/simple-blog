# Simple Blog for iOS

A native iOS client: enter your own backend domain, sign in with username + password + TOTP or a passkey, then browse, write and upload images, and manage every content module plus account security from your phone.

<img src="Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="120" alt="App icon">

## What it does

- First launch asks for the backend URL (`https://blog.example.com`, or `http://192.168.1.10:33001` on a LAN), with recent-server history
- Username/password login with automatic two-factor prompt (TOTP code or backup code)
- Passkey login: opens the backend's secure handoff page, confirms with Face ID / Touch ID in the system browser, and returns to the app with a one-time code
- Home top navigation: floating glass bar, spring-animated tab underlines, two-edge gradient masks, a large title that shrinks and rebounds while scrolling, a search icon that morphs into a field, and text contrast derived from the cover image
- Post list with search (title / tags / body), pull to refresh and Markdown detail
- Create, edit, delete and hide posts; comma-separated tags; Markdown preview
- Pick photos from the library, upload them to the backend and insert the Markdown image syntax
- Module management: moments, comments (approve / reject / reply), tools, status, quirks; list and form fields come from the backend's `GET /api/admin/modules`
- Site settings: name, title, subtitle, avatar text, footer filings and social links
- Security center: change password, change username, two-factor, backup codes, passkeys, login devices (revoke / rename / block)
- Dark mode plus iOS 18 dark and tinted icons; the in-app avatar always follows the site's avatar text
- Session stored in the Keychain and cleared on logout; server address and username kept in local settings

## Requirements

| Item | Requirement |
| --- | --- |
| iOS | 17.0+ |
| Xcode | 16.0+ (with the iOS 17 SDK) |
| Project generation | [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.4x |
| Backend | v3.2+; v3.1 works for username/password login |

## Installer and packaging

Prebuilt unsigned IPAs (arm64, iOS 17+) live on the [release](https://github.com/usxs/simple-blog/releases/tag/ios-unsigned):

- `SimpleBlog-unsigned.ipa` plus a `.sha256` checksum file
- An unsigned IPA cannot be installed directly; pick one route:
  - **Sideloadly / AltStore / SideStore**: import the IPA and re-sign with your Apple ID (free accounts last 7 days, paid developer accounts a year)
  - **TrollStore**: installs unsigned IPAs directly on supported systems
  - **Your own developer certificate**: open the project in Xcode and Run, or export a signed build with `xcodebuild -exportArchive`

With Xcode installed locally, rebuild in one command:

```bash
cd ios
./scripts/build-ipa.sh          # output: ios/SimpleBlog-unsigned.ipa
```

Requires Xcode 16+ and `xcodegen`. CI builds it automatically via `.github/workflows/ios-ipa.yml` on a macOS runner; pushes touching `ios/**` refresh the release asset.

## Generate and run

```bash
# Install XcodeGen (pick one)
brew install xcodegen
# or download a release from https://github.com/yonaskolb/XcodeGen/releases and put xcodegen on PATH

cd ios
xcodegen generate
open SimpleBlog.xcodeproj
```

Select your Team under `Signing & Capabilities`, then run on a device or simulator.

> On the simulator use `http://127.0.0.1:33001` for a backend on the same Mac; on a real device use the Mac's LAN address, e.g. `http://192.168.1.10:33001`.

## First run

1. Enter the backend domain (the `https://` prefix is optional and defaults to https).
2. Sign in with the admin account; if two-factor is enabled, a verification code field appears.
3. After sign-in you land on the post list. The pencil button composes, swiping left deletes, and the detail page menu edits or deletes.
4. If the backend supports it and a passkey is registered, the login screen also shows "Sign in with passkey":

   App → `ASWebAuthenticationSession` opens `https://your-domain/app-login?redirect=simpleblog://auth&state=…`
   → passkey (or password) confirmation on the page → callback `simpleblog://auth?code=…&state=…`
   → app calls `POST /api/auth/app/exchange` to get a session token.

   The app never touches WebAuthn private keys and never shares Safari cookies.

## Backend requirements

- Username/password login needs no backend changes.
- The passkey handoff needs backend v3.3+ (`backend/backend/app-auth.js`, routes `/app-login` and `/api/auth/app/*`).
- Behind a reverse proxy, make sure `WEBAUTHN_RP_ID` and `WEBAUTHN_ORIGIN` match your real HTTPS domain, otherwise passkey registration/login verification fails.
- The callback allowlist only accepts `simpleblog://` by default; set `APP_AUTH_REDIRECTS=myapp://auth` (comma separated) to add schemes.
- The backend must live at the domain root, not under a subpath like `/blog` — the app relies on root-absolute `/api/*` like the web client does.

## Layout

```
ios/
├── project.yml                 # XcodeGen spec
├── Config/Info.plist           # generated by xcodegen; declares the simpleblog:// URL scheme
├── Resources/Assets.xcassets   # app icon and accent color
├── App/                        # SwiftUI layer
│   ├── SimpleBlogApp.swift     # @main
│   ├── AppModel.swift          # auth state, post list, save / upload / delete
│   ├── PasskeyLogin.swift      # ASWebAuthenticationSession handoff (iOS only)
│   ├── Design.swift            # colors, avatar, fields, buttons
│   └── Views/                  # setup, login, list, detail, editor, Markdown rendering
└── SimpleBlogKit/              # SwiftPM networking layer (independently testable)
    ├── Sources/SimpleBlogKit/
    │   ├── ServerAddress.swift
    │   ├── APIClient.swift
    │   ├── AuthAPI.swift
    │   ├── Models.swift
    │   ├── APIError.swift
    │   └── KeychainSessionStore.swift
    ├── Sources/SimpleBlogCheck/ # command-line smoke test
    └── Tests/                  # XCTest (needs Xcode)
```

## Networking notes

- `URLSession` cookie storage is disabled: the app sends `Cookie: console_session=…` explicitly, which keeps the session under its own control.
- Non-GET requests carry `Origin: https://your-domain`, satisfying the backend's `assertSameOrigin` CSRF check; native requests without an Origin header are also accepted.
- The session token comes from either the login response `Set-Cookie` or the `token` field of `/api/auth/app/exchange`.
- Uploaded image URLs are scheme-normalized: the backend builds absolute URLs with `x-forwarded-proto || 'https'`, so plain-HTTP deployments return https links; the kit rewrites them to the server's real scheme.

## Testing

```bash
cd ios/SimpleBlogKit
swift build

# Smoke test against a running backend (creates and deletes an iOS-冒烟-* post)
SIMPLEBLOG_TEST_SERVER=http://127.0.0.1:33001 \
SIMPLEBLOG_TEST_USERNAME=admin \
SIMPLEBLOG_TEST_PASSWORD=your-password \
swift run simpleblog-check
```

With Xcode installed you can also run XCTest:

```bash
cd ios/SimpleBlogKit
SIMPLEBLOG_TEST_SERVER=http://127.0.0.1:33001 SIMPLEBLOG_TEST_PASSWORD=… swift test
```

## Known limitations

- Not included: IndexNow / Telegram push, link review, backup and migration, probe nodes — those stay in the web admin.
- Markdown rendering is a lightweight in-house implementation, not full CommonMark; tables and footnotes fall back to paragraphs.
- Passkey login depends on the system browser; if no passkey is available, username/password still works.
- To support LAN HTTP backends, `Info.plist` enables `NSAllowsArbitraryLoads`. If you only deploy HTTPS, remove it before App Store submission to tighten transport security.

## Security notes

- The session token lives in the Keychain (`AfterFirstUnlockThisDeviceOnly`); the app never stores the password.
- Handoff codes are single-use and expire after 60 seconds; code creation is limited to 20/min and exchange to 40/min.
- Logging out calls `/api/auth/logout` to invalidate the server session and removes the Keychain entry.
