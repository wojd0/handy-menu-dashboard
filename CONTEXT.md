# CONTEXT

Domain language for handy-menu-dashboard. Architecture reviews and new code should use these
terms exactly.

## Domain

**Provider** — one coding-agent service whose usage the app tracks: Cursor, GitHub Copilot,
Claude, ChatGPT, Antigravity. Modelled as an enum. It carries per-provider facts, never behaviour.
Its `accentColor` is the default color of its first account.

**Account** — one signed-in instance of a provider. It has an `id` (`AccountID`), a `provider`, a
`name` and a `color`. More than one account can exist for each provider. The `AccountID` is the
drag payload for reordering, the `cardHeights` key and the `ForEach` identity in the dashboard and
settings. The popover, the menu bar, Settings and the notifications use the account name and color.

**Legacy account** — the first account of a provider that existed before multi-account support. Its
ID is `provider.rawValue`, so all of its keys stay byte-identical to the keys that shipped before.
A new account has the ID `"<provider>-<lowercased UUID>"`.

**Draft** — an account and its service that a login makes before the account exists. An account
exists only after a successful login. A draft is not listed, shown, pending, refreshed by the loop
or notified. A successful login registers it. A cancelled login discards it.

**Account name** — the default is the provider display name. If an account has that name, the next
free index follows: "Claude 2", "Claude 3". A valid name is trimmed, not empty and unique among the
other accounts. Uniqueness ignores case.

**Account color** — the provider default color, one of 20 palette colors, or a custom sRGB color.
A new account gets the provider default if no account uses it. Then it gets the first free palette
color. After that, it gets a random color that is not near a color in use. The palette colors are
not near each other or the provider defaults.

**Account order** — the order of the account cards. It is saved under `providerOrder` as
comma-separated account IDs, so the saved order of legacy accounts stays.

**Usage reading** — what one provider reports at a point in time: used, limit, whether the
account is unlimited. Always expressed in **dollars or credits, never cents**. The reading owns
percent-used, percent-remaining, over-limit and the strings derived from them.

**Pool** — one metered bucket within a provider. Claude is the only provider with more than one:
**spend** (the general usage limit), **credit** (a monthly dollar pool with its own reset date) and the
two subscription windows, **session** (`five_hour`) and **weekly** (`seven_day`). The windows report
percent only, with a reset time. The credit pool key is obfuscated and changes (`cinder_cove`,
`iguana_necktie`). The decoder takes `cinder_cove` first, then the first other object that has `limit_dollars`.

**Quota group** — one Antigravity model group, such as "Gemini Models" or "Claude and GPT models". Each group
has a 5-hour window and a weekly window. Google reports each window as a remaining fraction with a reset time.
If the fraction is absent, the window is used up. Antigravity has no monetary unit, so Settings offers only
% used and % remaining.

**Antigravity usage pool** — two choices: the pool type and the pool time range. The lists are not fixed: each
refresh builds them from the payload.

- The **pool type** is Most Used or one quota group. Most Used takes the windows of all groups. The saved choice
  keeps the group name and its window IDs. A group matches it if one window ID is the same, else if the name is
  the same. If no group matches, the menu bar uses Most Used. This is `resolvedUsagePool`.
- The **pool time range** is Most Used or one window period, such as `5h` or `weekly`. Settings lists only the
  periods of the resolved pool type. If that pool type does not report the saved period, the menu bar uses Most
  Used. This is `resolvedPoolRange`.

The menu bar shows the window with the highest percent used in the pool type and the time range. A fallback does
not change the saved choice.

**Usage pool** — which pool the menu bar reports. Only Claude and Antigravity have one.
Claude's usage pools are Most Used, General, Credit, Combined, Session or
Weekly. Settings lists only the usage pools that have data. Most Used needs more than one pool and reports the pool
with the highest percent used. Combined needs both spend and credit. If the chosen pool has no data, the menu bar uses the first
available pool in this order: Session, Weekly, General, Credit. The saved choice does not change.
This is `resolvedUsagePool`.

**Menu-bar fragment** — the short string one provider contributes to the menu-bar image, e.g.
`$150/100`, `5.3K/350K`, `98%`. Fragments are laid out into columns and rasterised through
`ImageRenderer`.

**Display mode** — the unit a fragment is rendered in: monetary, percent-used, percent-remaining.
Per provider.

**Percent remaining** — **the signed complement, `100 − percentUsed`, for every provider.** It
goes negative when an account is over limit. Copilot previously used GitHub's own reported
`remaining` figure, which floors at zero; that divergence was deliberately removed. See
`docs/adr/0001`.

**Unlimited** — an account with no enforced limit. An **explicit** field, set only where a
provider actually reports it (Cursor, Copilot). A zero limit means "nothing configured", which is
not the same thing and must not be conflated. See `docs/adr/0002`.

**Over limit** — `!isUnlimited && percentUsed > 100`. One definition, one place.

**Session** — an authenticated cookie header for one account, plus everything that hangs off it:
the Keychain entry, whether the account is enabled, and the refresh loop. Each new account has its
own WebView data store. A legacy account uses the default data store. Sessions are
established either by harvesting the user's browser (with consent) or through a WebView sign-in,
never a password.

**Pending update** — an account that `isEnabled && !isAuthenticated`: expired or rejected.
Computed, never stored. `SessionUpdateCoordinator.pending` lists the account IDs in account order. A
pending account shows a warning in the menu bar, the popover and its Settings card.

**Login status** — "Logged in" for a registered, authenticated account. "Not logged in yet" for a
draft. "Outdated login" for a registered account that is not authenticated.

**Login source** — where the last successful login of an account came from: a browser harvest (with the
browser) or the WebView login in the app. It is saved with the account. An account saved before this
value existed has an unknown source. The login window shows the status and the source in one note, for
example "Logged in using cookies from Firefox", "Logged in using this app" or "Outdated login from Firefox". If the source is
unknown, the note is "Logged in" or "Outdated login".

**Login window** — the sheet that logs in one account: a new draft, or a registered account from its
card, its pending warning or a notification for one pending account. The user can edit the account
name in its header. The user logs in with the WebView or approves a browser harvest. A success
registers the draft or renames the account. A close without success discards the draft. The consent
dialog for more than one account stays for "Sign in all" and for more than one pending account.

**Enabled** — an account is off until it has a session. A stored credential with no saved choice
turns it on at launch, and so does any sign-in.

**Consent** — the app never reads the browser without approval. A pending account raises the
warnings and one edge-triggered notification; the user opens a dialog and **approves** a named
harvest, or **skips** it (the warnings stay). An approval that updates an account is also the
consent for **automatic renewal** of that account from the same browser and profile. There is no
switch for automatic renewal. An account with no browser approval does not read the browser silently.

**Disconnect** — asks for confirmation, then removes the account: its credential, WebView data store,
preferences, automatic renewal entry and order entry. For a legacy account, it clears only the website
data of the provider domains in the default data store, so the other legacy accounts keep their sessions.

**Cookie source** — which browser the harvest reads: the default browser (`.automatic`) or a
chosen one. Stored under `browserCookieSource`.

**Harvest result** — the outcome of one account's harvest: `updated`, `notSignedInBrowser` (no
session in the browser), `rejected` (validation failed), `accessDenied`/`keyDenied` (the sandbox or
TCC blocked the read, so the manual clipboard fallback is offered), or `failed`.

**Harvest** — the rule that decides when a sign-in WebView has produced a usable session: which
host, which path, which cookie names. Per provider, expressed as data.

**Credential policy** — two orthogonal per-provider facts, deliberately not one flag:
`clearsCredentialOnAuthExpiry` (Copilot, ChatGPT and Antigravity discard on 401/403; Cursor and Claude retain,
so a transient Cloudflare 403 self-heals on the next refresh) and whether it validates before persisting
(Copilot, ChatGPT and Antigravity prove the session works before writing to the Keychain; Cursor and Claude
currently do not).

## Modules

**UsageReading** — the single definition of percent, over-limit, the menu-bar fragment and the
dashboard detail string. A plain value type. Formatting varies along two independent
axes: **AmountStyle** (menu bar) and **DetailStyle** (dashboard). They are not diagonal — Cursor
and Claude share an amount style but not a detail style.

**UsageBar** — one usage row with a progress bar in the popover: a Claude pool, an Antigravity window, or
the single bar of Cursor, Copilot and ChatGPT. The user can hide each bar in Settings. All bars show by default.

**UsagePace / UsageWindow** — the expected elapsed fraction of a provider's active billing or rolling reset
window, rendered in the popover as a vertical pace marker bar on `UsageProgressBar` and a `"speed"` (ahead) or
`"speed_2"` (behind) template icon next to the pool name or card title.

**UsageSession** — owns the refresh envelope (`run(load:apply:unexpected:)`: the cookie preamble, the
loading flag, the staleness guard, the catch) and the credential lifecycle. Owns the enabled flag,
display mode and hidden usage bars via **ProviderPreferences**. Does *not* own the refresh loop — that would form a
retain cycle a `@MainActor deinit` cannot break.

**RefreshLoop** — the 180-second loop and its cancellation. Deliberately **not** `@Observable`:
the macro rewrites the stored task into a computed property, which makes `deinit` illegal.

**SessionTransition** — the failure-to-state rule as a pure reducer. Per-provider credential
policy is data, not a branch.

**UsageRequest / HTTPOutcome / BrowserIdentity / CookieHeader** — request construction and status
classification as pure values, behind one transport seam with two adapters: `URLSession` in
production, a closure in tests.

**CookieHarvest** — the five harvest rules as testable data, lifted out of the
`WKNavigationDelegate` callbacks no test can reach.

**LoginFlow** — the reentrancy guard, retry latch and clear-then-reload recovery, lifted out of
the WebView Coordinator. Its side effects are installed by the Coordinator, not injected at init.

**ProviderSettingsCard** — one generic settings card with a slot for provider-specific controls.
Generic over the concrete service type, because `@Bindable` needs `AnyObject & Observable` and
existentials do not self-conform. Its header has the editable account name and a circle in the
account color. The circle opens `NSColorPanel` next to the circle. The login button is "Log In", or
"Login Details" if the account is authenticated.

**Add buttons** — a three-column grid of prominent buttons in Settings, one for each provider. All buttons
have the same width. Each label is the provider name and a plus icon. A button opens the login
window for a new draft of that provider.

**ServiceSet** — the observable registry of account services in account order. It is the single
dispatch point from an `AccountID` to its service. It makes, registers and discards drafts, and it
removes, reorders, renames and recolors accounts. Views track the account list and the individual
services they read.

## Vocabulary

Architecture discussion uses: **module, interface, implementation, depth, deep, shallow, seam,
adapter, leverage, locality**. Not: component, boundary, layer, wrapper.
