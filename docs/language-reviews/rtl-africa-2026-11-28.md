# AI language review — RTL, Africa, Slavic and Turkish (2026-11-28)

Scope: frontend ARB catalogs for Arabic, Persian, Hebrew, Urdu, Afrikaans, Amharic, Swahili, Zulu, Russian, Ukrainian and Turkish, compared with the English source; Swedish/English source consistency reviewed alongside them. The pass considered interface labels, profile/onboarding options, errors, notifications, account closure, location consent and commerce warnings. Existing translations were retained where meaning was already sound; changes target concrete errors and unclear wording. This is an AI semantic review, not independent native-speaker certification or hardware layout testing.

## Concrete corrections

- Arabic foreground-GPS explanations used `يتحدّث موقعك` (your location speaks). Both now use `يُحدَّث موقعك` (your location is updated). The like-back action now explicitly sends a reciprocal like rather than labelling an already mutual like.
- Urdu described an unsaved photo as an unsafe photo. It now explicitly says the photo had not been saved; the separate Hide Activity subscription sentence is also grammatically clearer.
- Hebrew account creation now clearly remains in progress; job/residence/exercise questions use more natural constructions.
- Zulu `often` no longer says `always`: `Kaningi` replaces `Njalo`.
- Turkish Boost allowance explicitly says per billing **month**, rather than per billing period (which could misleadingly imply one Boost per year on annual plans). Hide Activity terminology, included-benefit labels, rewind and password/login wording are consistent.
- Russian/Ukrainian password and notification-settings instructions retain the formal form used by the rest of the interface.
- Afrikaans and Swahili sent-like feedback is localized consistently; Swahili pause text avoids mixed noun-class agreement.
- Swedish notification failure no longer exposes technical “Push/initieras” wording; location permission instructions clearly refer to opening the phone settings.
- All owned incoming-Superlike descriptions now clearly mean **received** Superlikes. English/Swedish sources were coordinated with the parent agent; Russian/Ukrainian already expressed this correctly.
- Upload expiry now explicitly means expired upload time/session, rather than claiming successful upload completion.

## Added messages

All13 owned catalogs include actual translations for:

1. `noSuperlikesRemaining` — exhaustion must not imply a successful send.
2. `superlikeSent` — confirmed successful action with the star emoji.
3. `incorrectAccountPassword` — wrong password for an account operation; account remains unchanged, no false re-login instruction.
4. `verificationEmailBody` — six-digit code placeholder, 15-minute expiry, do-not-share warning and ignore-if-not-requested instruction. SMTP remains disabled/paused.

English metadata declares the verification code placeholder as String. All email bodies preserve the paragraph/line-break pattern and expiry meaning; Persian uses native digits for15.

## Validation

A read-only structural check parsed all13 owned JSON catalogs, verified551 message keys per catalog, matched named-placeholder sets against English, and checked matching newline counts for every message. `git diff --check` passed at handoff. The parent owns Flutter/adapter/native-resource regeneration and the global manifest; this agent did not edit generated files, tests, manifest, backend, release readiness flags or deployment configuration.

Changed message counts (including4 additions per language):

| Catalog | Changed messages |
| --- | ---: |
| en | 6 |
| sv | 11 |
| ar | 9 |
| fa | 6 |
| he | 10 |
| ur | 8 |
| af | 7 |
| am | 6 |
| sw | 8 |
| zu | 7 |
| ru | 7 |
| uk | 7 |
| tr | 13 |

## Practical limits

Translation text is not locale selection: OS/app language propagation, raw server-error fallback and foreground/background notification behavior are being handled separately by the parent. Native push resources must be regenerated after these edits. This pass cannot prove on-device font shaping, truncation, email-client RTL rendering or cultural preference. Some languages use grammatical gender and varying levels of formality; there is no new gender-aware rendering system here. No original profile text/chat content is translated and no personal message contents are added to push notifications.
