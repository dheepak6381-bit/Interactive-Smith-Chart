/**
 * Emulator-only seed script creating 3 synthetic demo accounts for
 * SMITH CHART.IO 3.0 (`demo-smith-chart`). NEVER run against production.
 */
process.env.GCLOUD_PROJECT = "demo-smith-chart";
process.env.FIREBASE_AUTH_EMULATOR_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST || "127.0.0.1:9099";
process.env.FIRESTORE_EMULATOR_HOST = process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080";

const admin = require("../functions/node_modules/firebase-admin");
admin.initializeApp({ projectId: "demo-smith-chart" });

async function upsertUser({ uid, email, password, displayName, role, institutionId }) {
  try {
    await admin.auth().createUser({ uid, email, password, displayName });
  } catch (e) {
    if (e.code !== "auth/uid-already-exists" && e.code !== "auth/email-already-exists") throw e;
  }
  await admin.auth().setCustomUserClaims(uid, { role, institutionId });
  await admin.firestore().doc(`users/${uid}`).set(
    { name: displayName, email, role, institutionId, seededAt: admin.firestore.FieldValue.serverTimestamp() },
    { merge: true }
  );
  console.log(`Seeded ${role}: ${email} (${uid})`);
}

async function main() {
  const inst = "demo_college_a";
  await admin.firestore().doc(`institutions/${inst}`).set({ name: "Demo RF College A" }, { merge: true });
  await upsertUser({
    uid: "demo_faculty_1",
    email: "faculty@demo.local",
    password: "DemoPassword123!",
    displayName: "Dr. Demo Faculty",
    role: "faculty",
    institutionId: inst,
  });
  await upsertUser({
    uid: "demo_student_1",
    email: "student@demo.local",
    password: "DemoPassword123!",
    displayName: "Demo Student",
    role: "student",
    institutionId: inst,
  });
  await upsertUser({
    uid: "demo_outsider_1",
    email: "outsider@demo.local",
    password: "DemoPassword123!",
    displayName: "Demo Outsider",
    role: "student",
    institutionId: "demo_college_b",
  });
  console.log("All 3 synthetic emulator accounts seeded cleanly.");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
