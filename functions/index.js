const {onSchedule} = require("firebase-functions/v2/scheduler");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");

initializeApp();

// All users get the reminder at this time in this timezone.
const TIME_ZONE = "America/Los_Angeles";
const SCHEDULE = "0 19 * * *"; // every day at 7:00 PM

exports.sendDailyReminders = onSchedule(
    {schedule: SCHEDULE, timeZone: TIME_ZONE},
    async () => {
      const db = getFirestore();

      // Today's date as YYYY-MM-DD in the schedule's timezone.
      // This matches the challengeDate your app saves with each result.
      const today = new Intl.DateTimeFormat("en-CA", {
        timeZone: TIME_ZONE,
      }).format(new Date());

      const users = await db.collection("users").get();

      // Find users with a token who have NOT finished today's challenge.
      const recipients = [];
      await Promise.all(users.docs.map(async (doc) => {
        const token = doc.get("fcmToken");
        if (!token) return;

        const done = await doc.ref
            .collection("results")
            .where("challengeDate", "==", today)
            .limit(1)
            .get();

        if (done.empty) {
          recipients.push({ref: doc.ref, token});
        }
      }));

      console.log(`Today ${today}: sending to ${recipients.length} of ` +
        `${users.size} users`);

      // sendEach accepts up to 500 messages at a time.
      for (let i = 0; i < recipients.length; i += 500) {
        const chunk = recipients.slice(i, i + 500);

        const response = await getMessaging().sendEach(
            chunk.map((r) => ({
              token: r.token,
              notification: {
                title: "Your Daily Challenge is ready",
                body: "Take a minute to complete today's challenge!",
              },
            })),
        );

        // Remove tokens that are no longer valid (app uninstalled, etc.).
        await Promise.all(response.responses.map(async (res, idx) => {
          if (!res.success && res.error &&
              res.error.code === "messaging/registration-token-not-registered") {
            await chunk[idx].ref.update({fcmToken: FieldValue.delete()});
          }
        }));
      }
    },
);