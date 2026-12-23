# AquaFlow – Water Business Management System

Next.js + TypeScript + Tailwind + Supabase. All money and stock rules live in the database.

## What has and has not been verified
- **Database:** tested on PostgreSQL 16 with a stand-in for Supabase Auth (`supabase/tests/run.sh`). Not yet run on a Supabase project; the file storage part is untested.
- **Screens:** **never built or run** (Next.js and its libraries were unavailable). They were type-checked with
  placeholder library types, and every table, column and function they name was checked against the database
  (`supabase/tests/check_ui.ts`). Expect to fix some errors on the first `npm run build`.

## Setup
1. Create a Supabase project. In the SQL editor run `supabase/migrations/0001` to `0007` in order. Never run `tests/`.
2. Authentication: turn off public sign-ups, then create the owner's user and copy its ID.
3. SQL editor: `select app.create_company('Company name', '<owner-user-id>', 'Owner name');`
4. Copy `.env.example` to `.env.local` and fill in the project URL and anon key. Never put the service-role key here.
5. `npm install && npm run build && npm start`
6. Deploy: push to a private GitHub repository, import into Vercel, add the same two variables.

## First use (as owner)
Settings (name, logo, tax) → Inventory: Products and Locations → Materials: Suppliers and Materials →
"Opening stock" on each product and material → Customers → Staff → Vehicles and Machines.
New staff: create the user in Supabase Authentication, then Users & Audit → Add user with that ID.
Drivers must be linked to their employee record.

## Another water company
New Supabase project, same code, steps 1–6. Nothing about a company is written into the code.

## Business rules to confirm
- One tax rate, added on top of prices (starts at 0). Confirm your Ghana tax treatment with an accountant.
- Expenses from GH₵1,000 need a second person's approval.
- Weighted average costing; stock counted in whole bags; sales recognised on delivery confirmation.
- Payroll deductions accumulate in "Payroll liabilities"; record paying them out with a manual journal.

## Not covered, or simpler than the brief
- Individual-sachet stock tracking
- Opening customer debts and supplier balances from before go-live
- Part-receipt against a purchase order (cancel it and use "Receive goods")
- Voiding a sale created by a delivery
- Expenses on credit (they are recorded as paid)
- Approval workflows other than expenses
- Offline use (the app installs as a PWA but needs a connection)
- Password reset screen (reset in Supabase)
- PDF export uses the browser's "Save as PDF"
- Receipt settings are the footer and company details only
- Lists show at most 1,000 records
- Backups: configure in Supabase according to your plan
