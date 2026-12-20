import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:smith_chart/data/models/classroom_models.dart';
import 'package:smith_chart/data/repositories/classroom_repository.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';

/// Explicit runtime backend environment indicator.
enum BackendEnvironment {
  localDemo,
  emulator,
  staging,
  production,
  offline,
}

extension BackendEnvironmentLabel on BackendEnvironment {
  String get label {
    switch (this) {
      case BackendEnvironment.localDemo:
        return 'Local Demo (Not Synced)';
      case BackendEnvironment.emulator:
        return 'Firebase Emulator (demo-smith-chart)';
      case BackendEnvironment.staging:
        return 'Staging';
      case BackendEnvironment.production:
        return 'Production';
      case BackendEnvironment.offline:
        return 'Offline';
    }
  }
}

/// Independent Firestore + Cloud Functions implementation of [ClassroomRepository].
///
/// Key release-blocker guarantees:
/// - `load()` is strictly idempotent (never creates duplicate subscriptions).
/// - Per-assignment submission & grade listeners are tracked by key so updates
///   never duplicate listeners or leak subscriptions.
/// - `_publishedGrades` are stored independently from submission snapshots and
///   merged on read regardless of listener event order.
/// - Clears all in-memory data and cancels subscriptions on sign-out / account switch.
/// - Zero `SharedPreferences` imports and zero local fallback.
class FirestoreClassroomRepository extends ClassroomRepository {
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;
  final FirebaseAuth _auth;
  final BackendEnvironment environment;

  final List<Course> _courses = [];
  final List<Classroom> _classrooms = [];
  final List<LabAssignment> _assignments = [];
  final List<AssignmentSubmission> _submissions = [];
  final List<ClassroomAnnouncement> _announcements = [];

  /// Independent grade map keyed by `'${assignmentId}__${studentUid}'` so
  /// published grades merge reliably regardless of listener event order.
  final Map<String, Map<String, dynamic>> _publishedGrades = {};

  bool _loaded = false;
  bool _loadStarted = false;
  String? lastError;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _membershipSub;
  final List<StreamSubscription<dynamic>> _courseSubs = [];
  final Map<String, StreamSubscription<dynamic>> _sectionAssignListeners = {};
  final Map<String, StreamSubscription<dynamic>> _sectionAnnListeners = {};
  final Map<String, StreamSubscription<dynamic>> _assignmentSubListeners = {};
  final Map<String, StreamSubscription<dynamic>> _assignmentGradeListeners = {};

  FirestoreClassroomRepository({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
    FirebaseAuth? auth,
    this.environment = BackendEnvironment.emulator,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instance,
        _auth = auth ?? FirebaseAuth.instance;

  @override
  bool get isLoaded => _loaded;

  @override
  bool get isConnectedMode => true;

  @override
  String get environmentLabel => environment.label;

  CollectionReference<Map<String, dynamic>> _coursesRef(String institutionId) =>
      _firestore.collection('institutions').doc(institutionId).collection('courses');

  static String _gradeKey(String assignmentId, String studentUid) => '${assignmentId}__$studentUid';

  static String _toIso(dynamic value) {
    if (value is Timestamp) return value.toDate().toIso8601String();
    if (value is DateTime) return value.toIso8601String();
    if (value is String && value.isNotEmpty) return value;
    return DateTime.now().toIso8601String();
  }

  Map<String, dynamic> _normalizeDoc(String id, Map<String, dynamic> raw, {String? institutionId}) {
    final copy = Map<String, dynamic>.from(raw);
    copy['id'] = id;
    if (institutionId != null) copy['institutionId'] = institutionId;
    if (copy.containsKey('createdAt')) copy['createdAt'] = _toIso(copy['createdAt']);
    if (copy.containsKey('deadline')) copy['deadline'] = _toIso(copy['deadline']);
    if (copy.containsKey('submittedAt')) copy['submittedAt'] = _toIso(copy['submittedAt']);
    return copy;
  }

  void _requireConnectedIdentity(String uid, String institutionId) {
    if (uid.trim().isEmpty) {
      throw const AuthorizationException('Authenticated Firebase UID is required in connected mode.');
    }
    if (institutionId.trim().isEmpty || institutionId == 'local_institution') {
      throw const AuthorizationException('Valid trusted institutionId is required in connected mode.');
    }
  }

  void _cancelCourseAndChildListeners() {
    for (final s in _courseSubs) {
      s.cancel();
    }
    _courseSubs.clear();
    for (final s in _sectionAssignListeners.values) {
      s.cancel();
    }
    _sectionAssignListeners.clear();
    for (final s in _sectionAnnListeners.values) {
      s.cancel();
    }
    _sectionAnnListeners.clear();
    for (final s in _assignmentSubListeners.values) {
      s.cancel();
    }
    _assignmentSubListeners.clear();
    for (final s in _assignmentGradeListeners.values) {
      s.cancel();
    }
    _assignmentGradeListeners.clear();
  }

  void _clearAllState() {
    _cancelCourseAndChildListeners();
    _courses.clear();
    _classrooms.clear();
    _assignments.clear();
    _submissions.clear();
    _announcements.clear();
    _publishedGrades.clear();
    lastError = null;
  }

  /// Idempotent real-time membership-scoped hydration.
  @override
  Future<void> load() async {
    if (_loadStarted) return;
    _loadStarted = true;
    _authSub = _auth.authStateChanges().listen((user) {
      _membershipSub?.cancel();
      _clearAllState();
      if (user == null || user.isAnonymous) {
        _loaded = true;
        notifyListeners();
        return;
      }
      _loaded = false;
      notifyListeners();
      _subscribeToMemberships(user.uid);
    });
  }

  void _subscribeToMemberships(String uid) {
    _membershipSub = _firestore
        .collection('users')
        .doc(uid)
        .collection('memberships')
        .where('active', isEqualTo: true)
        .snapshots()
        .listen(
      (snap) {
        _cancelCourseAndChildListeners();
        _courses.clear();
        _classrooms.clear();
        _assignments.clear();
        _submissions.clear();
        _announcements.clear();
        _publishedGrades.clear();

        if (snap.docs.isEmpty) {
          _loaded = true;
          notifyListeners();
          return;
        }

        for (final m in snap.docs) {
          final data = m.data();
          final instId = data['institutionId'] as String?;
          final courseId = (data['courseId'] as String?) ?? m.id;
          final isInstructor = data['courseRole'] == 'instructor';
          if (instId == null || instId.isEmpty) continue;
          _subscribeCourse(institutionId: instId, courseId: courseId, uid: uid, isInstructor: isInstructor);
        }
        _loaded = true;
        notifyListeners();
      },
      onError: (Object err) {
        lastError = err.toString();
        _loaded = true;
        notifyListeners();
      },
    );
  }

  void _subscribeCourse({
    required String institutionId,
    required String courseId,
    required String uid,
    required bool isInstructor,
  }) {
    final cRef = _coursesRef(institutionId).doc(courseId);

    _courseSubs.add(cRef.snapshots().listen(
      (doc) {
        if (!doc.exists || doc.data() == null) {
          _courses.removeWhere((x) => x.id == courseId);
        } else {
          final course = Course.fromJson(_normalizeDoc(doc.id, doc.data()!, institutionId: institutionId));
          _upsert(_courses, course, (x) => x.id == course.id);
        }
        notifyListeners();
      },
      onError: (Object err) {
        lastError = err.toString();
        notifyListeners();
      },
    ));

    final classroomsQuery = isInstructor
        ? cRef.collection('classrooms')
        : cRef.collection('classrooms').where('enrolledStudentUids', arrayContains: uid);

    _courseSubs.add(classroomsQuery.snapshots().listen(
      (qs) {
        _classrooms.removeWhere((x) => x.courseId == courseId && x.institutionId == institutionId);
        for (final d in qs.docs) {
          _classrooms.add(Classroom.fromJson(_normalizeDoc(d.id, d.data(), institutionId: institutionId)));
        }
        if (!isInstructor) {
          _reconcileStudentSectionListeners(
            cRef: cRef,
            institutionId: institutionId,
            courseId: courseId,
            uid: uid,
            enrolledClassroomIds: qs.docs.map((d) => d.id).toSet(),
          );
        }
        notifyListeners();
      },
      onError: (Object err) {
        lastError = err.toString();
        notifyListeners();
      },
    ));

    if (isInstructor) {
      _courseSubs.add(cRef.collection('announcements').snapshots().listen(
        (qs) {
          final clsIds = _classrooms.where((c) => c.courseId == courseId).map((c) => c.id).toSet();
          _announcements.removeWhere((x) => clsIds.contains(x.classroomId));
          for (final d in qs.docs) {
            _announcements.add(ClassroomAnnouncement.fromJson(_normalizeDoc(d.id, d.data())));
          }
          notifyListeners();
        },
        onError: (Object err) {
          lastError = err.toString();
          notifyListeners();
        },
      ));

      _courseSubs.add(cRef.collection('assignments').snapshots().listen(
        (qs) => _handleAssignmentsSnapshot(
          cRef: cRef,
          qs: qs,
          institutionId: institutionId,
          courseId: courseId,
          uid: uid,
          isInstructor: true,
        ),
        onError: (Object err) {
          lastError = err.toString();
          notifyListeners();
        },
      ));
    }
  }

  void _reconcileStudentSectionListeners({
    required DocumentReference<Map<String, dynamic>> cRef,
    required String institutionId,
    required String courseId,
    required String uid,
    required Set<String> enrolledClassroomIds,
  }) {
    final prefix = '${courseId}__';
    final staleSections = _sectionAssignListeners.keys
        .where((k) => k.startsWith(prefix) && !enrolledClassroomIds.contains(k.substring(prefix.length)))
        .toList();
    for (final k in staleSections) {
      final clsId = k.substring(prefix.length);
      _sectionAssignListeners.remove(k)?.cancel();
      _sectionAnnListeners.remove(k)?.cancel();
      _assignments.removeWhere((a) => a.classroomId == clsId);
      _announcements.removeWhere((a) => a.classroomId == clsId);
    }

    for (final cid in enrolledClassroomIds) {
      final secKey = '$prefix$cid';
      if (!_sectionAnnListeners.containsKey(secKey)) {
        _sectionAnnListeners[secKey] = cRef
            .collection('announcements')
            .where('classroomId', isEqualTo: cid)
            .snapshots()
            .listen(
          (qs) {
            _announcements.removeWhere((x) => x.classroomId == cid);
            for (final d in qs.docs) {
              _announcements.add(ClassroomAnnouncement.fromJson(_normalizeDoc(d.id, d.data())));
            }
            notifyListeners();
          },
          onError: (Object err) {
            lastError = err.toString();
            notifyListeners();
          },
        );
      }
      if (!_sectionAssignListeners.containsKey(secKey)) {
        _sectionAssignListeners[secKey] = cRef
            .collection('assignments')
            .where('classroomId', isEqualTo: cid)
            .snapshots()
            .listen(
          (qs) => _handleAssignmentsSnapshot(
            cRef: cRef,
            qs: qs,
            institutionId: institutionId,
            courseId: courseId,
            uid: uid,
            isInstructor: false,
            scopedClassroomId: cid,
          ),
          onError: (Object err) {
            lastError = err.toString();
            notifyListeners();
          },
        );
      }
    }
  }

  void _handleAssignmentsSnapshot({
    required DocumentReference<Map<String, dynamic>> cRef,
    required QuerySnapshot<Map<String, dynamic>> qs,
    required String institutionId,
    required String courseId,
    required String uid,
    required bool isInstructor,
    String? scopedClassroomId,
  }) {
    final activeIds = qs.docs.map((d) => d.id).toSet();
    _assignments.removeWhere((x) =>
        (scopedClassroomId != null ? x.classroomId == scopedClassroomId : x.courseId == courseId) &&
        !activeIds.contains(x.id));

    if (scopedClassroomId == null) {
      final staleKeys = _assignmentSubListeners.keys
          .where((k) => k.startsWith('${courseId}__') && !activeIds.contains(k.split('__').last))
          .toList();
      for (final k in staleKeys) {
        _assignmentSubListeners.remove(k)?.cancel();
        _assignmentGradeListeners.remove(k)?.cancel();
      }
    }

    for (final d in qs.docs) {
      final asg = LabAssignment.fromJson(_normalizeDoc(d.id, d.data(), institutionId: institutionId));
      _upsert(_assignments, asg, (x) => x.id == asg.id);

      final listenerKey = '${courseId}__${d.id}';
      if (_assignmentSubListeners.containsKey(listenerKey)) continue;

      final aRef = cRef.collection('assignments').doc(d.id);
      if (isInstructor) {
        _assignmentSubListeners[listenerKey] = aRef.collection('submissions').snapshots().listen(
          (subQs) {
            _submissions.removeWhere((x) => x.assignmentId == d.id);
            for (final sd in subQs.docs) {
              _submissions.add(AssignmentSubmission.fromJson(_normalizeDoc(sd.id, sd.data())));
            }
            notifyListeners();
          },
          onError: (Object err) {
            lastError = err.toString();
            notifyListeners();
          },
        );
        _assignmentGradeListeners[listenerKey] = aRef.collection('publishedGrades').snapshots().listen(
          (gQs) {
            for (final gd in gQs.docs) {
              _publishedGrades[_gradeKey(d.id, gd.id)] = gd.data();
            }
            notifyListeners();
          },
          onError: (Object err) {
            lastError = err.toString();
            notifyListeners();
          },
        );
      } else {
        _assignmentSubListeners[listenerKey] = aRef.collection('submissions').doc(uid).snapshots().listen(
          (sd) {
            _submissions.removeWhere((x) => x.assignmentId == d.id && x.studentUid == uid);
            if (sd.exists && sd.data() != null) {
              _submissions.add(AssignmentSubmission.fromJson(_normalizeDoc(sd.id, sd.data()!)));
            }
            notifyListeners();
          },
          onError: (Object err) {
            lastError = err.toString();
            notifyListeners();
          },
        );
        _assignmentGradeListeners[listenerKey] = aRef.collection('publishedGrades').doc(uid).snapshots().listen(
          (gd) {
            final gKey = _gradeKey(d.id, uid);
            if (gd.exists && gd.data() != null && gd.data()!['gradePublished'] == true) {
              _publishedGrades[gKey] = gd.data()!;
            } else {
              _publishedGrades.remove(gKey);
            }
            notifyListeners();
          },
          onError: (Object err) {
            lastError = err.toString();
            notifyListeners();
          },
        );
      }
    }
    notifyListeners();
  }

  /// Merges independent `_publishedGrades` map onto a submission regardless of
  /// listener arrival order.
  AssignmentSubmission _mergeGrade(AssignmentSubmission sub) {
    final g = _publishedGrades[_gradeKey(sub.assignmentId, sub.studentUid)];
    if (g == null || g['gradePublished'] != true) return sub;
    return sub.copyWith(
      marksAwarded: (g['marksAwarded'] as num?)?.toDouble(),
      facultyFeedback: g['facultyFeedback'] as String?,
      gradePublished: true,
      status: SubmissionStatus.reviewed,
    );
  }

  void _upsert<T>(List<T> list, T item, bool Function(T existing) match) {
    final idx = list.indexWhere(match);
    if (idx >= 0) {
      list[idx] = item;
    } else {
      list.add(item);
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _membershipSub?.cancel();
    _cancelCourseAndChildListeners();
    super.dispose();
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
    final cls = _classrooms.where((c) => c.id == classroomId).firstOrNull;
    if (cls == null || cls.facultyUid != facultyUid) {
      throw const AuthorizationException('Faculty is not authorized for this classroom.');
    }
    return _submissions.where((s) => s.classroomId == classroomId).map(_mergeGrade).toList();
  }

  @override
  List<AssignmentSubmission> submissionsForStudent(String studentUid) =>
      _submissions.where((s) => s.studentUid == studentUid).map(_mergeGrade).toList();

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
    _requireConnectedIdentity(facultyUid, institutionId);
    if (!isFacultyRole) {
      throw const AuthorizationException('Only authorized faculty can create courses.');
    }
    final courseId = 'crs_${DateTime.now().microsecondsSinceEpoch}';
    await _functions.httpsCallable('createCourse').call({
      'institutionId': institutionId,
      'courseId': courseId,
      'code': code.trim(),
      'name': name.trim(),
      'department': department.trim(),
      'semester': semester.trim(),
      'academicYear': academicYear.trim(),
    });
    final course = Course(
      id: courseId,
      institutionId: institutionId,
      name: name.trim(),
      code: code.trim(),
      department: department.trim(),
      semester: semester.trim(),
      academicYear: academicYear.trim(),
      facultyUid: facultyUid,
      createdAt: DateTime.now(),
    );
    _upsert(_courses, course, (x) => x.id == course.id);
    notifyListeners();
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
    _requireConnectedIdentity(facultyUid, institutionId);
    if (!isFacultyRole) {
      throw const AuthorizationException('Only authorized faculty can create classrooms.');
    }
    final clsId = 'cls_${DateTime.now().microsecondsSinceEpoch}';
    await _functions.httpsCallable('createClassroom').call({
      'institutionId': institutionId,
      'courseId': courseId,
      'classroomId': clsId,
      'sectionName': sectionName.trim(),
    });
    final cls = Classroom(
      id: clsId,
      courseId: courseId,
      institutionId: institutionId,
      sectionName: sectionName.trim(),
      facultyUid: facultyUid,
      createdAt: DateTime.now(),
    );
    _upsert(_classrooms, cls, (x) => x.id == cls.id);
    notifyListeners();
    return cls;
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
    final res = await _functions.httpsCallable('generateInvitation').call({
      'institutionId': cls.institutionId,
      'courseId': cls.courseId,
      'classroomId': cls.id,
      'validDays': validFor.inDays.clamp(1, 30),
    });
    final data = Map<String, dynamic>.from(res.data as Map);
    final inv = ClassroomInvitation(
      code: data['code'] as String,
      classroomId: cls.id,
      courseId: cls.courseId,
      institutionId: cls.institutionId,
      expiresAt: DateTime.parse(data['expiresAt'] as String),
      createdByUid: facultyUid,
    );
    _classrooms[idx] = cls.copyWith(activeInvitation: inv);
    notifyListeners();
    return inv;
  }

  @override
  Future<void> revokeInvitation({required String classroomId, required String facultyUid}) async {
    final idx = _classrooms.indexWhere((c) => c.id == classroomId);
    if (idx < 0 || _classrooms[idx].facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to revoke invitations for this classroom.');
    }
    final cls = _classrooms[idx];
    if (cls.activeInvitation == null) return;
    await _functions.httpsCallable('revokeInvitation').call({
      'institutionId': cls.institutionId,
      'courseId': cls.courseId,
      'code': cls.activeInvitation!.code,
    });
    _classrooms[idx] = cls.copyWith(activeInvitation: cls.activeInvitation!.copyWith(revoked: true));
    notifyListeners();
  }

  @override
  Future<void> archiveClassroom({required String classroomId, required String facultyUid}) async {
    final idx = _classrooms.indexWhere((c) => c.id == classroomId);
    if (idx < 0 || _classrooms[idx].facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to archive this classroom.');
    }
    final cls = _classrooms[idx];
    await _coursesRef(cls.institutionId)
        .doc(cls.courseId)
        .collection('classrooms')
        .doc(cls.id)
        .update({'archived': true});
    _classrooms[idx] = cls.copyWith(archived: true);
    notifyListeners();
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
    final cls = _classrooms.where((c) => c.id == classroomId).firstOrNull;
    if (cls == null || cls.facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to create assignments in this classroom.');
    }
    final effectiveDeadline = deadline ?? DateTime.now().add(const Duration(days: 7));
    final asgId = 'asg_${DateTime.now().microsecondsSinceEpoch}';
    final asg = LabAssignment(
      id: asgId,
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
      deadline: effectiveDeadline,
      createdByUid: facultyUid,
    );
    await _functions.httpsCallable('createAssignment').call({
      ...asg.toJson(),
      'assignmentId': asgId,
    });
    _upsert(_assignments, asg, (x) => x.id == asg.id);
    notifyListeners();
    return asg;
  }

  @override
  Future<void> postAnnouncement({
    required String classroomId,
    required String facultyUid,
    required String message,
  }) async {
    final cls = _classrooms.where((c) => c.id == classroomId).firstOrNull;
    if (cls == null || cls.facultyUid != facultyUid) {
      throw const AuthorizationException('Not authorized to post announcements in this classroom.');
    }
    final annId = 'ann_${DateTime.now().microsecondsSinceEpoch}';
    final ann = ClassroomAnnouncement(
      id: annId,
      classroomId: classroomId,
      authorUid: facultyUid,
      message: message.trim(),
      createdAt: DateTime.now(),
    );
    await _coursesRef(cls.institutionId)
        .doc(cls.courseId)
        .collection('announcements')
        .doc(annId)
        .set(ann.toJson());
    _upsert(_announcements, ann, (x) => x.id == ann.id);
    notifyListeners();
  }

  @override
  Future<Classroom> joinClassroomWithCode({
    required String inviteCode,
    required String studentUid,
    required String studentName,
    DateTime? now,
  }) async {
    final res = await _functions.httpsCallable('redeemInvitation').call({
      'code': inviteCode.trim().toUpperCase(),
      'studentName': studentName,
    });
    await _auth.currentUser?.getIdToken(true);

    final data = Map<String, dynamic>.from(res.data as Map);
    final clsMap = Map<String, dynamic>.from(data['classroom'] as Map);
    final cls = Classroom.fromJson(
      _normalizeDoc(clsMap['id'] as String, clsMap, institutionId: data['institutionId'] as String?),
    );
    _upsert(_classrooms, cls, (x) => x.id == cls.id);
    notifyListeners();
    return cls;
  }

  @override
  Future<AssignmentSubmission> submitAssignment({
    required String assignmentId,
    required String studentUid,
    required String studentName,
    required LabObservationSnapshot snapshot,
    required String studentConclusion,
  }) async {
    final asg = _assignments.where((a) => a.id == assignmentId).firstOrNull;
    if (asg == null) {
      throw const AuthorizationException('Assignment not found in active remote session.');
    }
    await _functions.httpsCallable('submitAssignment').call({
      'institutionId': asg.institutionId,
      'courseId': asg.courseId,
      'assignmentId': asg.id,
      'classroomId': asg.classroomId,
      'studentName': studentName,
      'status': SubmissionStatus.submitted.name,
      'snapshot': snapshot.toJson(),
      'studentConclusion': studentConclusion.trim(),
    });
    final sub = AssignmentSubmission(
      id: studentUid,
      assignmentId: asg.id,
      classroomId: asg.classroomId,
      studentUid: studentUid,
      studentName: studentName,
      status: SubmissionStatus.submitted,
      snapshot: snapshot,
      studentConclusion: studentConclusion.trim(),
      submittedAt: DateTime.now(),
      gradePublished: false,
    );
    _upsert(_submissions, sub, (x) => x.assignmentId == sub.assignmentId && x.studentUid == sub.studentUid);
    notifyListeners();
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
    final cls = _classrooms.where((c) => c.id == sub.classroomId).firstOrNull;
    if (cls == null || cls.facultyUid != facultyUid) {
      throw const AuthorizationException('Faculty is not authorized for this classroom.');
    }

    if (publish) {
      await _functions.httpsCallable('publishGrade').call({
        'institutionId': cls.institutionId,
        'courseId': cls.courseId,
        'assignmentId': sub.assignmentId,
        'studentUid': sub.studentUid,
        'marksAwarded': marksAwarded,
        'feedback': feedback.trim(),
      });
      _publishedGrades[_gradeKey(sub.assignmentId, sub.studentUid)] = {
        'marksAwarded': marksAwarded,
        'facultyFeedback': feedback.trim(),
        'gradePublished': true,
      };
    } else if (returnForCorrection) {
      await _functions.httpsCallable('returnSubmission').call({
        'institutionId': cls.institutionId,
        'courseId': cls.courseId,
        'assignmentId': sub.assignmentId,
        'studentUid': sub.studentUid,
        'reason': feedback.trim(),
      });
      final returnedSub = sub.copyWith(status: SubmissionStatus.returned);
      _submissions[idx] = returnedSub;
      notifyListeners();
      return returnedSub;
    } else {
      await _functions.httpsCallable('draftEvaluation').call({
        'institutionId': cls.institutionId,
        'courseId': cls.courseId,
        'assignmentId': sub.assignmentId,
        'studentUid': sub.studentUid,
        'marksAwarded': marksAwarded,
        'privateNotes': feedback.trim(),
      });
    }

    final updated = _mergeGrade(sub);
    _submissions[idx] = updated;
    notifyListeners();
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
