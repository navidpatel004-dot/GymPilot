# GymPilot — Android MVP

GymPilot is an Android app starter for gym owners. It is intended for direct APK sharing, not Play Store publishing.

## Included in the project plan
- Owner email/password sign-in with Supabase Auth.
- Separate gym workspace and database row-level security.
- Member management, payment status, manual attendance.
- Member registration QR and owner approval workflow.

## Setup
1. Enable Email authentication in Supabase.
2. Run the supplied `supabase_schema.sql` in the Supabase SQL Editor.
3. Deploy the `gym-registration` Supabase Edge Function and configure server-side secrets.
4. Copy `.env.example` to `.env` and add the Supabase Project URL and publishable/anon key.
5. Install dependencies with `npm install`.

## Build APK
Use Expo EAS:
```bash
npx eas-cli login
npx eas-cli build:configure
npx eas-cli build --platform android --profile preview
```

## Not live yet
WhatsApp sending requires Meta Business onboarding and a secure server-side integration. Subscription billing is not implemented. QR member registration requires the Edge Function deployment. QR attendance scanner is not implemented.

Never commit Supabase service-role/secret keys or Meta access tokens. This is an MVP starter and needs testing and security review before real-world use.