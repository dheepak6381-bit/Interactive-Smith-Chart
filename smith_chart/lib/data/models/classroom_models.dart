import 'package:smith_chart/features/virtual_lab/lab_session.dart';

enum SubmissionStatus { draft, submitted, reviewed, returned }

class Course {
  final String id;
  final String institutionId;
  final String name;
  final String code;
  final String department;
  final String semester;
  final String academicYear;
  final String facultyUid;
  final DateTime createdAt;

  const Course({
    required this.id,
    required this.institutionId,
    required this.name,
    required this.code,
    required this.department,
    required this.semester,
    required this.academicYear,
    required this.facultyUid,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'institutionId': institutionId,
        'name': name,
        'code': code,
        'department': department,
        'semester': semester,
        'academicYear': academicYear,
        'facultyUid': facultyUid,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Course.fromJson(Map<String, dynamic> json) => Course(
        id: json['id'] as String,
        institutionId: json['institutionId'] as String,
        name: json['name'] as String,
        code: json['code'] as String,
        department: (json['department'] as String?) ?? '',
        semester: (json['semester'] as String?) ?? '',
        academicYear: (json['academicYear'] as String?) ?? '',
        facultyUid: json['facultyUid'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

class ClassroomInvitation {
  final String code;
  final String classroomId;
  final String courseId;
  final String institutionId;
  final DateTime expiresAt;
  final bool revoked;
  final String createdByUid;

  const ClassroomInvitation({
    required this.code,
    required this.classroomId,
    required this.courseId,
    required this.institutionId,
    required this.expiresAt,
    this.revoked = false,
    required this.createdByUid,
  });

  bool isValidAt(DateTime now) => !revoked && now.isBefore(expiresAt);

  ClassroomInvitation copyWith({bool? revoked}) => ClassroomInvitation(
        code: code,
        classroomId: classroomId,
        courseId: courseId,
        institutionId: institutionId,
        expiresAt: expiresAt,
        revoked: revoked ?? this.revoked,
        createdByUid: createdByUid,
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'classroomId': classroomId,
        'courseId': courseId,
        'institutionId': institutionId,
        'expiresAt': expiresAt.toIso8601String(),
        'revoked': revoked,
        'createdByUid': createdByUid,
      };

  factory ClassroomInvitation.fromJson(Map<String, dynamic> json) => ClassroomInvitation(
        code: json['code'] as String,
        classroomId: json['classroomId'] as String,
        courseId: json['courseId'] as String,
        institutionId: json['institutionId'] as String,
        expiresAt: DateTime.parse(json['expiresAt'] as String),
        revoked: (json['revoked'] as bool?) ?? false,
        createdByUid: json['createdByUid'] as String,
      );
}

class Classroom {
  final String id;
  final String courseId;
  final String institutionId;
  final String sectionName;
  final String facultyUid;
  final bool archived;
  final List<String> enrolledStudentUids;
  final List<String> enrolledStudentNames;
  final ClassroomInvitation? activeInvitation;
  final DateTime createdAt;

  const Classroom({
    required this.id,
    required this.courseId,
    required this.institutionId,
    required this.sectionName,
    required this.facultyUid,
    this.archived = false,
    this.enrolledStudentUids = const [],
    this.enrolledStudentNames = const [],
    this.activeInvitation,
    required this.createdAt,
  });

  Classroom copyWith({
    bool? archived,
    List<String>? enrolledStudentUids,
    List<String>? enrolledStudentNames,
    ClassroomInvitation? activeInvitation,
    bool clearInvitation = false,
  }) =>
      Classroom(
        id: id,
        courseId: courseId,
        institutionId: institutionId,
        sectionName: sectionName,
        facultyUid: facultyUid,
        archived: archived ?? this.archived,
        enrolledStudentUids: enrolledStudentUids ?? this.enrolledStudentUids,
        enrolledStudentNames: enrolledStudentNames ?? this.enrolledStudentNames,
        activeInvitation: clearInvitation ? null : (activeInvitation ?? this.activeInvitation),
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'courseId': courseId,
        'institutionId': institutionId,
        'sectionName': sectionName,
        'facultyUid': facultyUid,
        'archived': archived,
        'enrolledStudentUids': enrolledStudentUids,
        'enrolledStudentNames': enrolledStudentNames,
        'activeInvitation': activeInvitation?.toJson(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory Classroom.fromJson(Map<String, dynamic> json) => Classroom(
        id: json['id'] as String,
        courseId: json['courseId'] as String,
        institutionId: json['institutionId'] as String,
        sectionName: json['sectionName'] as String,
        facultyUid: json['facultyUid'] as String,
        archived: (json['archived'] as bool?) ?? false,
        enrolledStudentUids: ((json['enrolledStudentUids'] as List?) ?? const []).map((e) => e.toString()).toList(),
        enrolledStudentNames: ((json['enrolledStudentNames'] as List?) ?? const []).map((e) => e.toString()).toList(),
        activeInvitation: json['activeInvitation'] is Map
            ? ClassroomInvitation.fromJson(Map<String, dynamic>.from(json['activeInvitation'] as Map))
            : null,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

class LabAssignment {
  final String id;
  final String courseId;
  final String classroomId;
  final String institutionId;
  final int experimentNumber;
  final String title;
  final String aim;
  final double z0Ohm;
  final double loadR;
  final double loadX;
  final double frequencyHz;
  final String requiredTopology;
  final String instructions;
  final double maxMarks;
  final double residualGammaTolerance;
  final DateTime deadline;
  final String rubric;
  final String createdByUid;

  const LabAssignment({
    required this.id,
    required this.courseId,
    required this.classroomId,
    required this.institutionId,
    required this.experimentNumber,
    required this.title,
    required this.aim,
    required this.z0Ohm,
    required this.loadR,
    required this.loadX,
    required this.frequencyHz,
    required this.requiredTopology,
    required this.instructions,
    required this.maxMarks,
    this.residualGammaTolerance = 0.05,
    required this.deadline,
    this.rubric = 'Circuit validity (50%), Observations (30%), Conclusion (20%)',
    required this.createdByUid,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'courseId': courseId,
        'classroomId': classroomId,
        'institutionId': institutionId,
        'experimentNumber': experimentNumber,
        'title': title,
        'aim': aim,
        'z0Ohm': z0Ohm,
        'loadR': loadR,
        'loadX': loadX,
        'frequencyHz': frequencyHz,
        'requiredTopology': requiredTopology,
        'instructions': instructions,
        'maxMarks': maxMarks,
        'residualGammaTolerance': residualGammaTolerance,
        'deadline': deadline.toIso8601String(),
        'rubric': rubric,
        'createdByUid': createdByUid,
      };

  factory LabAssignment.fromJson(Map<String, dynamic> json) => LabAssignment(
        id: json['id'] as String,
        courseId: json['courseId'] as String,
        classroomId: json['classroomId'] as String,
        institutionId: json['institutionId'] as String,
        experimentNumber: (json['experimentNumber'] as num).toInt(),
        title: json['title'] as String,
        aim: (json['aim'] as String?) ?? '',
        z0Ohm: (json['z0Ohm'] as num).toDouble(),
        loadR: (json['loadR'] as num).toDouble(),
        loadX: (json['loadX'] as num).toDouble(),
        frequencyHz: (json['frequencyHz'] as num).toDouble(),
        requiredTopology: (json['requiredTopology'] as String?) ?? 'Any valid matching network',
        instructions: (json['instructions'] as String?) ?? '',
        maxMarks: (json['maxMarks'] as num).toDouble(),
        residualGammaTolerance: (json['residualGammaTolerance'] as num?)?.toDouble() ?? 0.05,
        deadline: DateTime.parse(json['deadline'] as String),
        rubric: (json['rubric'] as String?) ?? '',
        createdByUid: json['createdByUid'] as String,
      );
}

class AssignmentSubmission {
  final String id;
  final String assignmentId;
  final String classroomId;
  final String studentUid;
  final String studentName;
  final SubmissionStatus status;
  final LabObservationSnapshot snapshot;
  final String studentConclusion;
  final DateTime submittedAt;
  final double? marksAwarded; // Faculty/backend only
  final String? facultyFeedback; // Faculty/backend only
  final bool gradePublished; // Faculty/backend only

  const AssignmentSubmission({
    required this.id,
    required this.assignmentId,
    required this.classroomId,
    required this.studentUid,
    required this.studentName,
    required this.status,
    required this.snapshot,
    required this.studentConclusion,
    required this.submittedAt,
    this.marksAwarded,
    this.facultyFeedback,
    this.gradePublished = false,
  });

  AssignmentSubmission copyWith({
    SubmissionStatus? status,
    double? marksAwarded,
    String? facultyFeedback,
    bool? gradePublished,
  }) =>
      AssignmentSubmission(
        id: id,
        assignmentId: assignmentId,
        classroomId: classroomId,
        studentUid: studentUid,
        studentName: studentName,
        status: status ?? this.status,
        snapshot: snapshot,
        studentConclusion: studentConclusion,
        submittedAt: submittedAt,
        marksAwarded: marksAwarded ?? this.marksAwarded,
        facultyFeedback: facultyFeedback ?? this.facultyFeedback,
        gradePublished: gradePublished ?? this.gradePublished,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'assignmentId': assignmentId,
        'classroomId': classroomId,
        'studentUid': studentUid,
        'studentName': studentName,
        'status': status.name,
        'snapshot': snapshot.toJson(),
        'studentConclusion': studentConclusion,
        'submittedAt': submittedAt.toIso8601String(),
        'marksAwarded': marksAwarded,
        'facultyFeedback': facultyFeedback,
        'gradePublished': gradePublished,
      };

  factory AssignmentSubmission.fromJson(Map<String, dynamic> json) => AssignmentSubmission(
        id: json['id'] as String,
        assignmentId: json['assignmentId'] as String,
        classroomId: json['classroomId'] as String,
        studentUid: json['studentUid'] as String,
        studentName: (json['studentName'] as String?) ?? 'Student',
        status: SubmissionStatus.values.firstWhere(
          (e) => e.name == json['status'],
          orElse: () => SubmissionStatus.submitted,
        ),
        snapshot: LabObservationSnapshot.fromJson(Map<String, dynamic>.from(json['snapshot'] as Map)),
        studentConclusion: (json['studentConclusion'] as String?) ?? '',
        submittedAt: DateTime.parse(json['submittedAt'] as String),
        marksAwarded: (json['marksAwarded'] as num?)?.toDouble(),
        facultyFeedback: json['facultyFeedback'] as String?,
        gradePublished: (json['gradePublished'] as bool?) ?? false,
      );
}

class ClassroomAnnouncement {
  final String id;
  final String classroomId;
  final String authorUid;
  final String message;
  final DateTime createdAt;

  const ClassroomAnnouncement({
    required this.id,
    required this.classroomId,
    required this.authorUid,
    required this.message,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'classroomId': classroomId,
        'authorUid': authorUid,
        'message': message,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ClassroomAnnouncement.fromJson(Map<String, dynamic> json) => ClassroomAnnouncement(
        id: json['id'] as String,
        classroomId: json['classroomId'] as String,
        authorUid: json['authorUid'] as String,
        message: json['message'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
