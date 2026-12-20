import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:smith_chart/ai/circuit_context_snapshot.dart';
import 'package:smith_chart/ai/offline_rf_tutor.dart';
import 'package:smith_chart/ai/on_device_llm_service.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';

export 'package:smith_chart/ai/offline_rf_tutor.dart' show TutorLanguage;

/// Full-page Bilingual Analytical RF Tutor (English / தமிழ் / Tanglish) backed
/// by [OfflineRfTutor] (3-tier fallback + Pure Dart RF Engine + bundled KB).
class BilingualTutorPage extends StatefulWidget {
  final CircuitState state;

  const BilingualTutorPage({required this.state, super.key});

  @override
  State<BilingualTutorPage> createState() => _BilingualTutorPageState();
}

class _BilingualTutorPageState extends State<BilingualTutorPage> {
  final OfflineRfTutor _tutor = OfflineRfTutor();
  final _queryCtrl = TextEditingController();
  final _answerVswrCtrl = TextEditingController();

  TutorLanguage _lang = TutorLanguage.english;
  TutorPedagogyMode _pedagogy = TutorPedagogyMode.standard;
  OfflineTutorResponse? _activeResponse;
  String? _verifyResult;
  LocalLlmDeviceStatus? _deviceStatus;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadHardwareAndCircuitIntro();
  }

  Future<void> _loadHardwareAndCircuitIntro() async {
    final status = await OnDeviceLlmService.instance.inspectCapabilities();
    final intro = await _tutor.ask(
      query: 'Analyze my current circuit',
      snapshot: CircuitContextSnapshot.fromState(widget.state),
      language: _lang,
      mode: _pedagogy,
      tryLocalLlm: status.modelLoaded,
    );
    if (!mounted) return;
    setState(() {
      _deviceStatus = status;
      _activeResponse = intro;
    });
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _answerVswrCtrl.dispose();
    super.dispose();
  }

  Future<void> _askTutor(String prompt) async {
    if (prompt.trim().isEmpty) return;
    setState(() => _loading = true);
    final res = await _tutor.ask(
      query: prompt,
      snapshot: CircuitContextSnapshot.fromState(widget.state),
      language: _lang,
      mode: _pedagogy,
      tryLocalLlm: _deviceStatus?.modelLoaded ?? false,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _activeResponse = res;
    });
  }

  Future<void> _verifyVswr() async {
    final entered = _answerVswrCtrl.text.trim();
    if (entered.isEmpty) return;
    final res = await _tutor.ask(
      query: 'Verify my answer VSWR = $entered',
      snapshot: CircuitContextSnapshot.fromState(widget.state),
      language: _lang,
      mode: _pedagogy,
      tryLocalLlm: false,
    );
    if (!mounted) return;
    setState(() => _verifyResult = res.markdown);
  }

  @override
  Widget build(BuildContext context) {
    final primary = AppTheme.primary(context);
    final activeSnapshot = CircuitContextSnapshot.fromState(widget.state);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Bilingual RF Tutor (EN / தமிழ் / Tanglish)'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                avatar: Icon(
                  _deviceStatus?.modelLoaded == true ? Icons.memory : Icons.offline_bolt,
                  size: 16,
                  color: primary,
                ),
                label: Text(
                  _activeResponse?.tierUsed.shortLabel ?? 'Mode B: Local RF Knowledge + Engine',
                ),
              ),
              ChoiceChip(
                label: const Text('English'),
                selected: _lang == TutorLanguage.english,
                onSelected: (_) {
                  setState(() => _lang = TutorLanguage.english);
                  _askTutor('Analyze my current circuit');
                },
              ),
              ChoiceChip(
                label: const Text('தமிழ்'),
                selected: _lang == TutorLanguage.tamil,
                onSelected: (_) {
                  setState(() => _lang = TutorLanguage.tamil);
                  _askTutor('Analyze my current circuit');
                },
              ),
              ChoiceChip(
                label: const Text('Tanglish'),
                selected: _lang == TutorLanguage.tanglish,
                onSelected: (_) {
                  setState(() => _lang = TutorLanguage.tanglish);
                  _askTutor('Analyze my current circuit');
                },
              ),
              DropdownButton<TutorPedagogyMode>(
                value: _pedagogy,
                items: const [
                  DropdownMenuItem(value: TutorPedagogyMode.standard, child: Text('Standard Mode')),
                  DropdownMenuItem(value: TutorPedagogyMode.beginner, child: Text('Beginner Mode')),
                  DropdownMenuItem(value: TutorPedagogyMode.advanced, child: Text('Advanced Mode')),
                  DropdownMenuItem(value: TutorPedagogyMode.stepByStep, child: Text('Step-by-Step Mode')),
                  DropdownMenuItem(value: TutorPedagogyMode.hint, child: Text('Hint Mode')),
                  DropdownMenuItem(value: TutorPedagogyMode.viva, child: Text('Viva Mode')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _pedagogy = v);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final q in const [
                'What is a Smith Chart?',
                'Why do we normalize impedance?',
                'Calculate reflection coefficient',
                'Solve single-stub matching',
                'Compare Pi and T matching',
                'Explain wavelength toward generator',
                'Explain my S2P measurement',
                'Suggest a suitable RF experiment',
              ])
                ActionChip(
                  label: Text(q, style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    _queryCtrl.text = q;
                    _askTutor(q);
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _queryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ask any RF engineering or viva question offline',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: _askTutor,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _loading ? null : () => _askTutor(_queryCtrl.text),
                icon: const Icon(Icons.send),
                label: const Text('Ask'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading) const LinearProgressIndicator(),
          if (_activeResponse != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MarkdownBody(data: _activeResponse!.markdown),
                    const SizedBox(height: 10),
                    Text(
                      _activeResponse!.provenanceNote,
                      style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Verify My Answer / Diagnose Mistake (Active VSWR = ${activeSnapshot.vswr.format(decimals: 3)})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _answerVswrCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Enter your calculated VSWR (or negative RL to test convention)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(onPressed: _verifyVswr, child: const Text('Verify')),
                    ],
                  ),
                  if (_verifyResult != null) ...[
                    const SizedBox(height: 10),
                    MarkdownBody(data: _verifyResult!),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Single Source of Truth: Every numerical calculation uses Pure Dart RF Engine v${RfConstants.engineVersion} deterministically. '
            'No external cloud AI service or internet connection is required.',
            style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
