import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/data/models/classroom_models.dart';
import 'package:smith_chart/data/repositories/classroom_repository.dart';
import 'package:smith_chart/features/classroom/classroom_presenter_page.dart';
import 'package:smith_chart/features/virtual_lab/virtual_lab_page.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/utils/file_manager.dart';

/// Classroom-scoped Faculty Workspace — ZERO legacy global Firestore queries
/// and ZERO mock statistics.
class FacultyDashboard extends StatefulWidget {
  final VoidCallback onEnterLab;

  const FacultyDashboard({required this.onEnterLab, super.key});

  @override
  State<FacultyDashboard> createState() => _FacultyDashboardState();
}

class _FacultyDashboardState extends State<FacultyDashboard> {
  int _selectedTab = 0;
  String? _selectedClassroomId;

  /// Always uses trusted Firebase Auth UID (never display name).
  String _facultyUid(AuthState auth) => auth.uid ?? '';
  String _instId(AuthState auth, ClassroomRepository repo) {
    if (repo.isConnectedMode) return auth.institutionId ?? '';
    return auth.institutionId ?? 'local_institution';
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthState>(context);
    final repo = Provider.of<ClassroomRepository>(context);
    final circuitState = Provider.of<CircuitState>(context, listen: false);

    if (!auth.isFacultyOrAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Access Denied')),
        body: const Center(
          child: Text('Faculty or Institution Administrator authorization is required.'),
        ),
      );
    }

    final facultyUid = _facultyUid(auth);
    final instId = _instId(auth, repo);
    final courses = repo.coursesForFaculty(facultyUid: facultyUid, institutionId: instId);
    final classrooms = repo.classroomsForFaculty(facultyUid: facultyUid, institutionId: instId);

    if (_selectedClassroomId == null && classrooms.isNotEmpty) {
      _selectedClassroomId = classrooms.first.id;
    }

    final destinations = const [
      NavigationRailDestination(icon: Icon(Icons.dashboard), label: Text('Overview')),
      NavigationRailDestination(icon: Icon(Icons.menu_book), label: Text('Courses')),
      NavigationRailDestination(icon: Icon(Icons.groups), label: Text('Classrooms')),
      NavigationRailDestination(icon: Icon(Icons.assignment), label: Text('Assignments')),
      NavigationRailDestination(icon: Icon(Icons.inbox), label: Text('Submissions')),
      NavigationRailDestination(icon: Icon(Icons.grade), label: Text('Gradebook')),
    ];

    Widget content;
    switch (_selectedTab) {
      case 0:
        content = _buildOverview(courses, classrooms, repo, facultyUid);
        break;
      case 1:
        content = _buildCourses(courses, repo, facultyUid, instId);
        break;
      case 2:
        content = _buildClassrooms(courses, classrooms, repo, facultyUid, instId);
        break;
      case 3:
        content = _buildAssignments(classrooms, repo, facultyUid);
        break;
      case 4:
        content = _buildSubmissions(classrooms, repo, facultyUid, circuitState);
        break;
      default:
        content = _buildGradebook(classrooms, repo, facultyUid);
    }

    final mobileLabels = const [
      (Icons.dashboard, 'Overview'),
      (Icons.menu_book, 'Courses'),
      (Icons.groups, 'Classrooms'),
      (Icons.assignment, 'Assignments'),
      (Icons.inbox, 'Submissions'),
      (Icons.grade, 'Gradebook'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'SMITH CHART.IO 3.0 — Faculty',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.present_to_all),
            tooltip: 'Presentation Mode',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ClassroomPresenterPage(state: circuitState)),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.science),
            tooltip: 'Open RF Studio',
            onPressed: widget.onEnterLab,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign Out',
            onPressed: auth.logout,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 720) {
            return Row(
              children: [
                SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: IntrinsicHeight(
                      child: NavigationRail(
                        selectedIndex: _selectedTab,
                        onDestinationSelected: (i) => setState(() => _selectedTab = i),
                        labelType: NavigationRailLabelType.all,
                        destinations: destinations,
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            );
          }

          return Column(
            children: [
              SizedBox(
                height: 54,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: mobileLabels.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final item = mobileLabels[i];
                    return ChoiceChip(
                      avatar: Icon(item.$1, size: 16),
                      label: Text(item.$2),
                      selected: _selectedTab == i,
                      onSelected: (_) => setState(() => _selectedTab = i),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              Expanded(child: content),
            ],
          );
        },
      ),
    );
  }

  Widget _buildOverview(
    List<Course> courses,
    List<Classroom> classrooms,
    ClassroomRepository repo,
    String facultyUid,
  ) {
    int totalStudents = 0;
    int totalSubmissions = 0;
    for (final c in classrooms) {
      totalStudents += c.enrolledStudentUids.length;
      try {
        totalSubmissions += repo.submissionsForClassroom(classroomId: c.id, facultyUid: facultyUid).length;
      } catch (_) {}
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Classroom-Scoped Overview (Real Authorized Records Only)',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _metricCard('My Courses', '${courses.length}', Icons.menu_book, Colors.blue),
            _metricCard('My Classrooms', '${classrooms.length}', Icons.groups, Colors.teal),
            _metricCard('Enrolled Students', '$totalStudents', Icons.people, Colors.indigo),
            _metricCard('Submissions', '$totalSubmissions', Icons.inbox, Colors.orange),
          ],
        ),
        const SizedBox(height: 20),
        if (courses.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('No courses created yet'),
              subtitle: Text('Go to the Courses tab to create your first RF course and classroom section.'),
            ),
          ),
      ],
    );
  }

  Widget _metricCard(String label, String value, IconData icon, Color color) {
    return SizedBox(
      width: 240,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: color, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCourses(List<Course> courses, ClassroomRepository repo, String facultyUid, String instId) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('My Courses', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              onPressed: () => _showCreateCourseDialog(repo, facultyUid, instId),
              icon: const Icon(Icons.add),
              label: const Text('Create Course'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (courses.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No courses yet. Click "Create Course" to get started.'),
            ),
          )
        else
          ...courses.map((c) => Card(
                child: ListTile(
                  title: Text('${c.code} — ${c.name}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${c.department} | ${c.semester} | ${c.academicYear}'),
                ),
              )),
      ],
    );
  }

  Widget _buildClassrooms(
    List<Course> courses,
    List<Classroom> classrooms,
    ClassroomRepository repo,
    String facultyUid,
    String instId,
  ) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('My Classrooms & Invitations', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              onPressed: courses.isEmpty ? null : () => _showCreateClassroomDialog(courses, repo, facultyUid, instId),
              icon: const Icon(Icons.add),
              label: const Text('Create Classroom'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (classrooms.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No classrooms yet. Create a course first, then add a classroom section.'),
            ),
          )
        else
          ...classrooms.map((cls) {
            final inv = cls.activeInvitation;
            final invValid = inv != null && inv.isValidAt(DateTime.now());
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${cls.sectionName}${cls.archived ? " (Archived)" : ""}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    Text('Enrolled students: ${cls.enrolledStudentUids.length}'),
                    if (inv != null)
                      Text(
                        'Invite Code: ${inv.code} (${invValid ? "Active until ${inv.expiresAt.toLocal().toString().split(" ").first}" : "Expired / Revoked"})',
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: cls.archived
                              ? null
                              : () => repo.generateInvitation(classroomId: cls.id, facultyUid: facultyUid),
                          icon: const Icon(Icons.vpn_key),
                          label: const Text('Generate Invite Code'),
                        ),
                        if (invValid)
                          OutlinedButton.icon(
                            onPressed: () => repo.revokeInvitation(classroomId: cls.id, facultyUid: facultyUid),
                            icon: const Icon(Icons.block),
                            label: const Text('Revoke Invite'),
                          ),
                        if (!cls.archived)
                          TextButton.icon(
                            onPressed: () => repo.archiveClassroom(classroomId: cls.id, facultyUid: facultyUid),
                            icon: const Icon(Icons.archive),
                            label: const Text('Archive'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Classroom? _resolveActiveClassroom(List<Classroom> classrooms) {
    if (classrooms.isEmpty) return null;
    return classrooms.where((c) => c.id == _selectedClassroomId).firstOrNull ??
        classrooms.first;
  }

  Widget _classroomSelector(List<Classroom> classrooms, Classroom activeCls) {
    if (classrooms.length <= 1) {
      return Text(
        'Section: ${activeCls.sectionName}',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: activeCls.id,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Active Classroom Section',
        isDense: true,
      ),
      items: classrooms
          .map(
            (c) => DropdownMenuItem(
              value: c.id,
              child: Text(
                '${c.sectionName} (${c.enrolledStudentUids.length} enrolled)',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: (v) {
        if (v != null) setState(() => _selectedClassroomId = v);
      },
    );
  }

  Widget _buildAssignments(List<Classroom> classrooms, ClassroomRepository repo, String facultyUid) {
    final activeCls = _resolveActiveClassroom(classrooms);
    final assignments = activeCls == null ? const <LabAssignment>[] : repo.assignmentsForClassroom(activeCls.id);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Laboratory Assignments', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              onPressed: activeCls == null ? null : () => _showCreateAssignmentDialog(activeCls, repo, facultyUid),
              icon: const Icon(Icons.add),
              label: const Text('Assign Experiment'),
            ),
          ],
        ),
        if (activeCls != null) ...[
          const SizedBox(height: 10),
          _classroomSelector(classrooms, activeCls),
        ],
        const SizedBox(height: 12),
        if (assignments.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No assignments created for this classroom yet.'),
            ),
          )
        else
          ...assignments.map((a) => Card(
                child: ListTile(
                  title: Text('Exp ${a.experimentNumber}: ${a.title}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    'Z₀=${a.z0Ohm} Ω | Z_L=${a.loadR}+j${a.loadX} Ω | f=${UnitConverter.formatFrequency(a.frequencyHz)} | '
                    'Max Marks: ${a.maxMarks}',
                  ),
                ),
              )),
      ],
    );
  }

  Widget _buildSubmissions(
    List<Classroom> classrooms,
    ClassroomRepository repo,
    String facultyUid,
    CircuitState circuitState,
  ) {
    final activeCls = _resolveActiveClassroom(classrooms);
    if (activeCls == null) {
      return const Center(child: Text('Create a classroom first to review submissions.'));
    }
    final subs = repo.submissionsForClassroom(classroomId: activeCls.id, facultyUid: facultyUid);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Student Submissions & Circuit Replay',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        _classroomSelector(classrooms, activeCls),
        const SizedBox(height: 12),
        if (subs.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No submissions received yet.'),
            ),
          )
        else
          ...subs.map((sub) {
            final verified = repo.verifySubmittedCircuit(sub);
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${sub.studentName} — Status: ${sub.status.name.toUpperCase()}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Submitted Z_in: ${sub.snapshot.inputImpedanceText} | '
                      'Engine-Verified |Γ|: ${verified.reflection.magnitude.format(decimals: 4)} | '
                      'Marks: ${sub.marksAwarded ?? "Ungraded"} ${sub.gradePublished ? "(Published)" : ""}',
                      style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            final elems = sub.snapshot.circuitElementsJson
                                .map((j) => CircuitElement.fromJson(j))
                                .toList();
                            circuitState.updateFrequency(sub.snapshot.frequencyHz);
                            circuitState.loadLabQuestion(sub.snapshot.z0Ohm, elems);
                            widget.onEnterLab();
                          },
                          child: const Text('Replay'),
                        ),
                        ElevatedButton(
                          onPressed: () => _showGradeDialog(sub, repo, facultyUid),
                          child: const Text('Grade'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildGradebook(List<Classroom> classrooms, ClassroomRepository repo, String facultyUid) {
    final activeCls = _resolveActiveClassroom(classrooms);
    if (activeCls == null) {
      return const Center(child: Text('No classrooms available.'));
    }
    final subs = repo.submissionsForClassroom(classroomId: activeCls.id, facultyUid: facultyUid);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Gradebook — ${activeCls.sectionName}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ElevatedButton.icon(
              onPressed: subs.isEmpty
                  ? null
                  : () {
                      final csv = repo.exportGradebookCsv(classroomId: activeCls.id, facultyUid: facultyUid);
                      FileManager.downloadBytes(utf8.encode(csv), 'gradebook_${activeCls.sectionName}.csv',
                          mimeType: 'text/csv');
                    },
              icon: const Icon(Icons.download),
              label: const Text('Export CSV'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _classroomSelector(classrooms, activeCls),
        const SizedBox(height: 12),
        if (subs.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(24), child: Text('No graded submissions yet.')))
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Student')),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('Marks')),
                DataColumn(label: Text('Published')),
              ],
              rows: subs
                  .map((s) => DataRow(cells: [
                        DataCell(Text(s.studentName)),
                        DataCell(Text(s.status.name)),
                        DataCell(Text(s.marksAwarded?.toStringAsFixed(1) ?? '-')),
                        DataCell(Text(s.gradePublished ? 'Yes' : 'No')),
                      ]))
                  .toList(),
            ),
          ),
      ],
    );
  }

  void _showCreateCourseDialog(ClassroomRepository repo, String facultyUid, String instId) {
    final nameCtrl = TextEditingController(text: 'Transmission Line Theory');
    final codeCtrl = TextEditingController(text: 'EC301');
    final deptCtrl = TextEditingController(text: 'ECE');
    final semCtrl = TextEditingController(text: 'Semester 5');
    final yrCtrl = TextEditingController(text: '2026-27');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Course'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Course Name')),
              const SizedBox(height: 8),
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Course Code')),
              const SizedBox(height: 8),
              TextField(controller: deptCtrl, decoration: const InputDecoration(labelText: 'Department')),
              const SizedBox(height: 8),
              TextField(controller: semCtrl, decoration: const InputDecoration(labelText: 'Semester')),
              const SizedBox(height: 8),
              TextField(controller: yrCtrl, decoration: const InputDecoration(labelText: 'Academic Year')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              await repo.createCourse(
                institutionId: instId,
                facultyUid: facultyUid,
                isFacultyRole: true,
                name: nameCtrl.text,
                code: codeCtrl.text,
                department: deptCtrl.text,
                semester: semCtrl.text,
                academicYear: yrCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showCreateClassroomDialog(
    List<Course> courses,
    ClassroomRepository repo,
    String facultyUid,
    String instId,
  ) {
    String selectedCourseId = courses.first.id;
    final sectionCtrl = TextEditingController(text: 'Section A');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Classroom'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedCourseId,
                isExpanded: true,
                items: courses.map((c) => DropdownMenuItem(value: c.id, child: Text('${c.code} — ${c.name}', overflow: TextOverflow.ellipsis))).toList(),
                onChanged: (v) => selectedCourseId = v ?? courses.first.id,
                decoration: const InputDecoration(labelText: 'Course'),
              ),
              const SizedBox(height: 8),
              TextField(controller: sectionCtrl, decoration: const InputDecoration(labelText: 'Section Name')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final cls = await repo.createClassroom(
                courseId: selectedCourseId,
                institutionId: instId,
                facultyUid: facultyUid,
                isFacultyRole: true,
                sectionName: sectionCtrl.text,
              );
              setState(() => _selectedClassroomId = cls.id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showCreateAssignmentDialog(Classroom cls, ClassroomRepository repo, String facultyUid) {
    LabExperiment selectedExp = virtualLabExperiments[9]; // Default Exp 10 Single Stub
    final marksCtrl = TextEditingController(text: '100');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Virtual Experiment'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: selectedExp.number,
                isExpanded: true,
                items: virtualLabExperiments
                    .map((e) => DropdownMenuItem(value: e.number, child: Text('Exp ${e.number}: ${e.title}')))
                    .toList(),
                onChanged: (n) {
                  selectedExp = virtualLabExperiments.firstWhere((e) => e.number == n);
                },
                decoration: const InputDecoration(labelText: 'Experiment'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: marksCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Maximum Marks'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              await repo.createAssignment(
                classroomId: cls.id,
                facultyUid: facultyUid,
                experimentNumber: selectedExp.number,
                title: selectedExp.title,
                aim: selectedExp.aim,
                z0Ohm: selectedExp.z0,
                loadR: selectedExp.loadR,
                loadX: selectedExp.loadX,
                frequencyHz: selectedExp.frequencyHz,
                maxMarks: double.tryParse(marksCtrl.text) ?? 100.0,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Assign'),
          ),
        ],
      ),
    );
  }

  void _showGradeDialog(AssignmentSubmission sub, ClassroomRepository repo, String facultyUid) {
    final marksCtrl = TextEditingController(text: sub.marksAwarded?.toString() ?? '');
    final fbCtrl = TextEditingController(text: sub.facultyFeedback ?? '');
    bool publish = sub.gradePublished;
    bool returnForCorrection = false;
    String? errorMsg;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Evaluate ${sub.studentName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Student Conclusion: ${sub.studentConclusion}', style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                TextField(
                  controller: marksCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Marks Awarded'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: fbCtrl,
                  decoration: const InputDecoration(labelText: 'Written Feedback'),
                  maxLines: 3,
                ),
                CheckboxListTile(
                  value: publish,
                  onChanged: (v) => setLocal(() {
                    publish = v ?? false;
                    if (publish) returnForCorrection = false;
                  }),
                  title: const Text('Publish grade & feedback to student'),
                  contentPadding: EdgeInsets.zero,
                ),
                CheckboxListTile(
                  value: returnForCorrection,
                  onChanged: (v) => setLocal(() {
                    returnForCorrection = v ?? false;
                    if (returnForCorrection) publish = false;
                  }),
                  title: const Text('Return submission for student correction'),
                  contentPadding: EdgeInsets.zero,
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(errorMsg!, style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await repo.gradeSubmission(
                    submissionId: sub.id,
                    facultyUid: facultyUid,
                    isFacultyRole: true,
                    marksAwarded: double.tryParse(marksCtrl.text) ?? 0.0,
                    feedback: fbCtrl.text,
                    publish: publish,
                    returnForCorrection: returnForCorrection,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) setLocal(() => errorMsg = '$e');
                }
              },
              child: const Text('Save Evaluation'),
            ),
          ],
        ),
      ),
    );
  }
}
