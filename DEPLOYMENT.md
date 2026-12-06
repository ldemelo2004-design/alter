# ALTER deployment
Hosted dedicated project gyewvmhzcymoisaggqij is active. Browser uses its fixed public publishable key and endpoint in src/api.ts; no service secret. Four migrations applied. Never connect another project's backend.

1. GitHub Settings > Pages > Source: GitHub Actions. Run ALTER Pages preview manually, or enable repository variable ALTER_PAGES_ENABLED=true for automatic main updates. No Vercel.
2. Supabase Auth URL Configuration: set Site URL and exact redirect allowlist to https://ldemelo2004-design.github.io/alter/ (or the verified actual deployment URL). Do not use broad wildcards.
3. Configure a supported custom SMTP provider, verified sender, credentials only in Supabase dashboard, with zero-cost terms approved. Default SMTP restricts recipients to organization members. Keep email verification enabled. Verify registration, confirmation, password recovery and login with an actual authorized user. No connector action currently changes these Auth settings.
4. LiveKit and TURN remain unconfigured. Never enable video until verified server issuance, consent and room termination are implemented. Camera preflight is local only.
5. Verify CI and actual Pages publication, then run acceptance matrix. No claim of production readiness.
