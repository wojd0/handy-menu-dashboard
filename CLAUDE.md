# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

This is a **macOS-only** SwiftUI menu bar app (not iOS). `SUPPORTED_PLATFORMS = macosx`.

- **Open in Xcode:** `open "handy-menu-dashboard.xcodeproj"` then Cmd+R
- **Build:** `make build`
- **Install while iterating:** `make install-dev` builds Release and replaces `~/Applications/handy-menu-dashboard.app`
- **Run tests:** `make test`
- **Lint:** `make lint` (requires swiftlint; non-fatal if missing)

Scheme name: `handy-menu-dashboard`

## Project Configuration

- Xcode 26.4, macOS deployment target 26.3
- Swift 5 language version with **Swift 6 concurrency mode**: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and `SWIFT_APPROACHABLE_CONCURRENCY = YES`. All types are implicitly `@MainActor` unless opted out.
- `LSUIElement = YES` — menu bar only, no Dock icon.
- Uses `PBXFileSystemSynchronizedRootGroup` — Xcode auto-manages file references; new Swift files added to the `handy-menu-dashboard/` folder are automatically included in the build.
- App Sandbox enabled with `com.apple.security.network.client` entitlement.
- Tests use the **Swift Testing** framework (not XCTest).

## Architecture

Menu bar app using `MenuBarExtra` with `.window` style showing coding agent usage statistics.

### Data Flow

An **account** is one signed-in instance of a provider. More than one account can exist for each provider.
Each account has one `@Observable` service (`CursorService`, `CopilotService`, `ClaudeService`, `ChatGPTService`
or `AntigravityService`). `ServiceSet` is an `@Observable` registry of these services in the saved account order.
The `App` struct creates it as `@State` and passes it to views as one parameter, not through `@Environment`.
Each service is a thin shell: it decodes its provider's payload and applies it. Everything shared sits behind
modules the shell depends on.

Per-provider facts — display name, icon, default color, legacy keychain key, error noun, monetary label,
credential policy, cookie harvest rule — are data on the `Provider` enum, not branches at
call sites. Per-account keys are data on `AccountID`. `ServiceSet` is the single dispatch point from an
`AccountID` to its service, and the only place that makes a service for a provider.

### Accounts

- **`AccountID`** — A string. The legacy account of a provider (the account that existed before multi-account
  support) has `id == provider.rawValue`. All of its keys are byte-identical to the keys that shipped before.
  A new account has `"<provider>-<lowercased UUID>"`. Its keys use the account ID in place of the provider
  name. `claudeMenuBarBaseline`, `antigravityMenuBarUsagePool` and `antigravityMenuBarPoolRange` get the
  suffix `.<accountID>`. The keychain key is `com.wojd0.dashboard.<accountID>Cookies`.
- **`Account`** — `@Observable`: `id`, `provider`, editable `name`, `color`, `isDraft` and `loginSource`.
- **`AccountLoginSource`** — Where the last successful login came from: `.browser(Browser)` or `.webView`.
  `nil` means unknown, for example a legacy account. `AccountLoginStatus.title(source:)` is the pure rule for the
  status note text, for example "Logged in using cookies from Firefox", "Logged in using this app" or "Outdated login from Firefox".
  Every successful login sets it through `ServiceSet.setLoginSource`: a browser approval, a manual clipboard
  import, an automatic renewal (through the `onLogin` closure of `SessionUpdateCoordinator`) and a WebView login.
- **`AccountColor`** — `.providerDefault(Provider)`, `.palette(Int)` (20 fixed colors) or `.custom("#RRGGBB")`.
  `assign` gives the provider default if it is free, then the first free palette color, then a random color
  that is not near a color in use. `needsOutline` is true for a bright color.
- **`AccountName`** — The default name is the provider display name, then `"<name> 2"`, `"<name> 3"` (the first
  free index). A valid name is trimmed, not empty and unique among the other accounts (case-insensitive).
- **`AccountStore`** — Saves the accounts under `accounts` and the order under `providerOrder` (comma-separated
  account IDs). Each entry has an optional `loginSource` value: `browser:<Browser raw value>` or `webView`. An
  absent or unknown value loads as `nil`. If `accounts` is absent, it migrates: one legacy account for each provider with a stored
  credential or `<provider>Enabled == true`.
- **Drafts** — `ServiceSet.makeDraft(for:)` makes an account and its service for a login. A draft is not in
  `accounts`. It is never pending, shown, refreshed by the loop or notified. A draft keeps its login source when
  it is registered. `register(_:name:)` adds it;
  `discard(_:)` erases its keychain entry, preferences, auto-renew entry and WebView data store.
- **Removal** — `ServiceSet.remove(_:)` erases the same data for a registered account and its order entry.
  Disconnect asks for confirmation, then removes the account.

See `CONTEXT.md` for the domain glossary and `docs/adr/` for decisions that should not be re-litigated.

### Shared modules

- **`UsageSession`** — Owns the refresh envelope (`run(load:apply:unexpected:)`: the cookie preamble, the
  loading flag, the staleness guard, the catch) and the credential lifecycle. Also owns `isEnabled` and
  `menuBarDisplayMode`. A provider is off until it has a session: a stored credential with no saved
  choice, or any sign-in (`persist`), turns it on. Deliberately does **not** own the refresh loop — that would form a retain cycle a
  `@MainActor deinit` cannot break.
- **`RefreshLoop`** — The 180-second loop and its cancellation. Deliberately **not** `@Observable`: the macro
  rewrites the stored task into a computed property, which makes `deinit` illegal.
- **`UsageTransport` / `UsageRequest` / `HTTPOutcome` / `BrowserIdentity` / `CookieHeader`** — Request
  construction and status classification as pure values, behind one seam with two adapters: `URLSession` in
  production (`DefaultDataLoader.live`), a closure in tests. `AuthExpiredPolicy.github` adds 404 and the
  `/login` path; every other provider uses `.standard`.
- **`SessionTransition` / `UsageFailure`** — The failure-to-state rule as a pure reducer. Whether a provider
  discards its credential on auth expiry is data on `Provider`, not a branch.
- **`UsageReading` / `AmountStyle` / `DetailStyle`** — The single definition of percent, over-limit, the
  menu-bar fragment and the dashboard detail string. Always dollars or credits, never cents.
- **`UsagePace` / `UsageWindow`** — Pure value types computing expected usage progress within a billing or
  reset window and classifying actual usage as ahead or behind pace for the progress bar's pace marker and tooltip.
- **`UsageMath`** — Leaf formatting and generic percent maths only. It must not learn provider names again;
  it still holds the five `Decodable` response structs.
- **`ProviderPreferences`** — The only owner of the `<account>Enabled`, `<account>MenuBarShowPercent`,
  `<account>HiddenUsageBars` and usage pool keys, derived from `AccountID`. `ProviderPreferencesTests` and
  `AccountTests` pin the legacy strings against the literals that shipped — a one-character drift would silently
  reset every user's saved settings.
- **`CookieHarvest`** — The five sign-in harvest rules as testable data: start URL, path gate, domain match,
  session-cookie rule, website-data domains.
- **`LoginFlow`** — The reentrancy guard, retry latch and clear-then-reload recovery, lifted out of the
  WebView coordinator. Its side effects are installed by the coordinator in `makeNSView`, not injected at init.
- **Browser harvest** — Reading the user's browser cookie stores, only after consent. `Browser`
  carries per-browser facts (bundle IDs, profile paths, Safe Storage names) as data, like `Provider`.
  `BrowserCookieReading` is the seam with `LiveBrowserCookieReader` (production) and
  `DisabledBrowserCookieReader` (test host). Engines: `GeckoCookieStore` (Firefox/Zen SQLite),
  `ChromiumCookieStore` + `ChromiumCookieCipher` (Chrome/Brave/Edge/Arc/Vivaldi/Chromium, key from
  the Keychain), `SafariBinaryCookies` (Safari `binarycookies`). `SQLiteSnapshot` copies the locked
  DB before reading. `ManualCookieImport` builds the copy-run-paste Terminal fallback for the
  sandbox/TCC case. Nothing runs until `SessionUpdateCoordinator.approve`.
- **`SessionUpdateCoordinator`** — Owns `pending`, the consent `phase` (one harvest at a time), the
  edge-triggered notification (`SessionUpdateNotifying`) and the harvest. Held in `ServiceSet`. It keys all
  state by `AccountID`. It can approve and adopt for a draft. A successful `approve` records automatic renewal
  for that account with the chosen browser profile. There is no user switch for automatic renewal: an account
  that never had a browser approval does not read the browser silently.
  `adoptBrowserCookies` on each service routes harvested cookies through the same adopt path as the
  WebView sign-in. Disconnect removes the account, so its warning does not return.
  `UserNotificationsNotifier` is the notification-center delegate; a click calls `onNotificationOpened`,
  which `MenuBarLabel` wires to open Settings and call `requestConsent`. Settings presents
  `consentRequest` as a sheet. If the request has one target account, `loginAccount` is set and the sheet is
  `AccountLoginView`. If it has more than one, the sheet is `SessionUpdateSheet`, which hosts
  `SessionUpdateDialog` and shows `ProviderLoginSheet` for the web-view fallback.
- **`KeychainStoring` / `KeychainStore`** — Protocol + production implementation wrapping `SecItem*`.
  `KeychainKey` is a string value. Tests use `InMemoryKeychainStore`. Credentials share the `com.wojd0.dashboard.credentials` entry, cached per
  store instance. Users upgrading from per-provider storage authenticate again.
- **`PreferenceStoring`** — Same pattern for `UserDefaults`. Tests use `InMemoryPreferenceStore` and the test
  host uses `EphemeralPreferenceStore`, so the suite neither reads nor writes real user preferences.

### Services

- **CursorService** — Fetches usage via `cursor.com/api/usage-summary`, then resolves the display name once
  from `/api/auth/me`. Stores cents; `reading` normalises to dollars.
- **CopilotService** — Fetches credit quota via the undocumented GitHub web entitlement endpoint
  (`/github-copilot/chat/entitlement`). Validates before persisting; an account with no quota is rejected.
- **ClaudeService** — Fetches `claude.ai/api/organizations/{orgId}/usage`. Org ID comes from the
  `lastActiveOrg` cookie, falling back to `/api/organizations`. Tracks four pools: **spend** (usage limit),
  **credit** (monthly dollar pool; the payload key is obfuscated and changes, so
  `ClaudeUsageResponse` takes `cinder_cove` or the first other object with `limit_dollars`), and the
  subscription windows **session** (`five_hour`) and **weekly** (`seven_day`), which report percent only.
  Six usage pools (`mostUsed`, `usageLimit`, `credit`, `combined`, `session`, `weekly`). `mostUsed` is offered when
  more than one pool has data and reports the pool with the highest percent used. Each refresh replaces all pools, so
  a pool that leaves the payload clears. `resolvedUsagePool` falls back to session, then weekly, when the chosen pool is empty.
- **ChatGPTService** — Fetches monthly credits from the account's spend-control endpoint. Refreshes the bearer
  token through the session endpoint and verifies its account claim against the `_account` cookie.
- **AntigravityService** — Fetches the Google Antigravity quota through a `POST` to
  `JetskiRemoteAgentProxyService/GetUserQuotaSummary` on `aicode.clients6.google.com`. The body is
  `application/json+protobuf`: positional arrays, not keyed objects. `AntigravityQuotaResponse` decodes them.
  Each model group has a 5-hour window and a weekly window, as a remaining fraction with a reset time.
  `applyQuota` puts the session window first, then the weekly window, as Claude does.
  Each refresh builds two lists from the payload: the pool types (Most Used plus one for each group) and the pool
  time ranges (Most Used plus each window period of the resolved pool type). The menu bar shows the window with
  the highest percent used in both. `resolvedUsagePool` matches the saved group by window ID, then by name;
  `resolvedPoolRange` needs the saved period in the pool type. Both fall back to Most Used.
  `GoogleSessionAuthorization` signs each request
  with `SAPISIDHASH`: the SHA-1 of the timestamp, the `SAPISID` cookie and the `antigravity.google.com` origin.
  The session keeps only the `google.com` cookies that a browser sends to the quota host.

Cursor and Claude **retain** their stored cookie through a 401/403 so a transient block self-heals on the next
tick; Copilot, ChatGPT and Antigravity **discard** it. This is deliberate and pinned by `SessionTransitionTests` — see
`Provider.clearsCredentialOnAuthExpiry`.

### Views

- **handy_menu_dashboardApp** — App entry point. `MenuBarExtra` shows the usage summary; a separate
  `Window("Settings", id: "settings")` is opened via `openWindow`. `MenuBarLabel` rasterises the fragments
  through `ImageRenderer` — it reads `menuBarText` and `sessionUpdates.pending` (for the trailing
  warning icon), never `isLoading`, or every 3-minute refresh re-renders the whole image.
- **DashboardView** — Popover with a usage card for each active account in saved order, settings gear and quit
  button. `ProviderTitle` shows the account name. The menu bar item draws a box around each value in the account color.
- **UsageCardView** / **ClaudeUsageCardView** / **AntigravityUsageCardView** — One headline percentage plus a
  bar, versus pool rows: Claude's rows are gated on its `has*` flags, Antigravity's rows are grouped by model
  group. Both pool cards use **UsagePoolRow**.
- **UsageProgressBar** — Progress bar filled with the account color (minimum 1:1 width at 0%) with an optional
  pace marker bar and hover tooltip explaining the marker.
  The marker is black or white, with a halo of the opposite tone. `markerTone` picks the tone from the color under the marker center.
- **SettingsView** — One card for each registered account plus the General section. You can reorder only the
  connected cards (by `AccountID`). The unconnected cards come last, with no drag handle and no "Show in menu
  bar widget" toggle. Each card has a "Log In" button that opens `AccountLoginView` for its account. If the account is
  authenticated, the button is "Login Details". The button is prominent when the account is pending. The
  "Disconnect" button is to the left of it. It asks for confirmation, then removes the account. The card header has the account name
  as one line of text that truncates. A click shows a `TextField` with the style of the login window. Submit or focus loss commits the name through `rename`. If the name is not valid, the
  card shows the reason for a short time and reverts to the saved name. At the right end of the header, the label "Color:" and a 14 pt
  circle shows the account color. A click opens `NSColorPanel` through `ColorPanelBridge`, next to the circle. Each card is one generic
  `ProviderSettingsCard<Service, Extra>`; the Claude and Antigravity usage pool pickers pass through the `Extra`
  slot. Each authenticated card has a "Usage bars in menu bar popup" menu above the "Show in menu bar widget" toggle, with one checkbox for each `UsageBar` of the
  service. The setting stores the hidden bar IDs, so all bars show by default and new bars show when they appear.
  Cursor, Copilot and ChatGPT have one bar. If all bars of a provider are hidden, the popover does not show its card.
  The unit picker has the label "Menu Bar Widget Unit". It shows the money option only if the menu bar reading has
  a money amount. A Claude session or weekly window gives percent only, so the card hides "Dollars".
  Antigravity shows two segmented pickers under one "Menu Bar Usage Pool" label: pool type, then pool time range.
  The pool type picker sizes its segments to their titles, and each segment shows its title as a tooltip. The card is
  **generic, not existential** — `@Bindable var service: any UsageDisplaying` does not compile.
- **AddAccountButtons** — A three-column grid of `.borderedProminent` buttons below the account cards, one for each
  `Provider`. All buttons have the same width. Each label is the provider name and a `plus` icon. A button makes a draft and calls `requestConsent` for it, so the login window opens.
- **AccountLoginView** — The login window for one account: a new draft or a registered account. For a draft, the
  header is "Logging into" and the editable account name, with no status note. For a registered account, the
  name is not editable. The header is "<name> login details" if the account was authenticated when the window
  opened, else "Logging into <name>". Under it, a note shows the `AccountLoginStatus` and the login source as
  plain secondary text. The window content has no icons and uses the body font. Only the header uses
  `.headline`. The name is
  validated live; an invalid name disables the actions. Step one has "Cancel", "Log in here" and "Use session from
  browser". Step two shows `BrowserSessionForm` with "Back" and "Approve". If the harvest fails, it shows
  `HarvestResultsView`. `AccountLoginStep.content(for:account:)` is the pure rule for what the window shows. A
  success calls `ServiceSet.completeLogin`: it registers a draft or renames a registered account. Every close path
  discards a draft that is not registered, and Settings discards all drafts when it closes.
- **BrowserSessionForm** / **HarvestResultsView** — The shared parts of the consent flow, used by
  `SessionUpdateDialog` and `AccountLoginView`. The form has the browser picker, the profile picker and
  `CookieAccessDetails`. The results view has the result rows, the manual Terminal import and the recovery buttons.
  These views have no icons and use the body font.
- **ColorPanelBridge** — Binds the shared `NSColorPanel` to one owner at a time. A new owner replaces the old
  one. Each open puts the top-left corner of the panel below and right of the clicked circle. `ColorPanelAnchor`
  gives the screen frame of the circle. If the frame is not available, the mouse location is used.
  `ColorPanelBridge.frame(size:near:in:)` keeps the panel in the visible frame of the screen. Settings releases the panel and closes it when the Settings window closes.
- **CursorLoginView** / **ClaudeLoginView** — Simple `WKWebView` sheets that harvest cookies and persist them
  without validating. Each login uses `WebAuthSession.dataStore(for:)`: `.default()` for a legacy account,
  `WKWebsiteDataStore(forIdentifier:)` for a new account. Both use `Provider.harvest`; Claude's rule gates on host only, not on leaving `/login`.
- **ValidatingLoginView** / **ValidatingWebView** — One login sheet serving Copilot, ChatGPT and Antigravity: validates the
  session before persisting, with an error banner, retry, and clear-then-reload recovery.
- **ProviderLoginSheet** — Opens the WebView login for one account service, a draft or a registered account.
  Its caller sets the `.webView` login source in `onAuthenticated`.
  `onAuthenticated` tells the caller that the login succeeded.

**No test in the target touches `SettingsView`, `ProviderSettingsCard`, `AccountDropDelegate`, `AddAccountButtons`,
`AccountLoginView` or `ColorPanelBridge`.** Changes to the settings layout, the login window or the drag-reorder
loop can only be verified by running the app. Tests cover only `AccountLoginStep` and `ServiceSet.completeLogin`.
