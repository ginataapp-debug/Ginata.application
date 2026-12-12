# Ginata email verification and password reset

Google sign-in and email-code delivery have separate paths. Google sign-in uses Supabase OAuth. Ginata uses its backend email provider for email/password verification, password resets, invitations, and transactional messages. A new account created through a verified Google identity does not need a separate Ginata email code. If an existing password account has email verification enabled, the user must verify it before they can sign in and link Google.

## Production findings on 12 December 2026

- The live Render password-reset endpoint returned HTTP 503 with “Email delivery is not configured” for a non-deliverable test address. This check did not send a message. The running service did not recognize usable mail configuration. Render logs and saved variables require access from the backend maintainer.
- The live Google configuration returned enabled. Ginata accepted `https://ginata-application.pages.dev/app/` as the redirect, and Supabase redirected to Google Accounts. The check stopped before signing in, so it did not test Google consent or the return callback.
- Render Free web services block outbound ports 25, 465, and 587. Gmail SMTP cannot deliver codes from a free Render web service over those ports, even with a correct Google app password.

## Enable HTTPS delivery on Render

1. In Brevo, set up an approved sender. Use a verified address for a domain you control and authenticate the domain in Brevo.
2. Deploy the backend changes from the workspace review branch through the Render source repository. The HTTP client is already in Ginata's requirements.
3. In the active Render web service, set `EMAIL_PROVIDER=brevo`, `BREVO_FROM_EMAIL` to the approved sender address, and `BREVO_API_KEY` to the Brevo key. Save the key directly in Render Environment. Save and redeploy so the active process reads the variables.
4. With an authorized staging test mailbox, test signup verification, resend, password reset, and the staff invite. Check delivery and rejection events in Brevo. Verify a code works once and that giving a wrong address does not identify whether an account exists.
5. Enable `REQUIRE_EMAIL_VERIFICATION=true` if signup should require a code. Verify delivery in staging before enabling this requirement.
6. Separately, test Google sign-in through the production app URL with an authorized account. If start succeeds but the callback fails, compare the Supabase redirect allowlist, Google consent-screen audience, and deployed site origin before changing any configuration.

SMTP remains the default for existing deployments with a working SMTP service. Changing `EMAIL_PROVIDER` selects one transport for all Ginata transactional mail. Supabase provider settings and Cloudflare environment variables do not control the backend's mail transport.

[Render restrictions](https://render.com/docs/free) · [Brevo transactional email API](https://developers.brevo.com/reference/send-transac-email) · [Supabase Google setup](https://supabase.com/docs/guides/auth/social-login/auth-google)
