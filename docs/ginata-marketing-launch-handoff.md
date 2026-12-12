# Ginata marketing and onboarding update

## What to publish

The marketing-only branch adds a public host and staff guide, a dedicated watch page, a 20.4-second vertical MP4, updated privacy and account deletion pages, and SEO assets. The Pages build now copies all of these files. The guide separates everyday host workflows from the Team operations rollout. The campaign features the existing host workspace, stay calendar, and finances with fictional records. The video uses the site’s existing property imagery and interface, Ginata typography, and an original instrumental score. It was rendered locally with FFmpeg. The live app and backend release do not depend on this marketing change.

## SEO findings and changes

The live `robots.txt` and `sitemap.xml` URLs previously returned the homepage HTML. The published assets now have the appropriate formats and list six public pages. Each public page has a production canonical URL. The homepage has web site and app metadata, an original social card, and natural copy for short-stay property management in Kenya. App pages carry `noindex`; keep guide, video, legal, and marketing pages crawlable. The video uses `preload="none"` and plays only when requested.

After the Pages build is released, verify response status and type for the crawler files, verify the live revision marker, and submit the sitemap in the property owner’s Search Console. Check search coverage and Core Web Vitals there. Organic rankings and field performance need post-release data.

## Privacy findings and changes

The policy now describes Gmail transaction emails, the browser appearance preference, and staff assignment processing where enabled. Account deletion distinguishes shared workspace records from deleting the last account. Unverified deletion and backup deadlines were removed from the draft policy. The owner should confirm the actual backup and asset-retention schedule and review both public legal pages before publication.

Two backend follow-ups came from the public copy review:

- An organisation owner can currently remove their account while other members remain. Review ownership transfer or block that operation until a successor is assigned. Use a staging owner and staff account to verify access and workspace continuity.
- Database deletion does not itself demonstrate deletion of every external media object. Document the storage cleanup policy and verify it in staging with a test object and a controlled backup process.

Release staff, Admin Console and Gmail changes through their separate handoffs. This marketing branch adds no database migration or Render changes.

## Ad storyboard and sharing copy

| Time | Beat |
|---|---|
| 0:00–0:02.4 | Great stays. Calmer days. |
| 0:02.4–0:06 | Give hosting a home. |
| 0:06–0:09.6 | See arrivals and departures in the host workspace. |
| 0:09.6–0:13.2 | See upcoming stays in the sample calendar. |
| 0:13.2–0:16.8 | Review collections, balances and expenses. |
| 0:16.8–0:20.4 | Explore Ginata on the web. |

**Suggested caption**

Great stays. Calmer days. Ginata brings your properties, bookings and finances into one workspace for short-stay hosts. Explore the demo at https://ginata-application.pages.dev/.

The Brag Slim skill guided the storyboard and safe framing. Open Higgsfield’s short-format workflow informed the framing and start/end composition. Hosted generation requires a platform key. The SEO Audit and Copywriting skills guided the site changes, and the installed review skills guided browser and package acceptance checks.
