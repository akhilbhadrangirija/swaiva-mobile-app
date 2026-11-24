// Pairing and family alerts demo: two Cloud Functions.
// 1. sendFamilyPush: a new alerts/{id} -> a push with no health detail to
//    every token of the recipient.
// 2. clearAlertsAfterUnpair: pairs/{id} deleted -> delete its alerts.
const { onDocumentCreated, onDocumentDeleted } =
  require("firebase-functions/v2/firestore");
const { setGlobalOptions } = require("firebase-functions/v2");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

initializeApp();
setGlobalOptions({ region: "asia-south1", maxInstances: 5 });

const BODY = "You have a new family update.";

exports.sendFamilyPush = onDocumentCreated("alerts/{alertId}", async (event) => {
  const alert = event.data && event.data.data();
  if (!alert || typeof alert.to !== "string") return;
  const db = getFirestore();
  const deviceRef = db.collection("devices").doc(alert.to);
  const device = await deviceRef.get();
  const tokens = (device.exists && device.get("tokens")) || [];
  if (tokens.length === 0) return;

  // No test names, values or names in the push itself.
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification: { title: "Swaiva", body: BODY },
    android: {
      priority: "high",
      notification: { channelId: "family_alerts" },
    },
  });

  const dead = [];
  res.responses.forEach((r, i) => {
    const code = r.error && r.error.code;
    if (code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token") {
      dead.push(tokens[i]);
    }
  });
  if (dead.length > 0) {
    await deviceRef.update({ tokens: FieldValue.arrayRemove(...dead) });
  }
});

exports.clearAlertsAfterUnpair = onDocumentDeleted("pairs/{pairId}", async (event) => {
  const db = getFirestore();
  const snap = await db.collection("alerts")
    .where("pairId", "==", event.params.pairId).get();
  if (snap.empty) return;
  const batch = db.batch();
  snap.docs.forEach((d) => batch.delete(d.ref));
  await batch.commit();
});
