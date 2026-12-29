# KashFlow: app plan

An Android expense tracker for India that fills itself in. When you pay by UPI, card or bank transfer, KashFlow reads the bank SMS or the UPI app's notification on your phone and records the expense. AI then sorts, explains and answers questions about your spending.

**Rule for every choice: free and open source first.** Paid options are listed only where there is no free one.

**Stack:** Flutter (app), AWS Amplify Gen 2 (login and backup), Codemagic and GitHub Actions (builds), OpenRouter free models (AI).

**Status:** the code for Phases 0 and 1 is written. The message rules are tested. The app itself has not been compiled or run yet; the first cloud build does that.

Limits and policies below were checked on 29 December 2026. Items marked **[test]** are assumptions to prove on a real phone.

---

## 1. How automatic capture works

No app can open Google Pay or PhonePe and read their history. Android keeps each app's data private, and UPI apps offer no public API for it. What Android does allow, with the user's permission, is reading the messages those payments create.

| Source | What it gives | Permission | Role |
|---|---|---|---|
| Bank SMS | Debits, credits, UPI, card, ATM, NEFT/IMPS, often the balance | SMS (`READ_SMS`, `RECEIVE_SMS`) | Main source. Can also import old messages on day one |
| UPI app notifications (GPay, PhonePe, Paytm, BHIM, Amazon Pay, bank apps) | Amount and payee name | Notification access | Adds clean payee names and catches payments with no SMS |
| Statement import (PDF/CSV) | Everything | None, user picks the file | Fills gaps |
| Receipt photo | Cash purchases | Camera | Optional |
| Quick add | Cash | None | Always available |

### From payment to entry

```
Payment -> bank SMS / UPI notification
  -> Kotlin listener (works while the app is closed)
  -> filter: known bank sender or UPI app? drop OTPs, promos, everything else
  -> parser: amount, debit/credit, account last 4 digits, payee, UPI reference, balance
  -> duplicate check
  -> category: your own rules -> built-in merchant list -> AI for unknowns
  -> saved on the phone -> "Rs 240 to Swiggy, Food. Tap to change"
```

### Cases the parser must handle

- **Same payment seen twice** (SMS and notification): match on UPI reference number. If there is none, match amount + direction + account within a few minutes.
- **Failed or reversed payments:** not counted, or cancelled against the original.
- **Transfers between your own accounts and credit card bill payments:** marked as transfers, not spending.
- **Collect requests** ("X has requested Rs 500"): ignored until paid.
- **Refunds and cashback:** linked to the original where possible.
- **UPI apps read (21):** PhonePe, Google Pay, Paytm, Navi, super.money, BHIM, FamApp, CRED, Amazon Pay, MobiKwik, Freecharge, Airtel, Tata Neu, POP, Kiwi, Jupiter, slice, Samsung Wallet, PayZapp, Bajaj Finserv and BHIM SBI Pay. The bank SMS also covers any other UPI app.
- **Not read:** WhatsApp and Messages notifications, because they carry personal chats. WhatsApp payments still arrive through the bank SMS.
- **Unclear messages:** go to a "Review" list. The app never guesses silently.
- **Missing payments:** many bank SMS include the balance. If it drops by more than we recorded, the app asks "Rs 60 is missing, what was it?"

### Honest limits

- It will not catch 100%. Some banks skip SMS for small payments, and UPI apps do not always post a notification for money sent. **[test]**
- Xiaomi, Vivo, Oppo and Realme phones can stop background apps. Onboarding needs a battery-settings step for them. **[test]**
- iPhone does not let apps read SMS or other apps' notifications, so automatic capture is Android only.
- The official bank-data route in India (Account Aggregator) is for regulated financial companies, so it is out of scope.

So the promise to users should be "almost no manual entry", not "never".

---

## 2. Asking for permission

One permission at a time, always explained first, and the app still works if the user says no.

1. **Welcome:** "Stop typing your expenses. KashFlow adds them when you pay."
2. **What we read:**
   > KashFlow can read transaction SMS from your bank and payment notifications from your UPI apps, so you don't have to enter them yourself.
   >
   > We don't save OTPs or personal messages. Messages are processed on your phone. We can't move your money, and we never ask for your UPI PIN or bank password.
   >
   > **[Turn on automatic tracking]**  **[I'll add expenses myself]**
3. **SMS permission** (Android popup), then "Import the last 3 months?"
4. **Notification access** (Android settings screen, with a picture guide). The user picks which UPI apps to include.
5. **Battery setting**, only on phones that need it.
6. **First result:** "Found 142 transactions from 2 accounts."

Settings has an on/off switch per source, "Delete all my data", and a "What KashFlow has read" log.

---

## 3. Getting the APK onto phones: the biggest risk

**Google Play Protect can block this app if the APK is shared by link, WhatsApp or file manager.** Google announced a programme for India that automatically blocks sideloaded apps declaring SMS or notification access, which is exactly what we need. I could not confirm how strictly it is applied today. **[test]**

| Way to install | Cost | Notes |
|---|---|---|
| USB (`adb install`) | Free | Best for our own testing. Not one of the sources Google named. On Android 13+ you may need App info > "Allow restricted settings" |
| GitHub Releases | Free | Phones may block it, as above |
| F-Droid (open-source app store) | Free | Needs public source code and an open-source licence. PennyWise, a similar SMS tracker, is listed there |
| Google Play | One-time developer fee | The most reliable way to reach many people. Needs approval of the SMS permission |

**Play approval is realistic, not guaranteed.** Google's list of permitted SMS uses includes "SMS-based money management", for apps that track and manage budgets, subject to review.

Two design rules follow:

- **We don't read bank SMS through the Messages app's notifications.** Play policy says not to derive SMS data by other methods.
- **A `lite` version** (manual entry and statement import, no SMS) can still ship if Play rejects SMS access.

Google also plans to require verified developers for Android apps worldwide from 2027, including sideloaded ones. It has announced a free "limited distribution" account for students and hobbyists, reported to cover up to 20 devices.

---

## 4. Features

### Version 1: core
- Automatic capture from SMS and UPI notifications, with import of old SMS
- Home: spent this month, income, budget left, recent transactions
- Transaction list: search, filter, edit, split, notes, tags
- Categories: Food, Groceries, Travel, Bills, Rent, Shopping, Health, Entertainment, Education, EMI, Transfer, Income, plus custom
- "Always put this payee in this category" rules
- Accounts, cards and cash wallet
- Budgets, monthly and per category, with alerts at 80% and 100%
- Quick add for cash
- Fingerprint/PIN lock, works offline

### Version 2: AI and cloud
- Login, backup, and restore on a new phone
- AI categories for unknown merchants
- AI chat: "How much did I spend on food last month?"
- Weekly summary and monthly report
- Receipt scan

### Version 3: manager
- Subscription and recurring bill detection, with reminders
- EMI and credit card due dates
- Savings goals
- Unusual spending alerts and month-end forecast
- Split with friends
- Statement import, PDF/Excel export
- Hindi and other languages, home screen widget

---

## 5. Design

- **Bright, never black by default.** Soft blue, mint and peach behind the content. The app stays bright even when the phone is in dark mode. A dark version may come later as an optional setting.
- **Apple-style glass.** Frosted white panels with real blur on the main cards. Long lists use the same look without live blur, so budget phones stay smooth.
- **Animated splash:** a coin draws itself, a flow line runs through it, then the name appears, in 1.5 seconds.
- **Smooth motion:** cards rise in once, the monthly total counts up, and screens cross-fade. All of it switches off when the phone is set to reduce animations.

---

## 6. Architecture

```
Android phone (Flutter)
  Kotlin: SMS receiver, notification listener, import of old SMS
          -> filter drops OTPs and personal messages -> private queue
  Dart:   parser, duplicate check, categories
  Local database   <- the main copy, works offline
        | sync from Phase 4 (parsed payments only, never the SMS text)
AWS Amplify Gen 2 (Mumbai region)
  Cognito   login
  AppSync + DynamoDB   backup
  Lambda "ai-proxy"    holds the OpenRouter key, limits, cache
        |
OpenRouter free models
```

- **Phone first, cloud second.** Tracking works with no internet and no login. Today's build has no internet permission at all.
- **The SMS text never leaves the phone,** and is erased from the app after 30 days.
- **Message rules are data, not code** (`assets/rules/rules.json`), so adding a bank is a small edit plus a sample message.
- **Money is stored in paise as whole numbers** to avoid rounding errors.
- **Few packages.** Only `sqflite` and Flutter's own `material_ui`, both open source. Phase 2 adds database encryption and fingerprint lock.

### Open-source projects we learned from

| Project | Licence | How we use it |
|---|---|---|
| omoi-sms-parser, indian-bank-sms-parser, Savvo | MIT | Patterns, sample messages and capture ideas adapted, with credit in `THIRD_PARTY_NOTICES.md` |
| PennyWise | AGPL-3.0 | **Not copied.** Using its code would make us publish all of KashFlow's code under the same licence |

---

## 7. AI with several free models

**The key never goes inside the APK.** Anyone can unpack an APK and take it. The app calls our Lambda, and the Lambda calls OpenRouter.

**The real limit:** OpenRouter's free models allow 20 requests a minute and **50 a day for the whole account**, shared by all users. More keys or accounts don't raise it. After buying $10 of credit once, it becomes 1,000 a day. Several models help when one is down or busy, but they don't raise the daily limit.

So AI is the last step, not the first:

1. User rules and a built-in merchant list handle common payees with no AI.
2. Unknown payees are sent in batches, up to about 30 per request.
3. Each answer is cached, so a merchant is only looked up once.
4. Totals are always calculated by the app. AI only explains them, so it can't invent numbers.
5. Each user gets a daily AI limit. When it runs out, the app says so and everything else keeps working.

**Models free today** (this list changes often, so it lives in server config, not in the app):

| Job | First choice | Fallbacks |
|---|---|---|
| Categories (JSON) | `google/gemma-4-26b-a4b-it:free` | `z-ai/glm-5.3:free`, `openrouter/free` |
| Chat and reports | `z-ai/glm-5.3:free` | `google/gemma-4-31b-it:free`, `openrouter/free` |
| Receipt photos | `google/gemma-4-31b-it:free` | `nvidia/nemotron-3.5-super-vl:free`, `openrouter/free` |

This order is a starting point. We compare them on sample data in Phase 5 before fixing it.

**Privacy:** some free providers may store or train on prompts. We send only payee, amount, category and date, with no names, phone numbers, account numbers or UPI IDs. We also set OpenRouter's `data_collection: "deny"` and check which free models still work with it. **[test]** Person-to-person payments are not sent to AI.

---

## 8. What "free" really means

| Service | Free allowance | Watch out for |
|---|---|---|
| AWS Free plan | $100 credit on a new account | **Ends 6 months after sign-up, or sooner if the credit runs out. The account then closes, and data is deleted 90 days later unless you upgrade** |
| Cognito | 10,000 monthly users, no expiry | Direct or social login |
| Lambda | 1 million requests a month | |
| DynamoDB | 25 GB, 25 read/25 write units | Only in "provisioned" mode, so we must set that |
| AppSync | 250,000 operations a month | Expires after 12 months, then $4 per million |
| Codemagic | 250 macOS minutes a month (its docs; its pricing page says 500) | Linux builds are not free. We build only when you ask or push a version tag |
| GitHub Actions | Free for public repos; 2,000 Linux minutes a month for private ones | Runs the tests on every push. Can also build the APK if Codemagic runs out |
| OpenRouter | 50 AI requests a day | 1,000 a day after a one-time $10 |
| Google Play | None | One-time developer fee |

**Don't press "Activate advanced features" in AWS Settings.** It needs the paid plan, removes spend limits and can't be undone. Amplify, Cognito, AppSync, DynamoDB and Lambda are all on the free list without it.

**Before the free plan ends:** either upgrade AWS with a $1 budget alert, or move the backup elsewhere. Because the main copy is on the phone, users keep their data even if the cloud goes away.

---

## 9. Security and privacy

- Encrypted database, with the key in Android Keystore (Phase 2; until then Android's app sandbox protects it, and Google backup is off)
- Fingerprint/PIN lock, and app content hidden in the recent-apps screen
- OTP messages dropped before anything is saved
- Each cloud record readable only by its owner
- Clear consent, export, and full delete (phone and cloud), in line with India's DPDP Act
- Privacy policy page, required by Google Play
- No ads and no selling data, which Play's SMS rules also demand

---

## 10. Build phases

Each phase ends with something you can use on your phone.

| Phase | What gets built | Done when |
|---|---|---|
| **0. Setup** (code written) | Flutter project, tests, Codemagic and GitHub builds | An APK built in the cloud opens on your phone |
| **1. Capture test** (code written) | SMS and UPI capture, parser, duplicate check, splash, onboarding, glass home screen | Your real payments appear by themselves after paying with the app closed |
| **2. Core app** | Encryption, accounts, category rules, search, quick add, app lock | You can use it daily with no internet |
| **3. Budgets** | Budgets, alerts, missing-payment check, battery-settings help | A new user is tracking within 2 minutes |
| **4. Cloud** | Amplify login, sync, backup, delete | Data comes back on a second phone |
| **5. AI** | ai-proxy, fallback models, categories, chat, reports | Works with one model down, and stays within the daily limit |
| **6. Manager features** | Bills, goals, forecast, statement import, export | |
| **7. Launch** | Privacy policy, Play forms, testers, `lite` version | Approved on Google Play |

Phase 1 comes early on purpose. Automatic capture is the heart of the app and the riskiest part, so we prove it before building everything else.

**Testing:** parser tests run on a growing set of sample messages. Target: at least 95% of supported bank messages parsed correctly, and zero OTPs or promos saved as expenses.

---

## 11. What is needed from you

**For Phases 0 and 1**
1. A GitHub account and a repo for this folder, then a Codemagic account linked to it
2. An Android phone and USB cable; tell me the model and Android version
3. Your main banks and UPI apps
4. 10 to 20 transaction SMS, with names, account numbers, UPI IDs and reference numbers changed

**Later**
- Phase 4: connect the GitHub repo in the Amplify console. The backend files are ready in `amplify/`
- Phase 5: an OpenRouter key. **Don't paste it in chat or in code.** You type it once into Amplify's secret store with a command I'll give you
- Phase 7: a Google Play developer account

---

## Sources

- Play Protect in India: https://blog.google/intl/en-in/products/launching-enhanced-fraud-protection-pilot-in-india/
- Play SMS policy: https://support.google.com/googleplay/android-developer/answer/10208820 and https://support.google.com/googleplay/android-developer/answer/16909972
- Android developer verification: https://developer.android.com/developer-verification/guides
- Restricted settings: https://www.androidauthority.com/android-15-restricted-settings-sideloading-3481098
- AWS Free plan: https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html and https://aws.amazon.com/free/terms/
- AWS pricing: https://aws.amazon.com/cognito/pricing/ , https://aws.amazon.com/appsync/pricing/ , https://aws.amazon.com/lambda/pricing/ , https://aws.amazon.com/dynamodb/pricing/provisioned/
- Amplify offline support: https://github.com/aws-amplify/amplify-swift/issues/3764
- OpenRouter limits: https://openrouter.ai/docs/api/reference/limits
- OpenRouter privacy: https://openrouter.ai/docs/guides/privacy/provider-logging
- Codemagic pricing: https://docs.codemagic.io/billing/pricing/
- GitHub Actions pricing: https://docs.github.com/en/billing/concepts/product-billing/github-actions
- AWS services on the free list: https://docs.aws.amazon.com/accounts/latest/reference/supported-services-sign-up-new.html
- AWS advanced features: https://docs.aws.amazon.com/accounts/latest/reference/activate-advanced-features.html
- F-Droid listing of PennyWise: https://f-droid.org/packages/com.pennywiseai.tracker/
