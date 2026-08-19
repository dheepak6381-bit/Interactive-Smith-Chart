import 'package:flutter/material.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/ai/local_model_engine.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/ai/nlp_engine.dart';
import 'package:smith_chart/ai/rf_solver.dart';
import 'package:complex/complex.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final Widget? actionWidget;

  ChatMessage({required this.text, required this.isUser, this.actionWidget});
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
  final List<ChatMessage> _messages = [];
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _messages.add(
      ChatMessage(
        text:
            "Hello! I am your **SMITH CHART.IO** Assistant.\nI run entirely **OFFLINE** using a local Neural Inference Engine.\n\nAsk me questions ('What is VSWR?'), give commands ('Add load 50'), or ask for help ('Match this').",
        isUser: false,
      ),
    );
    widget.state.addListener(_checkState);
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final history = prefs.getStringList('chat_history');
    if (history != null && history.isNotEmpty) {
      setState(() {
        _messages.clear();
        for (var item in history) {
          try {
            final map = jsonDecode(item);
            _messages.add(ChatMessage(text: map['text'], isUser: map['isUser']));
          } catch (e) {
            // Ignore error
          }
        }
      });
      _scrollToBottom();
    }
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> historyList = _messages.map((m) => jsonEncode({'text': m.text, 'isUser': m.isUser})).toList();
    await prefs.setStringList('chat_history', historyList);
  }

  Future<void> _deleteHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('chat_history');
    setState(() {
      _messages.clear();
      _messages.add(
        ChatMessage(
          text: "History deleted. How can I help you?",
          isUser: false,
        ),
      );
    });
  }

  @override
  void dispose() {
    widget.state.removeListener(_checkState);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _checkState() {
    // Optional: Proactive alerts
  }

  void _handleSubmitted(String text) {
    if (text.trim().isEmpty) return;

    setState(() {
      _messages.add(ChatMessage(text: text, isUser: true));
    });
    _controller.clear();
    _saveHistory();
    _scrollToBottom();

    _processAiResponse(text);
  }

  void _processAiResponse(String text) async {
    debugPrint("AI Processing: $text");

    // 1. Process via Local NLP & Model Engine
    final localResult = NLPEngine.process(text, isExamMode: widget.state.isExamMode);

    if (localResult.type != IntentType.unknown) {
      if (localResult.type == IntentType.solve) {
        _handleSolveIntent(localResult);
      } else {
        _executeLocalCommand(localResult);
      }
      return;
    }

    // 2. Default Fallback (Rule-based)
    setState(() {
      _messages.add(
        ChatMessage(
          text:
              "I'm specialized in RF matching. Try asking 'What is VSWR?' or 'Solve this load'.",
          isUser: false,
        ),
      );
    });
    _saveHistory();
    _scrollToBottom();
  }

  void _handleSolveIntent(NIpResult result) {
    if (widget.state.elements.isEmpty) {
      setState(() {
        _messages.add(
          ChatMessage(
            text: "Please add a load first before solving.",
            isUser: false,
          ),
        );
      });
      return;
    }

    // Find the first load element
    LoadElement? load;
    try {
      load =
          widget.state.elements.firstWhere((e) => e is LoadElement)
              as LoadElement;
    } catch (_) {
      load = null;
    }

    if (load == null) {
      setState(() {
        _messages.add(
          ChatMessage(
            text: "I couldn't find a Load to match. Please 'Add Load' first.",
            isUser: false,
          ),
        );
      });
      return;
    }

    bool isDoubleStub = widget.state.matchingMode == MatchingMode.doubleStub;
    final zL = Complex(load.value, load.imaginaryValue);
    final recommendations = LocalModelEngine.solveForLoad(
      zL,
      widget.state.zo,
      widget.state.frequency,
      isDoubleStub: isDoubleStub,
      doubleStubSpacing: widget.state.doubleStubSpacing,
    );

    // 1. Add Message
    setState(() {
      _messages.add(ChatMessage(text: result.response, isUser: false));
      _messages.add(
        ChatMessage(text: LocalModelEngine.getReasoning(zL, isDoubleStub: isDoubleStub), isUser: false),
      );
    });

    // 2. Add Elements
    for (var element in recommendations) {
      widget.state.addElement(element);
    }

    _saveHistory();
    _scrollToBottom();
  }

  void _executeLocalCommand(NIpResult result) {
    if (result.type == IntentType.command) {
      bool hasChanges = false;
      
      if (result.zo != null) {
        widget.state.updateZo(result.zo!);
        hasChanges = true;
      }

      if (result.frequency != null) {
        widget.state.updateFrequency(result.frequency!);
        hasChanges = true;
      }
      
      if (result.elementsToAdd != null) {
        for (var element in result.elementsToAdd!) {
          if (element is LoadElement) {
            widget.state.elements.clear();
            widget.state.addElement(element);
          } else {
            widget.state.addElement(element);
          }
        }
        hasChanges = true;
      }
      
      if (hasChanges) {
        setState(() {
          _messages.add(
            ChatMessage(
              text: result.response,
              isUser: false,
              actionWidget: const Icon(
                Icons.check_circle,
                color: Colors.green,
                size: 16,
              ),
            ),
          );
        });
      }
    } else if (result.type == IntentType.solve) {
      _handleSolveIntent(result);
    } else if (result.type == IntentType.example) {
      _showExampleOptions();
    } else if (result.type == IntentType.labQuestion) {
      // Apply frequency first if parsed
      if (result.frequency != null) {
        widget.state.updateFrequency(result.frequency!);
      }
      final double activeFreq = widget.state.frequency;
      final double activeZo = result.zo ?? widget.state.zo;

      List<CircuitElement> newElements = [
        LoadElement(value: result.zlR ?? 50, imaginaryValue: result.zlX ?? 0)
      ];

      if (result.isDoubleStub == true) {
        // Double-stub: use analytic solver for correct initial values
        final zL = Complex(result.zlR ?? 50, result.zlX ?? 0);
        final solutions = RFSolver.solveDoubleStub(zL, activeZo, activeFreq, 0.125);

        if (solutions.isNotEmpty) {
          final best = solutions.reduce((a, b) {
            final dA = a[0].value + a[2].value;
            final dB = b[0].value + b[2].value;
            return dA <= dB ? a : b;
          });
          newElements.addAll(best);
        } else {
          // Fallback to placeholders if forbidden region
          newElements.add(ShortStub(
            id: 'ai_ds_stub1_${DateTime.now().millisecond}',
            length: 0.10,
            isElectricalLength: true,
          ));
          newElements.add(TransmissionLine(
            id: 'ai_ds_line_${DateTime.now().millisecond}',
            length: 0.125,
            isElectricalLength: true,
          ));
          newElements.add(ShortStub(
            id: 'ai_ds_stub2_${DateTime.now().millisecond}',
            length: 0.10,
            isElectricalLength: true,
          ));
        }
      } else {
        // Single-stub: use analytic solver for correct initial values
        final zL = Complex(result.zlR ?? 50, result.zlX ?? 0);
        final solutions = RFSolver.solveSingleStub(zL, activeZo, activeFreq);

        if (solutions.isNotEmpty) {
          // Use the solution with the shorter stub distance (textbook convention)
          final best = solutions.reduce((a, b) {
            final dA = (a[0] as TransmissionLine).value;
            final dB = (b[0] as TransmissionLine).value;
            return dA <= dB ? a : b;
          });
          newElements.addAll(best);
        } else {
          // Fallback to placeholders
          newElements.add(TransmissionLine(
            id: 'ai_ss_line_${DateTime.now().millisecond}',
            length: 0.15,
            isElectricalLength: true,
          ));
          newElements.add(ShortStub(
            id: 'ai_ss_stub_${DateTime.now().millisecond}',
            length: 0.15,
            isElectricalLength: true,
          ));
        }
      }

      widget.state.loadLabQuestion(activeZo, newElements);

      setState(() {
        _messages.add(ChatMessage(text: result.response, isUser: false));
      });
    } else if (result.type == IntentType.analysis || result.type == IntentType.reverseSolve) {
      // Just load the target load onto the chart without any matching network
      List<CircuitElement> newElements = [
        LoadElement(value: result.zlR ?? 50, imaginaryValue: result.zlX ?? 0)
      ];
      widget.state.loadLabQuestion(result.zo ?? 50.0, newElements);

      setState(() {
        _messages.add(ChatMessage(text: result.response, isUser: false));
      });
    } else {
      // Default fallback for any intents that forgot to add a message
      if (result.response.isNotEmpty) {
        setState(() {
          _messages.add(ChatMessage(text: result.response, isUser: false));
        });
      }
    }
    _saveHistory();
    _scrollToBottom();
  }

  void _showExampleOptions() {
    setState(() {
      _messages.add(
        ChatMessage(
          text:
              "I can show you specific matching examples. Which one interests you?",
          isUser: false,
          actionWidget: Column(
            children: [
              _buildExampleButton("Transmission Line", "transmission_line"),
              _buildExampleButton("Single Stub Matching", "single_stub"),
              _buildExampleButton("Double Stub Matching", "double_stub"),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildExampleButton(String label, String type) {
    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.secondary,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 36),
        ),
        onPressed: () {
          widget.state.loadExample(type);
          setState(() {
            _messages.add(
              ChatMessage(
                text:
                    "Applied the **$label** example to your workspace! Check the Smith Chart and Schematic.",
                isUser: false,
              ),
            );
          });
        },
        child: Text(label),
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: const Color(0xFF6200EE),
            child: Row(
              children: [
                const Icon(Icons.chat_bubble, color: Colors.white),
                const SizedBox(width: 8),
                const Text(
                  "AI ASSISTANT",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.white),
                  onPressed: _deleteHistory,
                  tooltip: 'Delete History',
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),

          // Messages List
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (ctx, i) {
                final msg = _messages[i];
                return _buildMessageBubble(msg);
              },
            ),
          ),

          const Divider(height: 1),

          // Input Field
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      hintText: "Type a command or question...",
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: isDark ? Colors.white10 : Colors.grey[200],
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                    onSubmitted: _handleSubmitted,
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: const Color(0xFF6200EE),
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

  Widget _buildMessageBubble(ChatMessage msg) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: msg.isUser
              ? Theme.of(context).colorScheme.primary
              : (isDark ? Colors.white12 : Colors.grey[200]),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(12),
            topRight: const Radius.circular(12),
            bottomLeft: Radius.circular(msg.isUser ? 12 : 0),
            bottomRight: Radius.circular(msg.isUser ? 0 : 12),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MarkdownBody(
              data: msg.text,
              styleSheet: MarkdownStyleSheet(
                p: TextStyle(
                  color: msg.isUser
                      ? Colors.white
                      : Theme.of(context).textTheme.bodyLarge?.color,
                  fontSize: 13,
                ),
                strong: TextStyle(
                  color: msg.isUser
                      ? Colors.white
                      : Theme.of(context).textTheme.titleSmall?.color,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
                listBullet: TextStyle(
                  color: msg.isUser
                      ? Colors.white
                      : Theme.of(context).textTheme.bodyLarge?.color,
                  fontSize: 13,
                ),
              ),
            ),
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
