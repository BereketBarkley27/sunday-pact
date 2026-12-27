# App Store listing

This is what App Store Connect has. Version 1.0 (build 4) has been live on the App Store since 2026-12-25. Version 1.1 (build 5), with goal cards and the year to today, was uploaded for TestFlight on 2026-12-27 and has not been submitted for review. Limits are Apple's: name and subtitle 30 characters, promotional text 170, keywords 100, description 4,000.

**Name:** New Year, New Me

**Subtitle:** Resolutions with friends

**Category:** Lifestyle. Second choice: Social Networking.

**Promotional text:** Start the year with your friends. Promise something small each week, then find out on Sunday how everyone really did.

**Keywords:** resolution,goals,habit,accountability,friends,new year,weekly,check in,buddy,streak,promise,tracker

## Description

Keep your New Year’s resolutions with the people who know you best.

Bring one to three resolutions and make each one small enough for a busy week. On Sunday, post how it went. Only then do you see how your friends did.

Every promise you keep grows a leaf on your group’s tree. Grow enough together and it blooms.

WHY IT WORKS
• One honest check in a week, not a daily chore
• Results stay hidden until you post, so nobody waits to see who goes first
• A new buddy each Sunday who notices if you go quiet
• No leaderboard. You win or miss as a group

WHEN LIFE HAPPENS
• Miss a week and nothing breaks
• Miss a few and you can shrink the promise, pause it or start fresh
• Take a break and come back to everything where you left it

YOUR YEAR
• Every Sunday of your year on one page, seen only by you
• Mark the days you did something and watch a small plant grow. Those marks stay on your phone
• A short look back each month
• Badges, dares and a little cheering on between Sundays
• Widgets for your tree and the days until Sunday
• Light and dark looks

It’s free, has no ads and does not track you. Groups are shared through iCloud, so everyone needs to be signed in to iCloud on their iPhone. It uses none of your iCloud storage.

## Screenshots, in order

Run `ios/screenshots.sh`. It saves them in `shots/` (not on GitHub).

1. `6-bloom` The tree in bloom
2. `3-sunday` Your one next step
3. `4-midweek` Marking the days you did something
4. `9-friends` Your friends and your buddy
5. `12-you` Your year
6. `27-dark-tree` Dark mode

## Header and search pictures

Both show the icon's sprout, sun and hill. They appear on iOS 27 and later.

- **Header:** 3840 x 1646, no words.
- **Search results:** 3840 x 2560, "Small promises, kept together". It takes the place of the screenshots in search.

## Price, age rating and privacy answers

- **Price:** free. Every country except mainland China, which asks for extra paperwork. iPhone only, not Mac or Vision Pro.
- **Age rating:** 13+. Apple's questions work out to 4+; it is raised because the privacy page says the app is not for children under 13. Yes to user-generated content and to messaging; no or none to everything else. Social media is no, since groups are private, by invitation and at most ten people.
- **Privacy:** the only data we can read is in a report. Name, emails or text messages (notes between friends), other user content and user ID. All linked to the person, all for app functionality, none for tracking. `PrivacyInfo.xcprivacy` says the same.

## Still to do

- The app tried on two real phones with a TestFlight build (the CloudKit schema is in Production since 2026-12-23), and the `owner` role given to your account there
