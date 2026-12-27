# FINsight product update and demonstration

Use a disposable account and synthetic records. See [setup](backend/README.md), [release rehearsal](deploy/README.md) and [data flow](ARCHITECTURE.md#planning-records-and-statement-integrity). All amounts use INR. Payment and investment actions are simulations.

## Demonstration in Chrome

Build the connected release. From the configured backend environment run `python showcase.py --large --reviews --port 8042`. Open the printed loopback address in a separate window. Use the temporary login file locally. Stop the launcher with Ctrl+C to remove the disposable database. Start a new instance for a clean run. The showcase deliberately requests an unavailable AI model so the fallback can be demonstrated.

1. Open **Home → See calculation**. In the 21-bill fixture, ₹5,74,250 in cash and zero goal reserves leave cash above the ₹7,250 budget remainder. Deduct ₹1,020 of unpaid commitments to reach ₹6,230. Open the bill calendar to inspect the source.
2. In **Pay**, go to page two, review Service 11 and confirm once. The balance falls by ₹1, the active count becomes 20 and Service 12 is first on the second page. A schedule with a pending review requires resolving that review before changing the schedule.
3. In **Plan → Budgets**, allocate ₹2,000 to Food & Dining. The fixture has already spent that amount. Inspect the zero remainder. Under **What if**, compare alternatives from the same ledger, preview extra loan payments or try a simulated purchase of 1.250 g at ₹6,000 per gram. Check ₹7,500 of virtual value.
4. Open **Track → Reports & analytics**. Select Housing in the distribution, then export the matching rent payment. The web print action uses the browser's PDF destination. Exports include merchant names. Keep files private.
5. Ask **Coach** “How much did I spend this month?” followed by “What about last month?” Open **View records**. Compare the dates and net expense with the export preview. The monthly results change as records are added.
6. Switch to **Business → Plan → Invoices & payables**. Create a ₹1,250 invoice and record a ₹500 receipt. Verify ₹750 remains and monthly cash flow rises by ₹500. Freelancer projects record receipts and expenses against planned hours. Merchant inventory supports restocking and sales. Use Merchant Pay for a searchable refund.
7. Use **Account settings** to inspect other sessions or try the privacy cover. End with **Log out**.

### Statement fixture

Save the following as a UTF-8 CSV. Use an existing account and a past or current India date. Open the upload icon in Track, choose the account and file, inspect the preview and confirm. Submitting the identical file again should leave the entry count unchanged.

```csv
reference,date,type,amount,description,category,merchant
fixture17,2026-01-01,expense,12.34,Test entry,Demo,Demo store
```

Use exactly these columns and unique stable references of 1–42 letters, digits, underscores or hyphens. The limit is 100 rows and 128 KiB per file. Use positive amounts with at most two decimal places. Each row must fit on one line. Reports use a separate export format. Changing a reference creates a distinct transaction.

## What has been checked

| Check | Evidence |
|---|---|
| Flutter | Analysis clean. 132 tests passed, including missing acknowledgement recovery, 320 px loan preview, 200% onboarding, hidden semantics and CSV edge cases. |
| Database and API | 40 tests passed with a Starlette test-client deprecation warning. Ruff and Alembic drift checks passed. The recovery exercise restored 12,500 paise, replayed erasure and expired an aged archive. |
| Local Chrome | Separate visible windows exercised HTTP and HTTPS, 1200×820 and 390×844 layouts, secure cookie rotation, sign-out, transaction pages 1, 2, 250 and 1, and 42 distinct payment rows. Manual journeys covered the examples above, including a repeated CSV import and a category CSV download. |
| Coach | Synthetic budget, purchase and limited-history forecast questions returned the same calculated answers through the local Gemma 3 1B adapter and with inference disabled. This checks three examples. It does not establish model accuracy for arbitrary questions. |
| Packaging | Both release web variants built. Android arm64 preview built against example.invalid and verified with a disposable signature. |

## Remaining work

| Area | Current boundary and follow-up |
|---|---|
| Experience | The checklist and privacy preferences are transient. The screen cover conceals the whole view until manual reveal. Interactive amount masking, dark theme, personal card order, translations, full branding refresh and comprehensive keyboard and screen reader qualification remain open. |
| Alerts and planning | Alerts link to relevant sections and the full calendar. Individual deep links, date grouping across alert types, OS reminders, snooze, expected income, subscription detection and automatic budget rollover remain open. Renewal updates the current policy and preserves old bills. A dedicated policy revision log and claim attachments remain open. |
| Transactions and reports | Custom labels, recent duplicate checks, copy, two-part splits and read-only daily reconciliation are available. Still open are merchant rules, configurable CSV mapping, OCR, linked split refunds, a full correction timeline, historical month-end reviews and offline draft conflict handling. Browser print to PDF and native file dialogs need end-to-end platform checks. |
| Intelligence | Comparison previews are independent. Combined scenarios, anomaly feedback and broader profile-specific coaching remain open. Backtest challengers have no authority to change live balances or forecasts. |
| Work profiles | Invoices, projects and stock have separate owner registers. Further work includes invoice documents, finer viewer permissions, operating projections, tax reserves, actual time tracking, returns to inventory and closing reconciliation. |
| Identity and release | Verified account recovery, additional sign-in factors, hosted CI, Apple and physical-device checks, production credentials, managed staging and a full retention rehearsal remain open. See [release criteria](DEVELOPMENT_ROADMAP.md). |
