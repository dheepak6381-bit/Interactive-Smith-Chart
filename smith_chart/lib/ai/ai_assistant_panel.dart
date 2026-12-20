import 'dart:convert';
import 'package:complex/complex.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/ai/circuit_context_snapshot.dart';
import 'package:smith_chart/ai/nlp_engine.dart';
import 'package:smith_chart/ai/offline_rf_tutor.dart';
import 'package:smith_chart/ai/on_device_llm_service.dart';
import 'package:smith_chart/ai/rf_solver.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final String? tierBadge;
  final String? provenanceNote;
  final Widget? actionWidget;

  ChatMessage({
    required this.text,
    required this.isUser,
    this.tierBadge,
    this.provenanceNote,
    this.actionWidget,
  });
}

class AiAssistantPanel extends StatefulWidget {
  final CircuitState state;
  final VoidCallback onClose;

  const AiAssistantPanel({
    required this.state,
    required this.onClose,
    super.key,
  });

  @override
  State<AiAssistantPanel> createState() => _AiAssistantPanelState();
}

class _AiAssistantPanelState extends State<AiAssistantPanel> {
  static const String _historyPrefsKey = 'chat_history';
  final List<ChatMessage> _messages = [];
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final OfflineRfTutor _tutor = OfflineRfTutor();

  TutorLanguage _language = TutorLanguage.english;
  TutorPedagogyMode _pedagogy = TutorPedagogyMode.standard;
  TutorExecutionTier _activeTier = TutorExecutionTier.knowledgeRetrieval;
  LocalLlmDeviceStatus? _deviceStatus;
  bool _isThinking = false;

  @override
  void initState() {
    super.initState();
    _messages.add(
      ChatMessage(
        text:
            "Hello! I am your **SMITH CHART.IO 3.0 Offline RF Tutor**.\n"
            "All numerical calculations come from the **deterministic Pure Dart RF Engine** + bundled RF Knowledge Base — zero internet or external API keys required.\n\n"
            "Try: *'What is a Smith Chart?'*, *'Analyze my current circuit'*, *'Solve single-stub matching'*, or *'Verify my answer VSWR = 2.0'*.",
        isUser: false,
        tierBadge: _activeTier.shortLabel,
      ),
    );
    _refreshHardwareStatus();
    _loadHistory();
  }

  Future<void> _refreshHardwareStatus() async {
    final status = await OnDeviceLlmService.instance.inspectCapabilities();
    if (!mounted) return;
    setState(() {
      _deviceStatus = status;
      if (status.modelLoaded) {
        _activeTier = TutorExecutionTier.localLlm;
      }
    });
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = prefs.getStringList(_historyPrefsKey);
      if (history != null && history.isNotEmpty && mounted) {
        setState(() {
          _messages.clear();
          for (final item in history) {
            try {
              final map = jsonDecode(item) as Map<String, dynamic>;
              _messages.add(
                ChatMessage(
                  text: (map['text'] as String?) ?? '',
                  isUser: (map['isUser'] as bool?) ?? false,
                  tierBadge: map['tierBadge'] as String?,
                  provenanceNote: map['provenanceNote'] as String?,
                ),
              );
            } catch (_) {}
          }
        });
        _scrollToBottom();
      }
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String> historyList = _messages
          .map(
            (m) => jsonEncode({
              'text': m.text,
              'isUser': m.isUser,
              if (m.tierBadge != null) 'tierBadge': m.tierBadge,
              if (m.provenanceNote != null) 'provenanceNote': m.provenanceNote,
            }),
          )
          .toList();
      await prefs.setStringList(_historyPrefsKey, historyList);
    } catch (_) {}
  }

  Future<void> _deleteHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_historyPrefsKey);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _messages.clear();
      _messages.add(
        ChatMessage(
          text: 'Chat history cleared. Ask any RF question or Smith Chart command.',
          isUser: false,
          tierBadge: _activeTier.shortLabel,
        ),
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmitted(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isThinking) return;

    setState(() {
      _messages.add(ChatMessage(text: trimmed, isUser: true));
      _isThinking = true;
    });
    _controller.clear();
    await _saveHistory();
    _scrollToBottom();

    final snapshot = CircuitContextSnapshot.fromState(widget.state);
    final response = await _tutor.ask(
      query: trimmed,
      snapshot: snapshot,
      language: _language,
      mode: _pedagogy,
      tryLocalLlm: _deviceStatus?.modelLoaded ?? false,
    );

    if (!mounted) return;

    Widget? actionWidget;

    // Handle explicit interactive Studio commands cleanly
    final cmd = response.studioCommandResult;
    if (cmd != null) {
      if (cmd.type == IntentType.command) {
        if (cmd.zo != null) widget.state.updateZo(cmd.zo!);
        if (cmd.frequency != null) widget.state.updateFrequency(cmd.frequency!);
        if (cmd.elementsToAdd != null) {
          for (final element in cmd.elementsToAdd!) {
            if (element is LoadElement) {
              widget.state.elements.clear();
            }
            widget.state.addElement(element);
          }
        }
        actionWidget = const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green, size: 16),
            SizedBox(width: 6),
            Expanded(child: Text('Applied command to active circuit.', style: TextStyle(fontSize: 12))),
          ],
        );
      } else if (cmd.type == IntentType.example) {
        actionWidget = Column(
          children: [
            _buildExampleButton('Transmission Line', 'transmission_line'),
            _buildExampleButton('Single Stub Matching', 'single_stub'),
            _buildExampleButton('Double Stub Matching', 'double_stub'),
          ],
        );
      } else if (cmd.type == IntentType.reverseSolve) {
        widget.state.loadLabQuestion(cmd.zo ?? widget.state.zo, [
          LoadElement(value: cmd.zlR ?? 50, imaginaryValue: cmd.zlX ?? 0),
        ]);
      } else if (cmd.type == IntentType.labQuestion) {
        final zL = Complex(cmd.zlR ?? 50, cmd.zlX ?? 0);
        final zo = cmd.zo ?? widget.state.zo;
        final sols = cmd.isDoubleStub == true
            ? RFSolver.solveDoubleStub(zL, zo, cmd.frequency ?? widget.state.frequency, 0.125)
            : RFSolver.solveSingleStub(zL, zo, cmd.frequency ?? widget.state.frequency);
        final List<CircuitElement> newElements = [
          LoadElement(value: zL.real, imaginaryValue: zL.imaginary),
          if (sols.isNotEmpty) ...sols.first,
        ];
        if (cmd.frequency != null) widget.state.updateFrequency(cmd.frequency!);
        widget.state.loadLabQuestion(zo, newElements);
      }
    } else if (response.requiresUserConfirmationForCircuitEdit &&
        response.suggestedElementsToAdd != null &&
        response.suggestedElementsToAdd!.isNotEmpty) {
      // Never mutate circuit from Q&A without explicit user confirmation.
      actionWidget = ElevatedButton.icon(
        icon: const Icon(Icons.playlist_add_check, size: 16),
        label: const Text('Apply Suggested Match to Chart'),
        onPressed: () {
          final z0 = response.suggestedZ0 ?? widget.state.zo;
          final existingLoad = widget.state.elements.isNotEmpty && widget.state.elements.first is LoadElement
              ? widget.state.elements.first as LoadElement
              : LoadElement(value: z0);
          widget.state.pushUndoSnapshot();
          widget.state.loadLabQuestion(z0, [
            existingLoad,
            ...response.suggestedElementsToAdd!,
          ]);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Applied verified matching circuit to Smith Chart.')),
          );
        },
      );
    }

    setState(() {
      _activeTier = response.tierUsed;
      _isThinking = false;
      _messages.add(
        ChatMessage(
          text: response.markdown,
          isUser: false,
          tierBadge: response.tierUsed.shortLabel,
          provenanceNote: response.provenanceNote,
          actionWidget: actionWidget,
        ),
      );
    });
    await _saveHistory();
    _scrollToBottom();
  }

  Widget _buildExampleButton(String label, String type) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 34)),
        onPressed: () {
          widget.state.loadExample(type);
          setState(() {
            _messages.add(
              ChatMessage(
                text: 'Applied **$label** example to your Smith Chart.',
                isUser: false,
                tierBadge: TutorExecutionTier.deterministicSolver.shortLabel,
              ),
            );
          });
        },
        child: Text(label),
      ),
    );
  }

  Future<void> _showLocalModelDialog() async {
    await _refreshHardwareStatus();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final st = _deviceStatus;
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.memory_outlined),
                SizedBox(width: 8),
                Expanded(child: Text('On-Device GGUF Model Pack (Optional)')),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      st == null
                          ? 'Inspecting device hardware...'
                          : st.platformSupported
                              ? 'Hardware: ${st.hardwareName}\n'
                                  'Free RAM: ${st.freeRamMb > 0 ? '${st.freeRamMb} MB' : 'Unknown'} | '
                                  'Vulkan GPU: ${st.gpuVulkanSupported ? 'Yes (layers=${st.recommendedGpuLayers})' : 'CPU mode'}\n'
                                  'Active Model: ${st.modelLoaded ? (st.loadedModelName ?? 'Loaded') : 'None (Using Mode B/C Offline Engine)'}'
                              : 'Current Runtime: ${st.hardwareName}\n'
                                  'Native llama.cpp inference runs only on compatible Android ARM64 builds.\n'
                                  'Mode B (Bundled RF Knowledge Base) + Mode C (Pure Dart RF Solver) remain 100% active offline.',
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (st?.lastError != null) ...[
                      const SizedBox(height: 8),
                      Text(st!.lastError!, style: const TextStyle(color: Colors.amber, fontSize: 12)),
                    ],
                    const SizedBox(height: 12),
                    const Text('Compatible Open-Weight Quantized Models (Import .gguf):',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    for (final rec in recommendedOfflineModels)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '• ${rec.name} (${rec.license}, ${rec.approxSize}, ${rec.minFreeRam})\n  ${rec.strengths}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              if (st?.modelLoaded == true)
                TextButton(
                  onPressed: () async {
                    await OnDeviceLlmService.instance.unloadModel();
                    await _refreshHardwareStatus();
                    setModalState(() {});
                  },
                  child: const Text('Unload Model'),
                ),
              if (st?.platformSupported == true)
                FilledButton.icon(
                  icon: const Icon(Icons.folder_open, size: 16),
                  label: const Text('Import .gguf File'),
                  onPressed: () async {
                    final picked = await FilePicker.platform.pickFiles(type: FileType.any);
                    final path = picked?.files.single.path;
                    if (path == null || !path.toLowerCase().endsWith('.gguf')) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please select a valid .gguf model file.')),
                        );
                      }
                      return;
                    }
                    await OnDeviceLlmService.instance.loadModelFromPath(path);
                    await _refreshHardwareStatus();
                    setModalState(() {});
                  },
                ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          );
        },
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = AppTheme.primary(context);

    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            color: AppTheme.navyDeep,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.psychology, color: AppTheme.tealPrimaryDark, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'OFFLINE RF TUTOR',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.memory, color: Colors.white70, size: 19),
                      onPressed: _showLocalModelDialog,
                      tooltip: 'On-Device LLM Settings (.gguf)',
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, color: Colors.white70, size: 19),
                      onPressed: _deleteHistory,
                      tooltip: 'Clear History',
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, color: Colors.white, size: 20),
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.tealPrimaryDark.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _activeTier.shortLabel,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppTheme.tealPrimaryDark, fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                    ),
                    DropdownButton<TutorLanguage>(
                      value: _language,
                      dropdownColor: AppTheme.navySurface,
                      underline: const SizedBox.shrink(),
                      isDense: true,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                      items: const [
                        DropdownMenuItem(value: TutorLanguage.english, child: Text('English')),
                        DropdownMenuItem(value: TutorLanguage.tamil, child: Text('தமிழ்')),
                        DropdownMenuItem(value: TutorLanguage.tanglish, child: Text('Tanglish')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _language = v);
                      },
                    ),
                    DropdownButton<TutorPedagogyMode>(
                      value: _pedagogy,
                      dropdownColor: AppTheme.navySurface,
                      underline: const SizedBox.shrink(),
                      isDense: true,
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                      items: const [
                        DropdownMenuItem(value: TutorPedagogyMode.standard, child: Text('Standard')),
                        DropdownMenuItem(value: TutorPedagogyMode.beginner, child: Text('Beginner')),
                        DropdownMenuItem(value: TutorPedagogyMode.stepByStep, child: Text('Steps')),
                        DropdownMenuItem(value: TutorPedagogyMode.hint, child: Text('Hint')),
                        DropdownMenuItem(value: TutorPedagogyMode.viva, child: Text('Viva')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _pedagogy = v);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length,
              itemBuilder: (ctx, i) => _buildMessageBubble(_messages[i], isDark, primary),
            ),
          ),
          if (_isThinking)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                _quickPromptChip('Analyze my current circuit'),
                _quickPromptChip('Solve single-stub matching'),
                _quickPromptChip('Compare Pi and T matching'),
                _quickPromptChip('Generate viva questions'),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      hintText: 'Ask RF question, command, or verify answer...',
                      hintStyle: const TextStyle(fontSize: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: isDark ? Colors.white10 : Colors.grey.shade200,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    ),
                    onSubmitted: _handleSubmitted,
                  ),
                ),
                const SizedBox(width: 6),
                CircleAvatar(
                  backgroundColor: primary,
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white, size: 18),
                    onPressed: () => _handleSubmitted(_controller.text),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickPromptChip(String prompt) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ActionChip(
        visualDensity: VisualDensity.compact,
        label: Text(prompt, style: const TextStyle(fontSize: 11)),
        onPressed: () => _handleSubmitted(prompt),
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage msg, bool isDark, Color primary) {
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: msg.isUser ? primary : (isDark ? Colors.white12 : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!msg.isUser && msg.tierBadge != null) ...[
              Text(
                msg.tierBadge!,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: primary),
              ),
              const SizedBox(height: 4),
            ],
            MarkdownBody(
              data: msg.text,
              styleSheet: MarkdownStyleSheet(
                p: TextStyle(
                  color: msg.isUser ? Colors.white : Theme.of(context).textTheme.bodyLarge?.color,
                  fontSize: 13,
                ),
                strong: TextStyle(
                  color: msg.isUser ? Colors.white : Theme.of(context).textTheme.titleSmall?.color,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
                listBullet: TextStyle(
                  color: msg.isUser ? Colors.white : Theme.of(context).textTheme.bodyLarge?.color,
                  fontSize: 13,
                ),
              ),
            ),
            if (msg.provenanceNote != null && !msg.isUser) ...[
              const SizedBox(height: 6),
              Text(
                msg.provenanceNote!,
                style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: Colors.grey),
              ),
            ],
            if (msg.actionWidget != null) ...[
              const SizedBox(height: 8),
              msg.actionWidget!,
            ],
          ],
        ),
      ),
    );
  }
}
