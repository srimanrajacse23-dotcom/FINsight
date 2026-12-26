
# FINsight — Unified Intelligent Financial Management Platform

FINsight is a unified financial management platform designed to combine simulated digital payments, expense tracking, budgeting, financial planning, analytics, and AI-powered financial assistance in one application.

## Project Overview

The platform provides tailored financial experiences for four user profiles:

1. Personal / Individual
2. Business
3. Freelancer / Professional
4. Merchant

A planned administrative interface would support platform monitoring and management.

## Planned Scope and Features

- Simulated wallet and virtual account management
- Simulated money transfers and QR payments
- Transaction history and payment tracking
- Expense and income management
- Budget planning and savings goals
- Financial health score and safe-to-spend calculations
- Financial analytics and reports
- Bill payment and autopay simulation
- Insurance policy management
- Simulated gold investment tracking
- AI-powered financial insights and assistance
- Notifications and financial alerts
- Profile-specific dashboards and experiences

## Academic Project Scope

FINsight version 1 targets a simulated financial ecosystem.

No real-money transfers, live banking integrations, actual gold trading, or real investment execution are performed.

These integrations may be considered future enhancements.

## Technology Stack

- Flutter
- Dart
- Riverpod
- GoRouter

## Architecture

The application follows a feature-first architecture with shared components, centralized theme configuration, responsive layouts, and structured navigation.

## Supported Platforms

- Android
- iOS
- Web
- macOS

## Development Status

Onboarding, profile selection and five-tab navigation work across four profiles. Personal Home displays demo balances, cash flow, budget, health and recent activity. Its quick actions show demo messages. Recent transactions are a sample, so their sum does not represent the monthly totals.

Personal → Plan opens the What-If simulator. Try ₹12,000.25 against ₹11,550 of remaining budget. The preview shows a ₹450.25 budget shortfall without recording a transaction. It subtracts the purchase independently from balance, remaining budget and the demo safe-to-spend amount using integer paise. The most restrictive warning appears first, with insufficient balance taking priority. No future income or bills are forecast.

Personal Pay, Track and Coach and all other profiles’ tabs are placeholders. There is no persistent ledger, payment service, admin interface or AI integration.

## Recommended implementation sequence

1. **Track and Home.** Keep the feature-first Flutter structure, Riverpod for shared state and GoRouter for navigation. Define a profile-scoped transaction repository with stable IDs, positive integer paise, direction, merchant, category and timestamp. Test create, edit, delete and monthly totals against an in-memory implementation. Keep demo fixtures separate from user records.
2. **Persistence.** Evaluate local database adapters on Android, iOS, web and macOS before choosing a package. Verify restart recovery, schema migrations, profile isolation, deletion and protection of stored data. Expose a single Riverpod snapshot to Home and Plan. Compute balance from opening balance plus net activity and monthly spend from expenses in the selected calendar month.
3. **Plan and Pay.** Add editable budgets, recurring commitments and reminders. Define how unpaid bills reduce safe-to-spend without counting paid bills twice. Keep simulated payment records clearly labelled and separate from live payment execution.
4. **Coach.** Derive category totals, savings rate and explainable score components in pure Dart. Compare forecasts with held-out months and handle sparse history explicitly. Introduce a model only for measured needs such as categorisation or grounded explanations. Keep arithmetic deterministic and require explicit consent before sending financial data off device.

No server is needed for the current simulator. Revisit backend choices when account sync or remote inference has concrete requirements.

Run `flutter pub get`, `flutter analyze` and `flutter test` from the project root. Use `flutter run -d chrome` for a browser demo.
