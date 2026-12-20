const { describe, it, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");
const { doc, getDoc, setDoc, updateDoc, Timestamp, serverTimestamp } = require("firebase/firestore");

const PROJECT_ID = "demo-smith-chart";
const INST_A = "inst_a";
const INST_B = "inst_b";
const COURSE_1 = "ec301";
const COURSE_2 = "ec402";
const ASG_1 = "asg_single_stub";
const ASG_EXPIRED = "asg_expired";

let testEnv;

const VALID_SNAPSHOT = {
  engineVersion: "3.0.0",
  frequencyHz: 1e9,
  z0Ohm: 50.0,
  physicalSweepMode: true,
  loadImpedanceText: "75.00 + j50.00 Ω",
  inputImpedanceText: "50.00 + j0.00 Ω",
  gammaMagState: "finite",
  vswrState: "finite",
  circuitElementsJson: [
    { id: "load", type: "load", value: 75, imaginaryValue: 50, unit: "Ω" },
    { id: "tl1", type: "transmissionLine", value: 0.125, unit: "λ" },
  ],
};

before(async () => {
  const rules = fs.readFileSync(path.join(__dirname, "..", "firestore.rules"), "utf8");
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { rules },
  });
});

after(async () => {
  if (testEnv) await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const futureDl = Timestamp.fromDate(new Date(Date.now() + 7 * 86400 * 1000));
    const pastDl = Timestamp.fromDate(new Date(Date.now() - 3600 * 1000));

    await setDoc(doc(db, `institutions/${INST_A}`), { name: "Demo College A" });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}`), {
      id: COURSE_1,
      institutionId: INST_A,
      facultyUid: "fac1",
      code: "EC301",
      name: "Transmission Line Theory",
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/members/fac1`), {
      uid: "fac1",
      courseRole: "instructor",
      active: true,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/members/revoked_fac`), {
      uid: "revoked_fac",
      courseRole: "instructor",
      active: false,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/members/stu1`), {
      uid: "stu1",
      courseRole: "student",
      active: true,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/members/stu2`), {
      uid: "stu2",
      courseRole: "student",
      active: true,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/classrooms/cls_a`), {
      id: "cls_a",
      courseId: COURSE_1,
      institutionId: INST_A,
      sectionName: "ECE-A",
      facultyUid: "fac1",
      archived: false,
      enrolledStudentUids: ["stu1", "stu2"],
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/classrooms/cls_b`), {
      id: "cls_b",
      courseId: COURSE_1,
      institutionId: INST_A,
      sectionName: "ECE-B",
      facultyUid: "fac1",
      archived: false,
      enrolledStudentUids: [],
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/announcements/ann_sec_a`), {
      id: "ann_sec_a",
      classroomId: "cls_a",
      authorUid: "fac1",
      message: "Section A lab briefing",
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/announcements/ann_sec_b`), {
      id: "ann_sec_b",
      classroomId: "cls_b",
      authorUid: "fac1",
      message: "Section B confidential note",
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}`), {
      id: ASG_1,
      institutionId: INST_A,
      courseId: COURSE_1,
      classroomId: "cls_a",
      createdByUid: "fac1",
      title: "Single Stub",
      maxMarks: 50,
      deadline: futureDl.toDate().toISOString(),
      deadlineAt: futureDl,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_EXPIRED}`), {
      id: ASG_EXPIRED,
      institutionId: INST_A,
      courseId: COURSE_1,
      classroomId: "cls_a",
      createdByUid: "fac1",
      title: "Expired Lab",
      maxMarks: 50,
      deadline: pastDl.toDate().toISOString(),
      deadlineAt: pastDl,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/asg_sec_b`), {
      id: "asg_sec_b",
      institutionId: INST_A,
      courseId: COURSE_1,
      classroomId: "cls_b",
      createdByUid: "fac1",
      title: "Section B Only",
      maxMarks: 50,
      deadline: futureDl.toDate().toISOString(),
      deadlineAt: futureDl,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/answerKeys/k1`), { d: 0.044 });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/evaluations/stu1`), {
      marksAwarded: 46,
      privateNotes: "Draft only",
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu1`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu1",
      studentName: "Student 1",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Matched",
      submittedAt: serverTimestamp(),
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/publishedGrades/stu1`), {
      marksAwarded: 46,
      maxMarks: 50,
      gradePublished: true,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/publishedGrades/stu2`), {
      marksAwarded: 40,
      maxMarks: 50,
      gradePublished: false,
    });
    await setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_2}/members/fac2`), {
      uid: "fac2",
      courseRole: "instructor",
      active: true,
    });
    await setDoc(doc(db, `institutions/${INST_B}/courses/other/members/fac_b`), {
      uid: "fac_b",
      courseRole: "instructor",
      active: true,
    });
  });
});

function ctxFor(uid, role, institutionId) {
  return testEnv.authenticatedContext(uid, { role, institutionId }).firestore();
}

describe("SMITH CHART.IO 3.0 Hardened Firestore Security Rules (demo-smith-chart)", () => {
  it("1. unauthenticated users cannot access private classroom records", async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}`)));
  });

  it("2. students cannot self-escalate to faculty role on profile creation", async () => {
    const db = ctxFor("new_stu", "student", INST_A);
    await assertFails(setDoc(doc(db, "users/new_stu"), { role: "faculty", institutionId: INST_A }));
  });

  it("3. students cannot read another student's private submission", async () => {
    const db = ctxFor("stu2", "student", INST_A);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu1`)));
  });

  it("4. students cannot read private faculty evaluations (unpublished marks/notes)", async () => {
    const db = ctxFor("stu1", "student", INST_A);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/evaluations/stu1`)));
  });

  it("5. faculty CAN read/write private evaluations for their own active course", async () => {
    const db = ctxFor("fac1", "faculty", INST_A);
    await assertSucceeds(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/evaluations/stu1`)));
  });

  it("6. students cannot read confidential answer keys", async () => {
    const db = ctxFor("stu1", "student", INST_A);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/answerKeys/k1`)));
  });

  it("7. students cannot access unrelated courses", async () => {
    const db = ctxFor("stu1", "student", INST_A);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_2}`)));
  });

  it("8. faculty cannot access classrooms/submissions they do not manage", async () => {
    const db = ctxFor("fac2", "faculty", INST_A);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu1`)));
  });

  it("9. faculty cannot access another institution's data", async () => {
    const db = ctxFor("fac_b", "faculty", INST_B);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}`)));
  });

  it("10. revoked faculty cannot access protected resources", async () => {
    const db = ctxFor("revoked_fac", "faculty", INST_A);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/evaluations/stu1`)));
  });

  it("11. enrolled student can submit a valid laboratory snapshot before deadline using serverTimestamp", async () => {
    const db = ctxFor("stu2", "student", INST_A);
    await assertSucceeds(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Done",
      submittedAt: serverTimestamp(),
    }));
  });

  it("12. malformed empty snapshot {} is rejected by Firestore rules", async () => {
    const db = ctxFor("stu2", "student", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: {},
      studentConclusion: "Bad snapshot",
      submittedAt: serverTimestamp(),
    }));
  });

  it("13. unauthorized outsider student cannot submit assignment", async () => {
    const db = ctxFor("outsider", "student", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/outsider`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "outsider",
      studentName: "Outsider",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "No",
      submittedAt: serverTimestamp(),
    }));
  });

  it("14. submission containing marksAwarded is rejected", async () => {
    const db = ctxFor("stu2", "student", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Cheat",
      submittedAt: serverTimestamp(),
      marksAwarded: 50,
    }));
  });

  it("15. direct client write to publishedGrades is rejected (backend only)", async () => {
    const db = ctxFor("fac1", "faculty", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/publishedGrades/stu1`), {
      marksAwarded: 50,
      gradePublished: true,
    }));
  });

  it("16. students cannot read unpublished grades", async () => {
    const db = ctxFor("stu2", "student", INST_A);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/publishedGrades/stu2`)));
  });

  it("17. students can read their own published grades", async () => {
    const db = ctxFor("stu1", "student", INST_A);
    await assertSucceeds(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/publishedGrades/stu1`)));
  });

  it("18. audit logs are read-only for clients (backend Admin SDK write only)", async () => {
    const db = ctxFor("fac1", "faculty", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/auditLogs/a1`), {
      action: "tamper",
    }));
  });

  it("19. cross-institution admin cannot access unrelated institution", async () => {
    const db = ctxFor("admin_b", "admin", INST_B);
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}`)));
  });

  it("20. faculty can create valid assignments in their own active classroom section", async () => {
    const db = ctxFor("fac1", "faculty", INST_A);
    const futureDl = Timestamp.fromDate(new Date(Date.now() + 3 * 86400 * 1000));
    await assertSucceeds(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/asg_new`), {
      id: "asg_new",
      institutionId: INST_A,
      courseId: COURSE_1,
      classroomId: "cls_a",
      createdByUid: "fac1",
      title: "Quarter-Wave Transformer",
      maxMarks: 50,
      deadlineAt: futureDl,
    }));
  });

  it("21. section isolation (writes): student enrolled in cls_a cannot submit to cls_b assignment or spoof classroomId", async () => {
    const db = ctxFor("stu2", "student", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/asg_sec_b/submissions/stu2`), {
      assignmentId: "asg_sec_b",
      classroomId: "cls_b",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Cross-section attempt",
      submittedAt: serverTimestamp(),
    }));
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/asg_sec_b/submissions/stu2`), {
      assignmentId: "asg_sec_b",
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Spoofed classroomId attempt",
      submittedAt: serverTimestamp(),
    }));
  });

  it("22. draft update equivalence & lock after submit: validates snapshot schema and locks submitted docs", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
        assignmentId: ASG_1,
        classroomId: "cls_a",
        studentUid: "stu2",
        studentName: "Student 2",
        status: "draft",
        snapshot: VALID_SNAPSHOT,
        studentConclusion: "Initial draft",
        submittedAt: Timestamp.now(),
      });
    });
    const db = ctxFor("stu2", "student", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: {},
      studentConclusion: "Corrupted update",
      submittedAt: serverTimestamp(),
    }));
    await assertSucceeds(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Final verified submission",
      submittedAt: serverTimestamp(),
    }));
    // Once submitted, further unauthorized modification is blocked
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Post-submit tamper",
      submittedAt: serverTimestamp(),
    }));
  });

  it("23. section isolation (reads): student in cls_a cannot read cls_b classroom, assignment, or announcement", async () => {
    const db = ctxFor("stu1", "student", INST_A);
    await assertSucceeds(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/classrooms/cls_a`)));
    await assertSucceeds(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}`)));
    await assertSucceeds(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/announcements/ann_sec_a`)));

    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/classrooms/cls_b`)));
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/asg_sec_b`)));
    await assertFails(getDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/announcements/ann_sec_b`)));
  });

  it("24. deadline enforcement & serverTimestamp integrity reject late or backdated submissions", async () => {
    const db = ctxFor("stu2", "student", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_EXPIRED}/submissions/stu2`), {
      assignmentId: ASG_EXPIRED,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Late submission",
      submittedAt: serverTimestamp(),
    }));
    // Spoofed backdated timestamp even on active assignment rejected
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: VALID_SNAPSHOT,
      studentConclusion: "Backdated attempt",
      submittedAt: Timestamp.fromDate(new Date("2025-01-01T00:00:00Z")),
    }));
  });

  it("25. immutable assignment/classroom ownership and protected membership changes", async () => {
    const facDb = ctxFor("fac1", "faculty", INST_A);
    await assertFails(updateDoc(doc(facDb, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}`), {
      createdByUid: "fac2",
    }));
    await assertFails(updateDoc(doc(facDb, `institutions/${INST_A}/courses/${COURSE_1}/classrooms/cls_a`), {
      facultyUid: "fac2",
    }));
    const stuDb = ctxFor("stu1", "student", INST_A);
    await assertFails(setDoc(doc(stuDb, `institutions/${INST_A}/courses/${COURSE_1}/members/stu1`), {
      uid: "stu1",
      courseRole: "instructor",
      active: true,
    }));
  });

  it("26. invalid physical RF metrics in snapshot (frequency <= 0 or empty elements) are rejected", async () => {
    const db = ctxFor("stu2", "student", INST_A);
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: { ...VALID_SNAPSHOT, frequencyHz: -100 },
      studentConclusion: "Negative frequency",
      submittedAt: serverTimestamp(),
    }));
    await assertFails(setDoc(doc(db, `institutions/${INST_A}/courses/${COURSE_1}/assignments/${ASG_1}/submissions/stu2`), {
      assignmentId: ASG_1,
      classroomId: "cls_a",
      studentUid: "stu2",
      studentName: "Student 2",
      status: "submitted",
      snapshot: { ...VALID_SNAPSHOT, circuitElementsJson: [] },
      studentConclusion: "Empty circuit",
      submittedAt: serverTimestamp(),
    }));
  });
});
