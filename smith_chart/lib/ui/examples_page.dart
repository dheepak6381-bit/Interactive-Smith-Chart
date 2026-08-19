import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/models/tutorial_data.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:smith_chart/smith_chart_widget.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/theme/app_colors.dart';

class ExamplesPage extends StatefulWidget {
  final CircuitState state;
  final VoidCallback onBack;
  final VoidCallback onApply;

  const ExamplesPage({
    required this.state,
    required this.onBack,
    required this.onApply,
    super.key,
  });

  @override
  State<ExamplesPage> createState() => _ExamplesPageState();
}

class _ExamplesPageState extends State<ExamplesPage> {
  late String selectedTutorialId;
  late CircuitState _previewState;
  Set<String> _completedTutorials = {};
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    selectedTutorialId = allTutorials.first.id;
    _previewState = CircuitState();
    _loadCompletionStatus();
    _loadTutorialIntoPreview(allTutorials.firstWhere((t) => t.id == selectedTutorialId));
  }

  Future<void> _loadCompletionStatus() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _completedTutorials = (prefs.getStringList('completed_tutorials') ?? []).toSet();
    });
  }

  Future<void> _markCompleted(String id) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _completedTutorials.add(id);
    });
    await prefs.setStringList('completed_tutorials', _completedTutorials.toList());
  }

  @override
  void dispose() {
    _previewState.dispose();
    super.dispose();
  }

  void _loadTutorialIntoPreview(Tutorial tutorial) {
    _previewState.setupProblem(tutorial);
    
    // CUSTOM TOPIC-SPECIFIC VISUAL MATCHING
    switch (tutorial.id) {
      case 'theory_quarter_wave':
        _previewState.elements.add(TransmissionLine(id: 'l1', length: 0.25, isElectricalLength: true));
        break;
      case 'theory_single_stub':
        _previewState.autoSolveCurrentLoad();
        break;
      case 'theory_double_stub':
        _previewState.elements.add(ShortStub(id: 's1', length: 0.1003, isElectricalLength: true));
        _previewState.elements.add(TransmissionLine(id: 'l1', length: 0.125, isElectricalLength: true));
        _previewState.elements.add(ShortStub(id: 's2', length: 0.0260, isElectricalLength: true));
        break;
      case 'rw_wifi_24ghz':
        _previewState.elements.add(SeriesInductor(id: 'ind', inductance: 2.51));
        _previewState.elements.add(ShuntCapacitor(id: 'cap', capacitance: 0.867));
        break;
      case 'rw_mri_64mhz':
        _previewState.elements.add(SeriesCapacitor(id: 'c1', capacitance: 13.44));
        _previewState.elements.add(ShuntCapacitor(id: 'c2', capacitance: 149.0));
        break;
      case 'rw_5g_base_station':
        _previewState.elements.add(TransmissionLine(id: 'l1', length: 0.09, isElectricalLength: true));
        _previewState.elements.add(OpenStub(id: 's1', length: 0.08, isElectricalLength: true));
        break;
      case 'rw_rfid_915mhz':
        _previewState.elements.add(ShuntInductor(id: 'l1', inductance: 10.0));
        _previewState.elements.add(TransmissionLine(id: 'tl', length: 0.15, isElectricalLength: true));
        break;
      default:
        break;
    }
    
    // Notify to rebuild preview
    // Note: since we add directly to elements list, notifyListeners isn't implicitly called by CircuitState methods 
    // unless we use addElement, but we just want it to render statically for preview.
    // Actually, it's better to force it if needed.
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    _previewState.notifyListeners();
  }

  void _onTutorialSelected(String id) {
    setState(() {
      selectedTutorialId = id;
      _loadTutorialIntoPreview(allTutorials.firstWhere((t) => t.id == id));
    });
  }

  Widget _buildCategoryGroup(String title, TutorialCategory category, bool isMobile) {
    var tutorials = allTutorials.where((t) => t.category == category).toList();
    if (_searchQuery.isNotEmpty) {
      tutorials = tutorials.where((t) => 
        t.title.toLowerCase().contains(_searchQuery.toLowerCase()) || 
        t.description.toLowerCase().contains(_searchQuery.toLowerCase())
      ).toList();
    }
    if (tutorials.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
              color: Theme.of(context).hintColor,
            ),
          ),
        ),
        ...tutorials.map((p) {
          bool isSelected = selectedTutorialId == p.id;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => _onTutorialSelected(p.id),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      p.icon,
                      size: 20,
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).hintColor,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              p.title,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).textTheme.bodyLarge?.color,
                              ),
                            ),
                          ),
                          if (_completedTutorials.contains(p.id))
                            Icon(Icons.check_circle, size: 16, color: AppTheme.success(context)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.state.isExamMode) {
      return Scaffold(
        backgroundColor: AppTheme.background(context),
        appBar: AppBar(
          title: const Text("Interactive Tutorials"),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: widget.onBack,
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.security, color: Colors.redAccent, size: 64),
                const SizedBox(height: 24),
                Text(
                  "Interactive Tutorials are disabled during an active exam.",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary(context),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final tutorial = allTutorials.firstWhere((p) => p.id == selectedTutorialId);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final isMobile = screenWidth < 900 && !isLandscape;

    Widget sidebarContent;
    if (isMobile) {
      List<Widget> chips = [];
      for (var category in TutorialCategory.values) {
        var tutorials = allTutorials.where((t) => t.category == category).toList();
        if (_searchQuery.isNotEmpty) {
          tutorials = tutorials.where((t) => 
            t.title.toLowerCase().contains(_searchQuery.toLowerCase()) || 
            t.description.toLowerCase().contains(_searchQuery.toLowerCase())
          ).toList();
        }
        for (var p in tutorials) {
          bool isSelected = selectedTutorialId == p.id;
          chips.add(
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: ChoiceChip(
                label: Text(p.title),
                selected: isSelected,
                onSelected: (val) {
                  if (val) _onTutorialSelected(p.id);
                },
                selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
              ),
            ),
          );
        }
      }

      sidebarContent = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Text(
              "Progress: ${_completedTutorials.length} / ${allTutorials.length} Completed",
              style: TextStyle(
                color: AppTheme.textSecondary(context),
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 16.0),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              style: TextStyle(color: AppTheme.textPrimary(context)),
              decoration: InputDecoration(
                hintText: "Search tutorials...",
                hintStyle: TextStyle(color: AppTheme.textMuted(context)),
                prefixIcon: Icon(Icons.search, color: AppTheme.textMuted(context)),
                filled: true,
                fillColor: isDark ? Colors.white12 : Colors.black12,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: chips,
            ),
          ),
          const SizedBox(height: 8),
        ],
      );
    } else {
      sidebarContent = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 8.0),
            child: Text(
              "Progress: ${_completedTutorials.length} / ${allTutorials.length} Completed",
              style: TextStyle(
                color: AppTheme.textSecondary(context),
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 16.0),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              style: TextStyle(color: AppTheme.textPrimary(context)),
              decoration: InputDecoration(
                hintText: "Search tutorials...",
                hintStyle: TextStyle(color: AppTheme.textMuted(context)),
                prefixIcon: Icon(Icons.search, color: AppTheme.textMuted(context)),
                filled: true,
                fillColor: isDark ? Colors.white12 : Colors.black12,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _buildCategoryGroup("Smith Chart Basics", TutorialCategory.basics, isMobile),
                _buildCategoryGroup("Core Matching Theory", TutorialCategory.theory, isMobile),
                _buildCategoryGroup("Real-World Engineering", TutorialCategory.realWorld, isMobile),
              ],
            ),
          ),
        ],
      );
    }

    Widget markdownContainer = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E2E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: MarkdownBody( // MarkdownBody doesn't scroll independently, good for Column
        data: tutorial.detailedMarkdown,
        styleSheet: MarkdownStyleSheet(
          h1: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold, fontSize: 24),
          h2: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
          h3: TextStyle(color: Theme.of(context).colorScheme.secondary, fontWeight: FontWeight.bold, fontSize: 18),
          p: const TextStyle(fontSize: 16, height: 1.6),
          code: TextStyle(
            backgroundColor: isDark ? Colors.black26 : Colors.grey[200],
            fontFamily: 'monospace',
          ),
          codeblockDecoration: BoxDecoration(
            color: isDark ? Colors.black54 : Colors.grey[100],
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );

    Widget visualPreview = Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161621) : const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.1)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            width: double.infinity,
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
            child: const Text(
              "INTERACTIVE VISUAL PREVIEW",
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.5, fontSize: 12),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: ListenableBuilder(
                listenable: _previewState,
                builder: (context, _) {
                  return ChangeNotifierProvider.value(
                    value: _previewState,
                    child: Builder(
                      builder: (ctx) {
                        return SmithChartWidget(
                          trajectory: _previewState.trajectory,
                          elements: _previewState.elements,
                          isAdmittanceView: _previewState.isAdmittanceView,
                          frequency: _previewState.frequency,
                          isTowardsGenerator: _previewState.isTowardsGenerator,
                          matchingMode: _previewState.matchingMode,
                          doubleStubSpacing: _previewState.doubleStubSpacing,
                        );
                      }
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );

    Widget applyButtons = Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 20),
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              foregroundColor: Theme.of(context).colorScheme.primary,
              side: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              _markCompleted(tutorial.id);
              widget.state.setupProblem(tutorial);
              widget.onApply();
            },
            icon: const Icon(Icons.handyman),
            label: const Text('APPLY TO ENGINEERING LAB', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
        if (tutorial.category != TutorialCategory.basics) ...[
          const SizedBox(width: 16),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 20),
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                _markCompleted(tutorial.id);
                widget.state.setupProblem(tutorial);
                widget.state.autoSolveCurrentLoad();
                widget.onApply();
              },
              icon: const Icon(Icons.auto_awesome),
              label: const Text('AUTO SOLVE (AI)', style: TextStyle(fontWeight: FontWeight.bold)),
            ).animate(onPlay: (controller) => controller.repeat()).shimmer(duration: 1500.ms),
          ),
        ],
      ],
    );

    Widget mainPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tutorial.title,
          style: TextStyle(
            fontSize: isMobile ? 24 : 32,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            tutorial.category.name.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.5,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 20),
        
        Text(
          tutorial.description,
          style: TextStyle(
            fontSize: 16,
            color: Theme.of(context).textTheme.bodyLarge?.color?.withValues(alpha: 0.8),
            fontStyle: FontStyle.italic,
          ),
        ),
        const SizedBox(height: 24),
        
        Expanded(
          child: isMobile
            ? SingleChildScrollView(
                child: Column(
                  children: [
                    SizedBox(
                      height: 400, // Fixed height for interactive preview on mobile
                      child: visualPreview,
                    ),
                    const SizedBox(height: 16),
                    if (tutorial.imagePath != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(tutorial.imagePath!, height: 200, width: double.infinity, fit: BoxFit.cover),
                      ),
                      const SizedBox(height: 16),
                    ],
                    markdownContainer,
                    const SizedBox(height: 24),
                    applyButtons,
                    const SizedBox(height: 40),
                  ],
                ),
              )
            : Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      children: [
                        if (tutorial.imagePath != null) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.asset(tutorial.imagePath!, height: 250, width: double.infinity, fit: BoxFit.cover),
                          ),
                          const SizedBox(height: 16),
                        ],
                        Expanded(child: SingleChildScrollView(child: markdownContainer)),
                        const SizedBox(height: 16),
                        applyButtons,
                      ],
                    )
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 4,
                    child: visualPreview,
                  ),
                ],
              ),
        ),
      ],
    );

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF1A1A2E), const Color(0xFF16213E)]
                : [const Color(0xFFF0F2F5), const Color(0xFFE0E5EC)],
          ),
        ),
        child: Column(
          children: [
            SafeArea(
              child: Padding(
                padding: EdgeInsets.all(isMobile ? 16 : 24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios),
                      onPressed: widget.onBack,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        screenWidth < 400 ? 'TUTORIALS' : 'INTERACTIVE TUTORIALS & MANUALS',
                        style: TextStyle(
                          fontSize: isMobile ? 16 : 20,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: isMobile
                  ? Column(
                      children: [
                        sidebarContent,
                        const Divider(),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: KeyedSubtree(
                                key: ValueKey(selectedTutorialId),
                                child: mainPanel,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 350,
                          margin: const EdgeInsets.only(left: 24, bottom: 24),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E1E2E).withValues(alpha: 0.8) : Colors.white.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppTheme.border(context)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 20,
                              )
                            ],
                          ),
                          child: sidebarContent,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 32, right: 32, bottom: 24),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: KeyedSubtree(
                                key: ValueKey(selectedTutorialId),
                                child: mainPanel,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
