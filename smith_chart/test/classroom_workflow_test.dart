import 'package:complex/complex.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/data/models/classroom_models.dart';
import 'package:smith_chart/data/repositories/classroom_repository.dart';
import 'package:smith_chart/data/repositories/local_classroom_repository.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';

void main() {
  group('End-to-End Classroom Workflow (Task 9)', () {
    test('Faculty creates course/classroom -> student joins -> submits matched circuit -> faculty grades & exports CSV',
        () async {
      final repo = LocalClassroomRepository();
      const instId = 'inst_demo_college';
      const facultyUid = 'fac_001';
      const otherFacultyUid = 'fac_other';
      const studentUid = 'stu_001';

      // 1. Unauthorized student cannot create a course
      await expectLater(
        repo.createCourse(
          institutionId: instId,
          facultyUid: studentUid,
          isFacultyRole: false,
          name: 'Unauthorized',
          code: 'XX000',
          department: 'ECE',
          semester: 'S5',
          academicYear: '2026-27',
        ),
        throwsA(isA<AuthorizationException>()),
      );

      // 2. Faculty creates "Transmission Line Theory" course
      final course = await repo.createCourse(
        institutionId: instId,
        facultyUid: facultyUid,
        isFacultyRole: true,
        name: 'Transmission Line Theory',
        code: 'EC301',
        department: 'ECE',
        semester: 'Semester 5',
        academicYear: '2026-27',
      );

      // 3. Faculty creates classroom & generates invitation code
      final cls = await repo.createClassroom(
        courseId: course.id,
        institutionId: instId,
        facultyUid: facultyUid,
        isFacultyRole: true,
        sectionName: 'ECE-A',
      );
      final invite = await repo.generateInvitation(
        classroomId: cls.id,
        facultyUid: facultyUid,
        validFor: const Duration(days: 7),
      );

      // Expired invitation must be rejected
      await expectLater(
        repo.joinClassroomWithCode(
          inviteCode: invite.code,
          studentUid: studentUid,
          studentName: 'Demo Student',
          now: DateTime.now().add(const Duration(days: 10)),
        ),
        throwsA(isA<AuthorizationException>()),
      );

      // 4. Student joins with valid code
      await repo.joinClassroomWithCode(
        inviteCode: invite.code,
        studentUid: studentUid,
        studentName: 'Demo Student',
      );
      expect(repo.classroomsForStudent(studentUid).length, 1);

      // 5. Faculty assigns Single Stub Impedance Matching (Exp 10)
      final asg = await repo.createAssignment(
        classroomId: cls.id,
        facultyUid: facultyUid,
        experimentNumber: 10,
        title: 'Single-Stub Impedance Matching',
        aim: 'Match ZL = 15 + j10 Ohm to Z0 = 50 Ohm',
        z0Ohm: 50.0,
        loadR: 15.0,
        loadX: 10.0,
        frequencyHz: 1e9,
        maxMarks: 100.0,
      );

      // 6. Student solves load using Branch 2 (alternative valid matching branch)
      final state = CircuitState();
      state.updateZo(50.0);
      state.updateFrequency(1e9);
      state.updateLoad(15.0, 10.0);
      final matchRes = MatchingSolver.solveSingleStub(
        zLoad: const Complex(15.0, 10.0),
        z0: 50.0,
        frequencyHz: 1e9,
      );
      expect(matchRes.solutions.length, 2);
      state.replaceMatchingNetwork(
        matchRes.solutions.last.elements.map(circuitElementFromSpec).toList(),
      );

      final snapshot = LabObservationSnapshot.fromCircuitState(
        experimentId: 10,
        state: state,
        studentGammaMag: 0.0,
      );

      // 7. Student submits actual circuit
      final sub = await repo.submitAssignment(
        assignmentId: asg.id,
        studentUid: studentUid,
        studentName: 'Demo Student',
        snapshot: snapshot,
        studentConclusion: 'Achieved verified match using branch 2.',
      );
      expect(sub.status, SubmissionStatus.submitted);
      expect(sub.gradePublished, isFalse);

      // 8. Unrelated faculty cannot read or grade another classroom's submissions
      expect(
        () => repo.submissionsForClassroom(classroomId: cls.id, facultyUid: otherFacultyUid),
        throwsA(isA<AuthorizationException>()),
      );

      // 9. Student cannot grade their own submission
      await expectLater(
        repo.gradeSubmission(
          submissionId: sub.id,
          facultyUid: studentUid,
          isFacultyRole: false,
          marksAwarded: 100.0,
          feedback: 'Self grade',
          publish: true,
        ),
        throwsA(isA<AuthorizationException>()),
      );

      // 10. Authorized faculty independently verifies submitted circuit (accepts valid branch 2)
      final verified = repo.verifySubmittedCircuit(sub);
      expect(verified.reflection.magnitude.value!, lessThan(1e-5));

      // 11. Authorized faculty assigns marks, feedback, and publishes
      final graded = await repo.gradeSubmission(
        submissionId: sub.id,
        facultyUid: facultyUid,
        isFacultyRole: true,
        marksAwarded: 95.0,
        feedback: 'Valid alternative single-stub branch verified.',
        publish: true,
      );
      expect(graded.status, SubmissionStatus.reviewed);
      expect(graded.gradePublished, isTrue);

      // 12. Student views published result
      final studentSubs = repo.submissionsForStudent(studentUid);
      expect(studentSubs.first.marksAwarded, 95.0);
      expect(studentSubs.first.gradePublished, isTrue);

      // 13. Faculty exports gradebook CSV
      final csv = repo.exportGradebookCsv(classroomId: cls.id, facultyUid: facultyUid);
      expect(csv, contains('Demo Student'));
      expect(csv, contains('95.0'));
      expect(csv, contains('reviewed'));

      // 14. Revoked invitation blocks future enrollment
      await repo.revokeInvitation(classroomId: cls.id, facultyUid: facultyUid);
      await expectLater(
        repo.joinClassroomWithCode(
          inviteCode: invite.code,
          studentUid: 'stu_002',
          studentName: 'Second Student',
        ),
        throwsA(isA<AuthorizationException>()),
      );
    });
  });
}
