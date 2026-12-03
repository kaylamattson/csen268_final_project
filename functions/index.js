const {onSchedule} = require("firebase-functions/v2/scheduler");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");

initializeApp();

const WINDOW_MINUTES = 15;

// Runs every 15 minutes. Each user has their own reminder time, stored as
// local hour/minute plus their UTC offset, so we convert "now" to each
// user's local time and check whether their reminder falls in this window.
exports.sendDailyReminders = onSchedule(
    {schedule: "*/15 * * * *", timeZone: "America/Los_Angeles"},
    async () => {
      const db = getFirestore();
      const now = Date.now();
      const users = await db.collection("users").get();

      const recipients = [];
      await Promise.all(users.docs.map(async (doc) => {
        const token = doc.get("fcmToken");
        if (!token) return;
        if (doc.get("reminderEnabled") === false) return;

        const offset = doc.get("utcOffsetMinutes") ?? -480;
        const hour = doc.get("reminderHour") ?? 19;
        const minute = doc.get("reminderMinute") ?? 0;

        // The user's current local time.
        const local = new Date(now + offset * 60000);
        const localMinutes = local.getUTCHours() * 60 + local.getUTCMinutes();
        const windowStart =
          Math.floor(localMinutes / WINDOW_MINUTES) * WINDOW_MINUTES;
        const preferred = hour * 60 + minute;

        if (preferred < windowStart ||
            preferred >= windowStart + WINDOW_MINUTES) return;

        // The user's local date, matching the challengeDate the app saves.
        const today = local.toISOString().slice(0, 10);

        const done = await doc.ref
            .collection("results")
            .where("challengeDate", "==", today)
            .limit(1)
            .get();

        if (done.empty) {
          recipients.push({ref: doc.ref, token});
        }
      }));

      console.log(`Sending to ${recipients.length} of ${users.size} users`);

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

        await Promise.all(response.responses.map(async (res, idx) => {
          if (!res.success && res.error &&
              res.error.code === "messaging/registration-token-not-registered") {
            await chunk[idx].ref.update({fcmToken: FieldValue.delete()});
          }
        }));
      }
    },
);