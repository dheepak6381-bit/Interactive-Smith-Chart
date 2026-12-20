import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/data/models/classroom_models.dart';
import 'package:smith_chart/data/repositories/classroom_repository.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';

class StudentDashboardPage extends StatelessWidget {
  final CircuitState circuitState;
  final VoidCallback onOpenStudio;

  const StudentDashboardPage({
    required this.circuitState,
    required this.onOpenStudio,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthState>(context);
    final repo = Provider.of<ClassroomRepository>(context);
    /// Always uses trusted Firebase Auth UID (never display name).
    final studentUid = auth.uid ?? '';
    final studentName = auth.userName ?? 'Student';

    final classrooms = repo.classroomsForStudent(studentUid);
    final assignments = repo.assignmentsForStudent(studentUid);
    final submissions = repo.submissionsForStudent(studentUid);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Student Portal',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => _showJoinDialog(context, repo, studentUid, studentName),
            icon: const Icon(Icons.group_add),
            label: const Text('Join'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Joined Classrooms', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (classrooms.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('Not enrolled in any classroom yet'),
                subtitle: Text('Click "Join Classroom" above and enter your faculty invitation code.'),
              ),
            )
          else
            ...classrooms.map((c) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.groups),
                    title: Text(c.sectionName),
                    subtitle: Text('Institution: ${c.institutionId}'),
                  ),
                )),
          const SizedBox(height: 16),
          const Text('Assigned Experiments', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (assignments.isEmpty)
            const Card(child: ListTile(title: Text('No assignments yet.')))
          else
            ...assignments.map((a) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Exp ${a.experimentNumber}: ${a.title}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Z₀=${a.z0Ohm} Ω | Z_L=${a.loadR}+j${a.loadX} Ω | f=${UnitConverter.formatFrequency(a.frequencyHz)} | '
                          'Due: ${a.deadline.toLocal().toString().split(" ").first}',
                          style: const TextStyle(fontSize: 13),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () {
                                circuitState.updateFrequency(a.frequencyHz);
                                circuitState.loadLabQuestion(a.z0Ohm, [
                                  LoadElement(value: a.loadR, imaginaryValue: a.loadX),
                                ]);
                                onOpenStudio();
                              },
                              icon: const Icon(Icons.radar, size: 16),
                              label: const Text('Launch in Studio'),
                            ),
                            ElevatedButton.icon(
                              onPressed: () => _showSubmitDialog(context, repo, a, studentUid, studentName),
                              icon: const Icon(Icons.upload, size: 16),
                              label: const Text('Submit Active Circuit'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )),
          const SizedBox(height: 16),
          const Text('Submissions & Published Results', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (submissions.isEmpty)
            const Card(child: ListTile(title: Text('No submissions yet.')))
          else
            ...submissions.map((s) => Card(
                  child: ListTile(
                    title: Text('Submission ${s.id} (${s.status.name.toUpperCase()})'),
                    subtitle: Text(
                      s.gradePublished
                          ? 'Marks: ${s.marksAwarded ?? "-"} | Feedback: ${s.facultyFeedback ?? ""}'
                          : 'Awaiting faculty review & publication. Captured Z_in: ${s.snapshot.inputImpedanceText}',
                    ),
                  ),
                )),
        ],
      ),
    );
  }

  void _showJoinDialog(BuildContext context, ClassroomRepository repo, String uid, String name) {
    final codeCtrl = TextEditingController();
    String? errorMsg;
    bool submitting = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Join Classroom'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Invitation Code'),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  errorMsg!,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontSize: 12),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      setDialogState(() {
                        submitting = true;
                        errorMsg = null;
                      });
                      try {
                        await repo.joinClassroomWithCode(
                          inviteCode: codeCtrl.text,
                          studentUid: uid,
                          studentName: name,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            submitting = false;
                            errorMsg = '$e';
                          });
                        }
                      }
                    },
              child: Text(submitting ? 'Joining...' : 'Join'),
            ),
          ],
        ),
      ),
    );
  }

  void _showSubmitDialog(
    BuildContext context,
    ClassroomRepository repo,
    LabAssignment assignment,
    String uid,
    String name,
  ) {
    final conclusionCtrl = TextEditingController();
    final preview = LabObservationSnapshot.fromCircuitState(
      experimentId: assignment.experimentNumber,
      state: circuitState,
    );
    String? errorMsg;
    bool submitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Submit Exp ${assignment.experimentNumber}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Active Z_in: ${preview.inputImpedanceText}', style: const TextStyle(fontFamily: 'monospace')),
                Text('Active |Γ|: ${LabObservationSnapshot.formatStored(preview.gammaMag, preview.gammaMagState)}',
                    style: const TextStyle(fontFamily: 'monospace')),
                const SizedBox(height: 8),
                TextField(
                  controller: conclusionCtrl,
                  decoration: const InputDecoration(labelText: 'Your Conclusion & Observations'),
                  maxLines: 3,
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(errorMsg!, style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      setLocal(() {
                        submitting = true;
                        errorMsg = null;
                      });
                      try {
                        await repo.submitAssignment(
                          assignmentId: assignment.id,
                          studentUid: uid,
                          studentName: name,
                          snapshot: preview,
                          studentConclusion: conclusionCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          setLocal(() {
                            submitting = false;
                            errorMsg = '$e';
                          });
                        }
                      }
                    },
              child: Text(submitting ? 'Submitting...' : 'Submit Active Circuit'),
            ),
          ],
        ),
      ),
    );
  }
}
