# Customer language behavior and review — 2026-11-28

## Language rules

ZULLO resolves an explicit app choice first, otherwise the phone's supported locale list, otherwise English. Spanish phone + automatic app mode therefore uses Spanish. A manual German app selection uses German even on a Spanish phone. Chinese script/region and Norwegian aliases use the same existing locale resolver.

| Surface | Implementation |
| --- | --- |
| Screens, validation and known errors | Official Flutter ARB catalogs and resolved app locale. |
| Unknown API/provider errors | A localized safe retry message replaces raw diagnostic text. Canonical actionable errors remain mapped, including wrong account password. Technical error-detail wrappers cannot bypass the fallback. |
| Foreground app notification text | Existing localized app rendering. User-written names/messages remain unchanged. |
| Background push in automatic mode | Registration sends `locale: system`; server uses Android/APNs localization resource keys. The phone resolves its current OS language, including a language change while ZULLO is closed. Unsupported OS languages use the bundled English default. |
| Background push with manual app language | Versioned installation registration stores the supported app language; backend renders generic message/match/Superlike copy from the same reviewed ARBs. Returning to automatic clears the override even if the displayed language stays the same. |
| Verification email | Register/resend send the actual resolved app language. Forty generated backend templates share the ARB source. SMTP remains paused; no real inbox delivery was tested or enabled. |
| Apple/Google payment sheet and OS permission dialogs | Owned by the operating system/store, which controls their supported language. ZULLO localizes its own payment explanations/errors; it cannot rewrite platform dialogs. |
| Profiles, chat messages and other user content | Never automatically translated by this change. |

Language sync is nonblocking, uses fresh installation versions and retains account/token ownership safeguards. Login, token refresh and authenticated foreground resume retry registration; locale changes also trigger it. A manual preference changed while offline cannot reach the server until connectivity/sync succeeds. Alerts already delivered cannot be rewritten.

## Semantic review

All 40 selectable languages, plus the Simplified Chinese base catalog, received an AI semantic review against English, with special attention to payment, deletion, privacy, age restrictions, errors and notifications. Concrete fixes include Arabic GPS “speaks” versus “updates”, Thai Swipe versus a dial, inclusive Tamil age-18 wording, incoming versus sent Superlikes, expired versus completed uploads, billing-month Boost wording and consistent Czech/Russian/Ukrainian address forms.

Four new fully translated entries cover empty Superlike balance, sent Superlike, incorrect account-deletion password and the complete verification-email body. All 40 selectable catalogs contain 551 messages; placeholder/newline/duplicate checks and generated native notification resources must pass.

This is an AI linguistic and structural review. It does not prove every cultural nuance, hardware font, actual store dialog, inbox or APNs/FCM delivery. Physical phone and provider tests remain release gates. No paid service, SMTP or production release was activated.

## Deployment pairing

Frontend and backend PRs must be reviewed together. Backend adds a nullable installation locale column and backwards-compatible request fields; old clients retain native resource fallback. Apply and validate the additive backend migration through the normal approved staging/release process before relying on manual-language push. No deployed database was changed during this review.
