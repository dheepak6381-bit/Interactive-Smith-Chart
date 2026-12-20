import 'package:flutter/foundation.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/data/models/classroom_models.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';
import 'package:smith_chart/models/circuit_element.dart';

/// Authorization error thrown when a role, institution, or membership check fails.
class AuthorizationException implements Exception {
  final String message;
  const AuthorizationException(this.message);
  @override
  String toString() => 'AuthorizationException: $message';
}

/// Abstract classroom repository contract.
///
/// Compiler-enforced separation ensures [FirestoreClassroomRepository] can
/// NEVER accidentally inherit local `SharedPreferences` arrays or methods
/// from [LocalClassroomRepository].
abstract class ClassroomRepository extends ChangeNotifier {
  bool get isLoaded;
  bool get isConnectedMode;
  String get environmentLabel;

  Future<void> load();

  // ---- Scoped Queries ----
  List<Course> coursesForFaculty({required String facultyUid, required String institutionId});
  List<Classroom> classroomsForFaculty({required String facultyUid, required String institutionId});
  List<Classroom> classroomsForStudent(String studentUid);
  List<LabAssignment> assignmentsForClassroom(String classroomId);
  List<LabAssignment> assignmentsForStudent(String studentUid);
  List<AssignmentSubmission> submissionsForClassroom({
    required String classroomId,
    required String facultyUid,
  });
  List<AssignmentSubmission> submissionsForStudent(String studentUid);
  List<ClassroomAnnouncement> announcementsForClassroom(String classroomId);

  // ---- Faculty Mutations ----
  Future<Course> createCourse({
    required String institutionId,
    required String facultyUid,
    required bool isFacultyRole,
    required String name,
    required String code,
    required String department,
    required String semester,
    required String academicYear,
  });

  Future<Classroom> createClassroom({
    required String courseId,
    required String institutionId,
    required String facultyUid,
    required bool isFacultyRole,
    required String sectionName,
  });

  Future<ClassroomInvitation> generateInvitation({
    required String classroomId,
    required String facultyUid,
    Duration validFor = const Duration(days: 7),
  });

  Future<void> revokeInvitation({required String classroomId, required String facultyUid});

  Future<void> archiveClassroom({required String classroomId, required String facultyUid});

  Future<LabAssignment> createAssignment({
    required String classroomId,
    required String facultyUid,
    required int experimentNumber,
    required String title,
    required String aim,
    required double z0Ohm,
    required double loadR,
    required double loadX,
    required double frequencyHz,
    String requiredTopology = 'Any valid matching network',
    String instructions = '',
    double maxMarks = 100.0,
    double residualGammaTolerance = 0.05,
    DateTime? deadline,
  });

  Future<void> postAnnouncement({
    required String classroomId,
    required String facultyUid,
    required String message,
  });

  // ---- Student Enrollment & Submission ----
  Future<Classroom> joinClassroomWithCode({
    required String inviteCode,
    required String studentUid,
    required String studentName,
    DateTime? now,
  });

  Future<AssignmentSubmission> submitAssignment({
    required String assignmentId,
    required String studentUid,
    required String studentName,
    required LabObservationSnapshot snapshot,
    required String studentConclusion,
  });

  // ---- Evaluation & Gradebook ----
  Future<AssignmentSubmission> gradeSubmission({
    required String submissionId,
    required String facultyUid,
    required bool isFacultyRole,
    required double marksAwarded,
    required String feedback,
    required bool publish,
    bool returnForCorrection = false,
  });

  String exportGradebookCsv({required String classroomId, required String facultyUid});

  /// Pure stateless RF engine verification of any student-submitted circuit.
  NetworkEvaluation verifySubmittedCircuit(AssignmentSubmission sub) {
    final elements = sub.snapshot.circuitElementsJson
        .map((j) => CircuitElement.fromJson(j))
        .map((e) => e.toSpec(fallbackDesignFreqHz: sub.snapshot.frequencyHz))
        .toList();
    return NetworkSolver.evaluate(
      elements: elements,
      frequencyHz: sub.snapshot.frequencyHz,
      systemZ0: sub.snapshot.z0Ohm,
      physicalSweepMode: sub.snapshot.physicalSweepMode,
      designFrequencyHz: sub.snapshot.frequencyHz,
    );
  }
}
