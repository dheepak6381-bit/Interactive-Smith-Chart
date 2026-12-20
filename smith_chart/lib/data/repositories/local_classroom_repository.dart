import 'dart:convert';
import 'dart:math' as math;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/data/models/classroom_models.dart';
import 'package:smith_chart/data/repositories/classroom_repository.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';

/// Offline/local demo implementation backed strictly by `SharedPreferences`.
///
/// Used ONLY when `APP_ENV=local` or in isolated unit tests. Never used as
/// the authoritative institutional database in emulator, staging, or production.
class LocalClassroomRepository extends ClassroomRepository {
  static const String _storageKey = 'smith_chart_classroom_store_v3';

  final List<Course> _courses = [];
  final List<Classroom> _classrooms = [];
  final List<LabAssignment> _assignments = [];
  final List<AssignmentSubmission> _submissions = [];
  final List<ClassroomAnnouncement> _announcements = [];

  bool _loaded = false;

  @override
  bool get isLoaded => _loaded;

  @override
  bool get isConnectedMode => false;

  @override
  String get environmentLabel => 'Local Demo (Not Synced)';

  @override
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        _courses
          ..clear()
          ..addAll(((data['courses'] as List?) ?? const [])
              .map((e) => Course.fromJson(Map<String, dynamic>.from(e as Map))));
        _classrooms
          ..clear()
          ..addAll(((data['classrooms'] as List?) ?? const [])
              .map((e) => Classroom.fromJson(Map<String, dynamic>.from(e as Map))));
        _assignments
          ..clear()
          ..addAll(((data['assignments'] as List?) ?? const [])
              .map((e) => LabAssignment.fromJson(Map<String, dynamic>.from(e as Map))));
        _submissions
          ..clear()
          ..addAll(((data['submissions'] as List?) ?? const [])
              .map((e) => AssignmentSubmission.fromJson(Map<String, dynamic>.from(e as Map))));
        _announcements
          ..clear()
          ..addAll(((data['announcements'] as List?) ?? const [])
              .map((e) => ClassroomAnnouncement.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) {}
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode({
          'courses': _courses.map((e) => e.toJson()).toList(),
          'classrooms': _classrooms.map((e) => e.toJson()).toList(),
          'assignments': _assignments.map((e) => e.toJson()).toList(),
          'submissions': _submissions.map((e) => e.toJson()).toList(),
          'announcements': _announcements.map((e) => e.toJson()).toList(),
        }),
      );
    } catch (_) {}
    notifyListeners();
  }

  Classroom? _findClassroom(String id) {
    for (final c in _classrooms) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  List<Course> coursesForFaculty({required String facultyUid, required String institutionId}) =>
      _courses.where((c) => c.facultyUid == facultyUid && c.institutionId == institutionId).toList();

  @override
  List<Classroom> classroomsForFaculty({required String facultyUid, required String institutionId}) =>
      _classrooms.where((c) => c.facultyUid == facultyUid && c.institutionId == institutionId).toList();

  @override
  List<Classroom> classroomsForStudent(String studentUid) =>
      _classrooms.where((c) => c.enrolledStudentUids.contains(studentUid)).toList();

  @override
  List<LabAssignment> assignmentsForClassroom(String classroomId) =>
      _assignments.where((a) => a.classroomId == classroomId).toList();

  @override
  List<LabAssignment> assignmentsForStudent(String studentUid) {
    final ids = classroomsForStudent(studentUid).map((c) => c.id).toSet();
    return _assignments.where((a) => ids.contains(a.classroomId)).toList();
  }

  @override
  List<AssignmentSubmission> submissionsForClassroom({
    required String classroomId,
    required String facultyUid,
  }) {
    final cls = _findClassroom(classroomId);
    if (cls == null || cls.facultyUid != facultyUid) {
      throw const AuthorizationException('Faculty is not authorized for this classroom.');
    }
    return _submissions.where((s) => s.classroomId == classroomId).toList();
  }

  @override
  List<AssignmentSubmission> submissionsForStudent(String studentUid) =>
      _submissions.where((s) => s.studentUid == studentUid).toList();

  @override
  List<ClassroomAnnouncement> announcementsForClassroom(String classroomId) =>
      _announcements.where((a) => a.classroomId == classroomId).toList();

  @override
  Future<Course> createCourse({
    required String institutionId,
    required String facultyUid,
    required bool isFacultyRole,
    required String name,
    required String code,
    required String department,
    required String semester,
    required String academicYear,
  }) async {
    if (!isFacultyRole) {
      throw const AuthorizationException('Only authorized faculty can create courses.');
    }
    final course = Course(
      id: 'crs_${DateTime.now().microsecondsSinceEpoch}',
      institutionId: institutionId,
      name: name.trim(),
      code: code.trim(),
      department: department.trim(),
      semester: semester.trim(),
      academicYear: academicYear.trim(),
      facultyUid: facultyUid,
      createdAt: DateTime.now(),
    );
    _courses.add(course);
    await _persist();
    return course;
  }

  @override
  Future<Classroom> createClassroom({
    required String courseId,
    required String institutionId,
    required String facultyUid,
    required bool isFacultyRole,
    required String sectionName,
  }) async {
    if (!isFacultyRole) {
      throw const AuthorizationException('Only authorized faculty can create classrooms.');
    }
    final classroom = Classroom(
      id: 'cls_${DateTime.now().microsecondsSinceEpoch}',
      courseId: courseId,
      institutionId: institutionId,
      sectionName: sectionName.trim(),
      facultyUid: facultyUid,
      createdAt: DateTime.now(),
    );
    _classrooms.add(classroom);
    await _persist();
    return classroom;
  }

  String _generateCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = math.Random();
    return List.generate(6, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  @override
  Future<ClassroomInvitation> generateInvitation({
    required String classroomId,
    required String facultyUid,
    Duration validFor = const Duration(days: 7),
  }) async {
    final idx = _classrooms.indexWhere((c) => c.id == classroomId);
    if (idx < 0 || _classrooms[idx].facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to manage invitations for this classroom.');
    }
    final cls = _classrooms[idx];
    final inv = ClassroomInvitation(
      code: _generateCode(),
      classroomId: cls.id,
      courseId: cls.courseId,
      institutionId: cls.institutionId,
      expiresAt: DateTime.now().add(validFor),
      createdByUid: facultyUid,
    );
    _classrooms[idx] = cls.copyWith(activeInvitation: inv);
    await _persist();
    return inv;
  }

  @override
  Future<void> revokeInvitation({required String classroomId, required String facultyUid}) async {
    final idx = _classrooms.indexWhere((c) => c.id == classroomId);
    if (idx < 0 || _classrooms[idx].facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to revoke invitations for this classroom.');
    }
    final cls = _classrooms[idx];
    if (cls.activeInvitation != null) {
      _classrooms[idx] = cls.copyWith(activeInvitation: cls.activeInvitation!.copyWith(revoked: true));
      await _persist();
    }
  }

  @override
  Future<void> archiveClassroom({required String classroomId, required String facultyUid}) async {
    final idx = _classrooms.indexWhere((c) => c.id == classroomId);
    if (idx < 0 || _classrooms[idx].facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to archive this classroom.');
    }
    _classrooms[idx] = _classrooms[idx].copyWith(archived: true);
    await _persist();
  }

  @override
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
  }) async {
    final cls = _findClassroom(classroomId);
    if (cls == null || cls.facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to create assignments in this classroom.');
    }
    final assignment = LabAssignment(
      id: 'asg_${DateTime.now().microsecondsSinceEpoch}',
      courseId: cls.courseId,
      classroomId: cls.id,
      institutionId: cls.institutionId,
      experimentNumber: experimentNumber,
      title: title.trim(),
      aim: aim.trim(),
      z0Ohm: z0Ohm,
      loadR: loadR,
      loadX: loadX,
      frequencyHz: frequencyHz,
      requiredTopology: requiredTopology,
      instructions: instructions,
      maxMarks: maxMarks,
      residualGammaTolerance: residualGammaTolerance,
      deadline: deadline ?? DateTime.now().add(const Duration(days: 7)),
      createdByUid: facultyUid,
    );
    _assignments.add(assignment);
    await _persist();
    return assignment;
  }

  @override
  Future<void> postAnnouncement({
    required String classroomId,
    required String facultyUid,
    required String message,
  }) async {
    final cls = _findClassroom(classroomId);
    if (cls == null || cls.facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to post announcements in this classroom.');
    }
    _announcements.add(ClassroomAnnouncement(
      id: 'ann_${DateTime.now().microsecondsSinceEpoch}',
      classroomId: classroomId,
      authorUid: facultyUid,
      message: message.trim(),
      createdAt: DateTime.now(),
    ));
    await _persist();
  }

  @override
  Future<Classroom> joinClassroomWithCode({
    required String inviteCode,
    required String studentUid,
    required String studentName,
    DateTime? now,
  }) async {
    final code = inviteCode.trim().toUpperCase();
    final checkTime = now ?? DateTime.now();
    final idx = _classrooms.indexWhere(
      (c) => c.activeInvitation != null && c.activeInvitation!.code.toUpperCase() == code,
    );
    if (idx < 0) {
      throw const AuthorizationException('Invalid classroom invitation code.');
    }
    final cls = _classrooms[idx];
    if (cls.archived || !cls.activeInvitation!.isValidAt(checkTime)) {
      throw const AuthorizationException('Invitation code is expired, revoked, or classroom is archived.');
    }
    if (!cls.enrolledStudentUids.contains(studentUid)) {
      _classrooms[idx] = cls.copyWith(
        enrolledStudentUids: [...cls.enrolledStudentUids, studentUid],
        enrolledStudentNames: [...cls.enrolledStudentNames, studentName],
      );
      await _persist();
    }
    return _classrooms[idx];
  }

  @override
  Future<AssignmentSubmission> submitAssignment({
    required String assignmentId,
    required String studentUid,
    required String studentName,
    required LabObservationSnapshot snapshot,
    required String studentConclusion,
  }) async {
    final asg = _assignments.firstWhere(
      (a) => a.id == assignmentId,
      orElse: () => throw const AuthorizationException('Assignment not found.'),
    );
    final cls = _findClassroom(asg.classroomId);
    if (cls == null || !cls.enrolledStudentUids.contains(studentUid)) {
      throw const AuthorizationException('Student is not enrolled in this classroom.');
    }
    final sub = AssignmentSubmission(
      id: 'sub_${DateTime.now().microsecondsSinceEpoch}',
      assignmentId: asg.id,
      classroomId: asg.classroomId,
      studentUid: studentUid,
      studentName: studentName,
      status: SubmissionStatus.submitted,
      snapshot: snapshot,
      studentConclusion: studentConclusion.trim(),
      submittedAt: DateTime.now(),
      marksAwarded: null,
      facultyFeedback: null,
      gradePublished: false,
    );
    _submissions.add(sub);
    await _persist();
    return sub;
  }

  @override
  Future<AssignmentSubmission> gradeSubmission({
    required String submissionId,
    required String facultyUid,
    required bool isFacultyRole,
    required double marksAwarded,
    required String feedback,
    required bool publish,
    bool returnForCorrection = false,
  }) async {
    if (!isFacultyRole) {
      throw const AuthorizationException('Only authorized faculty can grade submissions.');
    }
    final idx = _submissions.indexWhere((s) => s.id == submissionId);
    if (idx < 0) {
      throw const AuthorizationException('Submission not found.');
    }
    final sub = _submissions[idx];
    final cls = _findClassroom(sub.classroomId);
    if (cls == null || cls.facultyUid != facultyUid) {
      throw const AuthorizationException('Faculty is not authorized for this classroom.');
    }
    final updated = sub.copyWith(
      status: returnForCorrection ? SubmissionStatus.returned : SubmissionStatus.reviewed,
      marksAwarded: marksAwarded,
      facultyFeedback: feedback.trim(),
      gradePublished: publish,
    );
    _submissions[idx] = updated;
    await _persist();
    return updated;
  }

  @override
  String exportGradebookCsv({required String classroomId, required String facultyUid}) {
    final subs = submissionsForClassroom(classroomId: classroomId, facultyUid: facultyUid);
    final sb = StringBuffer();
    sb.writeln('SubmissionId,AssignmentId,StudentUid,StudentName,Status,Marks,Published,EngineVersion,SubmittedAt');
    for (final s in subs) {
      sb.writeln(
        '${s.id},${s.assignmentId},${s.studentUid},"${s.studentName}",${s.status.name},'
        '${s.marksAwarded ?? ''},${s.gradePublished},${s.snapshot.engineVersion},${s.submittedAt.toIso8601String()}',
      );
    }
    return sb.toString();
  }
}
