# Product and modules

What GHbot does, who uses it, how it splits into modules, and what each module must do.

This map includes planned features. Each issue's “Done when” defines what ships in that change.

## Where the requirements came from

- [Onboarding and targets](https://github.com/osamaps518/GHBot/issues/8) has the agreed inputs, formulas and worked examples. [The module discussion](https://github.com/osamaps518/GHBot/issues/17#issuecomment-6394281523) links Ahmad's answers about the coach, research, food and exercises.
- [Diary meals](https://github.com/osamaps518/GHBot/issues/48#issuecomment-7054646440) and [custom targets](https://github.com/osamaps518/GHBot/issues/48#issuecomment-7064103446) cover meal grouping, edits and what happens when a profile changes. Ahmad's [later target rules](https://github.com/osamaps518/GHBot/issues/21#issuecomment-7253339439) go beyond what [the first release of custom targets](https://github.com/osamaps518/GHBot/pull/97) implemented.
- [The food lists](https://github.com/osamaps518/GHBot/issues/49#issuecomment-7258328290) explain the units, local names and recipe assumptions. The [catalog sources](../backend/seed/README.md) document what we imported.

## Users

GHbot is for adults who train, mainly aged 18 to 50. Nobody under 18 is eligible. Adult onboarding currently accepts [ages 18–100](design/profiles-and-targets.md#profiles). Teen mode is separate (#22).

| User | Who they are |
|---|---|
| **Trainee** | Uses the app for their own training and nutrition. |
| **Health professional** | A trainee's doctor or dietitian. Can set that trainee's targets. |
| **Trainer** | A human trainer at a gym. Sees the logs of trainees who allowed it. |
| **Gym owner** | Runs a partner gym. Sees the sign-ups and earnings from its code. |
| **Expert advisor** | A dietitian or exercise scientist. Approves the research library and the regional dishes in the app. |
| **Admin** | Manages foods, exercises, partner gyms and the research library. |

## Outside systems


| System | Used for |
|---|---|
| **Authentication provider** | Sign-up, sign-in and passwords ([provider deferred](adr/ADR-0005-identity.md)). |
| **Model provider** | The coach’s answers, research search and meal recognition. Model selection remains deferred. |
| **File storage** | Meal photos. |
| **Food data sources** | USDA FoodData Central and Open Food Facts, also for barcodes. See [food data licenses](food-data-licenses.md). |
| **Research sources** | PubMed and PubMed Central, for the research library. |
| **App store billing** | Google Play subscriptions. |
| **Payout provider** | Paying gyms their commission. May be limited by where we are. |
| **Push notification service** | Messages from the server, such as the weekly report being ready. Meal reminders are set on the phone. |
| **Email sender** | Account emails. May come with the authentication provider. |
| **Analytics tool** | Possibly, for the Analytics module. We may not need one. |
| **Hosting and database provider** | Where the backend runs. Hosting selection remains deferred. |

## Modules

| Module | What it is | Needs |
|---|---|---|
| **Accounts** | Who you are and getting in. | The authentication provider |
| **Profiles** | What a trainee tells us about themselves, and their preferences. | Accounts |
| **Targets** | Daily calories and macros. | Profiles |
| **Food database** | The foods a trainee can log. | The food data sources |
| **Food log** | What a trainee ate. | Food database, Targets, the model provider, file storage |
| **Exercise library** | The exercises a trainee can log. | Nothing |
| **Workout log** | What a trainee trained. | Exercise library |
| **Progress** | How it's going over time. | Food log, Workout log, Targets |
| **Coach** | The AI chat. | Research library, Profiles, Targets, the logs, the model provider |
| **Research library** | The sources the coach may answer from. | The research sources |
| **Supervision** | Other people linked to a trainee's account. | Accounts, Targets, the logs |
| **Gyms and referrals** | Partner gyms and their codes (#29). | Accounts, Subscriptions, the payout provider |
| **Subscriptions** | Free and premium. | Accounts, app store billing |
| **Notifications** | What the app tells a trainee without being asked. | Food log, the push notification service |
| **Analytics** | Numbers about the whole app, for admins. | Every other module, possibly an analytics tool |

## Requirements

### Accounts

- A person can sign up.
- A person can sign in.
- A person can sign out.
- A person can reset a forgotten password.
- A person can delete their account and their data. 
- A person under 18 can't sign up.
- A person sees the terms, the privacy policy and a "not medical advice" notice before using the app.
- Health professionals, trainers, gym owners and expert advisors each have their own kind of account.

### Profiles

- A trainee can enter their birth month and year, sex, height, weight, activity level and goal.
- A trainee can change this information at any time.
- A trainee can enter their training experience (#27).
- A trainee can enter the equipment they have (#27).
- The app uses the first supported language in the phone's preferences, falling back to English.
- A trainee can change the language in the app's settings: Arabic or English (#28).
- Hebrew comes later (#25).
- A trainee can choose metric or imperial units (#26).

### Targets

- A trainee sees their daily calorie target.
- A trainee sees their daily protein, carbs and fat in grams.
- A trainee can see how the targets were calculated.
- The app never recommends a target below the safe minimum and tells the trainee when it applied the minimum. Supervised targets are covered under [Supervision](#supervision).
- A trainee over 78 sees a warning before their targets.
- A trainee can set their own targets (#21).
- A trainee can go back to the recommended targets (#21).
- A trainee can see the history of their target changes. Manual edits and resets are recorded (#21). Changes from profile updates and new calculations are planned (#69).
- The app suggests a new target when the trainee's weight trend doesn't match their goal, and the trainee accepts or declines (#24).
- A trainee sees when their targets were set by their health professional (#23).

### Food database

- A trainee can search for a food in Arabic or English.
- A trainee can find regional dishes, such as maqluba and musakhan.
- A trainee can pick a food's amount in everyday units (a piece, a cup) or in grams.
- A trainee can add their own food with at least one Arabic or English name. [Own-food checks](design/foods.md#own-foods) work offline.
- A trainee can edit or delete their own food from search or the amount screen. Past entries keep the values they were logged with.
- A trainee can find a packaged food by scanning its barcode.
- An admin can add a food.
- An admin can fix a food's values.
- An expert advisor approves the regional dishes.

### Food log

- A trainee can log a food they ate.
- A trainee logs each food under a meal: Breakfast, Lunch, Dinner, or an extra meal they named.
- The app suggests adding an extra meal the trainee uses often: 3 days in a row, or after 3 training sessions in a row on training days (#77).
- A trainee can change a logged entry.
- A trainee can delete a logged entry.
- A trainee can see the day's totals next to their targets.
- A trainee can see past days.
- A trainee can move an entry to another day.
- A trainee can log foods already on the phone without internet. The phone saves entries locally and syncs them when back online. Searching the full catalog needs internet.
- A trainee's day starts at 4 a.m., so a late-night meal counts toward the day before.
- A trainee can change when their day starts.
- The app suggests a later day start to a trainee who often eats late (#36).
- A planned "Corrected" label will flag foods whose values changed. Past totals stay the same, even when the catalog is corrected.
- A trainee can log a meal from a photo.
- A trainee's meal photos are used to improve photo recognition only if the trainee allowed it.

### Exercise library

- A trainee can browse the exercises.
- A trainee can search for an exercise in Arabic or English.
- A trainee can filter exercises by equipment.
- An admin can add an exercise.
- An admin can fix an exercise.

### Workout log

- A trainee can log a workout: its exercises, and the sets, reps, weight and effort (RPE) of each.
- A trainee can change a logged workout.
- A trainee can delete a logged workout.
- A trainee can see their past workouts.
- A trainee can see their personal records.
- A trainee can see their estimated one-rep max for an exercise.
- A trainee can log without internet, and the workouts are saved once back online.

### Progress

- A trainee can log their weight.
- A trainee can see their weight trend.
- A trainee can see their strength trend.
- A trainee can see how often they logged and met their targets.
- A trainee earns streaks and badges, and never loses one they earned.
- A trainee gets a weekly report.

### Coach

- A trainee can ask the coach a question about training or nutrition.
- Every answer shows the sources it came from.
- The coach says so when the research doesn't cover a question.
- The coach declines questions outside training and nutrition.
- The coach answers a medical red flag (injury pain, diabetes, pregnancy, medication) with a safe reply and a referral to a professional.
- The coach answers signs of an eating disorder with support and a referral, not numbers.
- The coach's answers take the trainee's profile, targets, logs, experience and equipment into account.
- The coach explains the app's numbers but never calculates its own.
- The coach never recommends eating below the safe minimum.
- The coach never uses BMI to describe a trainee.
- The coach gives no calorie advice to a trainee whose targets were set by a health professional.
- A trainee can read their past conversations.
- A trainee can get a training program built from the research.
- An admin can run a set of test questions to check the coach's answers and sources.

### Research library

- An admin can add a source with its details (title, year, study type, evidence grade).
- An admin can remove a source.
- The coach uses a source only after an expert advisor approved it.
- The library keeps only abstracts, open-access papers and our own summaries.

### Supervision

- A trainee can add their health professional.
- A trainee can remove their health professional.
- The app suggests adding a health professional to a trainee with a BMI of 30 or more, or over 78.
- A health professional can set the targets of a trainee linked to them.
- A target below the safe minimum is only possible when set under a health professional, and never below 800 kcal.
- A trainee can allow a trainer to see their logs.
- A trainee can take that permission back.
- A trainer can see the logs of trainees who allowed it.
- Nobody sees a trainee's data without the trainee's permission.

### Gyms and referrals

- An admin can add a partner gym.
- Each partner gym gets its own code and a QR poster.
- A trainee can enter a gym's code when signing up.
- A trainee who signed up with a code gets a free trial 2 weeks longer than the normal one.
- A gym owner can see how many trainees signed up with the gym's code.
- A gym owner can see how many of them are subscribed.
- A gym owner can see the gym's earnings.
- A gym earns a share of each referred trainee's payments for 12 months.
- A gym is paid monthly, once its earnings pass a minimum.
- A gym never sees a trainee's health data.
- A trainee gets a free premium month for each friend who joins.

### Subscriptions

- A trainee can use food and workout logging for free.
- A free trainee can send a limited number of coach messages.
- A trainee can start a free trial of premium.
- A trainee can subscribe to premium.
- A trainee can cancel their subscription.
- A premium trainee gets unlimited coach messages, training programs and weekly reports.

### Notifications

- A trainee gets a reminder when a meal hasn't been logged 1 hour after its usual time.
- A trainee is notified when their weekly report is ready.
- A trainee can turn each kind of notification off.

### Analytics

- An admin can see how many trainees there are and how many signed up recently.
- An admin can see how many trainees log a meal and a workout in their first week.
- An admin can see how many trainees are still active after 7, 30 and 90 days.
- An admin can see how many free trainees became premium.
- An admin can see how often the coach cites correctly and declines correctly.
- An admin can see the sign-ups per gym and how many partner gyms are active.
- These numbers never show one trainee's health data.

## Archived

Ideas we keep but don't plan for. They come back only if the app grows enough to need them.

- **Teen mode** (#22): trainees aged 13–17 with a parent's approval. Dropped for now because of the consent and legal work. It would add two users, the teen trainee and the parent.
- **Ramadan mode** (#35): the day starts at dawn during Ramadan. It would add an outside system, a prayer times source.
