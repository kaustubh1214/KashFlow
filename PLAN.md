# KashFlow: app plan

An Android expense tracker for India that fills itself in. When you pay by UPI, card or bank transfer, KashFlow reads the bank SMS or the UPI app's notification on your phone and records the expense. AI then sorts, explains and answers questions about your spending.

**Rule for every choice: free and open source first.** Paid options are listed only where there is no free one.

**Stack:** Flutter (app), FastAPI on Vercel with a Neon Postgres database (login and backup), Codemagic and GitHub Actions (builds), OpenRouter free models (AI).

**Status:** the app has automatic capture, budgets, search, insights, login, backup and AI answers. All of it passes automated tests in the cloud, where the APK is also used on emulated phones with Android 9, 14 and 16. It has not been tried on a real phone yet.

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

- **Bright, never black.** Peacock teal on a cool mist, with one marigold accent. The app stays bright even when the phone is in dark mode.
- **The flow.** The shape behind the home screen is not decoration: it is this month's spending, day by day, with the budget as a dashed line. It rises on the splash screen and changes shape as you move between screens. Insights shows the month as a river that splits into one stream per category.
- **Apple-style glass.** Frosted panels with real blur over the flow. The panels in a list share one blur, so budget phones stay smooth. **[test]**
- **One typeface, one icon set.** Anek Latin, an open font from Mumbai with a proper ₹, and Phosphor line icons in a single colour. No emoji, no coloured icon tiles.
- **Smooth motion:** the logo draws itself, the monthly total counts up, and pages slide while the flow moves under them. All of it switches off when the phone is set to reduce animations.

---

## 6. Architecture

```
Android phone (Flutter)
  Kotlin: SMS receiver, notification listener, import of old SMS
          -> filter drops OTPs and personal messages -> private queue
  Dart:   parser, duplicate check, categories
  Local database   <- the main copy, works offline
        | sync, only with an account (parsed payments, never the SMS text)
FastAPI on Vercel (Singapore)      code in backend/
  /auth      login, recovery code
  /sync      backup and restore
  /ai        holds the OpenRouter key, daily limits
        |
Neon Postgres (Singapore)
        |
OpenRouter free models
```

- **Phone first, cloud second.** Tracking works with no internet and no login. The app only goes online for the account, the backup and AI answers.
- **The SMS text never leaves the phone,** and is erased from the app after 30 days.
- **Message rules are data, not code** (`assets/rules/rules.json`), so adding a bank is a small edit plus a sample message.
- **Money is stored in paise as whole numbers** to avoid rounding errors.
- **Few packages.** Only `sqflite` and Flutter's own `material_ui`, both open source. Database encryption and fingerprint lock are still to come.

### Open-source projects we learned from

| Project | Licence | How we use it |
|---|---|---|
| omoi-sms-parser, indian-bank-sms-parser, Savvo | MIT | Patterns, sample messages and capture ideas adapted, with credit in `THIRD_PARTY_NOTICES.md` |
| PennyWise | AGPL-3.0 | **Not copied.** Using its code would make us publish all of KashFlow's code under the same licence |

---

## 7. AI with several free models

**The key never goes inside the APK.** Anyone can unpack an APK and take it. The app calls our backend, and the backend calls OpenRouter.

**The real limit:** OpenRouter's free models allow 20 requests a minute and **50 a day for the whole account**, shared by all users. More keys or accounts don't raise it. After buying $10 of credit once, it becomes 1,000 a day. Several models help when one is down or busy, but they don't raise the daily limit.

So AI is the last step, not the first:

1. Built-in rules handle common payees with no AI.
2. A shop only has to be sorted once. The next payment to the same name goes to the same category.
3. Unknown names are sent in one batch, up to 40 per request.
4. Totals are always calculated by the app. AI only explains them.
5. Each user gets 15 AI answers a day. When they run out, the app says so and everything else keeps working.

**Models used** (in `backend/ai.py`, so they can change without a new APK):

| Round | Models | Rule |
|---|---|---|
| First | Gemma 4 31B, Gemma 4 26B, Particle 1 | Only companies that don't keep or train on what they receive |
| Second | GLM (latest free), Intellect 4 | The same, but these think first and are slower |
| Last | Gemma 4 31B, Nemotron 3.5 Lightning, OpenRouter's own free pick | Any free model |

Only free models may be listed. A test checks it, because falling back to a paid model would cost money.

**Privacy:** AI is off until the user reads what is sent and turns it on. The app sends the question, monthly totals, the budget, the largest payments and the shops that were paid. It never sends SMS text, accounts, banks, phone numbers or the email. Names under Rent and Other stay on the phone, because they are often people. For category suggestions the user picks which names may be sent. The backend saves none of it.

---

## 8. What "free" really means

| Service | Free allowance | Watch out for |
|---|---|---|
| Vercel Hobby | 1 million requests, 4 hours of processor time and 100 GB a month | **Personal, non-commercial use only.** It pauses if a limit is passed, and doesn't charge |
| Neon Free | 1 GB of Postgres, 100 compute hours and 5 GB of traffic a month | Sleeps after 5 idle minutes and wakes on the next request. Nearest region is Singapore |
| Codemagic | 250 macOS minutes a month (its docs; its pricing page says 500) | Linux builds are not free. We build only when you ask or push a version tag |
| GitHub Actions | Free for public repos; 2,000 Linux minutes a month for private ones | Runs the tests on every push. Can also build the APK if Codemagic runs out |
| OpenRouter | 50 AI requests a day | 1,000 a day after a one-time $10 |
| Google Play | None | One-time developer fee |

**Why not AWS:** its free plan ends after 6 months, and it blocks every service until an Indian identity check passes. Vercel and Neon have no end date.

**If we outgrow this:** the backend is ordinary FastAPI and Postgres, so it can move to any host. Because the main copy is on the phone, users keep their data even if the cloud goes away.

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
| **2. Core app** (search, quick add, categories done) | Encryption, accounts, category rules, search, quick add, app lock | You can use it daily with no internet |
| **3. Budgets** (monthly budget done) | Budgets, alerts, missing-payment check, battery-settings help | A new user is tracking within 2 minutes |
| **4. Cloud** (done) | Login, sync, backup, delete | Data comes back on a second phone |
| **5. AI** (answers and categories done) | Fallback models, categories, chat, reports | Works with one model down, and stays within the daily limit |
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
- Phase 4: a Vercel account linked to the GitHub repo, and a free Neon database added from Vercel's Storage tab. Steps are in `README.md`
- Phase 5: an OpenRouter key. **Don't paste it in chat or in code.** You type it once into Vercel's environment variables
- Phase 7: a Google Play developer account

---

## Sources

- Play Protect in India: https://blog.google/intl/en-in/products/launching-enhanced-fraud-protection-pilot-in-india/
- Play SMS policy: https://support.google.com/googleplay/android-developer/answer/10208820 and https://support.google.com/googleplay/android-developer/answer/16909972
- Android developer verification: https://developer.android.com/developer-verification/guides
- Restricted settings: https://www.androidauthority.com/android-15-restricted-settings-sideloading-3481098
- Vercel: https://vercel.com/docs/plans/hobby and https://vercel.com/docs/frameworks/backend/fastapi
- Neon: https://neon.com/docs/introduction/plans and https://neon.com/docs/introduction/regions
- OpenRouter limits: https://openrouter.ai/docs/api/reference/limits
- OpenRouter privacy: https://openrouter.ai/docs/guides/privacy/provider-logging
- Codemagic pricing: https://docs.codemagic.io/billing/pricing/
- GitHub Actions pricing: https://docs.github.com/en/billing/concepts/product-billing/github-actions
- F-Droid listing of PennyWise: https://f-droid.org/packages/com.pennywiseai.tracker/
