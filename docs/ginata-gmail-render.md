# Send Ginata codes through Gmail on Render Free

Ginata exchanges a Gmail refresh token over HTTPS, then sends the message through the Gmail API. This transport handles signup verification, resends, password resets, and transactional mail. Render Free blocks standard outbound SMTP ports. The Gmail API uses HTTPS on port 443.

## Render Environment

Set these on the active Ginata backend **Web Service**. Save and deploy the backend revision that adds the Gmail provider.

| Variable | Value |
|---|---|
| `EMAIL_PROVIDER` | `gmail` |
| `GMAIL_CLIENT_ID` | Google OAuth client ID that issued the refresh token |
| `GMAIL_CLIENT_SECRET` | Secret for the same OAuth client |
| `GMAIL_REFRESH_TOKEN` | Refresh token granted by the sender mailbox with the `https://www.googleapis.com/auth/gmail.send` scope |
| `GMAIL_FROM_EMAIL` | The Gmail mailbox that granted the token, for example `ginata.app@gmail.com` if that mailbox authorized it |
| `SMTP_FROM_NAME` | Optional sender display name, such as `Ginata Property Management` |
| `REQUIRE_EMAIL_VERIFICATION` | `true` to require a code for new email/password accounts. Prove delivery before enabling a new requirement. |

Keep existing credentials if their variable names match and the token is still valid. Paste raw values in Render, without surrounding quotes. Keep secrets in Render Environment.

## What the Render maintainer deploys

Apply this backend-only pull request's `backend/` changes to the exact branch in `xjijou/Ginata` configured under the Render service's Git settings. Deploy that new revision from Render and check the active commit. This branch includes the shared delivery code and the Gmail implementation. It has no dependency on the staff draft pull request, database migrations, or a web release. Ginata already installs the HTTP client used here.

Enable the **Gmail API** in the Google Cloud project that owns the OAuth client. The Gmail account used to grant consent should match `GMAIL_FROM_EMAIL`. If the old token came from Google sign-in or Google Forms integration with different scopes, authorize the sender with the Gmail send scope and offline access. A Google OAuth consent screen with an external audience in **Testing** normally expires refresh tokens for Gmail scopes after seven days. Check the publishing status and obtain a fresh token if needed.

## Acceptance checks

1. Request a password reset for an authorized test account. Check the Gmail inbox and verify the code works. Test signup verification and resend with a second test address.
2. Check the sender's Gmail **Sent** folder and Render logs. If the API returns HTTP 503 for missing settings, confirm the active revision and the exact variable names. If the log says `invalid_grant`, replace the expired or revoked refresh token. If it says `invalid_client`, check that the ID and secret belong to the client that issued the refresh token. A send response of HTTP 403 can point to the Gmail API being disabled or the grant missing the Gmail send scope.

[Google OAuth refresh and expiration](https://developers.google.com/identity/protocols/oauth2) · [Gmail send API](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.messages/send) · [Render Free restrictions](https://render.com/docs/free#free-web-services)
