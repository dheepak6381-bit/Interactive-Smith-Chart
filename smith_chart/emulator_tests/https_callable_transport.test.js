const { describe, it } = require("node:test");
const assert = require("node:assert/strict");

const PROJECT_ID = "demo-smith-chart";
const AUTH_URL = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-api-key";
const FN_BASE = `http://127.0.0.1:5001/${PROJECT_ID}/us-central1`;

async function signIn(email, password) {
  const res = await fetch(AUTH_URL, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  const body = await res.json();
  if (!res.ok || !body.idToken) {
    throw new Error(`Emulator signIn failed for ${email}: ${JSON.stringify(body)}`);
  }
  return body.idToken;
}

async function callHttpsCallable(fnName, idToken, data) {
  const headers = { "Content-Type": "application/json" };
  if (idToken) headers.Authorization = `Bearer ${idToken}`;
  const res = await fetch(`${FN_BASE}/${fnName}`, {
    method: "POST",
    headers,
    body: JSON.stringify({ data }),
  });
  const json = await res.json().catch(() => ({}));
  return { status: res.status, ok: res.ok, body: json };
}

describe("Live Authenticated HTTPS Callable Transport (demo-smith-chart:5001)", () => {
  it("executes real authenticated HTTP workflow across createCourse, createClassroom, assign, submit, return, grade, publish", async () => {
    const facToken = await signIn("faculty@demo.local", "DemoPassword123!");
    const stuToken = await signIn("student@demo.local", "DemoPassword123!");
    const outToken = await signIn("outsider@demo.local", "DemoPassword123!");

    const stamp = Date.now();
    const courseId = `http_crs_${stamp}`;
    const clsA = `http_cls_a_${stamp}`;
    const clsB = `http_cls_b_${stamp}`;
    const asgId = `http_asg_${stamp}`;
    const asgExp = `http_exp_${stamp}`;
    const asgB = `http_asg_b_${stamp}`;
    const instId = "demo_college_a";

    // 1. Student cannot invoke createCourse over HTTP
    const badCrs = await callHttpsCallable("createCourse", stuToken, {
      institutionId: instId,
      courseId,
      code: "EC301",
      name: "Unauthorized",
    });
    assert.equal(badCrs.status, 403);

    // 2. Faculty creates course & two sections (A and B) over HTTP
    const okCrs = await callHttpsCallable("createCourse", facToken, {
      institutionId: instId,
      courseId,
      code: "EC301",
      name: "Transmission Line Theory",
      department: "ECE",
      semester: "V",
      academicYear: "2026-27",
    });
    assert.equal(okCrs.status, 200);
    assert.equal(okCrs.body.result.ok, true);

    const okClsA = await callHttpsCallable("createClassroom", facToken, {
      institutionId: instId,
      courseId,
      classroomId: clsA,
      sectionName: "ECE-A",
    });
    assert.equal(okClsA.status, 200);

    const okClsB = await callHttpsCallable("createClassroom", facToken, {
      institutionId: instId,
      courseId,
      classroomId: clsB,
      sectionName: "ECE-B",
    });
    assert.equal(okClsB.status, 200);

    // Duplicate classroom ID fails safely
    const dupCls = await callHttpsCallable("createClassroom", facToken, {
      institutionId: instId,
      courseId,
      classroomId: clsA,
      sectionName: "Hijack",
    });
    assert.equal(dupCls.ok, false);

    // 3. Invitation generation & cross-institution outsider denial
    const inv = await callHttpsCallable("generateInvitation", facToken, {
      institutionId: instId,
      courseId,
      classroomId: clsA,
      validDays: 7,
    });
    assert.equal(inv.status, 200);
    const code = inv.body.result.code;
    assert.ok(code);

    const badRedeem = await callHttpsCallable("redeemInvitation", outToken, {
      code,
      studentName: "Demo Outsider",
    });
    assert.equal(badRedeem.status, 403);

    const okRedeem = await callHttpsCallable("redeemInvitation", stuToken, {
      code,
      studentName: "Demo Student",
    });
    assert.equal(okRedeem.status, 200);
    assert.equal(okRedeem.body.result.classroom.id, clsA);

    // 4. Create active assignment (clsA), expired assignment (clsA), and section B assignment
    const futureIso = new Date(Date.now() + 86400000).toISOString();
    const pastIso = new Date(Date.now() - 3600000).toISOString();

    const okAsg = await callHttpsCallable("createAssignment", facToken, {
      institutionId: instId,
      courseId,
      classroomId: clsA,
      assignmentId: asgId,
      experimentNumber: 10,
      title: "HTTP Single Stub",
      aim: "Verify stub matching",
      z0Ohm: 50,
      loadR: 75,
      loadX: 50,
      frequencyHz: 1e9,
      maxMarks: 50,
      deadline: futureIso,
    });
    assert.equal(okAsg.status, 200);

    await callHttpsCallable("createAssignment", facToken, {
      institutionId: instId,
      courseId,
      classroomId: clsA,
      assignmentId: asgExp,
      experimentNumber: 1,
      title: "Expired HTTP Lab",
      maxMarks: 50,
      deadline: pastIso,
    });
    await callHttpsCallable("createAssignment", facToken, {
      institutionId: instId,
      courseId,
      classroomId: clsB,
      assignmentId: asgB,
      experimentNumber: 1,
      title: "Section B Only",
      maxMarks: 50,
      deadline: futureIso,
    });

    const validSnapshot = {
      engineVersion: "3.0.0",
      frequencyHz: 1e9,
      z0Ohm: 50,
      physicalSweepMode: true,
      loadImpedanceText: "75.00 + j50.00 Ω",
      inputImpedanceText: "50.00 + j0.00 Ω",
      gammaMagState: "finite",
      vswrState: "finite",
      circuitElementsJson: [{ id: "l", type: "load", value: 75, imaginaryValue: 50 }],
    };

    // 5. Reject expired assignment submission, section B cross-submission, and empty snapshot
    const lateSub = await callHttpsCallable("submitAssignment", stuToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgExp,
      classroomId: clsA,
      studentName: "Demo Student",
      snapshot: validSnapshot,
      studentConclusion: "Too late",
    });
    assert.equal(lateSub.ok, false);

    const wrongSecSub = await callHttpsCallable("submitAssignment", stuToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgB,
      classroomId: clsB,
      studentName: "Demo Student",
      snapshot: validSnapshot,
      studentConclusion: "Section B intrusion",
    });
    assert.equal(wrongSecSub.status, 403);

    const badSnapSub = await callHttpsCallable("submitAssignment", stuToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgId,
      classroomId: clsA,
      studentName: "Demo Student",
      snapshot: { ...validSnapshot, circuitElementsJson: [] },
      studentConclusion: "Empty elements",
    });
    assert.equal(badSnapSub.ok, false);

    // 6. Valid submission -> Return -> Re-submit -> Out-of-range marks denied -> Draft -> Publish
    const okSub = await callHttpsCallable("submitAssignment", stuToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgId,
      classroomId: clsA,
      studentName: "Demo Student",
      snapshot: validSnapshot,
      studentConclusion: "Initial HTTP submission",
    });
    assert.equal(okSub.status, 200);

    // Locked after submit until returned
    const lockedResub = await callHttpsCallable("submitAssignment", stuToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgId,
      classroomId: clsA,
      studentName: "Demo Student",
      snapshot: validSnapshot,
      studentConclusion: "Overwrite while locked",
    });
    assert.equal(lockedResub.ok, false);

    const retRes = await callHttpsCallable("returnSubmission", facToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgId,
      studentUid: "demo_student_1",
      reason: "Include reflection phase notes",
    });
    assert.equal(retRes.status, 200);

    const resub = await callHttpsCallable("submitAssignment", stuToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgId,
      classroomId: clsA,
      studentName: "Demo Student",
      snapshot: validSnapshot,
      studentConclusion: "Updated with phase verification",
    });
    assert.equal(resub.status, 200);

    // Out-of-range grade (> maxMarks 50) rejected
    const badMarks = await callHttpsCallable("publishGrade", facToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgId,
      studentUid: "demo_student_1",
      marksAwarded: 75,
      feedback: "Too high",
    });
    assert.equal(badMarks.ok, false);

    // Student cannot call publishGrade
    const stuPub = await callHttpsCallable("publishGrade", stuToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgId,
      studentUid: "demo_student_1",
      marksAwarded: 48,
      feedback: "Self grade attempt",
    });
    assert.equal(stuPub.status, 403);

    const pub = await callHttpsCallable("publishGrade", facToken, {
      institutionId: instId,
      courseId,
      assignmentId: asgId,
      studentUid: "demo_student_1",
      marksAwarded: 48,
      feedback: "Verified over live HTTPS callable transport.",
    });
    assert.equal(pub.status, 200);
    assert.equal(pub.body.result.ok, true);

    await callHttpsCallable("revokeInvitation", facToken, {
      institutionId: instId,
      courseId,
      code,
    });
  });
});
