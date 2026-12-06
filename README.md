# GramSeva — Multi-Panchayat Digital Service Platform (Web + Android)

A multi-tenant Flutter + Firebase SaaS platform for Gram Panchayats to manage Master Job Cards, Staff Users, Work Demand Selections, and Excel Exports with Yearly Membership controls.

## Architecture (Phase 1)
- **Multi-Tenant Firestore Isolation:** Each Panchayat's data lives under `panchayats/{gpId}/job_cards` and `panchayats/{gpId}/selections`.
- **GP-Scoped Login:** Staff and GP Admins log in with `GP Code + User ID + Password` (internally `<gpCode>__<userId>@gramseva.app`).
- **Super Admin Dashboard:** Add new Panchayats, set Trial/Basic/Standard/Pro plans, manage `maxUsers`, renew plans (+1 Year / +30 Days), and suspend/activate accounts.
- **Subscription Gate:** Expired or suspended Panchayats automatically see the renewal lock screen while keeping all data safe.
- **Cross-Platform Excel Import/Export:** Works on both Web and Android from a single codebase (`lib/`).

## One-Time Firebase Setup
1. **Deploy Firestore Security Rules:**
   - Open Firebase Console -> Firestore Database -> **Rules**.
   - Copy the contents of `firestore.rules` and click **Publish**.
2. **Create the First Super Admin Account:**
   - Go to Firebase Console -> Authentication -> Users -> **Add user** (e.g., `owner@gramseva.app` + strong password) and copy the generated **User UID**.
   - Go to Firestore Database -> Start collection `users` -> Document ID = `<that UID>` with fields:
     - `uid`: `"<that UID>"`
     - `userId`: `"SUPERADMIN"`
     - `userName`: `"Platform Owner"`
     - `role`: `"super_admin"`
     - `isActive`: `true`
3. Log in on the app using **Super Admin** mode (`owner@gramseva.app` + password) and click **Add Panchayat** to onboard your first Gram Panchayat.
