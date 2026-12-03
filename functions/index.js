
const { onCall, HttpsError } = require("firebase-functions/v2/https");

exports.calculateChallengeAccuracy = onCall({
    maxInstances: 1,
    minInstances: 0,
    timeoutSeconds: 10,
    memory: "256MiB",
}, (request) => {
    // Require an authenticated user.
    if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "You must be signed in."
        );
    }

    const {
        directionError,
        tiltError,
        targetLight,
        actualLight,
    } = request.data;

    // Validate sensor measurements.
    const values = [
        directionError,
        tiltError,
        targetLight,
        actualLight,
    ];

    if (!values.every((value) =>
        Number.isFinite(value) && value >= 0
    )) {
        throw new HttpsError(
            "invalid-argument",
            "Invalid sensor measurements."
        );
    }

    const clamp = (value) =>
        Math.min(100, Math.max(0, value));

    // Direction and tilt accuracy.
    const angleAccuracy = (error) =>
        clamp(100 * (1 - error / 45));

    const directionAccuracy = angleAccuracy(directionError);
    const tiltAccuracy = angleAccuracy(tiltError);

    // Light accuracy.
    const target = targetLight + 50;
    const actual = actualLight + 50;

    const lightAccuracy = clamp(
        100 * Math.min(target / actual, actual / target)
    );

    // Overall accuracy.
    const overallAccuracy =
        (directionAccuracy + tiltAccuracy + lightAccuracy) / 3;

    return {
        directionAccuracy,
        tiltAccuracy,
        lightAccuracy,
        accuracy: overallAccuracy,
        scoringVersion: 1,
    };
});
