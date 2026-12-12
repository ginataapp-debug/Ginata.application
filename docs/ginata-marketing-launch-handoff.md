# Ginata marketing and onboarding update

## What to publish

The marketing-only branch adds a public host and staff guide, a dedicated watch page, a 30-second animated vertical MP4, updated privacy and account deletion pages, and SEO assets. The Pages build now copies all of these files. The guide separates everyday host workflows from the Team operations rollout. The campaign features the existing host workspace, stay calendar, and finances with fictional records. The revised motion ad uses animated sample booking, calendar and finance panels, one Ginata property image, Ginata typography, an original instrumental score, a locally synthesized Kokoro voiceover, and an English caption track. The music ducks under the narration. The logo and web address sequence from the earlier motion cut closes the spot. The video was rendered locally with FFmpeg at 1080 × 1920 and 30 frames per second. [Kokoro voice model](https://huggingface.co/hexgrad/Kokoro-82M). The live app and backend release do not depend on this marketing change.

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
| 0:00–0:04.5 | Property, booking and finance cards assemble under the headline. |
| 0:04.5–0:07.5 | Two property images reveal Ginata’s host workspace story. |
| 0:07.5–0:13.3 | A pointer confirms a sample booking and the confirmation appears. |
| 0:13.3–0:19.2 | Calendar dates animate into place and highlight an upcoming stay. |
| 0:19.2–0:25.15 | An example collection balance counts up as the chart builds. |
| 0:25.15–0:30 | The original animated logo ending and Ginata web address. |

**Suggested caption**

Great stays. Calmer days. Ginata brings your properties, bookings and finances into one workspace for short-stay hosts. Explore the demo at https://ginata-application.pages.dev/.

The Brag Slim skill guided the storyboard and safe framing. Open Higgsfield’s short-format workflow informed the framing and start/end composition. Hosted generation requires a platform key. The SEO Audit and Copywriting skills guided the site changes, and the installed review skills guided browser and package acceptance checks.
