const { describe, it } = require("node:test");
const assert = require("node:assert/strict");
const path = require("node:path");

// Direct execution against the live Firestore & Auth emulators via Firebase Admin SDK
process.env.GCLOUD_PROJECT = "demo-smith-chart";
process.env.FIRESTORE_EMULATOR_HOST = process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST || "127.0.0.1:9099";

const functionsModule = require(path.join(__dirname, "..", "functions", "index.js"));
const admin = require(path.join(__dirname, "..", "functions", "node_modules", "firebase-admin"));
const db = admin.firestore();

describe("Cloud Functions Callable End-to-End Integration (demo-smith-chart)", () => {
  it("runs complete faculty -> invite -> student redeem -> draft -> publish -> revoke flow", async () => {
    const instId = "inst_callable_test";
    const facUid = "fac_callable_1";
    const otherFacUid = "fac_callable_other";
    const stuUid = "stu_callable_1";
    const courseId = `crs_${Date.now()}`;
    const classroomId = `cls_${Date.now()}`;
    const assignmentId = `asg_${Date.now()}`;

    const facReq = { auth: { uid: facUid, token: { role: "faculty", institutionId: instId } } };
    const otherFacReq = { auth: { uid: otherFacUid, token: { role: "faculty", institutionId: instId } } };
    const stuReq = { auth: { uid: stuUid, token: { role: "student" } } };

    // Ensure synthetic student user exists in Auth Emulator so setCustomUserClaims succeeds
    try {
      await admin.auth().createUser({ uid: stuUid, email: "stu_callable@demo.local", password: "Password123!" });
    } catch (_) {}

    // 1. Unauthorized student cannot create course
    await assert.rejects(() =>
      functionsModule.createCourse.run({
        ...stuReq,
        data: { institutionId: instId, courseId, code: "EC301", name: "Bad" },
      })
    );

    // 2. Faculty creates course atomically (course + instructor member + user membership index)
    const courseRes = await functionsModule.createCourse.run({
      ...facReq,
      data: { institutionId: instId, courseId, code: "EC301", name: "Transmission Line Theory" },
    });
    assert.equal(courseRes.ok, true);

    // 3. Faculty creates classroom via callable
    const clsRes = await functionsModule.createClassroom.run({
      ...facReq,
      data: { institutionId: instId, courseId, classroomId, sectionName: "ECE-A" },
    });
    assert.equal(clsRes.ok, true);

    // 4. Unrelated faculty cannot generate invitation for another faculty's course
    await assert.rejects(() =>
      functionsModule.generateInvitation.run({
        ...otherFacReq,
        data: { institutionId: instId, courseId, classroomId },
      })
    );

    // 5. Authorized faculty generates crypto-random invitation
    const invRes = await functionsModule.generateInvitation.run({
      ...facReq,
      data: { institutionId: instId, courseId, classroomId, validDays: 7 },
    });
    assert.equal(invRes.ok, true);
    assert.ok(invRes.code);

    // 6. Student redeems using ONLY { code, studentName } (no internal IDs!)
    const redeemRes = await functionsModule.redeemInvitation.run({
      ...stuReq,
      data: { code: invRes.code, studentName: "Callable Student" },
    });
    assert.equal(redeemRes.ok, true);
    assert.equal(redeemRes.classroom.id, classroomId);
    assert.equal(redeemRes.alreadyEnrolled, false);

    // 7. Repeated redemption is idempotent
    const repeatRes = await functionsModule.redeemInvitation.run({
      ...stuReq,
      data: { code: invRes.code, studentName: "Callable Student" },
    });
    assert.equal(repeatRes.alreadyEnrolled, true);

    // 8. Verify active membership + user membership index exist
    const memSnap = await db.doc(`institutions/${instId}/courses/${courseId}/members/${stuUid}`).get();
    assert.equal(memSnap.exists, true);
    assert.equal(memSnap.data().active, true);
    const idxSnap = await db.doc(`users/${stuUid}/memberships/${courseId}`).get();
    assert.equal(idxSnap.exists, true);
    assert.equal(idxSnap.data().active, true);

    // 9. Seed assignment & submission for grading test (maxMarks = 50)
    await db.doc(`institutions/${instId}/courses/${courseId}/assignments/${assignmentId}`).set({
      id: assignmentId,
      title: "Single Stub",
      maxMarks: 50,
    });
    await db.doc(`institutions/${instId}/courses/${courseId}/assignments/${assignmentId}/submissions/${stuUid}`).set({
      assignmentId,
      classroomId,
      studentUid: stuUid,
      status: "submitted",
    });

    // 10. Out-of-range marks (75 > maxMarks 50) rejected!
    await assert.rejects(() =>
      functionsModule.draftEvaluation.run({
        ...facReq,
        data: { institutionId: instId, courseId, assignmentId, studentUid: stuUid, marksAwarded: 75, privateNotes: "Too high" },
      })
    );

    // 11. Valid private evaluation succeeds
    const evalRes = await functionsModule.draftEvaluation.run({
      ...facReq,
      data: { institutionId: instId, courseId, assignmentId, studentUid: stuUid, marksAwarded: 46, privateNotes: "Draft" },
    });
    assert.equal(evalRes.ok, true);

    // 12. Atomic grade publication + audit log succeeds
    const pubRes = await functionsModule.publishGrade.run({
      ...facReq,
      data: { institutionId: instId, courseId, assignmentId, studentUid: stuUid, marksAwarded: 46, feedback: "Verified match!" },
    });
    assert.equal(pubRes.ok, true);

    const pubSnap = await db.doc(`institutions/${instId}/courses/${courseId}/assignments/${assignmentId}/publishedGrades/${stuUid}`).get();
    assert.equal(pubSnap.data().gradePublished, true);
    assert.equal(pubSnap.data().marksAwarded, 46);

    // 13. Revoke invitation blocks new students
    await functionsModule.revokeInvitation.run({
      ...facReq,
      data: { institutionId: instId, courseId, code: invRes.code },
    });
    await assert.rejects(() =>
      functionsModule.redeemInvitation.run({
        auth: { uid: "stu_late", token: { role: "student" } },
        data: { code: invRes.code, studentName: "Late Student" },
      })
    );
  });
});
