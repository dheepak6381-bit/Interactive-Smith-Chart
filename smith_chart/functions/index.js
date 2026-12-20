/**
 * SMITH CHART.IO 3.0 — Complete Cloud Functions (Node 22, modular firebase-admin v12+)
 * STATUS: DRAFT / EMULATOR ONLY — NOT DEPLOYED TO PRODUCTION.
 */

const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { initializeApp, getApps } = require("firebase-admin/app");
const { getFirestore, FieldValue, Timestamp } = require("firebase-admin/firestore");
const { getAuth } = require("firebase-admin/auth");
const crypto = require("node:crypto");

if (!getApps().length) {
  initializeApp();
}
const db = getFirestore();
const authAdmin = getAuth();

function assertAuth(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Authentication required.");
  }
  return request.auth;
}

async function assertActiveInstructor(institutionId, courseId, uid, token) {
  if (!token || token.role !== "faculty" || token.institutionId !== institutionId) {
    throw new HttpsError("permission-denied", "Authorized faculty membership in this institution is required.");
  }
  const snap = await db
    .collection("institutions")
    .doc(institutionId)
    .collection("courses")
    .doc(courseId)
    .collection("members")
    .doc(uid)
    .get();
  if (!snap.exists || snap.data().courseRole !== "instructor" || snap.data().active !== true) {
    throw new HttpsError("permission-denied", "Active instructor membership in this course is required.");
  }
}

function handleUnexpected(name, err) {
  if (err instanceof HttpsError) throw err;
  console.error(`${name} runtime error:`, {
    code: err && err.code,
    message: err && err.message,
    name: err && err.name,
  });
  const isEmulator = Boolean(process.env.FUNCTIONS_EMULATOR || process.env.FIRESTORE_EMULATOR_HOST);
  throw new HttpsError(
    "internal",
    isEmulator ? `${name} failed: ${(err && err.message) || err}` : "Internal server error."
  );
}

exports.provisionRole = onCall(async (request) => {
  const auth = assertAuth(request);
  const { targetUid, role, institutionId } = request.data || {};
  if (!targetUid || !["student", "faculty", "admin"].includes(role) || !institutionId) {
    throw new HttpsError("invalid-argument", "targetUid, valid role, and institutionId are required.");
  }
  const isPlatformAdmin = auth.token.role === "platformAdmin";
  const isSameInstAdmin = auth.token.role === "admin" && auth.token.institutionId === institutionId;
  if (!isPlatformAdmin && !isSameInstAdmin) {
    throw new HttpsError("permission-denied", "Cannot provision roles outside your institution.");
  }
  try {
    await authAdmin.setCustomUserClaims(targetUid, { role, institutionId });
    await db.collection("users").doc(targetUid).set(
      { role, institutionId, updatedAt: FieldValue.serverTimestamp() },
      { merge: true }
    );
    return { ok: true, targetUid, role, institutionId };
  } catch (err) {
    handleUnexpected("provisionRole", err);
  }
});

exports.createCourse = onCall(async (request) => {
  const auth = assertAuth(request);
  const { institutionId, courseId, code, name, department, semester, academicYear } = request.data || {};
  if (!institutionId || !courseId || !code || !name) {
    throw new HttpsError("invalid-argument", "institutionId, courseId, code, and name are required.");
  }
  if (auth.token.role !== "faculty" || auth.token.institutionId !== institutionId) {
    throw new HttpsError("permission-denied", "Only faculty in this institution may create courses.");
  }

  const courseRef = db.collection("institutions").doc(institutionId).collection("courses").doc(courseId);
  const memberRef = courseRef.collection("members").doc(auth.uid);
  const indexRef = db.collection("users").doc(auth.uid).collection("memberships").doc(courseId);

  try {
    await db.runTransaction(async (tx) => {
      const existing = await tx.get(courseRef);
      if (existing.exists) {
        throw new HttpsError("already-exists", "Course ID already exists.");
      }
      tx.set(courseRef, {
        id: courseId,
        institutionId,
        code: String(code).trim(),
        name: String(name).trim(),
        department: String(department || "").trim(),
        semester: String(semester || "").trim(),
        academicYear: String(academicYear || "").trim(),
        facultyUid: auth.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
      tx.set(memberRef, {
        uid: auth.uid,
        courseRole: "instructor",
        active: true,
        joinedAt: FieldValue.serverTimestamp(),
      });
      tx.set(indexRef, {
        institutionId,
        courseId,
        courseRole: "instructor",
        active: true,
        joinedAt: FieldValue.serverTimestamp(),
      });
    });
    return { ok: true, courseId, institutionId };
  } catch (err) {
    handleUnexpected("createCourse", err);
  }
});

exports.createClassroom = onCall(async (request) => {
  const auth = assertAuth(request);
  const { institutionId, courseId, classroomId, sectionName } = request.data || {};
  if (!institutionId || !courseId || !classroomId || !sectionName) {
    throw new HttpsError("invalid-argument", "institutionId, courseId, classroomId, and sectionName are required.");
  }
  await assertActiveInstructor(institutionId, courseId, auth.uid, auth.token);

  try {
    const clsRef = db
      .collection("institutions").doc(institutionId)
      .collection("courses").doc(courseId)
      .collection("classrooms").doc(classroomId);

    await db.runTransaction(async (tx) => {
      const existing = await tx.get(clsRef);
      if (existing.exists) {
        throw new HttpsError("already-exists", "Classroom section already exists.");
      }
      tx.set(clsRef, {
        id: classroomId,
        courseId,
        institutionId,
        sectionName: String(sectionName).trim(),
        facultyUid: auth.uid,
        archived: false,
        enrolledStudentUids: [],
        enrolledStudentNames: [],
        createdAt: FieldValue.serverTimestamp(),
      });
    });
    return { ok: true, classroomId, courseId, institutionId };
  } catch (err) {
    handleUnexpected("createClassroom", err);
  }
});

exports.generateInvitation = onCall(async (request) => {
  const auth = assertAuth(request);
  const { institutionId, courseId, classroomId, validDays = 7 } = request.data || {};
  if (!institutionId || !courseId || !classroomId) {
    throw new HttpsError("invalid-argument", "institutionId, courseId, and classroomId are required.");
  }
  await assertActiveInstructor(institutionId, courseId, auth.uid, auth.token);

  try {
    const code = crypto.randomBytes(4).toString("hex").toUpperCase();
    const expiresAt = new Date(Date.now() + Math.max(1, Math.min(30, Number(validDays))) * 86400 * 1000);
    const payload = {
      code,
      institutionId,
      courseId,
      classroomId,
      revoked: false,
      expiresAt: Timestamp.fromDate(expiresAt),
      createdByUid: auth.uid,
      createdAt: FieldValue.serverTimestamp(),
    };

    await db.runTransaction(async (tx) => {
      tx.set(
        db.collection("institutions").doc(institutionId)
          .collection("courses").doc(courseId)
          .collection("invitations").doc(code),
        payload
      );
      tx.set(db.collection("invitationIndex").doc(code), payload);
    });

    return { ok: true, code, expiresAt: expiresAt.toISOString(), classroomId, courseId, institutionId };
  } catch (err) {
    handleUnexpected("generateInvitation", err);
  }
});

exports.revokeInvitation = onCall(async (request) => {
  const auth = assertAuth(request);
  const { institutionId, courseId, code } = request.data || {};
  if (!institutionId || !courseId || !code) {
    throw new HttpsError("invalid-argument", "institutionId, courseId, and code are required.");
  }
  await assertActiveInstructor(institutionId, courseId, auth.uid, auth.token);
  try {
    const normalized = String(code).trim().toUpperCase();
    await db.runTransaction(async (tx) => {
      tx.update(
        db.collection("institutions").doc(institutionId)
          .collection("courses").doc(courseId)
          .collection("invitations").doc(normalized),
        { revoked: true }
      );
      tx.set(db.collection("invitationIndex").doc(normalized), { revoked: true }, { merge: true });
    });
    return { ok: true, code: normalized };
  } catch (err) {
    handleUnexpected("revokeInvitation", err);
  }
});

exports.redeemInvitation = onCall(async (request) => {
  const auth = assertAuth(request);
  if (auth.token.firebase && auth.token.firebase.sign_in_provider === "anonymous") {
    throw new HttpsError("permission-denied", "Anonymous users cannot enroll in institutional classrooms.");
  }
  const { code, studentName } = request.data || {};
  if (!code) {
    throw new HttpsError("invalid-argument", "Invitation code is required.");
  }
  const normalized = String(code).trim().toUpperCase();
  const idxRef = db.collection("invitationIndex").doc(normalized);

  try {
    const result = await db.runTransaction(async (tx) => {
      const idxSnap = await tx.get(idxRef);
      if (!idxSnap.exists) {
        throw new HttpsError("not-found", "Invalid invitation code.");
      }
      const inv = idxSnap.data();
      if (inv.revoked === true || (inv.expiresAt && inv.expiresAt.toDate() < new Date())) {
        throw new HttpsError("failed-precondition", "Invitation code is expired or revoked.");
      }
      if (auth.token.institutionId && auth.token.institutionId !== inv.institutionId) {
        throw new HttpsError("permission-denied", "Invitation belongs to a different institution.");
      }

      const courseRef = db.collection("institutions").doc(inv.institutionId).collection("courses").doc(inv.courseId);
      const clsRef = courseRef.collection("classrooms").doc(inv.classroomId);
      const memberRef = courseRef.collection("members").doc(auth.uid);
      const userIdxRef = db.collection("users").doc(auth.uid).collection("memberships").doc(inv.courseId);

      const clsSnap = await tx.get(clsRef);
      if (!clsSnap.exists || clsSnap.data().archived === true) {
        throw new HttpsError("failed-precondition", "Classroom does not exist or is archived.");
      }
      const memSnap = await tx.get(memberRef);
      if (!memSnap.exists) {
        tx.set(memberRef, {
          uid: auth.uid,
          courseRole: "student",
          active: true,
          joinedAt: FieldValue.serverTimestamp(),
        });
      }
      tx.set(userIdxRef, {
        institutionId: inv.institutionId,
        courseId: inv.courseId,
        classroomId: inv.classroomId,
        classroomIds: FieldValue.arrayUnion(inv.classroomId),
        courseRole: memSnap.exists ? memSnap.data().courseRole : "student",
        active: true,
        joinedAt: FieldValue.serverTimestamp(),
      }, { merge: true });

      const clsData = clsSnap.data();
      const uids = Array.isArray(clsData.enrolledStudentUids) ? [...clsData.enrolledStudentUids] : [];
      const names = Array.isArray(clsData.enrolledStudentNames) ? [...clsData.enrolledStudentNames] : [];
      if (!uids.includes(auth.uid)) {
        uids.push(auth.uid);
        names.push(String(studentName || "Student"));
        tx.update(clsRef, { enrolledStudentUids: uids, enrolledStudentNames: names });
      }

      return {
        institutionId: inv.institutionId,
        courseId: inv.courseId,
        alreadyEnrolled: memSnap.exists,
        classroom: {
          ...clsData,
          enrolledStudentUids: uids,
          enrolledStudentNames: names,
          createdAt: clsData.createdAt && clsData.createdAt.toDate
            ? clsData.createdAt.toDate().toISOString()
            : new Date().toISOString(),
        },
      };
    });

    if (!auth.token.institutionId) {
      const existingRole = auth.token.role || "student";
      await authAdmin.setCustomUserClaims(auth.uid, {
        role: existingRole,
        institutionId: result.institutionId,
      });
      await db.collection("users").doc(auth.uid).set(
        {
          institutionId: result.institutionId,
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
    }

    return { ok: true, ...result };
  } catch (err) {
    handleUnexpected("redeemInvitation", err);
  }
});

exports.createAssignment = onCall(async (request) => {
  const auth = assertAuth(request);
  const {
    institutionId,
    courseId,
    classroomId,
    assignmentId,
    experimentNumber,
    title,
    aim,
    z0Ohm,
    loadR,
    loadX,
    frequencyHz,
    requiredTopology = "Any valid matching network",
    instructions = "",
    maxMarks = 100,
    residualGammaTolerance = 0.05,
    deadline,
    rubric = "Circuit validity (50%), Observations (30%), Conclusion (20%)",
  } = request.data || {};
  if (!institutionId || !courseId || !classroomId || !assignmentId || !title || !deadline) {
    throw new HttpsError("invalid-argument", "Assignment metadata and deadline are required.");
  }
  const numMarks = Number(maxMarks);
  if (!Number.isFinite(numMarks) || numMarks <= 0 || numMarks > 1000) {
    throw new HttpsError("invalid-argument", "maxMarks must be in (0, 1000].");
  }
  const deadlineDate = new Date(deadline);
  if (Number.isNaN(deadlineDate.getTime())) {
    throw new HttpsError("invalid-argument", "Valid ISO deadline is required.");
  }
  await assertActiveInstructor(institutionId, courseId, auth.uid, auth.token);

  const courseRef = db.collection("institutions").doc(institutionId).collection("courses").doc(courseId);
  const clsSnap = await courseRef.collection("classrooms").doc(classroomId).get();
  if (!clsSnap.exists) {
    throw new HttpsError("not-found", "Target classroom section does not exist.");
  }

  try {
    const asgRef = courseRef.collection("assignments").doc(assignmentId);
    await db.runTransaction(async (tx) => {
      const existing = await tx.get(asgRef);
      if (existing.exists) {
        throw new HttpsError("already-exists", "Assignment ID already exists.");
      }
      tx.set(asgRef, {
        id: assignmentId,
        courseId,
        classroomId,
        institutionId,
        experimentNumber: Number(experimentNumber || 1),
        title: String(title).trim(),
        aim: String(aim || "").trim(),
        z0Ohm: Number(z0Ohm || 50),
        loadR: Number(loadR || 50),
        loadX: Number(loadX || 0),
        frequencyHz: Number(frequencyHz || 1e9),
        requiredTopology: String(requiredTopology),
        instructions: String(instructions),
        maxMarks: numMarks,
        residualGammaTolerance: Number(residualGammaTolerance || 0.05),
        deadline: deadlineDate.toISOString(),
        deadlineAt: Timestamp.fromDate(deadlineDate),
        rubric: String(rubric),
        createdByUid: auth.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
    });
    return { ok: true, assignmentId, classroomId, courseId, institutionId };
  } catch (err) {
    handleUnexpected("createAssignment", err);
  }
});

exports.submitAssignment = onCall(async (request) => {
  const auth = assertAuth(request);
  if (auth.token.firebase && auth.token.firebase.sign_in_provider === "anonymous") {
    throw new HttpsError("permission-denied", "Anonymous users cannot submit graded assignments.");
  }
  const {
    institutionId,
    courseId,
    assignmentId,
    classroomId,
    studentName,
    snapshot,
    studentConclusion = "",
    status = "submitted",
  } = request.data || {};
  if (!institutionId || !courseId || !assignmentId || !classroomId || !snapshot || typeof snapshot !== "object") {
    throw new HttpsError("invalid-argument", "Valid submission parameters and circuit snapshot are required.");
  }
  if (!["draft", "submitted"].includes(status)) {
    throw new HttpsError("invalid-argument", "Submission status must be draft or submitted.");
  }
  if (auth.token.institutionId !== institutionId) {
    throw new HttpsError("permission-denied", "Cross-institution submission rejected.");
  }
  if (
    typeof snapshot.engineVersion !== "string" ||
    typeof snapshot.frequencyHz !== "number" ||
    !(snapshot.frequencyHz > 0) ||
    typeof snapshot.z0Ohm !== "number" ||
    !(snapshot.z0Ohm > 0) ||
    typeof snapshot.physicalSweepMode !== "boolean" ||
    !Array.isArray(snapshot.circuitElementsJson) ||
    snapshot.circuitElementsJson.length < 1
  ) {
    throw new HttpsError("invalid-argument", "Complete valid circuit snapshot is required.");
  }

  const courseRef = db.collection("institutions").doc(institutionId).collection("courses").doc(courseId);
  const memberRef = courseRef.collection("members").doc(auth.uid);
  const clsRef = courseRef.collection("classrooms").doc(classroomId);
  const asgRef = courseRef.collection("assignments").doc(assignmentId);
  const subRef = asgRef.collection("submissions").doc(auth.uid);

  try {
    await db.runTransaction(async (tx) => {
      const [memSnap, clsSnap, asgSnap, subSnap] = await Promise.all([
        tx.get(memberRef),
        tx.get(clsRef),
        tx.get(asgRef),
        tx.get(subRef),
      ]);
      if (!memSnap.exists || memSnap.data().active !== true) {
        throw new HttpsError("permission-denied", "Active course membership required.");
      }
      const clsData = clsSnap.exists ? clsSnap.data() : null;
      if (!clsData || !Array.isArray(clsData.enrolledStudentUids) || !clsData.enrolledStudentUids.includes(auth.uid)) {
        throw new HttpsError("permission-denied", "Student is not enrolled in the assignment classroom section.");
      }
      if (!asgSnap.exists) {
        throw new HttpsError("not-found", "Assignment not found.");
      }
      const asgData = asgSnap.data();
      if (asgData.classroomId !== classroomId) {
        throw new HttpsError("permission-denied", "Assignment does not belong to specified classroom section.");
      }
      const dl = asgData.deadlineAt && asgData.deadlineAt.toDate
        ? asgData.deadlineAt.toDate()
        : (asgData.deadline ? new Date(asgData.deadline) : null);
      if (dl && new Date() > dl) {
        throw new HttpsError("failed-precondition", "Submission deadline has passed.");
      }
      if (subSnap.exists && !["draft", "returned"].includes(subSnap.data().status)) {
        throw new HttpsError("failed-precondition", "Submitted work is locked unless returned by faculty.");
      }

      tx.set(subRef, {
        assignmentId,
        classroomId,
        studentUid: auth.uid,
        studentName: String(studentName || "Student"),
        status,
        snapshot,
        studentConclusion: String(studentConclusion).trim(),
        submittedAt: FieldValue.serverTimestamp(),
      });
    });
    return { ok: true, assignmentId, studentUid: auth.uid, status };
  } catch (err) {
    handleUnexpected("submitAssignment", err);
  }
});

exports.returnSubmission = onCall(async (request) => {
  const auth = assertAuth(request);
  const { institutionId, courseId, assignmentId, studentUid, reason = "" } = request.data || {};
  if (!institutionId || !courseId || !assignmentId || !studentUid) {
    throw new HttpsError("invalid-argument", "institutionId, courseId, assignmentId, and studentUid are required.");
  }
  await assertActiveInstructor(institutionId, courseId, auth.uid, auth.token);
  const asgRef = db
    .collection("institutions").doc(institutionId)
    .collection("courses").doc(courseId)
    .collection("assignments").doc(assignmentId);
  const subRef = asgRef.collection("submissions").doc(studentUid);
  const auditRef = asgRef.collection("auditLogs").doc();

  try {
    await db.runTransaction(async (tx) => {
      const subSnap = await tx.get(subRef);
      if (!subSnap.exists) throw new HttpsError("not-found", "Student submission not found.");
      tx.update(subRef, { status: "returned" });
      tx.set(auditRef, {
        action: "returnSubmission",
        studentUid,
        reason: String(reason),
        actorUid: auth.uid,
        timestamp: FieldValue.serverTimestamp(),
      });
    });
    return { ok: true };
  } catch (err) {
    handleUnexpected("returnSubmission", err);
  }
});

exports.draftEvaluation = onCall(async (request) => {
  const auth = assertAuth(request);
  const { institutionId, courseId, assignmentId, studentUid, marksAwarded, privateNotes } = request.data || {};
  if (!institutionId || !courseId || !assignmentId || !studentUid || typeof marksAwarded !== "number" || !Number.isFinite(marksAwarded)) {
    throw new HttpsError("invalid-argument", "Valid evaluation parameters are required.");
  }
  await assertActiveInstructor(institutionId, courseId, auth.uid, auth.token);

  try {
    const asgSnap = await db
      .collection("institutions").doc(institutionId)
      .collection("courses").doc(courseId)
      .collection("assignments").doc(assignmentId)
      .get();
    if (!asgSnap.exists) throw new HttpsError("not-found", "Assignment not found.");
    const maxMarks = Number(asgSnap.data().maxMarks ?? 100);
    if (marksAwarded < 0 || marksAwarded > maxMarks) {
      throw new HttpsError("out-of-range", `Marks must be between 0 and ${maxMarks}.`);
    }

    await db
      .collection("institutions").doc(institutionId)
      .collection("courses").doc(courseId)
      .collection("assignments").doc(assignmentId)
      .collection("evaluations").doc(studentUid)
      .set({
        marksAwarded,
        privateNotes: String(privateNotes || ""),
        evaluatorUid: auth.uid,
        updatedAt: FieldValue.serverTimestamp(),
      });
    return { ok: true };
  } catch (err) {
    handleUnexpected("draftEvaluation", err);
  }
});

exports.publishGrade = onCall(async (request) => {
  const auth = assertAuth(request);
  const { institutionId, courseId, assignmentId, studentUid, marksAwarded, feedback } = request.data || {};
  if (!institutionId || !courseId || !assignmentId || !studentUid || typeof marksAwarded !== "number" || !Number.isFinite(marksAwarded)) {
    throw new HttpsError("invalid-argument", "Valid publication parameters are required.");
  }
  await assertActiveInstructor(institutionId, courseId, auth.uid, auth.token);

  const asgRef = db
    .collection("institutions").doc(institutionId)
    .collection("courses").doc(courseId)
    .collection("assignments").doc(assignmentId);
  const subRef = asgRef.collection("submissions").doc(studentUid);
  const pubRef = asgRef.collection("publishedGrades").doc(studentUid);
  const auditRef = asgRef.collection("auditLogs").doc();

  try {
    await db.runTransaction(async (tx) => {
      const asgSnap = await tx.get(asgRef);
      if (!asgSnap.exists) throw new HttpsError("not-found", "Assignment not found.");
      const maxMarks = Number(asgSnap.data().maxMarks ?? 100);
      if (marksAwarded < 0 || marksAwarded > maxMarks) {
        throw new HttpsError("out-of-range", `Marks must be between 0 and ${maxMarks}.`);
      }
      const subSnap = await tx.get(subRef);
      if (!subSnap.exists) throw new HttpsError("not-found", "Student submission not found.");

      tx.set(pubRef, {
        marksAwarded,
        maxMarks,
        facultyFeedback: String(feedback || ""),
        gradePublished: true,
        publishedByUid: auth.uid,
        publishedAt: FieldValue.serverTimestamp(),
      });
      tx.set(auditRef, {
        action: "publishGrade",
        studentUid,
        marksAwarded,
        maxMarks,
        actorUid: auth.uid,
        timestamp: FieldValue.serverTimestamp(),
      });
    });

    return { ok: true };
  } catch (err) {
    handleUnexpected("publishGrade", err);
  }
});
